## dent-tell:分析镜 / 根须缚 / 火球灰 / 雷蒸洼。每个选项都有可见代价。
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

const NEW := ["radar_lens", "root_bind", "fire_ash", "volt_dry"]
const NAMES := ["t_version_and_copy", "t_radar_peek", "t_radar_cover", "t_root_bind", "t_root_cut", "t_ash_keep", "t_ash_douse", "t_volt_dry", "t_volt_skip"]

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
		u.poison = false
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
		if id == "radar_lens":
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
			# 雷蒸洼正文可写雷蒸发;湿标湿,按钮不因纯湿写电
			if id == "volt_dry":
				ok(str(db.events[id].text).contains("湿") and str(db.events[id].text).contains("湿仍标湿"), "雷蒸洼标湿")
				ok(str(db.events[id].text).contains("雷") and not str(ch.text).contains("电"), "正文写雷,按钮不写电")
			else:
				ok(not str(db.events[id].text).contains("电") and not str(ch.text).contains("电"), "不剧透电 " + id)
		if id == "radar_lens":
			ok(str(db.events[id].text).contains("雷达") or str(db.events[id].text).contains("破绽"), "分析镜写窥探")
	ok(db.events.radar_lens.name == "分析镜" and db.events.root_bind.name == "根须缚", "镜和根")
	ok(db.events.fire_ash.name == "火球灰" and db.events.volt_dry.name == "雷蒸洼", "灰和洼")

