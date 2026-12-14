## dent-tell:护颈架 / 分汤锅 / 烬箱 / 冲刺板。每个选项都有可见代价。
extends RefCounted

const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Ev = preload("res://core/events.gd")
const RB = preload("res://core/run_battle.gd")
const Sc = preload("res://view/screens.gd")
const D = preload("res://view/desc.gd")

const NEW := ["neck_rack", "broth_pot", "ember_crate", "dash_plank"]
const NAMES := ["t_version_and_copy", "t_neck_on", "t_neck_off", "t_broth_share", "t_broth_dump", "t_ember_open", "t_ember_seal", "t_dash_step", "t_dash_tear"]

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
			ok(not str(db.events[id].text).contains("电") and not str(ch.text).contains("电"), "不剧透电 " + id)
	ok(db.events.neck_rack.name == "护颈架" and db.events.broth_pot.name == "分汤锅", "架和锅")
	ok(db.events.ember_crate.name == "烬箱" and db.events.dash_plank.name == "冲刺板", "箱和板")

func t_neck_on() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "neck_rack")
	var i := idx(plan, "扣护颈")
	ok(plan[i].equip.id == "gorget" and plan[i].dent.equip == "plate", "得护颈,凹板甲")
	var shown := line(run, i)
	ok(shown.contains("护颈") and shown.contains("板甲") and shown.contains("受损"), "按钮写护颈和凹甲 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].dented.has("plate") and not run.party[0].broken.has("plate"), "板甲凹了还能挡")
	ok(C.armor(db, run.party[0], "torso") == 4, "躯干甲仍护身")
	var got := false
	for u in run.party:
		if u.equip.has("gorget"):
			got = true
			ok(C.armor(db, u, "head") >= 2, "头被护颈护住")
	ok(got, "队里有人拿到护颈")
	var bare := fresh()
	strip(bare)
	var pb := open(bare, "neck_rack")
	ok(pb[idx(pb, "扣护颈")].off and not pb[idx(pb, "拒护颈")].off, "没有完好甲不能扣,拒仍可走")

func t_neck_off() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "neck_rack")
	var i := idx(plan, "拒护颈")
	ok(plan[i].expose[0] == "hero" and int(plan[i].ice) == 3, "领队破绽,3 格冰")
	ok(not plan[i].has("dent") and not plan[i].has("equip"), "拒不凹甲不得盔")
	var shown := line(run, i)
	ok(shown.contains("破绽") and shown.contains("冰"), "按钮写破绽和冰 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.mark.expose.has("hero") and not run.party[0].dented.has("plate"), "破绽记下,甲完好")
	ok(C.armor(db, run.party[0], "torso") == 4, "拒不掉甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "ice") == 3 and count_fire(s) == 0, "前方 3 格冰")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "exposed"), "进场破绽")

func t_broth_share() -> void:
	var run := fresh()
	strip(run)
	for u in run.party:
		u.hp = maxi(1, int(u.max_hp) - 8)
	var before: Array = []
	for u in run.party:
		before.append(int(u.hp))
	var plan := open(run, "broth_pot")
	var i := idx(plan, "分汤")
	ok(is_equal_approx(float(plan[i].ops.heal_ratio), 0.2) and plan[i].expose[0] == "hero", "回血比例,领队破绽")
	var shown := line(run, i)
	ok(shown.contains("回复") and shown.contains("破绽"), "按钮写回复和破绽 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	for j in run.party.size():
		ok(int(run.party[j].hp) > before[j], "队员回血")
	ok(run.mark.expose.has("hero"), "记下破绽")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "exposed"), "进场破绽")

func t_broth_dump() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "broth_pot")
	var i := idx(plan, "倒汤")
	ok(int(plan[i].ops.gold) == 16 and int(plan[i].mud) == 2, "金币+16,2 格泥")
	ok(not plan[i].has("expose") and not plan[i].has("heal_ratio"), "倒汤不破绽不回血")
	var shown := line(run, i)
	ok(shown.contains("金币+16") and shown.contains("泥"), "按钮写金币和泥 " + shown)
	var g0 := int(run.gold)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(int(run.gold) == g0 + 16 and not "hero" in run.mark.get("expose", []), "金币到账,没有破绽")
	ok(C.armor(db, run.party[0], "torso") == 4, "倒汤不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 2 and count_fire(s) == 0, "前方泥,没有火")

func t_ember_open() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "ember_crate")
	var i := idx(plan, "开烬箱")
	ok(plan[i].equip.id == "bark" and int(plan[i].fire) == 2, "得树皮,2 格火")
	var shown := line(run, i)
	ok(shown.contains("树皮") and shown.contains("火焰"), "按钮写树皮和火 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	var got := false
	for u in run.party:
		if u.equip.has("bark"):
			got = true
	ok(got and int(res.fire) == 2, "树皮入手,记下火")
	ok(not run.party[0].broken.has("plate") and not run.party[0].dented.has("plate") and C.armor(db, run.party[0], "torso") >= 4, "板甲还在挡")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_fire(s) == 2 and count_type(s, "ice") == 0, "前方火焰,没有冰")

func t_ember_seal() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "ember_crate")
	var i := idx(plan, "封烬箱")
	ok(int(plan[i].ops.gold) == -10 and int(plan[i].ice) == 2, "付钱结冰")
	ok(not plan[i].has("equip") and not plan[i].has("fire"), "封箱不得甲不放火")
	var shown := line(run, i)
	ok(shown.contains("金币-10") and shown.contains("冰"), "按钮写金币和冰 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.gold == 30 and C.armor(db, run.party[0], "torso") == 4, "金币 40→30,甲完好")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "ice") == 2 and count_fire(s) == 0, "前方冰,没有火")
	var poor := fresh()
	poor.gold = 5
	var pp := open(poor, "ember_crate")
	ok(pp[idx(pp, "封烬箱")].off and not pp[idx(pp, "开烬箱")].off, "钱不够不能封,开箱仍可")

func t_dash_step() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "dash_plank")
	var i := idx(plan, "踩冲板")
	ok(int(plan[i].ops.light) == 24 and plan[i].expose[0] == "hero", "变轻 24,领队破绽")
	var shown := line(run, i)
	ok(shown.contains("轻") and shown.contains("破绽"), "按钮写轻和破绽 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(int(run.boon.get("light", 0)) == 24 and run.mark.expose.has("hero"), "记下轻和破绽")
	ok(C.armor(db, run.party[0], "torso") == 4, "踩板不掉甲")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "exposed"), "进场破绽")

func t_dash_tear() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "dash_plank")
	var i := idx(plan, "拆冲板")
	ok(int(plan[i].ops.gold) == 10 and int(plan[i].mud) == 2, "金币+10,2 格泥")
	ok(not plan[i].has("expose") and not plan[i].has("light"), "拆板不破绽不变轻")
	var shown := line(run, i)
	ok(shown.contains("金币+10") and shown.contains("泥"), "按钮写金币和泥 " + shown)
	var g0 := int(run.gold)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(int(run.gold) == g0 + 10 and not "hero" in run.mark.get("expose", []), "金币到账,没有破绽")
	ok(C.armor(db, run.party[0], "torso") == 4, "拆板不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 2 and count_fire(s) == 0, "前方泥,没有火")
