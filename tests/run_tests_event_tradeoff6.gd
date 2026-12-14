## event-tradeoff-6:断手龛 / 烤层棚 / 冰凹岔 / 湿火祠。每个选项都有可见代价,并进残疾、破绽延长、叠甲、湿火泥冰。
extends RefCounted

const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Ev = preload("res://core/events.gd")
const RB = preload("res://core/run_battle.gd")
const Sc = preload("res://view/screens.gd")
const D = preload("res://view/desc.gd")

const NEW := ["arm_niche", "peel_kiln", "ice_dent", "wet_hearth"]
const NAMES := ["t_version_and_copy", "t_arm_press", "t_arm_pull", "t_peel_fire", "t_peel_wet", "t_dent_ice", "t_leg_mud", "t_wet_fire", "t_dry_head"]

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

func crown(run: Dictionary) -> void:
	for u in run.party:
		u.hp = 8
	run.party[0].hp = 30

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

func count_fire(s: Dictionary) -> int:
	var n := 0
	for y in range(2, int(s.h) - 2):
		for x in int(s.w):
			if int(s.tiles[y][x].st.get("fire", 0)) >= int(s.round):
				n += 1
	return n

func battle(run: Dictionary) -> Dictionary:
	run.seen_elite = true
	return RB.build(run, {"id": 81, "type": "battle"})

func unit(s: Dictionary, id: String):
	for u in s.units:
		if u.id == id:
			return u
	return null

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
	ok(db.events.arm_niche.name == "断手龛" and db.events.peel_kiln.name == "烤层棚", "龛和棚")
	ok(db.events.ice_dent.name == "冰凹岔" and db.events.wet_hearth.name == "湿火祠", "岔和祠")

func t_arm_press() -> void:
	var run := fresh()
	strip(run)
	crown(run)
	run.party[0].equip = ["plate"]
	var sk0 := C.stat(db, run.party[0], "skill")
	var pw0 := C.stat(db, run.party[0], "power")
	var plan := open(run, "arm_niche")
	var i := idx(plan, "按手")
	ok(plan[i].disable.uid == "hero" and plan[i].disable.part == "arm" and int(plan[i].ice) == 3, "按手打在血最多的人,手残,3 格冰")
	ok(not plan[i].has("expose"), "按手不破绽")
	var shown := line(run, i)
	ok(shown.contains("转生者") and shown.contains("手残疾") and shown.contains("冰"), "按钮写手残和冰 " + shown)
	ok(not shown.contains("破绽"), "按手不写破绽")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].disabled.has("arm") and not run.party[0].broken.has("plate"), "手残,板甲还在")
	ok(C.armor(db, run.party[0], "arm") == 3 and C.armor(db, run.party[0], "torso") == 4, "残了的手仍被板甲挡住")
	ok(C.stat(db, run.party[0], "skill") == sk0 - 1 and C.stat(db, run.party[0], "power") == pw0 - 1, "手残技巧-1、力量-1")
	ok(int(res.ice) == 3 and int(run.mark.ice) == 3 and run.mark.expose.is_empty(), "记下冰,没有破绽")
	ok(str(D.result(run, res)).contains("手残疾") and str(D.result(run, res)).contains("冰"), "结果页写手残和冰")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "ice") == 3 and count_type(s, "mud") == 0 and count_fire(s) == 0, "前方 3 格冰")
	var full := fresh()
	for u in full.party:
		u.disabled = {"arm": true}
	var blocked := open(full, "arm_niche")
	ok(blocked[idx(blocked, "按手")].off and not blocked[idx(blocked, "缩手")].off, "手都残了不能再按,缩手仍可走")
	ok(line(full, idx(blocked, "按手")).contains("没有能残的手"), "按钮写没有能残的手")

func t_arm_pull() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "arm_niche")
	var i := idx(plan, "缩手")
	ok(plan[i].expose[0] == "hero" and int(plan[i].linger) == 1 and int(plan[i].mud) == 3, "缩手是领队破绽多留 1 回合,前方泥")
	ok(not plan[i].has("disable"), "缩手不残疾")
	var shown := line(run, i)
	ok(shown.contains("破绽") and shown.contains("多留1回合") and shown.contains("泥"), "按钮写破绽延长和泥 " + shown)
	ok(not shown.contains("残疾"), "缩手不写残疾")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(not run.party[0].disabled.has("arm") and not run.party[0].broken.has("plate") and not run.party[0].dented.has("plate"), "甲完好,手没残")
	ok(C.armor(db, run.party[0], "torso") == 4, "缩手不拆甲")
	ok(int(res.linger) == 1 and int(run.mark.linger.hero) == 1 and run.mark.expose[0] == "hero", "记下多留的破绽")
	ok(str(D.result(run, res)).contains("破绽") and str(D.result(run, res)).contains("多留1回合"), "结果页写破绽延长")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 3 and count_type(s, "ice") == 0, "前方 3 格泥,没有冰")
	var long := fresh()
	strip(long)
	long.party[0].equip = ["plate"]
	open(long, "arm_niche")
	Rw.choose_event(long, idx(long.pending.plan, "缩手"))
	var fight := battle(long)
	var hero = unit(fight, "hero")
	var short := fresh()
	strip(short)
	short.party[0].equip = ["plate"]
	open(short, "ice_stake")
	Rw.choose_event(short, idx(short.pending.plan, "躺上去"))
	var base := battle(short)
	ok(C.has(fight, hero, "exposed") and C.armor(db, hero, "torso") == 4, "进场破绽,甲仍然挡着")
	ok(int(hero.st.exposed) == int(unit(base, "hero").st.exposed) + 1, "比普通开局破绽多留 1 回合")
	ok(not long.has("mark"), "破绽延长用完就清")