func t_radar_peek() -> void:
	var run := fresh()
	elite_map(run)
	var base := Rw.scaled_price(run, 8)
	var plan := open(run, "radar_lens")
	var i := idx(plan, "窥测")
	ok(plan[i].scout.kind == "精英" and plan[i].scout.fault == "头裸" and plan[i].scout.name == "无赖", "下一精英是头裸的无赖")
	ok(is_equal_approx(float(plan[i].ops.shop_mult), 1.2), "本层店价×1.2")
	var shown := line(run, i)
	ok(shown.contains("本层商店×1.2") and not shown.contains("头裸"), "按钮写加价,不泄露弱点 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(str(D.result(run, res)).contains("下一精英弱点:头裸(无赖)"), "结果页写出弱点")
	ok(str(D.result(run, res)).contains("本层商店×1.2"), "结果页写出店价")
	ok(Rw.scaled_price(run, 8) == roundi(float(base) * 1.2), "本层商店加价")
	Run.next_floor(run)
	ok(not run.has("shop_tax") and Rw.scaled_price(run, 8) == base, "下一层店价恢复")

func t_radar_cover() -> void:
	var run := fresh()
	elite_map(run)
	strip(run)
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "radar_lens")
	var i := idx(plan, "遮镜")
	ok(int(plan[i].ops.gold) == -8 and int(plan[i].mud) == 3, "付钱,3 格泥")
	ok(not plan[i].has("scout"), "遮镜不探弱点")
	var shown := line(run, i)
	ok(shown.contains("金币-8") and shown.contains("泥"), "按钮写金和泥 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 - 8 and int(run.mark.mud) == 3, "扣钱,记下泥")
	ok(not run.has("shop_tax"), "不加价")
	ok(C.armor(db, run.party[0], "torso") == 4, "遮镜不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 3, "前方泥")
	var poor := fresh()
	poor.gold = 5
	elite_map(poor)
	var pp := open(poor, "radar_lens")
	ok(pp[idx(pp, "遮镜")].off and not pp[idx(pp, "窥测")].off, "钱不够不能遮,窥测仍可")

func t_root_bind() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	for u in run.party:
		u.hp = maxi(int(u.hp), 8)
	var plan := open(run, "root_bind")
	var i := idx(plan, "缠根")
	ok(plan[i].has("poison") and int(plan[i].ops.walls) == 2, "全队中毒,土墙×2")
	ok(plan[i].poison.size() == run.party.size(), "毒名单覆盖全队")
	var shown := line(run, i)
	ok(shown.contains("中毒") and shown.contains("土墙"), "按钮写毒和土墙 " + shown)
	Rw.choose_event(run, i)
	ok(run.party.all(func(u): return bool(u.get("poison", false))), "全队中毒记下")
	ok(int(run.boon.get("walls", 0)) == 2, "记下土墙")
	ok(C.armor(db, run.party[0], "torso") == 4, "缠根不伤甲")
	var fight := battle(run)
	ok(fight.get("boon_walls", []).size() == 2, "开局两道土墙")
	ok(unit(fight, "hero").get("poison", false), "进场仍中毒")

func t_root_cut() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "root_bind")
	var i := idx(plan, "斩根")
	ok(int(plan[i].ops.gold) == 13 and int(plan[i].fire) == 3, "金币+13,3 格火")
	ok(not plan[i].has("poison") and int(plan[i].ops.get("walls", 0)) == 0, "斩根不中毒不立墙")
	var shown := line(run, i)
	ok(shown.contains("金币+13") and shown.contains("火焰"), "按钮写金和火 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 + 13 and int(run.mark.fire) == 3, "金币到账,记下火")
	ok(not run.party.any(func(u): return bool(u.get("poison", false))), "不中毒")
	ok(not run.has("boon"), "不立墙")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_fire(s) == 3, "前方火焰")

func t_ash_keep() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "fire_ash")
	var i := idx(plan, "留火球")
	ok(int(plan[i].fire) == 6 and plan[i].expose[0] == "hero", "6 格火,领队破绽")
	var shown := line(run, i)
	ok(shown.contains("火焰") and shown.contains("破绽"), "按钮写火和破绽 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.mark.fire) == 6 and run.mark.expose.has("hero"), "记下火和破绽")
	ok(C.armor(db, run.party[0], "torso") == 4, "留火球不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_fire(s) == 6, "前方 6 格火焰")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "exposed"), "进场破绽")

func t_ash_douse() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "fire_ash")
	var i := idx(plan, "熄火球")
	ok(int(plan[i].ops.gold) == 12 and int(plan[i].ice) == 2, "金币+12,2 格冰")
	ok(not plan[i].has("expose") and not plan[i].has("fire"), "熄火不破绽不放火")
	var shown := line(run, i)
	ok(shown.contains("金币+12") and shown.contains("冰"), "按钮写金和冰 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 + 12 and int(run.mark.ice) == 2, "金币到账,记下冰")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "ice") == 2 and count_fire(s) == 0, "前方冰,没有火")

func t_volt_dry() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "volt_dry")
	var i := idx(plan, "引雷干")
	ok(bool(plan[i].dry) and int(plan[i].rods) == 3, "烤干,3 个桩")
	ok(not plan[i].has("wet"), "引雷干不湿身")
	var shown := line(run, i)
	ok(shown.contains("烤干") and shown.contains("避雷针") and not shown.contains("电"), "按钮写烤干和桩,不写电 " + shown)
	Rw.choose_event(run, i)
	ok(bool(run.mark.get("dry", false)) and int(run.mark.rods) == 3, "记下烤干和桩")
	ok(C.armor(db, run.party[0], "torso") == 4, "引雷干不伤甲")
	var s := grid()
	s.tiles[3][3].type = "mud"
	s.tiles[3][4].type = "puddle"
	RB.apply_mark(run, s, db)
	ok(str(s.tiles[3][3].type) == "dirt" and str(s.tiles[3][4].type) == "floor", "泥烤干成土,水洼成地")
	ok(rod_cells(s).size() == 3, "前方 3 个避雷针")

func t_volt_skip() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "volt_dry")
	var i := idx(plan, "不引雷")
	ok(int(plan[i].ops.gold) == 11 and plan[i].wet[0] == "hero", "金币+11,领队湿")
	ok(not plan[i].has("dry") and not plan[i].has("rods"), "不引不烤干不立桩")
	var shown := line(run, i)
	ok(shown.contains("金币+11") and shown.contains("湿身") and not shown.contains("电"), "按钮写金和湿 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 + 11 and run.mark.wet[0] == "hero", "金币到账,记下湿")
	ok(not bool(run.mark.get("dry", false)), "不烤干")
	ok(C.armor(db, run.party[0], "torso") == 4, "不引雷不伤甲")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "wet"), "进场湿身")
