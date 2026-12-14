## dent-tell:废甲台 / 滴水拱 / 裂隙号 / 烬木板。每个选项都有可见代价;湿只标湿。
extends RefCounted

const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Ev = preload("res://core/events.gd")
const RB = preload("res://core/run_battle.gd")
const Sc = preload("res://view/screens.gd")
const D = preload("res://view/desc.gd")

const NEW := ["scrap_bench", "drip_arch", "gap_horn", "cinder_plank"]
const NAMES := ["t_version_and_copy", "t_scrap_take", "t_scrap_flip", "t_arch_walk", "t_arch_bypass", "t_horn_blow", "t_horn_plug", "t_plank_cinder", "t_plank_wet"]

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
	ok(db.events.scrap_bench.name == "废甲台" and db.events.drip_arch.name == "滴水拱", "台和拱")
	ok(db.events.gap_horn.name == "裂隙号" and db.events.cinder_plank.name == "烬木板", "号和板")

func t_scrap_take() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "scrap_bench")
	var i := idx(plan, "收废靴")
	ok(plan[i].equip.id == "charm_boots" and plan[i].dent.equip == "plate", "得破甲,凹板甲")
	var shown := line(run, i)
	ok(shown.contains("轻便靴") and shown.contains("板甲") and shown.contains("受损"), "按钮写破甲和凹甲 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].dented.has("plate") and not run.party[0].broken.has("plate"), "板甲凹了还能挡")
	ok(C.armor(db, run.party[0], "torso") == 4, "凹甲仍护身")
	var got := false
	for u in run.party:
		if u.equip.has("charm_boots"):
			got = true
	ok(got, "队里有人拿到轻便靴")
	ok(str(D.result(run, res)).contains("轻便靴") or str(D.result(run, res)).contains("受损"), "结果页有得失")
	var bare := fresh()
	strip(bare)
	var pb := open(bare, "scrap_bench")
	ok(pb[idx(pb, "收废靴")].off and not pb[idx(pb, "掀台")].off, "没有完好甲不能收,掀台仍可走")

func t_scrap_flip() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "scrap_bench")
	var i := idx(plan, "掀台")
	ok(int(plan[i].ops.gold) == 14 and plan[i].expose[0] == "hero", "金币+14,领队破绽")
	ok(not plan[i].has("dent") and not plan[i].has("equip"), "掀台不得甲不凹甲")
	var shown := line(run, i)
	ok(shown.contains("金币+14") and shown.contains("破绽"), "按钮写金币和破绽 " + shown)
	var g0 := int(run.gold)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(int(run.gold) == g0 + 14 and not run.party[0].dented.has("plate"), "金币到账,甲完好")
	ok(C.armor(db, run.party[0], "torso") == 4, "掀台不掉护甲")
	ok(run.mark.expose.has("hero"), "记下破绽")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "exposed"), "进场破绽")

func t_arch_walk() -> void:
	var run := fresh()
	strip(run)
	for u in run.party:
		u.hp = maxi(1, int(u.max_hp) - 8)
	var before: Array = []
	for u in run.party:
		before.append(int(u.hp))
	var plan := open(run, "drip_arch")
	var i := idx(plan, "穿拱")
	ok(float(plan[i].ops.heal_ratio) == 0.15 and plan[i].wet.size() == run.party.size(), "回血比例,全队湿")
	var shown := line(run, i)
	ok(shown.contains("回复") and shown.contains("湿身"), "按钮写回复和湿 " + shown)
	ok(not shown.contains("电"), "穿拱不写电")
	var res: Dictionary = Rw.choose_event(run, i)
	for j in run.party.size():
		ok(int(run.party[j].hp) > before[j], "队员回血")
	ok(run.mark.wet.size() == run.party.size() and int(res.get("fire", 0)) == 0, "记下全队湿,没有火")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "wet") and not C.has(fight, unit(fight, "hero"), "exposed"), "进场湿身,没有破绽")

