## event-tradeoff-7:里层钉营 / 雷桩废墟 / 蛋保管龛 / 买绽路口。每个选项都有可见代价。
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

const NEW := ["inner_camp", "rod_ruin", "egg_shrine", "linger_toll"]
const NAMES := ["t_version_and_copy", "t_inner_nail", "t_inner_fire", "t_rods_wet", "t_rods_dent", "t_egg_keep", "t_egg_drop", "t_buy_linger", "t_refuse_rods"]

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
	ok(db.events.inner_camp.name == "里层钉营" and db.events.rod_ruin.name == "雷桩废墟", "营和废墟")
	ok(db.events.egg_shrine.name == "蛋保管龛" and db.events.linger_toll.name == "买绽路口", "龛和路口")

func t_inner_nail() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["leather", "plate"]
	var plan := open(run, "inner_camp")
	var i := idx(plan, "钉里层")
	ok(plan[i].dent.equip == "leather" and str(plan[i].inner_outer) == "plate" and plan[i].expose[0] == "hero", "钉的是里层皮甲,外层板甲,本人破绽")
	ok(not plan[i].off, "有里层就能钉")
	var shown := line(run, i)
	ok(shown.contains("里层皮甲") and shown.contains("板甲") and shown.contains("还在挡") and shown.contains("破绽"), "按钮写里层和外层 " + shown)
	ok(not shown.contains("脱落"), "钉里层不撬外层")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].dented.has("leather") and not run.party[0].dented.has("plate") and not run.party[0].broken.has("leather"), "里层凹了,外层完好")
	ok(C.armor(db, run.party[0], "torso") == 6 and C.armor(db, run.party[0], "arm") == 3, "外层加里层仍然护身")
	ok(int(res.get("linger", 0)) == 0 and run.mark.expose[0] == "hero", "记下破绽,没有延长")
	ok(str(D.result(run, res)).contains("里层皮甲") and str(D.result(run, res)).contains("板甲"), "结果页写里层还在外层下面")
	var bare := fresh()
	strip(bare)
	bare.party[0].equip = ["plate"]
	var pb := open(bare, "inner_camp")
	ok(pb[idx(pb, "钉里层")].off and not pb[idx(pb, "留火")].off, "没有里层不能钉,留火仍可走")
	ok(line(bare, idx(pb, "钉里层")).contains("没有可钉的里层"), "按钮写没有里层")
	ok(not pb[idx(pb, "钉里层")].has("expose"), "钉不成就不破绽")
	var mate := fresh()
	strip(mate)
	mate.party[1].equip = ["leather", "plate"]
	var pm := open(mate, "inner_camp")
	var j := idx(pm, "钉里层")
	ok(pm[j].dent.uid == mate.party[1].id and pm[j].expose[0] == mate.party[1].id, "里层在同伴身上,破绽也打在他身上")
	ok(line(mate, j).contains(mate.party[1].name), "按钮写同伴的名字")

func t_inner_fire() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["leather", "plate"]
	var plan := open(run, "inner_camp")
	var i := idx(plan, "留火")
	ok(plan[i].expose[0] == "hero" and int(plan[i].fire) == 3 and not plan[i].has("dent"), "留火只破绽并留火,不钉甲")
	var shown := line(run, i)
	ok(shown.contains("破绽") and shown.contains("火焰地板"), "按钮写破绽和火 " + shown)
	ok(not shown.contains("里层") and not shown.contains("避雷针"), "留火不写钉层和桩")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(not run.party[0].dented.has("leather") and not run.party[0].dented.has("plate"), "两层都没凹")
	ok(C.armor(db, run.party[0], "torso") == 6, "留火不掉护甲")
	ok(int(res.fire) == 3 and run.mark.expose[0] == "hero", "记下火和破绽")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_fire(s) == 3 and count_type(s, "ice") == 0 and rod_cells(s).is_empty(), "前方 3 格火,没有冰和桩")