func t_peel_fire() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["leather", "plate"]
	run.party[0].dented = {"plate": true}
	var plan := open(run, "peel_kiln")
	var i := idx(plan, "撬层")
	ok(plan[i].peeled.equip == "plate" and str(plan[i].inner) == "leather" and plan[i].expose[0] == "hero", "撬板甲,里层皮甲,本人破绽")
	ok(int(plan[i].linger) == 1 and int(plan[i].fire) == 3, "破绽多留,并留火")
	var shown := line(run, i)
	ok(shown.contains("板甲") and shown.contains("外层脱落") and shown.contains("皮甲") and shown.contains("破绽") and shown.contains("多留1回合") and shown.contains("火焰地板"), "按钮写外层、延长和火 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].broken.has("plate") and not run.party[0].broken.has("leather"), "外层脱落,里层还在")
	ok(C.armor(db, run.party[0], "torso") == 2 and "arm" in C.bare_parts(db, run.party[0]), "躯干还有皮甲,手裸露")
	ok(int(res.linger) == 1 and int(run.mark.linger.hero) == 1 and int(res.fire) == 3, "记下延长和火")
	ok(str(D.result(run, res)).contains("外层脱落") and str(D.result(run, res)).contains("皮甲") and str(D.result(run, res)).contains("多留1回合"), "结果页写里层和延长")
	var ground := grid()
	var mark_run := fresh()
	strip(mark_run)
	mark_run.party[0].equip = ["leather", "plate"]
	mark_run.party[0].dented = {"plate": true}
	open(mark_run, "peel_kiln")
	Rw.choose_event(mark_run, idx(mark_run.pending.plan, "撬层"))
	RB.apply_mark(mark_run, ground, db)
	ok(count_fire(ground) == 3 and count_type(ground, "mud") == 0, "前方 3 格火")
	var fight := battle(run)
	var hero = unit(fight, "hero")
	ok(C.has(fight, hero, "exposed") and C.armor(db, hero, "torso") == 2, "进场破绽,躯干甲还在")
	ok(int(hero.st.exposed) == int(fight.round) + int(db.config.status_rounds.exposed) + 1, "破绽到期点多 1 回合")
	var bare := fresh()
	strip(bare)
	bare.party[0].equip = ["plate"]
	bare.party[0].dented = {"plate": true}
	var pb := open(bare, "peel_kiln")
	ok(pb[idx(pb, "撬层")].off and not pb[idx(pb, "浇湿")].off, "没有里层不能撬,浇湿仍可走")
	ok(line(bare, idx(pb, "撬层")).contains("没有可撬的凹外层"), "按钮写不能撬")
	var mate := fresh()
	strip(mate)
	mate.party[1].equip = ["leather", "plate"]
	mate.party[1].dented = {"plate": true}
	var pm := open(mate, "peel_kiln")
	var j := idx(pm, "撬层")
	ok(pm[j].peeled.uid == mate.party[1].id and pm[j].expose[0] == mate.party[1].id and int(pm[j].linger) == 1, "外层在同伴身上,延长的破绽也打在他身上")
	ok(line(mate, j).contains(mate.party[1].name), "按钮写同伴的名字")

func t_peel_wet() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "peel_kiln")
	var i := idx(plan, "浇湿")
	var shown := line(run, i)
	ok(shown.contains("湿身") and shown.contains("泥"), "浇湿写全队湿和泥 " + shown)
	ok(not shown.contains("破绽") and not shown.contains("脱落"), "浇湿不拆甲也不破绽")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.mark.wet.size() == run.party.size() and int(res.mud) == 3, "全队湿,前方 3 格泥")
	ok(run.mark.expose.is_empty() and not run.party[0].broken.has("plate") and not run.party[0].dented.has("plate"), "甲还在,没有破绽")
	ok(C.armor(db, run.party[0], "torso") == 4, "浇湿不掉护甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 3 and count_fire(s) == 0, "泥 3 格,没有火")
	var fight := battle(run)
	for u in fight.units:
		if u.team == "player":
			ok(C.has(fight, u, "wet"), u.name + " 进场湿身")
			ok(not C.has(fight, u, "exposed"), u.name + " 没有破绽")

func t_dent_ice() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "ice_dent")
	var i := idx(plan, "踩冰")
	ok(plan[i].dent.equip == "plate" and int(plan[i].ice) == 4, "踩冰敲凹板甲,4 格冰")
	var shown := line(run, i)
	ok(shown.contains("板甲") and shown.contains("受损") and shown.contains("冰"), "按钮写凹甲和冰 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].dented.has("plate") and not run.party[0].broken.has("plate"), "甲凹了,没有脱落")
	ok(C.armor(db, run.party[0], "torso") == 4 and C.armor(db, run.party[0], "arm") == 3, "凹甲仍然护身")
	ok(int(res.ice) == 4 and not run.party[0].disabled.has("leg"), "留下冰,脚没残")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "ice") == 4 and count_type(s, "mud") == 0 and count_fire(s) == 0, "冰 4 格")
	var bare := fresh()
	strip(bare)
	var pb := open(bare, "ice_dent")
	ok(pb[idx(pb, "踩冰")].off and not pb[idx(pb, "踩泥")].off, "没有完好甲不能踩冰,踩泥仍可走")
	ok(line(bare, idx(pb, "踩冰")).contains("没有可献的完好装备"), "按钮写没有可凹的甲")

