## dent-tell:精神井 / 掩护墙 / 材质架 / 雾镜。每个选项都有可见代价。
extends RefCounted

const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Ev = preload("res://core/events.gd")
const RB = preload("res://core/run_battle.gd")
const Sc = preload("res://view/screens.gd")
const D = preload("res://view/desc.gd")
const SkTree = preload("res://core/tree.gd")

const NEW := ["mind_well", "cover_wall", "mat_rack", "fog_glass"]
const NAMES := ["t_version_and_copy", "t_mind_echo", "t_mind_hush", "t_cover_raise", "t_cover_tear", "t_mat_bark", "t_mat_smash", "t_fog_wipe", "t_fog_cover"]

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

func count_fire(s: Dictionary) -> int:
	var n := 0
	for y in range(2, int(s.h) - 2):
		for x in int(s.w):
			if int(s.tiles[y][x].st.get("fire", 0)) >= int(s.round):
				n += 1
	return n

func battle(run: Dictionary) -> Dictionary:
	run.seen_elite = true
	return RB.build(run, {"id": 91, "type": "battle"})

func unit(s: Dictionary, id: String):
	for u in s.units:
		if u.id == id:
			return u
	return null

func elite_map(run: Dictionary) -> void:
	run.map.nodes = [
		{"id": 0, "row": 0, "col": 0, "type": "battle", "next": [1]},
		{"id": 1, "row": 1, "col": 0, "type": "event", "next": [2]},
		{"id": 2, "row": 2, "col": 0, "type": "elite", "next": [3]},
		{"id": 3, "row": 3, "col": 0, "type": "boss", "next": []},
	]
	run.at = 1
	run.visited = [1]
	run.floor = 1
	run.seen_elite = false

func teach(run: Dictionary) -> void:
	var hero = run.party[0]
	SkTree.grant(db, hero, 1)
	ok(SkTree.spend(db, hero, "power") and SkTree.spend(db, hero, "power"), "点出两力量")
	ok(SkTree.light(db, hero, "H1") and str(hero.learned) == "throw" and "throw" in hero.skills, "上一战学到投掷")
	for u in run.party:
		if u.id != "hero":
			u.skills.erase("throw")

func member(run: Dictionary, id: String):
	for u in run.party:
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
		if id == "fog_glass":
			elite_map(run)
		if id == "mind_well":
			teach(run)
		var plan := open(run, id)
		ok(Sc.event(run)[0] == db.events[id].name, "旧界面标题 " + id)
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
			ok(not str(db.events[id].text).contains("电") and not str(ch.text).contains("电"), "不剧透电 " + id)
		if id == "mat_rack" or id == "fog_glass":
			ok(str(db.events[id].text).contains("湿") and str(db.events[id].text).contains("湿仍标湿"), id + " 正文标湿")
	ok(db.events.mind_well.name == "精神井" and db.events.cover_wall.name == "掩护墙", "井和墙")
	ok(db.events.mat_rack.name == "材质架" and db.events.fog_glass.name == "雾镜", "架和镜")

func t_mind_echo() -> void:
	var run := fresh()
	ok(run.party.size() >= 2, "有人能接试学")
	teach(run)
	var plan := open(run, "mind_well")
	var i := idx(plan, "汲神")
	ok(not plan[i].off and plan[i].echo.skill == "throw" and plan[i].echo.from == "hero", "试学写明投掷")
	ok(int(plan[i].mud) == 2, "2 格泥")
	var who = member(run, plan[i].echo.uid)
	ok(who != null and who.id != "hero", "给一个还不会的人")
	var shown := line(run, i)
	ok(shown.contains("投掷") and shown.contains("智力-1") and shown.contains("精神-1") and shown.contains("泥"), "按钮写试学和泥 " + shown)
	var intel0 := C.stat(db, who, "intellect")
	var spirit0 := C.stat(db, who, "spirit")
	Rw.choose_event(run, i)
	ok("throw" in who.skills and int(who.trial.throw) == 1, "先拿到一次投掷")
	ok(C.stat(db, who, "intellect") == intel0 - 1 and C.stat(db, who, "spirit") == spirit0 - 1, "本层智力精神各-1")
	ok(int(run.mark.mud) == 2, "记下泥")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 2, "前方泥")
	Run.next_floor(run)
	ok(not who.has("mind") and C.stat(db, who, "intellect") == intel0, "下一层智力回来")
	var quiet := fresh()
	var q := open(quiet, "mind_well")
	ok(q[idx(q, "汲神")].off and not q[idx(q, "封井")].off, "上一战没学新招就不能汲,封井仍可")

func t_mind_hush() -> void:
	var run := fresh()
	teach(run)
	var g0: int = run.gold
	var plan := open(run, "mind_well")
	var i := idx(plan, "封井")
	ok(plan[i].expose[0] == "hero" and int(plan[i].ops.gold) == -10, "学过的人破绽,付钱")
	ok(not plan[i].has("echo") and not plan[i].has("mud"), "封井不试学不铺泥")
	var shown := line(run, i)
	ok(shown.contains("破绽") and shown.contains("金币-10"), "按钮写破绽和金 " + shown)
	Rw.choose_event(run, i)
	ok(run.gold == g0 - 10 and run.mark.expose.has("hero"), "扣钱,记下破绽")
	ok(not run.party.any(func(u): return u.has("trial")), "不试学")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "exposed"), "进场破绽")
	var poor := fresh()
	teach(poor)
	poor.gold = 5
	var pp := open(poor, "mind_well")
	ok(pp[idx(pp, "封井")].off and not pp[idx(pp, "汲神")].off, "钱不够不能封,汲神仍可")