func t_rods_wet() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "rod_ruin")
	var i := idx(plan, "立桩")
	ok(int(plan[i].rods) == 4 and plan[i].wet.size() == 1 and plan[i].wet[0] == "hero", "4 个桩,只湿领队")
	ok(not plan[i].has("expose") and not plan[i].has("dent"), "立桩不破绽也不凹甲")
	var shown := line(run, i)
	ok(shown.contains("避雷针") and shown.contains("湿身"), "按钮写桩和湿 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(int(res.rods) == 4 and int(run.mark.rods) == 4 and run.mark.wet[0] == "hero", "记下桩和湿身")
	ok(not run.party[0].dented.has("plate") and C.armor(db, run.party[0], "torso") == 4, "甲还在挡")
	ok(str(D.result(run, res)).contains("避雷针") and str(D.result(run, res)).contains("湿身"), "结果页写桩和湿")
	var s := grid()
	RB.apply_mark(run, s, db)
	var cells := rod_cells(s)
	ok(cells.size() == 4, "前方 4 个避雷针")
	ok(cells[1] == cells[0] + Vector2i(1, 0) and cells[3] == cells[0] + Vector2i(3, 0), "连成一排")
	var stand := {"id": "foe", "race": "human", "equip": [], "broken": {}, "pos": cells[3], "st": {}, "hp": 20, "team": "enemy", "disabled": {}}
	s.units = [stand]
	ok("conductive" in C.tags(s, db, stand), "站在避雷针上导电")
	ok(stand in Fx.conducted(s, db, cells[0]), "雷从第一根桩导到末端")
	var fight := battle(fresh_marked())
	var hero = unit(fight, "hero")
	ok(C.has(fight, hero, "wet") and not C.has(fight, hero, "exposed"), "领队进场湿身,没有破绽")
	ok(rod_cells(fight).size() >= 1, "战场上立了避雷针")

func fresh_marked() -> Dictionary:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	open(run, "rod_ruin")
	Rw.choose_event(run, idx(run.pending.plan, "立桩"))
	return run

func t_rods_dent() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	run.party[1].equip = ["leather"]
	var plan := open(run, "rod_ruin")
	var i := idx(plan, "拆桩")
	ok(plan[i].dent.equip == "plate" and plan[i].expose[0] == "hero" and not plan[i].has("rods"), "拆桩凹最重的板甲,本人破绽,不立桩")
	var shown := line(run, i)
	ok(shown.contains("板甲") and shown.contains("受损") and shown.contains("破绽"), "按钮写凹甲和破绽 " + shown)
	ok(not shown.contains("避雷针"), "拆桩不写桩")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].dented.has("plate") and not run.party[0].broken.has("plate"), "甲凹了,没有脱落")
	ok(C.armor(db, run.party[0], "torso") == 4 and C.armor(db, run.party[0], "arm") == 3, "凹甲仍然护身")
	ok(not run.party[1].dented.has("leather"), "轻甲没凹")
	ok(int(res.get("rods", 0)) == 0 and run.mark.expose[0] == "hero", "没有避雷针,有破绽")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(rod_cells(s).is_empty() and count_fire(s) == 0 and count_type(s, "ice") == 0, "拆桩不改地形")
	var bare := fresh()
	strip(bare)
	var pb := open(bare, "rod_ruin")
	ok(pb[idx(pb, "拆桩")].off and not pb[idx(pb, "立桩")].off, "没有完好甲不能拆,立桩仍可走")
	ok(line(bare, idx(pb, "拆桩")).contains("没有可献的完好装备"), "按钮写没有可凹的甲")
	ok(not pb[idx(pb, "拆桩")].has("expose"), "凹不成就不破绽")