func t_leg_mud() -> void:
	var run := fresh()
	strip(run)
	crown(run)
	run.party[0].equip = ["plate"]
	var mv0 := C.stat(db, run.party[0], "move")
	var plan := open(run, "ice_dent")
	var i := idx(plan, "踩泥")
	ok(plan[i].disable.uid == "hero" and plan[i].disable.part == "leg" and int(plan[i].mud) == 4, "踩泥打在血最多的人,脚残,4 格泥")
	var shown := line(run, i)
	ok(shown.contains("转生者") and shown.contains("脚残疾") and shown.contains("泥"), "按钮写脚残和泥 " + shown)
	Rw.choose_event(run, i)
	ok(run.party[0].disabled.has("leg") and C.stat(db, run.party[0], "move") == mv0 - 1, "脚残,移动-1")
	ok(not run.party[0].dented.has("plate") and not run.party[0].broken.has("plate"), "甲没凹也没掉")
	ok(C.armor(db, run.party[0], "torso") == 4, "脚残不影响甲护身")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 4 and count_type(s, "ice") == 0, "泥 4 格,没有冰")

func t_wet_fire() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "wet_hearth")
	var i := idx(plan, "泼湿")
	ok(plan[i].wet[0] == "hero" and plan[i].wet.size() == 1 and int(plan[i].fire) == 4, "只湿领队,并留 4 格火")
	var shown := line(run, i)
	ok(shown.contains("湿身") and shown.contains("火焰地板"), "按钮写湿和火 " + shown)
	ok(not shown.contains("残疾") and not shown.contains("破绽"), "泼湿不残也不破绽")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.mark.wet.size() == 1 and int(res.fire) == 4, "湿身只有领队,火是 4 格")
	ok(not run.party[0].dented.has("plate") and C.armor(db, run.party[0], "torso") == 4, "甲还在挡")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_fire(s) == 4 and count_type(s, "mud") == 0 and count_type(s, "ice") == 0, "火 4 格,没有泥和冰")
	var fight := battle(run)
	var hero = unit(fight, "hero")
	ok(C.has(fight, hero, "wet") and not C.has(fight, hero, "exposed"), "领队进场湿身,没有破绽")
	ok(C.armor(db, hero, "torso") == 4, "湿身不掉甲")

func t_dry_head() -> void:
	var run := fresh()
	strip(run)
	crown(run)
	run.party[0].equip = ["helm"]
	var ct0 := C.stat(db, run.party[0], "control")
	var pw0 := C.stat(db, run.party[0], "power")
	var plan := open(run, "wet_hearth")
	var i := idx(plan, "烤干")
	ok(plan[i].disable.uid == "hero" and plan[i].disable.part == "head" and plan[i].get("dry", false), "烤干烫的是血最多的人头")
	var shown := line(run, i)
	ok(shown.contains("转生者") and shown.contains("头残疾") and shown.contains("烤干"), "按钮写头残和烤干 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].disabled.has("head") and C.armor(db, run.party[0], "head") == 4, "头残了,铁盔还在挡")
	ok(C.stat(db, run.party[0], "control") == ct0 - 1 and C.stat(db, run.party[0], "power") == pw0 - 1, "头残操控-1、力量-1")
	ok(res.get("dry", false) and str(D.result(run, res)).contains("头残疾") and str(D.result(run, res)).contains("烤干"), "结果页写头残和烤干")
	var s := grid()
	s.tiles[2][0].type = "mud"
	s.tiles[2][1].type = "puddle"
	s.tiles[3][0].type = "mud"
	RB.apply_mark(run, s, db)
	ok(str(s.tiles[2][0].type) == "dirt" and str(s.tiles[2][1].type) == "floor" and str(s.tiles[3][0].type) == "dirt", "前方泥变土,水洼烤干")
	ok(count_fire(s) == 0, "烤干不留火")
	var full := fresh()
	for u in full.party:
		u.disabled = {"head": true}
	var blocked := open(full, "wet_hearth")
	ok(blocked[idx(blocked, "烤干")].off and not blocked[idx(blocked, "泼湿")].off, "头都残了不能烤,泼湿仍可走")
	ok(line(full, idx(blocked, "烤干")).contains("没有能残的头"), "按钮写没有能残的头")
