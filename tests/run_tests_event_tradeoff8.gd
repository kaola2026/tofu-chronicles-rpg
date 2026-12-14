## event-tradeoff-8:眼孔棚 / 缝口 / 胶铜岔 / 换盔摊。每个选项都有可见代价。
extends RefCounted

const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Ev = preload("res://core/events.gd")
const RB = preload("res://core/run_battle.gd")
const Sc = preload("res://view/screens.gd")
const D = preload("res://view/desc.gd")
const Aim = preload("res://core/aim.gd")
const Fx = preload("res://core/skill_fx.gd")
const Rules = preload("res://core/rules.gd")

const NEW := ["eye_shed", "seam_gate", "rubber_fork", "helm_pass"]
const NAMES := ["t_version_and_copy", "t_eye_wide", "t_eye_shut", "t_eye_bench", "t_seam_hot", "t_seam_keep", "t_rubber", "t_copper", "t_helm_pass", "t_helm_keep"]

var t: Object
var db: Dictionary

func run(main: Object) -> void:
	t = main
	db = Db.get_data()
	for n in NAMES:
		var before: int = t.fails
		db.config.difficulty = "normal"
		call(n)
		print(("PASS " if t.fails == before else "FAIL ") + n)
	db.config.difficulty = "normal"

func ok(c: bool, m: String) -> void:
	t.check(c, m)

func fresh() -> Dictionary:
	var r := Run.new_run("hero", "normal", 5)
	r.gold = 40
	return r

func strip(run: Dictionary) -> void:
	for u in run.party:
		u.equip = []
		u.broken = {}
		u.dented = {}
		u.wear = {}
		u.disabled = {}
		u.wounds = {}
		u.egg = null

func open(run: Dictionary, id: String) -> Array:
	var plan := Ev.plan(run, id)
	run.pending = {"type": "event", "id": id, "plan": plan}
	run.phase = "event"
	return plan

func idx(plan: Array, text: String) -> int:
	for i in plan.size():
		if str(plan[i].text) == text:
			return i
	return -1

func line(run: Dictionary, i: int) -> String:
	return str(Sc.event(run)[2][i].text)

func grid() -> Dictionary:
	var tiles := []
	for y in 8:
		var row := []
		for x in 8:
			row.append({"type": "floor", "st": {}})
		tiles.append(row)
	return {"round": 1, "w": 8, "h": 8, "tiles": tiles, "units": []}

func count_type(s: Dictionary, kind: String) -> int:
	var n := 0
	for y in range(2, int(s.h) - 2):
		for x in int(s.w):
			if str(s.tiles[y][x].type) == kind:
				n += 1
	return n

func cells_of(s: Dictionary, kind: String) -> Array:
	var out := []
	for y in range(2, int(s.h) - 2):
		for x in int(s.w):
			if str(s.tiles[y][x].type) == kind:
				out.append(Vector2i(x, y))
	return out

func battle(run: Dictionary) -> Dictionary:
	run.seen_elite = true
	return RB.build(run, {"id": 91, "type": "battle"})

func unit(s: Dictionary, id: String):
	for u in s.units:
		if u.id == id:
			return u
	return null

func member(run: Dictionary, id: String):
	for u in run.party:
		if str(u.id) == id:
			return u
	return null

func pr0() -> Dictionary:
	return Aim.params(db, 0)

func outside(zone: String, scaled: float, key: String) -> Vector2:
	var base := pr0()
	var r0: Rect2 = Aim.rect(db, zone, base, "thrust")
	var wide := base.duplicate()
	wide[key] = scaled
	var r1: Rect2 = Aim.rect(db, zone, wide, "thrust")
	return Vector2(r0.end.x + (r1.end.x - r0.end.x) * 0.5, r0.get_center().y)

