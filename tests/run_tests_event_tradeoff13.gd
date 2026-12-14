## dent-tell:压腕桩 / 镶补炉 / 霜岔 / 探铃岗。每个选项都有可见代价。
extends RefCounted

const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Ev = preload("res://core/events.gd")
const RB = preload("res://core/run_battle.gd")
const Sc = preload("res://view/screens.gd")
const D = preload("res://view/desc.gd")

const NEW := ["cripple_post", "socket_forge", "frost_gap", "scout_horn"]
const NAMES := ["t_version_and_copy", "t_cripple_press", "t_cripple_pull", "t_socket_mend", "t_socket_refuse", "t_frost_step", "t_frost_bypass", "t_horn_ring", "t_horn_muffle"]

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
		if id == "scout_horn":
			elite_map(run)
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
		if id == "frost_gap":
			ok(str(db.events[id].text).contains("湿") and str(db.events[id].text).contains("湿仍标湿"), "霜岔正文标湿")
	ok(db.events.cripple_post.name == "压腕桩" and db.events.socket_forge.name == "镶补炉", "桩和炉")
	ok(db.events.frost_gap.name == "霜岔" and db.events.scout_horn.name == "探铃岗", "岔和岗")

func t_cripple_press() -> void:
	var run := fresh()
	strip(run)
	for u in run.party:
		u.hp = 10
		u.max_hp = 10
	run.party[0].hp = 30
	run.party[0].max_hp = 30
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "cripple_post")
	var i := idx(plan, "压腕")
	ok(plan[i].disable.uid == "hero" and plan[i].disable.part == "arm" and int(plan[i].ops.gold) == 15, "压腕打在血最多的人,手残,+15金")
	ok(not plan[i].has("expose") and not plan[i].has("mud"), "压腕不破绽不铺泥")
	var shown := line(run, i)
	ok(shown.contains("手残") and shown.contains("金币+15"), "按钮写手残和金 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].disabled.has("arm") and not run.party[0].broken.has("plate"), "手残,板甲还在")
	ok(int(run.gold) == g0 + 15, "金币到账")
	var fight := battle(run)
	ok(unit(fight, "hero").disabled.has("arm"), "进场手仍残")
	var full := fresh()
	strip(full)
	for u in full.party:
		u.disabled = {"arm": true}
	var blocked := open(full, "cripple_post")
	ok(blocked[idx(blocked, "压腕")].off and not blocked[idx(blocked, "缩腕")].off, "手都残了不能再压,缩腕仍可")

func t_cripple_pull() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "cripple_post")
	var i := idx(plan, "缩腕")
	ok(plan[i].expose[0] == "hero" and int(plan[i].mud) == 2, "领队破绽,2 格泥")
	ok(not plan[i].has("disable"), "缩腕不残手")
	var shown := line(run, i)
	ok(shown.contains("破绽") and shown.contains("泥"), "按钮写破绽和泥 " + shown)
	Rw.choose_event(run, i)
	ok(run.mark.expose.has("hero") and not run.party[0].disabled.has("arm"), "破绽记下,手没残")
	ok(C.armor(db, run.party[0], "torso") == 4, "缩腕不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 2 and count_fire(s) == 0, "前方泥,没有火")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "exposed"), "进场破绽")

func t_socket_mend() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["leather"]
	run.party[0].broken = {"leather": true}
	run.party[0].dented = {"leather": true}
	var plan := open(run, "socket_forge")
	var i := idx(plan, "镶补")
	ok(plan[i].mended.uid == "hero" and plan[i].mended.equip == "leather", "修之前写明是谁的皮甲")
	ok(plan[i].expose[0] == "hero", "镶补附带破绽")
	var shown := line(run, i)
	ok(shown.contains("皮甲") and shown.contains("完好") and shown.contains("破绽"), "按钮写完好和破绽 " + shown)
	Rw.choose_event(run, i)
	ok(not run.party[0].broken.has("leather") and not run.party[0].dented.has("leather"), "破损和凹痕都敲平")
	ok(C.armor(db, run.party[0], "torso") == 2, "皮甲又能挡")
	ok(run.mark.expose.has("hero"), "破绽记下")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "exposed"), "进场破绽")
	var bare := fresh()
	strip(bare)
	var none := open(bare, "socket_forge")
	ok(none[idx(none, "镶补")].off and not none[idx(none, "拒镶")].off, "没有破甲不能镶,拒镶仍可")

