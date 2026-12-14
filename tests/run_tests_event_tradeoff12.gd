## dent-tell:盾架 / 巢岩沿 / 铁水槽 / 投币火盆。每个选项都有可见代价。
extends RefCounted

const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Ev = preload("res://core/events.gd")
const RB = preload("res://core/run_battle.gd")
const Sc = preload("res://view/screens.gd")
const D = preload("res://view/desc.gd")
const Track = preload("res://core/track.gd")

const NEW := ["shield_rack", "nest_ledge", "iron_trough", "coin_brazier"]
const NAMES := ["t_version_and_copy", "t_shield_up", "t_shield_kick", "t_nest_keep", "t_nest_kick", "t_trough_dip", "t_trough_bypass", "t_brazier_pay", "t_brazier_grab"]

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

func rod_cells(s: Dictionary) -> Array:
	var out := []
	for c in s.get("ground_items", {}):
		if Track.rod_at(s, db, c):
			out.append(c)
	out.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	return out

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
			# 湿不标电;铁水槽正文可写导电
			if id == "iron_trough":
				ok(str(db.events[id].text).contains("湿") and not str(ch.text).contains("电"), "湿标湿,按钮不写电")
			else:
				ok(not str(db.events[id].text).contains("电") and not str(ch.text).contains("电"), "不剧透电 " + id)
	ok(db.events.shield_rack.name == "盾架" and db.events.nest_ledge.name == "巢岩沿", "架和沿")
	ok(db.events.iron_trough.name == "铁水槽" and db.events.coin_brazier.name == "投币火盆", "槽和盆")

func t_shield_up() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "shield_rack")
	var i := idx(plan, "举盾")
	ok(plan[i].equip.id == "shield" and plan[i].dent.equip == "plate", "得盾,凹板甲")
	var shown := line(run, i)
	ok(shown.contains("盾") and shown.contains("板甲") and shown.contains("受损"), "按钮写盾和凹甲 " + shown)
	ok(db.equipment.shield.get("block_front", false), "盾能挡正面")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].dented.has("plate") and not run.party[0].broken.has("plate"), "板甲凹了还能挡")
	ok(C.armor(db, run.party[0], "torso") >= 4, "躯干仍有甲")
	var got := false
	for u in run.party:
		if u.equip.has("shield"):
			got = true
	ok(got, "队里有人拿到盾")
	var bare := fresh()
	strip(bare)
	var pb := open(bare, "shield_rack")
	ok(pb[idx(pb, "举盾")].off and not pb[idx(pb, "推倒架")].off, "没有完好甲不能举,推倒仍可")

func t_shield_kick() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "shield_rack")
	var i := idx(plan, "推倒架")
	ok(plan[i].expose[0] == "hero" and int(plan[i].mud) == 3, "领队破绽,3 格泥")
	ok(not plan[i].has("equip") and not plan[i].has("dent"), "推倒不得盾不凹甲")
	var shown := line(run, i)
	ok(shown.contains("破绽") and shown.contains("泥"), "按钮写破绽和泥 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.mark.expose.has("hero") and not run.party[0].dented.has("plate"), "破绽记下,甲完好")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 3 and count_fire(s) == 0, "前方泥,没有火")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "exposed"), "进场破绽")

func t_nest_keep() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "nest_ledge")
	var i := idx(plan, "领蛋")
	ok(plan[i].keep == "hero" and str(plan[i].egg.tpl) == "brigand_juv", "甲厚的人领蛋")
	ok(plan[i].expose[0] == "hero" and int(plan[i].linger) == 1, "破绽多留 1")
	var shown := line(run, i)
	ok(shown.contains("保管蛋") and shown.contains("破绽") and shown.contains("多留"), "按钮写保管和延长 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].egg.tpl == "brigand_juv" and int(run.mark.linger.hero) == 1, "持蛋,记下延长")
	ok(C.armor(db, run.party[0], "torso") == 4, "领蛋不拆甲")
	var short := fresh()
	strip(short)
	short.party[0].equip = ["plate"]
	open(short, "ice_stake")
	Rw.choose_event(short, idx(short.pending.plan, "躺上去"))
	var base := battle(short)
	var fight := battle(run)
	var hero = unit(fight, "hero")
	ok(hero.egg.tpl == "brigand_juv" and C.has(fight, hero, "exposed"), "进场持蛋并破绽")
	ok(int(hero.st.exposed) == int(unit(base, "hero").st.exposed) + 1, "比普通开局破绽多留 1")

func t_nest_kick() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	run.party[1].egg = {"tpl": "brigand_juv", "floor": 0}
	var plan := open(run, "nest_ledge")
	var i := idx(plan, "踢蛋")
	ok(plan[i].drop_egg.uid == run.party[1].id and int(plan[i].fire) == 2, "丢掉同伴的蛋,2 格火")
	var shown := line(run, i)
	ok(shown.contains("丢掉") and shown.contains("火焰"), "按钮写丢掉和火 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[1].egg == null and int(res.fire) == 2, "蛋没了,记下火")
	ok(C.armor(db, run.party[0], "torso") == 4, "踢蛋不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_fire(s) == 2, "前方火焰")
	var none := fresh()
	strip(none)
	var pn := open(none, "nest_ledge")
	var k := idx(pn, "踢蛋")
	ok(not pn[k].off and pn[k].get("egg_none", false), "没有蛋也能踢,代价还在")

func t_trough_dip() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "iron_trough")
	var i := idx(plan, "浸铁槽")
	ok(plan[i].wet[0] == "hero" and int(plan[i].rods) == 2, "领队湿,2 个桩")
	var shown := line(run, i)
	ok(shown.contains("湿身") and shown.contains("避雷针"), "按钮写湿和桩 " + shown)
	ok(not shown.contains("电"), "按钮不把湿写成电")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.mark.wet[0] == "hero" and int(run.mark.rods) == 2, "记下湿和桩")
	ok(C.armor(db, run.party[0], "torso") == 4, "浸槽不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	var cells := rod_cells(s)
	ok(cells.size() == 2, "前方 2 个避雷针")
	var stand := {"id": "foe", "race": "human", "equip": [], "broken": {}, "pos": cells[0], "st": {}, "hp": 20, "team": "enemy", "disabled": {}}
	s.units = [stand]
	ok("conductive" in C.tags(s, db, stand), "站在铁桩上导电")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "wet") and not C.has(fight, unit(fight, "hero"), "exposed"), "进场湿身,没有破绽")

