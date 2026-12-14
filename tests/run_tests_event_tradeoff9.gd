## dent-tell:锈锁箱 / 潮声井 / 弃甲祭台 / 岔火签。每个选项都有可见代价。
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
const Fx = preload("res://core/skill_fx.gd")

const NEW := ["rust_chest", "tide_well", "shed_altar", "flame_lot"]
const NAMES := ["t_version_and_copy", "t_chest_open", "t_chest_bypass", "t_drink", "t_pour", "t_shed", "t_kneel", "t_fire_lot", "t_mud_lot"]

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
	ok(db.events.rust_chest.name == "锈锁箱" and db.events.tide_well.name == "潮声井", "箱和井")
	ok(db.events.shed_altar.name == "弃甲祭台" and db.events.flame_lot.name == "岔火签", "祭台和签")

func t_chest_open() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "rust_chest")
	var i := idx(plan, "撬箱")
	ok(plan[i].equip.id == "gauntlets" and plan[i].dent.equip == "plate", "得臂甲,凹板甲")
	ok(plan[i].equip.uid == run.party[0].id or plan[i].equip.uid == run.party[1].id, "臂甲交给活人")
	var shown := line(run, i)
	ok(shown.contains("臂甲") and shown.contains("板甲") and shown.contains("受损"), "按钮写臂甲和凹甲 " + shown)
	ok(not shown.contains("泥"), "撬箱不写泥")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].dented.has("plate") and not run.party[0].broken.has("plate"), "板甲凹了还能挡")
	ok(C.armor(db, run.party[0], "torso") == 4, "凹甲仍护身")
	var got := false
	for u in run.party:
		if u.equip.has("gauntlets"):
			got = true
	ok(got, "队里有人拿到臂甲")
	ok(str(D.result(run, res)).contains("臂甲") or str(D.result(run, res)).contains("受损"), "结果页有得失")
	var bare := fresh()
	strip(bare)
	var pb := open(bare, "rust_chest")
	ok(pb[idx(pb, "撬箱")].off and not pb[idx(pb, "绕箱")].off, "没有完好甲不能撬,绕箱仍可走")
	ok(line(bare, idx(pb, "撬箱")).contains("没有可献的完好装备"), "按钮写没有可凹的甲")

