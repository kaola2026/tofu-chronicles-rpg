## dent-tell:闪步桩 / 耐久台 / 积水桩 / 赊账簿。每个选项都有可见代价。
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

const NEW := ["dodge_step", "wear_bench", "rod_pool", "shop_tab"]
const NAMES := ["t_version_and_copy", "t_dodge_flash", "t_dodge_hold", "t_wear_mend", "t_wear_nick", "t_rod_plant", "t_rod_pull", "t_tab_credit", "t_tab_pay"]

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
		u.slow = false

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
		if id == "shop_tab":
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
			# 积水桩正文可写铁桩导电;按钮不因纯湿写电
			if id == "rod_pool":
				ok(str(db.events[id].text).contains("湿") and str(db.events[id].text).contains("导电") and str(db.events[id].text).contains("湿仍标湿"), "积水桩标湿并写铁桩导电")
				ok(not str(ch.text).contains("电"), "按钮不写电")
			else:
				ok(not str(db.events[id].text).contains("电") and not str(ch.text).contains("电"), "不剧透电 " + id)
	ok(db.events.dodge_step.name == "闪步桩" and db.events.wear_bench.name == "耐久台", "闪步和耐久")
	ok(db.events.rod_pool.name == "积水桩" and db.events.shop_tab.name == "赊账簿", "积水和赊账")

func t_dodge_flash() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "dodge_step")
	var i := idx(plan, "闪步")
	ok(int(plan[i].ops.light) == 30 and int(plan[i].mud) == 2, "变轻 30,2 格泥")
	ok(not plan[i].has("slow") and not plan[i].has("expose"), "闪步不失速不破绽")
	var shown := line(run, i)
	ok(shown.contains("轻") and shown.contains("泥"), "按钮写轻和泥 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.boon.get("light", 0)) == 30 and int(run.mark.mud) == 2, "记下轻和泥")
	ok(C.armor(db, run.party[0], "torso") == 4, "闪步不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 2, "前方泥")
	var fight := battle(run)
	ok(not run.has("boon") or int(run.get("boon", {}).get("light", 0)) == 0, "进场后轻许诺用掉")

func t_dodge_hold() -> void:
	var run := fresh()
	strip(run)
	for u in run.party:
		u.equip = ["plate", "helm", "iron"]
	run.party[0].equip = []
	var g0: int = run.gold
	var plan := open(run, "dodge_step")
	var i := idx(plan, "收步")
	ok(str(plan[i].slow) == "hero" and int(plan[i].ops.gold) == -9, "最轻的人失速,付钱")
	ok(int(plan[i].ops.get("light", 0)) == 0 and not plan[i].has("mud"), "收步不变轻不铺泥")
	var shown := line(run, i)
	ok(shown.contains("失速") and shown.contains("金币-9"), "按钮写失速和金 " + shown)
	Rw.choose_event(run, i)
	ok(bool(run.party[0].slow) and int(run.gold) == g0 - 9, "失速记下,扣钱")
	var fight := battle(run)
	ok(bool(unit(fight, "hero").get("slow", false)), "进场仍失速")
	var poor := fresh()
	poor.gold = 5
	var pp := open(poor, "dodge_step")
	ok(pp[idx(pp, "收步")].off and not pp[idx(pp, "闪步")].off, "钱不够不能收,闪步仍可")

func t_wear_mend() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["leather"]
	run.party[0].broken = {"leather": true}
	run.party[0].dented = {"leather": true}
	var plan := open(run, "wear_bench")
	var i := idx(plan, "加固")
	ok(plan[i].mended.uid == "hero" and plan[i].mended.equip == "leather" and int(plan[i].ice) == 2, "修皮甲,2 格冰")
	ok(not plan[i].has("nicked"), "加固不磨刃")
	var shown := line(run, i)
	ok(shown.contains("皮甲") and shown.contains("完好") and shown.contains("冰"), "按钮写完好和冰 " + shown)
	Rw.choose_event(run, i)
	ok(not run.party[0].broken.has("leather") and not run.party[0].dented.has("leather"), "破损和凹痕都敲平")
	ok(C.armor(db, run.party[0], "torso") == 2, "皮甲又能挡")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "ice") == 2, "前方冰")
	var bare := fresh()
	strip(bare)
	var none := open(bare, "wear_bench")
	ok(none[idx(none, "加固")].off and not none[idx(none, "凑合")].off, "没有破甲不能加固,凑合仍可")