func t_version_and_copy() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	ok(str(Sc.start("hero", "normal")[1]).contains("dent-tell"), "开局写出版本")
	var old_text := {}
	var old_ops: Array = []
	for id in db.events:
		if str(id).begins_with("_") or str(id) in NEW:
			continue
		for ch in db.events[id].choices:
			old_text[str(ch.text)] = true
			old_ops.append(ch.ops)
	for id in NEW:
		ok(db.events.has(id), "事件表有 " + id)
		ok(db.events[id].choices.size() == 2, id + " 两个选项")
		var run := fresh()
		var plan := open(run, id)
		var view: Array = Sc.event(run)
		ok(view[0] == db.events[id].name, "旧界面标题 " + id)
		for i in plan.size():
			var shown := line(run, i)
			var ch: Dictionary = db.events[id].choices[i]
			ok(ch.ops.size() > 0, id + " 选项有代价")
			ok(not old_text.has(str(ch.text)), "选项文案不重复 " + str(ch.text))
			var dup := false
			for o in old_ops:
				if o == ch.ops:
					dup = true
			ok(not dup, "效果不重复 " + id + " " + str(ch.text))
			ok(not shown.contains("什么也不发生"), "写明得失 " + shown)
	ok(db.events.eye_shed.name == "眼孔棚" and db.events.seam_gate.name == "缝口", "棚和缝口")
	ok(db.events.rubber_fork.name == "胶铜岔" and db.events.helm_pass.name == "换盔摊", "岔和摊")

func t_eye_wide() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["helm", "leather"]
	var plan := open(run, "eye_shed")
	var i := idx(plan, "撑眼")
	ok(not plan[i].off and plan[i].eye.equip == "helm" and plan[i].expose[0] == "hero", "撑的是铁盔,本人破绽")
	ok(is_equal_approx(float(plan[i].eye_aim), 1.6), "自己瞄眼孔也放大")
	var shown := line(run, i)
	ok(shown.contains("眼孔") and shown.contains("破绽") and shown.contains("铁盔"), "按钮写眼孔和破绽 " + shown)
	ok(not shown.contains("焊死") and not shown.contains("脱落"), "撑眼不焊也不卸")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(not run.party[0].dented.has("helm") and not run.party[0].broken.has("helm"), "盔没凹也没掉")
	ok(C.armor(db, run.party[0], "head") == 4, "盔还在护头")
	ok(str(run.mark.eye_wide) == "hero" and run.mark.expose[0] == "hero", "记下放大的眼孔和破绽")
	ok(str(D.result(run, res)).contains("眼孔放大") and str(D.result(run, res)).contains("破绽"), "结果页写眼孔和破绽")
	var s := battle(run)
	var hero = unit(s, "hero")
	ok(C.has(s, hero, "exposed") and is_equal_approx(float(hero.eye_wide), 1.6), "进场破绽,眼孔放大")
	ok(not hero.broken.has("helm") and C.armor(db, hero, "head") == 4, "战场上盔还在挡")
	var fl: Dictionary = Aim.flags(s, db, hero)
	ok(fl.gaps.get("eye", false) and fl.eye_shut == false and not fl.vital_head, "眼孔开着,头还不是要害")
	var pt := outside("eye", float(fl.eye), "eye")
	var bare := pr0()
	ok(Aim.zone_at(db, pt, bare, fl, "thrust") == "eye", "盔沿外的点,撑开后算眼孔")
	var shut := fl.duplicate()
	shut.eye = 1.0
	ok(Aim.zone_at(db, pt, bare, shut, "thrust") != "eye", "同一点,不放大就算不进眼孔")
	var aim_pr: Dictionary = Aim.params_for(db, hero, db.skills.strike, s)
	ok(is_equal_approx(float(aim_pr.get("eye", 1.0)), 1.6), "你出手时别人的眼孔也更大")
	ok(not run.has("boon"), "瞄准加成这一场用掉")
	var foe = null
	for u in s.units:
		if u.team == "enemy":
			foe = u
			break
	if foe != null:
		var foe_pr: Dictionary = Aim.params_for(db, foe, db.skills.strike, s)
		ok(float(foe_pr.get("eye", 1.0)) < 1.2, "敌人自己的瞄准没有被放大")