func t_trough_bypass() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "iron_trough")
	var i := idx(plan, "绕铁槽")
	ok(int(plan[i].ops.gold) == -11 and int(plan[i].ice) == 2, "付钱结冰")
	ok(not plan[i].has("wet") and not plan[i].has("rods"), "绕开不湿不立桩")
	var shown := line(run, i)
	ok(shown.contains("金币-11") and shown.contains("冰"), "按钮写金币和冰 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.gold == 29 and C.armor(db, run.party[0], "torso") == 4, "金币 40→29,甲完好")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "ice") == 2 and rod_cells(s).is_empty(), "前方冰,没有桩")
	var poor := fresh()
	poor.gold = 5
	var pp := open(poor, "iron_trough")
	ok(pp[idx(pp, "绕铁槽")].off and not pp[idx(pp, "浸铁槽")].off, "钱不够不能绕,浸仍可")

func t_brazier_pay() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "coin_brazier")
	var i := idx(plan, "投币")
	ok(int(plan[i].ops.gold) == -14 and bool(plan[i].dry), "付钱烤干")
	var shown := line(run, i)
	ok(shown.contains("金币-14") and shown.contains("烤干"), "按钮写金币和烤干 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.gold == 26 and bool(run.mark.get("dry", false)), "记下烤干")
	ok(C.armor(db, run.party[0], "torso") == 4, "投币不伤甲")
	var s := grid()
	s.tiles[3][3].type = "mud"
	s.tiles[3][4].type = "puddle"
	RB.apply_mark(run, s, db)
	ok(str(s.tiles[3][3].type) == "dirt" and str(s.tiles[3][4].type) == "floor", "泥烤干成土,水洼成地")
	var poor := fresh()
	poor.gold = 5
	var pp := open(poor, "coin_brazier")
	ok(pp[idx(pp, "投币")].off and not pp[idx(pp, "抢炭")].off, "钱不够不能投,抢炭仍可")

func t_brazier_grab() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "coin_brazier")
	var i := idx(plan, "抢炭")
	ok(int(plan[i].ops.gold) == 18 and int(plan[i].fire) == 2, "金币+18,2 格火")
	ok(not plan[i].has("dry"), "抢炭不烤干")
	var shown := line(run, i)
	ok(shown.contains("金币+18") and shown.contains("火焰"), "按钮写金币和火 " + shown)
	var g0 := int(run.gold)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(int(run.gold) == g0 + 18 and int(res.fire) == 2, "金币到账,记下火")
	ok(C.armor(db, run.party[0], "torso") == 4, "抢炭不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_fire(s) == 2 and not bool(run.get("mark", {}).get("dry", false)), "前方火,没有烤干")