func t_arch_bypass() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "drip_arch")
	var i := idx(plan, "绕拱")
	ok(plan[i].expose[0] == "hero" and int(plan[i].fire) == 2, "领队破绽,2 格火")
	ok(not plan[i].has("wet"), "绕拱不湿")
	var shown := line(run, i)
	ok(shown.contains("破绽") and shown.contains("火焰"), "按钮写破绽和火 " + shown)
	ok(not shown.contains("电"), "绕拱不写电")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(int(res.fire) == 2 and run.mark.expose.has("hero"), "记下火和破绽")
	ok(C.armor(db, run.party[0], "torso") == 4, "绕拱不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_fire(s) == 2 and count_type(s, "mud") == 0, "前方 2 格火,没有泥")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "exposed") and not C.has(fight, unit(fight, "hero"), "wet"), "进场破绽,不湿")

func t_horn_blow() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "gap_horn")
	var i := idx(plan, "吹号")
	ok(is_equal_approx(float(plan[i].ops.exec), 0.4) and plan[i].expose[0] == "hero", "窗口+0.4,领队破绽")
	var shown := line(run, i)
	ok(shown.contains("破绽窗口") and shown.contains("破绽"), "按钮写窗口和破绽 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(is_equal_approx(float(run.boon.get("exec", 0)), 0.4), "记下处决窗口")
	ok(run.mark.expose.has("hero") and C.armor(db, run.party[0], "torso") == 4, "破绽记下,甲还在")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "exposed"), "进场破绽")

func t_horn_plug() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "gap_horn")
	var i := idx(plan, "塞号")
	ok(int(plan[i].ops.gold) == -10 and int(plan[i].mud) == 2, "付钱铺泥")
	ok(not plan[i].has("expose") and not plan[i].has("exec"), "塞号不破绽不加窗口")
	var shown := line(run, i)
	ok(shown.contains("金币-10") and shown.contains("泥"), "按钮写金币和泥 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.gold == 30 and not "hero" in run.mark.get("expose", []), "金币 40→30,没有破绽印记")
	ok(C.armor(db, run.party[0], "torso") == 4, "塞号不掉甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 2 and count_fire(s) == 0, "前方 2 格泥")
	var poor := fresh()
	poor.gold = 5
	var pp := open(poor, "gap_horn")
	ok(pp[idx(pp, "塞号")].off and not pp[idx(pp, "吹号")].off, "钱不够不能塞,吹号仍可")

func t_plank_cinder() -> void:
	var run := fresh()
	strip(run)
	var before: int = run.relics.size()
	var plan := open(run, "cinder_plank")
	var i := idx(plan, "走烬板")
	ok(int(plan[i].fire) == 2 and plan[i].relics.size() == 1, "2 格火,得遗物")
	var shown := line(run, i)
	ok(shown.contains("火焰") and shown.contains("遗物"), "按钮写火和遗物 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(int(res.fire) == 2 and run.relics.size() == before + 1, "记下火,遗物入手")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_fire(s) == 2 and count_type(s, "mud") == 0, "前方火焰,没有泥")

func t_plank_wet() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "cinder_plank")
	var i := idx(plan, "走湿板")
	ok(int(plan[i].mud) == 3 and plan[i].wet[0] == "hero", "2 格泥,领队湿")
	ok(not plan[i].has("fire") and not plan[i].has("expose"), "湿板不发火不破绽")
	var shown := line(run, i)
	ok(shown.contains("泥") and shown.contains("湿身"), "按钮写泥和湿 " + shown)
	ok(not shown.contains("电"), "湿板不写电")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(int(res.mud) == 3 and run.mark.wet[0] == "hero", "记下泥和湿")
	ok(C.armor(db, run.party[0], "torso") == 4, "湿板不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 3 and count_fire(s) == 0, "前方泥,没有火")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "wet") and not C.has(fight, unit(fight, "hero"), "exposed"), "进场湿身,没有破绽")