func t_egg_keep() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "egg_shrine")
	var i := idx(plan, "抱蛋")
	ok(plan[i].keep == "hero" and str(plan[i].egg.tpl) == "brigand_juv" and plan[i].expose[0] == "hero", "甲最厚的人领蛋并破绽")
	var shown := line(run, i)
	ok(shown.contains("保管蛋") and shown.contains("小无赖") and shown.contains("破绽"), "按钮写抱蛋和破绽 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].egg.tpl == "brigand_juv" and int(run.party[0].egg.floor) == int(run.floor), "领到这层的蛋")
	ok(run.party[1].egg == null, "同伴没抢到蛋")
	ok(C.armor(db, run.party[0], "torso") == 4 and C.armor(db, run.party[0], "arm") == 3, "抱蛋不拆甲")
	ok(str(D.result(run, res)).contains("保管蛋") and str(D.result(run, res)).contains("破绽"), "结果页写抱蛋和破绽")
	var fight := battle(run)
	var hero = unit(fight, "hero")
	ok(hero.egg.tpl == "brigand_juv" and C.has(fight, hero, "exposed"), "进场持蛋并且破绽")
	ok(C.armor(db, hero, "torso") == 4, "破绽时甲还在挡")
	var moved := fresh()
	strip(moved)
	moved.party[0].equip = ["iron"]
	moved.party[1].equip = ["leather"]
	moved.party[1].egg = {"tpl": "golem_juv", "floor": 0}
	var pm := open(moved, "egg_shrine")
	var j := idx(pm, "抱蛋")
	ok(pm[j].keep == "hero" and str(pm[j].egg_from) == moved.party[1].id and str(pm[j].egg.tpl) == "golem_juv", "蛋交给甲更厚的人")
	ok(line(moved, j).contains("接过") and line(moved, j).contains(moved.party[1].name), "按钮写从同伴接过")
	Rw.choose_event(moved, j)
	ok(moved.party[1].egg == null and moved.party[0].egg.tpl == "golem_juv", "蛋换了保管者")
	ok(C.armor(db, moved.party[0], "leg") == 2, "铁甲还护着脚")

func t_egg_drop() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	run.party[1].egg = {"tpl": "brigand_juv", "floor": 0}
	var plan := open(run, "egg_shrine")
	var i := idx(plan, "弃蛋")
	ok(plan[i].drop_egg.uid == run.party[1].id and int(plan[i].rods) == 2 and plan[i].wet[0] == "hero", "丢掉同伴的蛋,领队湿,2 个桩")
	ok(not plan[i].has("expose"), "弃蛋不破绽")
	var shown := line(run, i)
	ok(shown.contains("丢掉") and shown.contains("小无赖") and shown.contains("湿身") and shown.contains("避雷针"), "按钮写丢蛋、湿和桩 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[1].egg == null and int(res.rods) == 2, "蛋没了,记下桩")
	ok(C.armor(db, run.party[0], "torso") == 4, "弃蛋不掉甲")
	ok(str(D.result(run, res)).contains("丢掉") and str(D.result(run, res)).contains("避雷针"), "结果页写丢蛋和桩")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(rod_cells(s).size() == 2, "前方 2 个避雷针")
	var none := fresh()
	strip(none)
	var pn := open(none, "egg_shrine")
	var k := idx(pn, "弃蛋")
	ok(not pn[k].off and pn[k].get("egg_none", false), "没有蛋也能弃,代价还在")
	ok(line(none, k).contains("没有蛋可丢") and line(none, k).contains("湿身") and line(none, k).contains("避雷针"), "按钮写没有蛋,但仍湿、仍立桩")

func t_buy_linger() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "linger_toll")
	var i := idx(plan, "买延长")
	ok(int(plan[i].ops.gold) == -15 and int(plan[i].linger) == 2 and int(plan[i].ice) == 2 and plan[i].expose[0] == "hero", "付钱换破绽多留 2 回合,并结冰")
	var shown := line(run, i)
	ok(shown.contains("金币-15") and shown.contains("多留2回合") and shown.contains("冰"), "按钮写金币、延长和冰 " + shown)
	ok(not shown.contains("避雷针"), "买延长不写桩")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.gold == 25 and int(res.linger) == 2 and int(run.mark.linger.hero) == 2, "金币 40→25,破绽多留")
	ok(not run.party[0].dented.has("plate") and C.armor(db, run.party[0], "torso") == 4, "付钱不凹甲")
	ok(str(D.result(run, res)).contains("金币") and str(D.result(run, res)).contains("多留2回合") and str(D.result(run, res)).contains("冰"), "结果页写金币、延长和冰")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "ice") == 2 and rod_cells(s).is_empty() and count_fire(s) == 0, "前方 2 格冰")
	var long := fresh()
	strip(long)
	long.party[0].equip = ["plate"]
	open(long, "linger_toll")
	Rw.choose_event(long, idx(long.pending.plan, "买延长"))
	var fight := battle(long)
	var hero = unit(fight, "hero")
	var short := fresh()
	strip(short)
	short.party[0].equip = ["plate"]
	open(short, "ice_stake")
	Rw.choose_event(short, idx(short.pending.plan, "躺上去"))
	var base := battle(short)
	ok(C.has(fight, hero, "exposed") and C.armor(db, hero, "torso") == 4, "进场破绽,甲仍然挡着")
	ok(int(hero.st.exposed) == int(unit(base, "hero").st.exposed) + 2, "比普通开局破绽多留 2 回合")
	var poor := fresh()
	poor.gold = 10
	var pp := open(poor, "linger_toll")
	ok(pp[idx(pp, "买延长")].off and not pp[idx(pp, "拒买")].off, "金币不够不能买,拒买仍可走")
	ok(line(poor, idx(pp, "买延长")).contains("金币不足"), "按钮写金币不足")

func t_refuse_rods() -> void:
	var run := fresh()
	strip(run)
	crown(run)
	run.party[0].equip = ["iron"]
	var mv0 := C.stat(db, run.party[0], "move")
	var plan := open(run, "linger_toll")
	var i := idx(plan, "拒买")
	ok(plan[i].disable.uid == "hero" and plan[i].disable.part == "leg" and int(plan[i].rods) == 3, "拒买打在血最多的人,脚残,3 个桩")
	ok(not plan[i].has("expose"), "拒买不破绽")
	var shown := line(run, i)
	ok(shown.contains("转生者") and shown.contains("脚残疾") and shown.contains("避雷针"), "按钮写脚残和桩 " + shown)
	ok(not shown.contains("金币"), "拒买不扣金")
	Rw.choose_event(run, i)
	ok(run.party[0].disabled.has("leg") and C.stat(db, run.party[0], "move") == mv0 - 1, "脚残,移动-1")
	ok(C.armor(db, run.party[0], "leg") == 2 and C.armor(db, run.party[0], "torso") == 4, "残了的脚仍被铁甲挡住")
	ok(run.gold == 40, "金币没动")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(rod_cells(s).size() == 3 and count_type(s, "ice") == 0, "前方 3 个避雷针,没有冰")
	var full := fresh()
	for u in full.party:
		u.disabled = {"leg": true}
	var blocked := open(full, "linger_toll")
	ok(blocked[idx(blocked, "拒买")].off and not blocked[idx(blocked, "买延长")].off, "脚都残了不能拒,买延长仍可走")
	ok(line(full, idx(blocked, "拒买")).contains("没有能残的脚"), "按钮写没有能残的脚")