func t_wear_nick() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["rapier"]
	var g0: int = run.gold
	var plan := open(run, "wear_bench")
	var i := idx(plan, "凑合")
	ok(plan[i].nicked.equip == "rapier" and int(plan[i].ops.gold) == 14, "刃耐久1,+14金")
	ok(not plan[i].has("mended") and not plan[i].has("ice"), "凑合不修甲不结冰")
	var shown := line(run, i)
	ok(shown.contains("耐久") and shown.contains("金币+14"), "按钮写耐久和金 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.party[0].wear.rapier) == 1 and int(run.gold) == g0 + 14, "记下耐久,金币到账")
	var bare := fresh()
	strip(bare)
	var pb := open(bare, "wear_bench")
	ok(not pb[idx(pb, "凑合")].off and pb[idx(pb, "凑合")].get("nick_bare", false), "没武器改破绽仍可选")

func t_rod_plant() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "rod_pool")
	var i := idx(plan, "插桩")
	ok(plan[i].wet[0] == "hero" and int(plan[i].rods) == 5, "领队湿,5 个桩")
	var shown := line(run, i)
	ok(shown.contains("湿身") and shown.contains("避雷针") and not shown.contains("电"), "按钮写湿和桩,不写电 " + shown)
	Rw.choose_event(run, i)
	ok(run.mark.wet[0] == "hero" and int(run.mark.rods) == 5, "记下湿和桩")
	ok(not run.party[0].broken.has("plate"), "插桩不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	var cells := rod_cells(s)
	ok(cells.size() == 5, "前方 5 个避雷针")
	var stand := {"id": "foe", "race": "human", "equip": [], "broken": {}, "pos": cells[0], "st": {}, "hp": 20, "team": "enemy", "disabled": {}}
	s.units = [stand]
	ok("conductive" in C.tags(s, db, stand), "站在铁桩上导电")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "wet"), "进场湿身")

func t_rod_pull() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "rod_pool")
	var i := idx(plan, "抽桩")
	ok(int(plan[i].ops.gold) == -13 and int(plan[i].mud) == 2, "付钱铺泥")
	ok(not plan[i].has("wet") and not plan[i].has("rods"), "抽桩不湿不立桩")
	var shown := line(run, i)
	ok(shown.contains("金币-13") and shown.contains("泥"), "按钮写金和泥 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 - 13 and C.armor(db, run.party[0], "torso") == 4, "扣钱,甲完好")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 2 and rod_cells(s).is_empty(), "前方泥,没有桩")
	var poor := fresh()
	poor.gold = 5
	var pp := open(poor, "rod_pool")
	ok(pp[idx(pp, "抽桩")].off and not pp[idx(pp, "插桩")].off, "钱不够不能抽,插仍可")

func t_tab_credit() -> void:
	var run := fresh()
	elite_map(run)
	var g0: int = run.gold
	var base := Rw.scaled_price(run, 8)
	var plan := open(run, "shop_tab")
	var i := idx(plan, "赊账")
	ok(int(plan[i].ops.gold) == 20 and is_equal_approx(float(plan[i].ops.shop_mult), 1.6), "金币+20,店价×1.6")
	ok(plan[i].scout.kind == "精英" and plan[i].scout.fault == "头裸", "下一精英弱点")
	var shown := line(run, i)
	ok(shown.contains("金币+20") and shown.contains("本层商店×1.6") and not shown.contains("头裸"), "按钮写金和加价,不泄露弱点 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(int(run.gold) == g0 + 20, "金币到账")
	ok(str(D.result(run, res)).contains("下一精英弱点:头裸(无赖)"), "结果页写出弱点")
	ok(str(D.result(run, res)).contains("本层商店×1.6"), "结果页写出店价")
	ok(Rw.scaled_price(run, 8) == roundi(float(base) * 1.6), "本层商店加价")
	Run.next_floor(run)
	ok(not run.has("shop_tax") and Rw.scaled_price(run, 8) == base, "下一层店价恢复")

func t_tab_pay() -> void:
	var run := fresh()
	elite_map(run)
	strip(run)
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "shop_tab")
	var i := idx(plan, "结清")
	ok(int(plan[i].ops.gold) == -15 and bool(plan[i].dry), "付钱烤干")
	ok(not plan[i].has("scout"), "结清不探弱点不加价")
	var shown := line(run, i)
	ok(shown.contains("金币-15") and shown.contains("烤干"), "按钮写金和烤干 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 - 15 and bool(run.mark.get("dry", false)), "扣钱,记下烤干")
	ok(not run.has("shop_tax"), "不加价")
	ok(C.armor(db, run.party[0], "torso") == 4, "结清不伤甲")
	var s := grid()
	s.tiles[3][3].type = "mud"
	s.tiles[3][4].type = "puddle"
	RB.apply_mark(run, s, db)
	ok(str(s.tiles[3][3].type) == "dirt" and str(s.tiles[3][4].type) == "floor", "泥烤干成土,水洼成地")
	var poor := fresh()
	poor.gold = 5
	elite_map(poor)
	var pp := open(poor, "shop_tab")
	ok(pp[idx(pp, "结清")].off and not pp[idx(pp, "赊账")].off, "钱不够不能结清,赊账仍可")