func t_eye_shut() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["helm"]
	var plan := open(run, "eye_shed")
	var i := idx(plan, "焊眼")
	ok(not plan[i].off and plan[i].eye_mode == "shut" and plan[i].dent.equip == "helm" and int(plan[i].ice) == 3, "焊死这顶盔并结冰")
	ok(not plan[i].has("expose"), "焊眼不先破绽")
	var shown := line(run, i)
	ok(shown.contains("焊死") and shown.contains("还在挡") and shown.contains("冰"), "按钮写焊死、还在挡、冰 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].dented.has("helm") and not run.party[0].broken.has("helm") and C.armor(db, run.party[0], "head") == 4, "盔凹了还在护头")
	ok(str(run.mark.eye_shut) == "hero" and int(run.mark.ice) == 3, "记下焊死和冰")
	ok(str(D.result(run, res)).contains("焊死") and str(D.result(run, res)).contains("冰"), "结果页写焊死和冰")
	var g := grid()
	RB.apply_mark(run, g, db)
	ok(count_type(g, "ice") == 3, "前方 3 格冰")
	var s := battle(run)
	var hero = unit(s, "hero")
	ok(hero.eye_shut and hero.dented.has("helm") and not C.has(s, hero, "exposed"), "进场眼孔焊死,没有破绽")
	C.set_status(s, db, [], hero, "exposed")
	var fl: Dictionary = Aim.flags(s, db, hero)
	ok(not fl.gaps.get("eye", false) and fl.eye_shut and not fl.vital_head, "破绽时眼孔关上,头仍不是要害")
	var eye_c: Vector2 = Aim.rect(db, "eye", pr0(), "thrust").get_center()
	var head_c: Vector2 = Aim.rect(db, "head", pr0(), "").get_center()
	ok(Aim.zone_at(db, eye_c, pr0(), fl, "thrust") != "eye", "原来的眼孔点不再是眼孔")
	ok(Aim.zone_at(db, head_c, pr0(), fl, "") == "glance", "盔面仍然擦过,不是爆头")
	var bare := fresh()
	strip(bare)
	for u in bare.party:
		u.equip = ["plate"]
	var pb := open(bare, "eye_shed")
	ok(pb[idx(pb, "撑眼")].off and not pb[idx(pb, "焊眼")].off, "没有眼孔盔不能撑,焊眼改按头")
	ok(line(bare, idx(pb, "撑眼")).contains("没有"), "撑眼写没有盔")
	var j := idx(pb, "焊眼")
	ok(pb[j].disable.part == "head" and int(pb[j].ice) == 3 and not pb[j].has("eye"), "没有盔:头残并结冰")
	ok(line(bare, j).contains("头") and line(bare, j).contains("冰"), "按钮写头和冰")
	var resb: Dictionary = Rw.choose_event(bare, j)
	var hurt = member(bare, str(resb.disable.uid))
	ok(hurt.disabled.has("head") and C.armor(db, hurt, "torso") == 4, "头残了,板甲还在挡躯干")

func t_eye_bench() -> void:
	var run := fresh()
	strip(run)
	run.party[1].equip = ["helm"]
	run.battles_done = 0
	run.seen_elite = false
	run.floor = 1
	var plan := open(run, "eye_shed")
	var i := idx(plan, "撑眼")
	ok(plan[i].eye.uid == run.party[1].id, "眼孔在同伴的盔上")
	Rw.choose_event(run, i)
	var s := RB.build(run, {"id": 92, "type": "battle"})
	ok(unit(s, run.party[1].id) == null, "开局这一场同伴不上场")
	ok(str(run.mark.get("eye_wide", "")) == run.party[1].id, "眼孔放大留到他上场")
	ok(run.mark.expose.has(run.party[1].id), "破绽也留着")
	run.seen_elite = true
	var s2 := RB.build(run, {"id": 93, "type": "battle"})
	var mate = unit(s2, run.party[1].id)
	ok(mate != null and is_equal_approx(float(mate.eye_wide), 1.6) and C.has(s2, mate, "exposed"), "上场后眼孔放大并破绽")
	ok(not mate.broken.has("helm") and C.armor(db, mate, "head") == 4, "同伴的盔还在挡")
	ok(not run.has("mark"), "上场后印记用掉")

func t_seam_hot() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["leather"]
	var plan := open(run, "seam_gate")
	var i := idx(plan, "剖缝")
	ok(not plan[i].off and plan[i].seam_equip == "leather" and plan[i].expose[0] == "hero", "剖的是皮甲,本人破绽")
	var shown := line(run, i)
	ok(shown.contains("甲缝") and shown.contains("还在挡") and shown.contains("破绽") and shown.contains("处决"), "按钮写缝、护甲、破绽、处决 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(not run.party[0].broken.has("leather") and not run.party[0].dented.has("leather"), "皮甲没凹也没掉")
	ok(C.armor(db, run.party[0], "torso") == 2, "甲还在护躯干")
	ok(str(run.mark.seam_wide) == "hero" and is_equal_approx(float(run.boon.hot_extra), 0.12), "记下甲缝和热区")
	ok(str(D.result(run, res)).contains("甲缝") and str(D.result(run, res)).contains("处决热区"), "结果页写缝和热区")
	var plain := battle(fresh())
	var s := battle(run)
	var hero = unit(s, "hero")
	ok(is_equal_approx(float(hero.seam_wide), 1.8) and C.has(s, hero, "exposed"), "进场甲缝裂开并破绽")
	ok(C.armor(db, hero, "torso") == 2, "战场上皮甲还在挡")
	var fl: Dictionary = Aim.flags(s, db, hero)
	ok(fl.gaps.get("seam", false) and fl.seam > 1.5, "一体皮甲也裂开甲缝")
	var pt := outside("seam", float(fl.seam), "seam")
	ok(Aim.zone_at(db, pt, pr0(), fl, "thrust") == "seam", "缝外的点,剖开后算甲缝")
	var p0: Dictionary = Aim.params_for(db, unit(plain, "hero"), db.skills.strike, plain)
	var p1: Dictionary = Aim.params_for(db, hero, db.skills.strike, s)
	ok(is_equal_approx(float(p1.hot) - float(p0.hot), 0.12), "处决热区放大来自这一场")
	var r0: Rect2 = Aim.rect(db, "core", p0, "smash")
	var r1: Rect2 = Aim.rect(db, "core", p1, "smash")
	ok(r1.size.x > r0.size.x and r1.size.y > r0.size.y, "心口热区比原来大")
	var bare := fresh()
	strip(bare)
	var pb := open(bare, "seam_gate")
	ok(pb[idx(pb, "剖缝")].off and not pb[idx(pb, "剖缝")].has("expose"), "没有甲不能剖,也不破绽")
	ok(line(bare, idx(pb, "剖缝")).contains("没有可剖的甲"), "按钮写没有甲")

func t_seam_keep() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "seam_gate")
	var i := idx(plan, "留甲")
	ok(plan[i].dent.equip == "plate" and int(plan[i].mud) == 3 and not plan[i].has("expose") and not plan[i].has("seam_who"), "留甲只凹甲并铺泥")
	var shown := line(run, i)
	ok(shown.contains("甲缝不裂") and shown.contains("泥") and shown.contains("板甲"), "按钮写不裂和泥 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].dented.has("plate") and not run.party[0].broken.has("plate") and C.armor(db, run.party[0], "torso") == 4, "板甲凹了还在挡")
	ok(int(run.mark.mud) == 3 and not run.mark.has("seam_wide"), "只有泥,没有裂缝")
	ok(str(D.result(run, res)).contains("泥"), "结果页写泥")
	var g := grid()
	RB.apply_mark(run, g, db)
	ok(count_type(g, "mud") == 3 and count_type(g, "ice") == 0, "前方 3 格泥")
	var s := battle(run)
	var hero = unit(s, "hero")
	ok(float(hero.get("seam_wide", 0.0)) < 1.1 and not C.has(s, hero, "exposed"), "留甲不裂缝也不破绽")
	ok(float(s.team_mods.player.get("hot_extra", 0.0)) < 0.01, "热区没有变大")
	var none := fresh()
	strip(none)
	var pn := open(none, "seam_gate")
	var k := idx(pn, "留甲")
	ok(not pn[k].off and pn[k].expose[0] == "hero" and int(pn[k].mud) == 3 and pn[k].armor_fail, "没有甲:破绽并铺泥")
	ok(line(none, k).contains("破绽") and line(none, k).contains("泥"), "按钮写破绽和泥")

func _dress(run: Dictionary) -> void:
	strip(run)
	var light := Ev._lightest(run)
	for u in run.party:
		if str(u.id) == light:
			u.equip = ["leather"]
		else:
			u.equip = ["plate"]

func t_rubber() -> void:
	var run := fresh()
	_dress(run)
	var light := Ev._lightest(run)
	var plan := open(run, "rubber_fork")
	var i := idx(plan, "披胶")
	ok(plan[i].wrap.uid == light and plan[i].wrap.kind == "rubber", "橡胶披在最轻的人身上")
	ok(plan[i].dent.uid == light and plan[i].dent.equip == "leather" and int(plan[i].mud) == 3, "敲凹他的皮甲,前方是泥")
	ok(not plan[i].has("expose"), "有甲可凹就不先破绽")
	var shown := line(run, i)
	ok(shown.contains("橡胶") and shown.contains("绝缘") and shown.contains("泥"), "按钮写绝缘和泥 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(member(run, light).dented.has("leather") and C.armor(db, member(run, light), "torso") == 2, "皮甲凹了还在挡")
	ok(str(run.mark.wrap.kind) == "rubber" and str(run.mark.wrap.uid) == light, "记下橡胶")
	ok(str(D.result(run, res)).contains("绝缘") and str(D.result(run, res)).contains("泥"), "结果页写绝缘和泥")
	var g := grid()
	RB.apply_mark(run, g, db)
	ok(count_type(g, "mud") == 3, "前方 3 格泥")
	var s := battle(run)
	var who = unit(s, light)
	ok(str(who.wrap) == "rubber" and "insulated" in C.tags(s, db, who) and not C.has(s, who, "wet"), "进场绝缘,还没湿")
	var arena: Dictionary = t.arena([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var bare = Rules.unit(arena, "thug")
	bare.equip = []
	bare.broken = {}
	var rb: Dictionary = t.skill(arena, "hero", "bolt", bare.pos)
	var wrapped: Dictionary = t.arena([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var bw = Rules.unit(wrapped, "thug")
	bw.equip = []
	bw.broken = {}
	bw.wrap = "rubber"
	var rw: Dictionary = t.skill(wrapped, "hero", "bolt", bw.pos)
	ok("橡胶绝缘!" in _texts(rw, "thug") and is_equal_approx(_mult(rw, "thug"), 0.5), "干橡胶挨雷:绝缘并且倍率减半")
	ok(_dmg(rw, "thug") < _dmg(rb, "thug"), "绝缘后雷伤更低")
	var wet: Dictionary = t.arena([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var mud = Rules.unit(wet, "thug")
	mud.equip = []
	mud.broken = {}
	mud.wrap = "rubber"
	wet.tiles[mud.pos.y][mud.pos.x].type = "mud"
	C.enter_cell(wet, db, [], mud)
	ok(C.has(wet, mud, "wet"), "踩进泥里会湿")
	var rm: Dictionary = t.skill(wet, "hero", "bolt", mud.pos)
	ok(not ("橡胶绝缘!" in _texts(rm, "thug")), "湿身之后绝缘失效")

func t_copper() -> void:
	var run := fresh()
	_dress(run)
	var light := Ev._lightest(run)
	var plan := open(run, "rubber_fork")
	var i := idx(plan, "引铜")
	ok(plan[i].wrap.kind == "copper" and plan[i].wrap.uid != light, "铜披在另一个人身上")
	ok(plan[i].wet[0] == plan[i].wrap.uid and plan[i].expose[0] == plan[i].wrap.uid and int(plan[i].puddle) == 3, "这个人湿身破绽,前方水洼")
	var who_id := str(plan[i].wrap.uid)
	ok(C.armor(db, member(run, who_id), "torso") == 4, "披铜的人甲还在")
	var shown := line(run, i)
	ok(shown.contains("铜") and shown.contains("导电") and shown.contains("湿身") and shown.contains("破绽") and shown.contains("水洼"), "按钮写导电、湿、破绽、水洼 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(not member(run, who_id).broken.has("plate") and C.armor(db, member(run, who_id), "torso") == 4, "铜不拆甲")
	ok(str(D.result(run, res)).contains("导电") and str(D.result(run, res)).contains("水洼"), "结果页写导电和水洼")
	var g := grid()
	RB.apply_mark(run, g, db)
	var cells := cells_of(g, "puddle")
	ok(cells.size() == 3, "前方 3 格水洼")
	ok(cells[1] == cells[0] + Vector2i(1, 0), "水洼连成一排")
	var stand := {"id": "foe", "race": "human", "equip": [], "broken": {}, "pos": cells[2], "st": {}, "hp": 20, "team": "enemy", "disabled": {}}
	g.units = [stand]
	ok(stand in Fx.conducted(g, db, cells[0]), "雷顺着水洼导过去")
	var s := battle(run)
	var who = unit(s, who_id)
	ok(str(who.wrap) == "copper" and C.has(s, who, "wet") and C.has(s, who, "exposed"), "进场导电的人又湿又破绽")
	ok("conductive" in C.tags(s, db, who) and C.armor(db, who, "torso") == 4, "人导电,甲还在挡")
	var arena: Dictionary = t.arena([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)], ["mage", Vector2i(4, 3)]])
	var b = Rules.unit(arena, "thug")
	b.equip = ["leather"]
	b.broken = {}
	b.wrap = "copper"
	var hp0: int = Rules.unit(arena, "mage").hp
	var r: Dictionary = t.skill(arena, "hero", "bolt", b.pos)
	ok("conductive" in C.tags(arena, db, b) and Rules.unit(arena, "mage").hp < hp0, "没有金属甲,铜皮也能把雷链到旁边")
	ok("导电触电!" in _texts(r, "thug"), "披铜的人触电")

func t_helm_pass() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["helm"]
	var plan := open(run, "helm_pass")
	var i := idx(plan, "换盔")
	ok(plan[i].passed.from == "hero" and plan[i].passed.to == run.party[1].id and plan[i].passed.equip == "helm", "盔从领队交给同伴")
	ok(plan[i].expose[0] == "hero" and int(plan[i].head_left) == 0, "交出的人破绽,头上没有别的甲")
	var shown := line(run, i)
	ok(shown.contains("交给") and shown.contains("破绽") and shown.contains("眼孔") and shown.contains("不再被甲护住"), "按钮写交接、破绽、眼孔 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(not run.party[0].equip.has("helm") and run.party[1].equip.has("helm"), "盔换到同伴身上")
	ok(C.armor(db, run.party[0], "head") == 0 and C.armor(db, run.party[1], "head") == 4, "交出的头不再被护,接到的头有盔")
	ok(str(D.result(run, res)).contains("不再被甲护住") and str(D.result(run, res)).contains("破绽"), "结果页写头和破绽")
	var s := battle(run)
	var hero = unit(s, "hero")
	var mate = unit(s, run.party[1].id)
	ok(C.has(s, hero, "exposed") and not C.has(s, mate, "exposed"), "只有交出的人破绽")
	var fh: Dictionary = Aim.flags(s, db, hero)
	var fm: Dictionary = Aim.flags(s, db, mate)
	ok(not fh.gaps.get("eye", false) and fm.gaps.get("eye", false) and not fm.vital_head, "同伴的盔留着眼孔,头不是要害")
	ok(C.armor(db, mate, "head") == 4, "同伴的盔在挡")
	var solo := fresh()
	strip(solo)
	solo.party = [solo.party[0]]
	solo.party[0].equip = ["helm"]
	var ps := open(solo, "helm_pass")
	ok(ps[idx(ps, "换盔")].off and not ps[idx(ps, "不换")].off, "没有同伴不能换,不换仍可走")
	ok(line(solo, idx(ps, "换盔")).contains("没有"), "按钮写不能换")

func t_helm_keep() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["helm"]
	var plan := open(run, "helm_pass")
	var i := idx(plan, "不换")
	ok(plan[i].dent.equip == "helm" and plan[i].expose[0] == "hero" and plan[i].helm_keep and not plan[i].has("puddle"), "不换:凹盔并破绽,不铺水")
	var shown := line(run, i)
	ok(shown.contains("眼孔仍在") and shown.contains("还在挡") and shown.contains("破绽"), "按钮写眼孔还在 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].dented.has("helm") and run.party[0].equip.has("helm") and C.armor(db, run.party[0], "head") == 4, "盔凹了还在护头")
	ok(str(D.result(run, res)).contains("破绽"), "结果页写破绽")
	var s := battle(run)
	var hero = unit(s, "hero")
	ok(C.has(s, hero, "exposed") and hero.dented.has("helm") and not hero.get("eye_shut", false), "破绽,眼孔没焊死")
	var fl: Dictionary = Aim.flags(s, db, hero)
	ok(fl.gaps.get("eye", false) and not fl.vital_head, "眼孔还在,头不是要害")
	var none := fresh()
	strip(none)
	var pn := open(none, "helm_pass")
	var k := idx(pn, "不换")
	ok(not pn[k].off and pn[k].helm_fail and pn[k].expose[0] == "hero" and int(pn[k].puddle) == 2, "没有盔:破绽并留水洼")
	ok(line(none, k).contains("没有可留的盔") and line(none, k).contains("水洼") and line(none, k).contains("破绽"), "按钮写没有盔、水洼、破绽")
	var rn: Dictionary = Rw.choose_event(none, k)
	var g := grid()
	RB.apply_mark(none, g, db)
	ok(count_type(g, "puddle") == 2, "前方 2 格水洼")
	ok(str(D.result(none, rn)).contains("水洼") and str(D.result(none, rn)).contains("破绽"), "结果页写水洼和破绽")

func _texts(r: Dictionary, id: String) -> Array:
	return r.ev.filter(func(e): return e.t == "text" and e.get("id", "") == id).map(func(e): return e.s)

func _dmg(r: Dictionary, id: String) -> int:
	for e in r.ev:
		if e.t == "dmg" and e.id == id:
			return int(e.n)
	return -1

func _mult(r: Dictionary, id: String) -> float:
	for e in r.ev:
		if e.t == "dmg" and e.id == id:
			return float(e.mult)
	return -1.0