func t_chest_bypass() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "rust_chest")
	var i := idx(plan, "绕箱")
	ok(plan[i].wet[0] == "hero" and int(plan[i].mud) == 2, "领队湿,2 格泥")
	ok(not plan[i].has("dent") and not plan[i].has("equip"), "绕箱不得甲不凹甲")
	var shown := line(run, i)
	ok(shown.contains("湿身") and shown.contains("泥"), "按钮写湿和泥 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(int(res.mud) == 2 and run.mark.wet[0] == "hero", "记下泥和湿")
	ok(not run.party[0].dented.has("plate") and C.armor(db, run.party[0], "torso") == 4, "绕箱不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 2 and count_fire(s) == 0, "前方 2 格泥,没有火")
	var fight := battle(run)
	var hero = unit(fight, "hero")
	ok(C.has(fight, hero, "wet") and not C.has(fight, hero, "exposed"), "进场湿身,没有破绽")

func t_drink() -> void:
	var run := fresh()
	strip(run)
	for u in run.party:
		u.hp = maxi(1, int(u.max_hp) - 8)
	var before: Array = []
	for u in run.party:
		before.append(int(u.hp))
	var plan := open(run, "tide_well")
	var i := idx(plan, "喝潮")
	ok(plan[i].wet[0] == "hero" and float(plan[i].ops.heal_ratio) == 0.2, "回血比例和领队湿")
	ok(not plan[i].has("rods"), "喝潮不立桩")
	var shown := line(run, i)
	ok(shown.contains("回复") and shown.contains("湿身"), "按钮写回复和湿 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	for j in run.party.size():
		ok(int(run.party[j].hp) > before[j], "队员回血 " + str(run.party[j].id))
	ok(run.mark.wet[0] == "hero" and int(res.get("rods", 0)) == 0, "记下湿,没有桩")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(rod_cells(s).is_empty(), "喝潮不立避雷针")

func t_pour() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["iron"]
	var plan := open(run, "tide_well")
	var i := idx(plan, "灌甲")
	ok(int(plan[i].rods) == 3 and plan[i].wet[0] == "hero", "3 个桩,领队湿")
	ok(not plan[i].has("expose") and not plan[i].has("dent"), "灌甲不破绽不凹甲")
	var shown := line(run, i)
	ok(shown.contains("避雷针") and shown.contains("湿身"), "按钮写桩和湿 " + shown)
	ok(not shown.contains("电"), "湿标不写成电")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(int(res.rods) == 3 and int(run.mark.rods) == 3, "记下桩")
	ok(C.armor(db, run.party[0], "torso") == 4, "铁甲还在挡")
	var s := grid()
	RB.apply_mark(run, s, db)
	var cells := rod_cells(s)
	ok(cells.size() == 3, "前方 3 个避雷针")
	var stand := {"id": "foe", "race": "human", "equip": [], "broken": {}, "pos": cells[2], "st": {}, "hp": 20, "team": "enemy", "disabled": {}}
	s.units = [stand]
	ok("conductive" in C.tags(s, db, stand), "站在避雷针上导电")
	var fight := battle(run)
	var hero = unit(fight, "hero")
	ok(C.has(fight, hero, "wet") and not C.has(fight, hero, "exposed"), "进场湿身,没有破绽")

func t_shed() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "shed_altar")
	var i := idx(plan, "卸甲")
	ok(plan[i].shed.equip == "plate" and plan[i].expose[0] == "hero" and int(plan[i].linger) == 1, "卸板甲,破绽多留 1")
	var shown := line(run, i)
	ok(shown.contains("板甲") and shown.contains("破绽") and shown.contains("多留"), "按钮写卸甲和延长 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].broken.has("plate") and run.party[0].equip.has("plate"), "甲记破损仍在身上可修")
	ok(C.armor(db, run.party[0], "torso") == 0, "破损甲不再挡")
	ok(int(res.linger) == 1 and int(run.mark.linger.hero) == 1, "记下延长")
	var short := fresh()
	strip(short)
	short.party[0].equip = ["plate"]
	open(short, "ice_stake")
	Rw.choose_event(short, idx(short.pending.plan, "躺上去"))
	var base := battle(short)
	var long := fresh()
	strip(long)
	long.party[0].equip = ["plate"]
	open(long, "shed_altar")
	Rw.choose_event(long, idx(long.pending.plan, "卸甲"))
	var fight := battle(long)
	var hero = unit(fight, "hero")
	ok(C.has(fight, hero, "exposed"), "进场破绽")
	ok(int(hero.st.exposed) == int(unit(base, "hero").st.exposed) + 1, "比普通开局破绽多留 1 回合")
	var bare := fresh()
	strip(bare)
	var pb := open(bare, "shed_altar")
	ok(pb[idx(pb, "卸甲")].off and not pb[idx(pb, "跪祭")].off, "没有甲不能卸,跪祭仍可走")

func t_kneel() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "shed_altar")
	var i := idx(plan, "跪祭")
	ok(int(plan[i].ops.gold) == -12 and int(plan[i].ice) == 2, "付钱结冰")
	ok(not plan[i].has("shed") and not plan[i].has("expose"), "跪祭不卸甲不破绽")
	var shown := line(run, i)
	ok(shown.contains("金币-12") and shown.contains("冰"), "按钮写金币和冰 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.gold == 28 and not run.party[0].broken.has("plate"), "金币 40→28,甲完好")
	ok(C.armor(db, run.party[0], "torso") == 4, "跪祭不掉护甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "ice") == 2 and count_fire(s) == 0, "前方 2 格冰")
	var poor := fresh()
	poor.gold = 5
	var pp := open(poor, "shed_altar")
	ok(pp[idx(pp, "跪祭")].off and not pp[idx(pp, "卸甲")].off, "金币不够不能跪,卸甲仍可走")

func t_fire_lot() -> void:
	var run := fresh()
	strip(run)
	var plan := open(run, "flame_lot")
	var i := idx(plan, "抽火签")
	ok(int(plan[i].fire) == 3 and int(plan[i].ops.gold) == 18, "3 格火,金币+18")
	ok(not plan[i].has("mud") and not plan[i].has("relics") or plan[i].relics.is_empty(), "火签不换遗物不留泥")
	var shown := line(run, i)
	ok(shown.contains("火焰地板") and shown.contains("金币+18"), "按钮写火和金 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.gold == 58 and int(res.fire) == 3, "金币 40→58,记下火")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_fire(s) == 3 and count_type(s, "mud") == 0, "前方 3 格火,没有泥")

func t_mud_lot() -> void:
	var run := fresh()
	strip(run)
	var before: int = run.relics.size()
	var plan := open(run, "flame_lot")
	var i := idx(plan, "抽泥签")
	ok(int(plan[i].mud) == 3 and plan[i].relics.size() == 1, "3 格泥,1 件遗物")
	ok(not plan[i].has("fire") or int(plan[i].get("fire", 0)) == 0, "泥签不留火")
	var shown := line(run, i)
	ok(shown.contains("泥") and shown.contains("遗物"), "按钮写泥和遗物 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.relics.size() == before + 1 and int(res.mud) == 3, "多一件遗物,记下泥")
	ok(run.gold == 40, "泥签不动金币")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 3 and count_fire(s) == 0, "前方 3 格泥,没有火")