func t_socket_refuse() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	run.party[0].broken = {"plate": true}
	var g0: int = run.gold
	var plan := open(run, "socket_forge")
	var i := idx(plan, "拒镶")
	ok(int(plan[i].ops.gold) == 12 and int(plan[i].fire) == 2, "金币+12,2 格火")
	ok(not plan[i].has("mended") and not plan[i].has("expose"), "拒镶不修不破绽")
	var shown := line(run, i)
	ok(shown.contains("金币+12") and shown.contains("火焰"), "按钮写金和火 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 + 12 and run.party[0].broken.has("plate"), "金币到账,甲仍破")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_fire(s) == 2, "前方火焰")

func t_frost_step() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "frost_gap")
	var i := idx(plan, "踏霜")
	ok(int(plan[i].ops.gold) == 14 and int(plan[i].ice) == 3, "金币+14,3 格冰")
	ok(not plan[i].has("wet") and not plan[i].has("mud"), "踏霜不湿不铺泥")
	var shown := line(run, i)
	ok(shown.contains("金币+14") and shown.contains("冰"), "按钮写金和冰 " + shown)
	ok(not shown.contains("电"), "按钮不把冰写成电")
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 + 14 and C.armor(db, run.party[0], "torso") == 4, "金币到账,甲完好")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "ice") == 3 and count_type(s, "mud") == 0, "前方冰,没有泥")

func t_frost_bypass() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "frost_gap")
	var i := idx(plan, "绕霜")
	ok(plan[i].has("wet") and int(plan[i].mud) == 2, "全队湿,2 格泥")
	ok(plan[i].wet.size() == run.party.size(), "湿名单覆盖全队")
	var shown := line(run, i)
	ok(shown.contains("湿身") and shown.contains("泥") and not shown.contains("电"), "按钮写湿和泥,不写电 " + shown)
	Rw.choose_event(run, i)
	ok(run.mark.wet.size() == run.party.size() and int(run.mark.mud) == 2, "记下全队湿和泥")
	ok(C.armor(db, run.party[0], "torso") == 4, "绕霜不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 2 and count_type(s, "ice") == 0, "前方泥,没有冰")
	var fight := battle(run)
	for u in run.party:
		ok(C.has(fight, unit(fight, u.id), "wet"), "进场湿身 " + str(u.id))

func t_horn_ring() -> void:
	var run := fresh()
	elite_map(run)
	var base := Rw.scaled_price(run, 8)
	var plan := open(run, "scout_horn")
	var i := idx(plan, "探铃")
	ok(plan[i].scout.kind == "精英" and plan[i].scout.fault == "头裸" and plan[i].scout.name == "无赖", "下一精英是头裸的无赖")
	ok(float(plan[i].ops.shop_mult) == 1.4, "本层店价×1.4")
	var shown := line(run, i)
	ok(shown.contains("本层商店×1.4") and not shown.contains("头裸"), "按钮写加价,不泄露弱点 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(str(D.result(run, res)).contains("下一精英弱点:头裸(无赖)"), "结果页写出弱点")
	ok(str(D.result(run, res)).contains("本层商店×1.4"), "结果页写出店价")
	ok(Rw.scaled_price(run, 8) == roundi(float(base) * 1.4), "本层商店加价")
	battle(run)
	ok(Rw.scaled_price(run, 8) == roundi(float(base) * 1.4), "打一仗还是这一层,店价还在")
	Run.next_floor(run)
	ok(not run.has("shop_tax") and Rw.scaled_price(run, 8) == base, "下一层店价恢复")

func t_horn_muffle() -> void:
	var run := fresh()
	elite_map(run)
	strip(run)
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "scout_horn")
	var i := idx(plan, "捂铃")
	ok(int(plan[i].ops.gold) == -8 and int(plan[i].fire) == 3, "付钱,3 格火")
	ok(not plan[i].has("scout") and not plan[i].has("shop"), "捂铃不探弱点不加价")
	var shown := line(run, i)
	ok(shown.contains("金币-8") and shown.contains("火焰"), "按钮写金和火 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 - 8 and not run.has("shop_tax"), "扣钱,不加价")
	ok(C.armor(db, run.party[0], "torso") == 4, "捂铃不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_fire(s) == 3, "前方火焰")
	var poor := fresh()
	poor.gold = 5
	elite_map(poor)
	var pp := open(poor, "scout_horn")
	ok(pp[idx(pp, "捂铃")].off and not pp[idx(pp, "探铃")].off, "钱不够不能捂,探铃仍可")