func t_cover_raise() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "cover_wall")
	var i := idx(plan, "立掩护")
	ok(int(plan[i].ops.walls) == 3 and plan[i].expose[0] == "hero", "土墙×3,领队破绽")
	var shown := line(run, i)
	ok(shown.contains("土墙") and shown.contains("破绽"), "按钮写土墙和破绽 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.boon.get("walls", 0)) == 3 and run.mark.expose.has("hero"), "记下土墙和破绽")
	ok(C.armor(db, run.party[0], "torso") == 4, "立墙不伤甲")
	var fight := battle(run)
	ok(fight.get("boon_walls", []).size() == 3, "开局三道土墙")
	ok(C.has(fight, unit(fight, "hero"), "exposed"), "进场破绽")
	ok(not run.has("boon") or int(run.get("boon", {}).get("walls", 0)) == 0, "许诺用掉")

func t_cover_tear() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "cover_wall")
	var i := idx(plan, "拆掩护")
	ok(int(plan[i].ops.gold) == 12 and int(plan[i].mud) == 3, "金币+12,3 格泥")
	ok(not plan[i].has("expose") and int(plan[i].ops.get("walls", 0)) == 0, "拆墙不破绽不立墙")
	var shown := line(run, i)
	ok(shown.contains("金币+12") and shown.contains("泥"), "按钮写金和泥 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 + 12 and int(run.mark.mud) == 3, "金币到账,记下泥")
	ok(not run.has("boon"), "不立墙")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 3, "前方泥")

func t_mat_bark() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "mat_rack")
	var i := idx(plan, "取木皮")
	ok(plan[i].equip.id == "bark" and plan[i].wet[0] == "hero", "得树皮,领队湿")
	ok(str(db.equipment.bark.material) == "wood", "树皮是木")
	var shown := line(run, i)
	ok(shown.contains("树皮") and shown.contains("湿身") and not shown.contains("电"), "按钮写树皮和湿 " + shown)
	Rw.choose_event(run, i)
	var got := false
	for u in run.party:
		if u.equip.has("bark"):
			got = true
	ok(got and run.mark.wet[0] == "hero", "队里有树皮,记下湿")
	ok(not run.party[0].broken.has("plate") and not run.party[0].dented.has("plate"), "取木皮不伤原甲")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "wet"), "进场湿身")

func t_mat_smash() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "mat_rack")
	var i := idx(plan, "砸铁皮")
	ok(plan[i].broke.equip == "plate" and int(plan[i].fire) == 2 and int(plan[i].ops.gold) == 10, "碎板甲,金币+10,2 格火")
	ok(not plan[i].has("wet") and not plan[i].has("equip"), "砸铁皮不湿不得树皮")
	var shown := line(run, i)
	ok(shown.contains("碎掉") and shown.contains("金币+10") and shown.contains("火焰"), "按钮写碎甲金和火 " + shown)
	Rw.choose_event(run, i)
	ok(run.party[0].broken.has("plate") and int(run.gold) == g0 + 10 and int(run.mark.fire) == 2, "甲碎了,金币到账,记下火")
	ok(str(db.equipment.plate.material) == "iron", "板甲是铁")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_fire(s) == 2, "前方火焰")
	var bare := fresh()
	strip(bare)
	var pb := open(bare, "mat_rack")
	ok(pb[idx(pb, "砸铁皮")].off and not pb[idx(pb, "取木皮")].off, "没有甲不能砸,取木皮仍可")

func t_fog_wipe() -> void:
	var run := fresh()
	elite_map(run)
	var base := Rw.scaled_price(run, 8)
	var plan := open(run, "fog_glass")
	var i := idx(plan, "擦镜")
	ok(plan[i].scout.kind == "精英" and plan[i].scout.fault == "头裸" and plan[i].scout.name == "无赖", "下一精英是头裸的无赖")
	ok(is_equal_approx(float(plan[i].ops.shop_mult), 1.3), "本层店价×1.3")
	var shown := line(run, i)
	ok(shown.contains("本层商店×1.3") and not shown.contains("头裸"), "按钮写加价,不泄露弱点 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(str(D.result(run, res)).contains("下一精英弱点:头裸(无赖)"), "结果页写出弱点")
	ok(str(D.result(run, res)).contains("本层商店×1.3"), "结果页写出店价")
	ok(Rw.scaled_price(run, 8) == roundi(float(base) * 1.3), "本层商店加价")
	Run.next_floor(run)
	ok(not run.has("shop_tax") and Rw.scaled_price(run, 8) == base, "下一层店价恢复")

func t_fog_cover() -> void:
	var run := fresh()
	elite_map(run)
	strip(run)
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "fog_glass")
	var i := idx(plan, "捂镜")
	ok(int(plan[i].ops.gold) == -12 and plan[i].wet.size() == run.party.size(), "付钱,全队湿")
	ok(not plan[i].has("scout"), "捂镜不探弱点")
	var shown := line(run, i)
	ok(shown.contains("金币-12") and shown.contains("湿身") and not shown.contains("电"), "按钮写金和湿 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 - 12 and run.mark.wet.size() == run.party.size(), "扣钱,记下全队湿")
	ok(not run.has("shop_tax"), "不加价")
	ok(C.armor(db, run.party[0], "torso") == 4, "捂镜不伤甲")
	var fight := battle(run)
	for u in run.party:
		ok(C.has(fight, unit(fight, u.id), "wet"), "进场湿身 " + str(u.id))
	var poor := fresh()
	poor.gold = 5
	elite_map(poor)
	var pp := open(poor, "fog_glass")
	ok(pp[idx(pp, "捂镜")].off and not pp[idx(pp, "擦镜")].off, "钱不够不能捂,擦镜仍可")
