## dent-tell:凝神桩 / 助跑道 / 墙水泥 / 泼水壶。每个选项都有可见代价。
extends RefCounted

const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Ev = preload("res://core/events.gd")
const RB = preload("res://core/run_battle.gd")
const Sc = preload("res://view/screens.gd")
const D = preload("res://view/desc.gd")

const NEW := ["focus_post", "dash_lane", "wall_mud", "splash_pot"]
const NAMES := ["t_version_and_copy", "t_focus_hold", "t_focus_wander", "t_dash_run", "t_dash_stop", "t_wall_pour", "t_wall_skip", "t_splash_foe", "t_splash_self"]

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
		if id == "splash_pot":
			ok(str(db.events[id].text).contains("湿") and str(db.events[id].text).contains("湿仍标湿"), "泼水壶正文标湿")
		if id == "dash_lane":
			ok(str(db.events[id].text).contains("物理"), "助跑道写明物理近战")
	ok(db.events.focus_post.name == "凝神桩" and db.events.dash_lane.name == "助跑道", "凝神和助跑")
	ok(db.events.wall_mud.name == "墙水泥" and db.events.splash_pot.name == "泼水壶", "墙和壶")

func t_focus_hold() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "focus_post")
	var i := idx(plan, "凝神")
	ok(plan[i].temp.uid == "hero" and int(plan[i].temp.skill) == 2 and int(plan[i].ice) == 2, "技巧+2,2 格冰")
	ok(not plan[i].has("expose"), "凝神不破绽")
	var shown := line(run, i)
	ok(shown.contains("技巧") and shown.contains("冰"), "按钮写技巧和冰 " + shown)
	var sk0 := C.stat(db, run.party[0], "skill")
	Rw.choose_event(run, i)
	ok(int(run.mark.temp["hero"].skill) == 2 and int(run.mark.ice) == 2, "记下技巧和冰")
	ok(C.armor(db, run.party[0], "torso") == 4, "凝神不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "ice") == 2, "前方冰")
	var fight := battle(run)
	ok(C.stat(db, unit(fight, "hero"), "skill", fight) == sk0 + 2 and not C.has(fight, unit(fight, "hero"), "exposed"), "进场技巧+2,无破绽")

func t_focus_wander() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "focus_post")
	var i := idx(plan, "走神")
	ok(plan[i].expose[0] == "hero" and int(plan[i].ops.gold) == -11, "领队破绽,付钱")
	ok(not plan[i].has("temp") and not plan[i].has("ice"), "走神不加技巧不结冰")
	var shown := line(run, i)
	ok(shown.contains("破绽") and shown.contains("金币-11"), "按钮写破绽和金 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 - 11 and run.mark.expose.has("hero"), "扣钱,记下破绽")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "exposed"), "进场破绽")
	var poor := fresh()
	poor.gold = 5
	var pp := open(poor, "focus_post")
	ok(pp[idx(pp, "走神")].off and not pp[idx(pp, "凝神")].off, "钱不够不能走神,凝神仍可")

func t_dash_run() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "dash_lane")
	var i := idx(plan, "助跑")
	ok(int(plan[i].ops.light) == 20 and int(plan[i].ice) == 2, "变轻 20,2 格冰")
	ok(not plan[i].has("expose") and not plan[i].has("fire"), "助跑不破绽不放火")
	var shown := line(run, i)
	ok(shown.contains("轻") and shown.contains("冰"), "按钮写轻和冰 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.boon.get("light", 0)) == 20 and int(run.mark.ice) == 2, "记下轻和冰")
	ok(C.armor(db, run.party[0], "torso") == 4, "助跑不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "ice") == 2, "前方冰")
	battle(run)
	ok(not run.has("boon") or int(run.get("boon", {}).get("light", 0)) == 0, "进场后轻许诺用掉")

func t_dash_stop() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "dash_lane")
	var i := idx(plan, "停步")
	ok(int(plan[i].ops.gold) == 15 and int(plan[i].fire) == 2, "金币+15,2 格火")
	ok(int(plan[i].ops.get("light", 0)) == 0 and not plan[i].has("ice"), "停步不变轻不结冰")
	var shown := line(run, i)
	ok(shown.contains("金币+15") and shown.contains("火焰"), "按钮写金和火 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 + 15 and int(run.mark.fire) == 2, "金币到账,记下火")
	ok(not run.has("boon"), "不变轻")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_fire(s) == 2, "前方火焰")

func t_wall_pour() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "wall_mud")
	var i := idx(plan, "立墙浇")
	ok(int(plan[i].ops.walls) == 2 and int(plan[i].mud) == 2, "土墙×2,2 格泥")
	ok(not plan[i].has("expose") and not plan[i].has("wet"), "立墙浇不破绽不湿身")
	var shown := line(run, i)
	ok(shown.contains("土墙") and shown.contains("泥"), "按钮写土墙和泥 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.boon.get("walls", 0)) == 2 and int(run.mark.mud) == 2, "记下土墙和泥")
	ok(C.armor(db, run.party[0], "torso") == 4, "立墙不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 2, "前方泥")
	var fight := battle(run)
	ok(fight.get("boon_walls", []).size() == 2, "开局两道土墙")

func t_wall_skip() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "wall_mud")
	var i := idx(plan, "不砌")
	ok(int(plan[i].ops.gold) == -14 and int(plan[i].fire) == 2, "付钱,2 格火")
	ok(int(plan[i].ops.get("walls", 0)) == 0 and not plan[i].has("mud"), "不砌不立墙不铺泥")
	var shown := line(run, i)
	ok(shown.contains("金币-14") and shown.contains("火焰"), "按钮写金和火 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 - 14 and int(run.mark.fire) == 2, "扣钱,记下火")
	ok(not run.has("boon"), "不立墙")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_fire(s) == 2 and count_type(s, "mud") == 0, "前方火,没有泥")
	var poor := fresh()
	poor.gold = 5
	var pp := open(poor, "wall_mud")
	ok(pp[idx(pp, "不砌")].off and not pp[idx(pp, "立墙浇")].off, "钱不够不能不砌,立墙浇仍可")

func t_splash_foe() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	for u in run.party:
		u.hp = maxi(int(u.hp), 8)
	var plan := open(run, "splash_pot")
	var i := idx(plan, "泼敌")
	ok(int(plan[i].ops.wet_foe) == 1 and int(plan[i].mud) == 2, "敌人也湿,2 格泥")
	ok(not plan[i].has("wet"), "泼敌不湿我方")
	var shown := line(run, i)
	ok(shown.contains("敌人也湿") and shown.contains("泥") and not shown.contains("电"), "按钮写敌湿和泥 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(bool(run.boon.get("wet_foe", false)) and int(run.mark.mud) == 2, "记下敌湿和泥")
	ok(str(D.result(run, res)).contains("下场敌人也湿"), "结果页写敌方湿")
	ok(C.armor(db, run.party[0], "torso") == 4, "泼敌不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 2, "前方泥")
	var fight := battle(run)
	ok(not run.has("boon"), "湿雾许诺用掉")
	ok(fight.units.filter(func(u): return u.team == "enemy").all(func(u): return C.has(fight, u, "wet")), "敌人开场湿")
	ok(fight.units.filter(func(u): return u.team == "player").all(func(u): return not C.has(fight, u, "wet")), "我方不开场湿")

func t_splash_self() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	for u in run.party:
		u.hp = maxi(int(u.hp), 8)
	var g0: int = run.gold
	var plan := open(run, "splash_pot")
	var i := idx(plan, "自泼")
	ok(plan[i].wet.size() == run.party.size() and int(plan[i].ops.gold) == 14, "全队湿,+14金")
	ok(int(plan[i].ops.get("wet_foe", 0)) == 0 and not plan[i].has("mud"), "自泼不湿敌人不铺泥")
	var shown := line(run, i)
	ok(shown.contains("湿身") and shown.contains("金币+14") and not shown.contains("电"), "按钮写湿和金 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 + 14 and run.mark.wet.size() == run.party.size(), "金币到账,记下全队湿")
	ok(not run.has("boon") or not bool(run.get("boon", {}).get("wet_foe", false)), "不湿敌人")
	ok(C.armor(db, run.party[0], "torso") == 4, "自泼不伤甲")
	var fight := battle(run)
	for u in run.party:
		ok(C.has(fight, unit(fight, u.id), "wet"), "进场湿身 " + str(u.id))
	ok(fight.units.filter(func(u): return u.team == "enemy").all(func(u): return not C.has(fight, u, "wet")), "敌人不湿")
