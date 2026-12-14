## event-tradeoff-pack:锈湖祭坛 / 焦土商队 / 弃甲道人 / 冻泉。每个事件至少一条选项真结算。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Db = preload("res://core/db.gd")
const C = preload("res://core/combat.gd")
const Board = preload("res://core/board.gd")
const Ev = preload("res://core/events.gd")
const Rw = preload("res://core/rewards.gd")
const RB = preload("res://core/run_battle.gd")
const Run = preload("res://core/run.gd")
const D = preload("res://view/desc.gd")
const Sc = preload("res://view/screens.gd")

const NAMES := ["t_version", "t_rust_dent", "t_rust_wet", "t_scorch_dry", "t_scorch_fire", "t_monk_shed", "t_monk_pay", "t_spring_wade", "t_spring_pay", "t_spring_cripple"]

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

func U(s, id):
	return Rules.unit(s, id)

func A(spec: Array) -> Dictionary:
	return t.arena(spec)

func _strip(r: Dictionary) -> void:
	for u in r.party:
		u.equip = []
		u.broken = {}
		u.dented = {}
		u.disabled = {}

func _event(r: Dictionary, id: String) -> void:
	r.pending = {"id": id, "plan": Ev.plan(r, id)}
	r.phase = "event"

func _grid() -> Dictionary:
	var tiles := []
	for y in 8:
		var row := []
		for x in 8:
			row.append({"type": "floor", "st": {}})
		tiles.append(row)
	return {"round": 1, "w": 8, "h": 8, "tiles": tiles, "units": []}

func _battle(r: Dictionary) -> Dictionary:
	return RB.build(r, {"id": 3, "type": "battle", "row": 1})

func _player(s: Dictionary, id: String):
	for u in s.units:
		if u.id == id and u.team == "player":
			return u
	return null

func t_version() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	for id in ["rust_altar", "scorch_wagon", "shed_monk", "frost_spring"]:
		ok(db.events.has(id), "有事件 %s" % id)
		ok(db.events[id].choices.size() >= 2 and db.events[id].choices.size() <= 3, "%s 是 2～3 个选项" % id)

func t_rust_dent() -> void:
	var r := Run.new_run("hero", "normal", 5)
	_strip(r)
	r.party[0].equip = ["leather"]
	_event(r, "rust_altar")
	var p: Dictionary = r.pending.plan[0]
	ok(p.dent.uid == "hero" and p.dent.equip == "leather" and p.relics.size() == 1, "献甲:选前写明皮甲和遗物")
	var line: String = D.plan(r, p)
	ok("皮甲" in line and "受损" in line and "遗物" in line, "选项文案写出耐久和遗物 %s" % line)
	ok("献甲耐久" in str(Sc.event(r)), "事件界面用现成选项")
	var promised: String = p.relics[0]
	var res: Dictionary = Rw.choose_event(r, 0)
	ok(r.party[0].dented.has("leather") and not r.party[0].broken.has("leather"), "皮甲只凹,没碎")
	ok(C.armor(db, r.party[0], "torso") == 2, "凹了还能挡")
	ok(promised in r.relics and res.relics[0] == promised, "换到的就是预告的遗物")
	ok("受损" in D.result(r, res), "结果页写受损")
	_strip(r)
	_event(r, "rust_altar")
	ok(r.pending.plan[0].off and not Rw.can_choose(r, 0) and Rw.choose_event(r, 0).is_empty(), "没有完好装备不能献")

func t_rust_wet() -> void:
	var r := Run.new_run("hero", "normal", 5)
	r.gold = 10
	_event(r, "rust_altar")
	var p: Dictionary = r.pending.plan[1]
	ok(p.wet == ["hero"] and not p.off, "浸湿打在领队身上")
	ok(p.relics.has("ash_ring"), "计划给灰烬戒")
	ok("下场湿身" in D.plan(r, p), "文案写湿身")
	var res: Dictionary = Rw.choose_event(r, 1)
	ok(r.gold == 10 and r.relics.has("ash_ring") and r.mark.wet == ["hero"], "浸湿取锈符,金币不动,印记留下")
	var s: Dictionary = _battle(r)
	var hero = _player(s, "hero")
	ok(hero != null and C.has(s, hero, "wet") and "wet" in C.tags(s, db, hero), "下一战领队开局湿身")
	ok(not r.has("mark"), "上场之后印记消耗")
	ok(not r.party[0].st.has("wet"), "湿身不写回队伍")

func t_scorch_dry() -> void:
	var r := Run.new_run("hero", "normal", 5)
	r.gold = 40
	_event(r, "scorch_wagon")
	ok("烤干" in D.plan(r, r.pending.plan[0]), "文案写烤干")
	var res: Dictionary = Rw.choose_event(r, 0)
	ok(r.gold == 24 and res.dry and r.mark.dry, "付 16 金,记下烤干")
	var s := _grid()
	s.tiles[3][1].type = "mud"
	s.tiles[4][2].type = "puddle"
	s.tiles[2][0].type = "grass"
	s.tiles[7][4].type = "mud"
	ok(Board.cost(s, db, Vector2i(1, 3)) == 2, "泥原先耗 2")
	RB.apply_mark(r, s, db)
	ok(s.tiles[3][1].type == "dirt" and Board.cost(s, db, Vector2i(1, 3)) == 1, "前方泥烤成土,移动恢复")
	ok(s.tiles[4][2].type == "floor" and not "wet" in Board.tile_tags(s, db, Vector2i(2, 4)), "前方水洼烤干")
	ok(s.tiles[2][0].type == "grass", "草不烤")
	ok(s.tiles[7][4].type == "mud" and Board.cost(s, db, Vector2i(4, 7)) == 2, "出生区的泥不动")
	ok(not r.has("mark"), "烤干用完就清")
	r.gold = 5
	_event(r, "scorch_wagon")
	ok(r.pending.plan[0].off and not r.pending.plan[1].off, "钱不够不能烤,拒绝仍可选")

func t_scorch_fire() -> void:
	var r := Run.new_run("hero", "normal", 5)
	var g0: int = r.gold
	_event(r, "scorch_wagon")
	ok("火焰地板" in D.plan(r, r.pending.plan[1]), "文案写火焰地板")
	var res: Dictionary = Rw.choose_event(r, 1)
	ok(r.gold == g0 and int(res.fire) == 4 and int(r.mark.fire) == 4, "拒绝不给钱,留下 4 格火")
	var s := _grid()
	s.tiles[2][0].type = "puddle"
	RB.apply_mark(r, s, db)
	var lit: Array = []
	for y in 8:
		for x in 8:
			if int(s.tiles[y][x].st.get("fire", 0)) >= s.round:
				lit.append(Vector2i(x, y))
	ok(lit.size() == 4, "前方铺了 4 格火 %s" % [str(lit)])
	ok(not Vector2i(0, 2) in lit, "水洼不留火")
	ok(s.tiles[7][0].st.is_empty() and s.tiles[0][0].st.is_empty(), "出生区不铺火")
	ok("fire" in Board.tile_tags(s, db, lit[0]), "火焰地板进地块标签")
	var battle: Dictionary = A([["hero", lit[0]]])
	Board.tile(battle, lit[0]).st["fire"] = s.tiles[lit[0].y][lit[0].x].st.fire
	var hp0: int = U(battle, "hero").hp
	C.enter_cell(battle, db, [], U(battle, "hero"))
	ok(U(battle, "hero").hp < hp0, "站上留下的火焰地板会掉血")

func t_monk_shed() -> void:
	var r := Run.new_run("hero", "normal", 5)
	_strip(r)
	r.party[0].equip = ["leather"]
	_event(r, "shed_monk")
	var p: Dictionary = r.pending.plan[0]
	ok(p.shed.equip == "leather" and "torso" in p.bare and p.expose == ["hero"], "卸甲前就写明皮甲、躯干裸露、破绽")
	ok(int(p.temp.power) == 2 and int(p.temp.skill) == 1, "临时力量+2 技巧+1")
	var line: String = D.plan(r, p)
	ok("裸露" in line and "破绽" in line and "力量" in line, "文案写破绽和力量 %s" % line)
	var pow0: int = C.stat(db, r.party[0], "power")
	var sk0: int = C.stat(db, r.party[0], "skill")
	Rw.choose_event(r, 0)
	ok(r.party[0].broken.has("leather") and C.armor(db, r.party[0], "torso") == 0, "皮甲破损,躯干不再有甲")
	ok("torso" in C.bare_parts(db, r.party[0]), "躯干变成可瞄准的裸露位")
	ok(int(r.party[0].bonus.get("power", 0)) == 0, "临时属性不写在队伍上")
	var s: Dictionary = _battle(r)
	var hero = _player(s, "hero")
	ok(C.has(s, hero, "exposed") and "torso" in C.aim_parts(s, db, hero), "下一战开局破绽,躯干能被瞄准")
	ok(C.stat(db, hero, "power", s) == pow0 + 2 and C.stat(db, hero, "skill", s) == sk0 + 1, "这一战力量+2 技巧+1")
	ok(C.stat(db, r.party[0], "power") == pow0 and C.stat(db, r.party[0], "skill") == sk0, "队伍本身不加永久属性")
	ok(not r.has("mark"), "破绽和临时属性用掉")
	var s2: Dictionary = _battle(r)
	var hero2 = _player(s2, "hero")
	ok(not C.has(s2, hero2, "exposed") and C.stat(db, hero2, "power", s2) == pow0, "再下一战不再破绽,力量回去")
	ok(r.party[0].broken.has("leather"), "甲还是破的")
	Rw.camp(r, "repair")
	ok(not r.party[0].broken.has("leather") and r.party[0].dented.has("leather") and C.armor(db, r.party[0], "torso") == 2, "营地能修回,凹痕还在")
	_strip(r)
	_event(r, "shed_monk")
	ok(r.pending.plan[0].off and Rw.choose_event(r, 0).is_empty() and not r.pending.plan[2].off, "没有甲不能卸,拒绝仍可选")

func t_monk_pay() -> void:
	var r := Run.new_run("hero", "normal", 5)
	_strip(r)
	r.party[0].equip = ["leather"]
	r.gold = 20
	_event(r, "shed_monk")
	var sk0: int = C.stat(db, r.party[0], "skill")
	Rw.choose_event(r, 1)
	ok(r.gold == 8 and not r.party[0].broken.has("leather") and C.armor(db, r.party[0], "torso") == 2, "付钱不卸甲")
	ok(int(r.mark.temp["hero"].skill) == 1 and int(r.mark.temp["hero"].power) == 0 and r.mark.expose.is_empty(), "只换下一战技巧")
	var s: Dictionary = _battle(r)
	var hero = _player(s, "hero")
	ok(C.stat(db, hero, "skill", s) == sk0 + 1 and not C.has(s, hero, "exposed"), "技巧+1,没有破绽")
	r.gold = 0
	_event(r, "shed_monk")
	ok(r.pending.plan[1].off, "钱不够不能买技巧")

func t_spring_wade() -> void:
	var r := Run.new_run("hero", "normal", 5)
	_event(r, "frost_spring")
	var living: Array = r.party.filter(func(u): return u.hp > 0).map(func(u): return u.id)
	ok(r.pending.plan[0].wet == living and int(r.pending.plan[0].ice) == 4, "全队湿,并预告 4 格冰")
	ok("湿身" in D.plan(r, r.pending.plan[0]) and "冰" in D.plan(r, r.pending.plan[0]), "文案写湿和冰")
	Rw.choose_event(r, 0)
	ok(r.mark.wet == living and int(r.mark.ice) == 4, "印记记下湿和冰")
	var grid := _grid()
	grid.tiles[2][0].type = "mud"
	RB.apply_mark(r, grid, db)
	var ice: Array = []
	for y in 8:
		for x in 8:
			if grid.tiles[y][x].type == "ice":
				ice.append(Vector2i(x, y))
	ok(ice.size() == 4 and not Vector2i(0, 2) in ice, "前方 4 格冰,泥不改成冰 %s" % [str(ice)])
	ok("slippery" in Board.tile_tags(grid, db, ice[0]), "冰面带滑")
	ok(grid.tiles[7][1].type == "floor" and grid.tiles[0][1].type == "floor", "出生区不铺冰")
	ok(r.mark.wet == living and int(r.mark.ice) == 0, "冰用掉,没上场的湿还留着")
	var early: Dictionary = _battle(r)
	ok(C.has(early, _player(early, "hero"), "wet"), "这一战领队湿身")
	ok("hero" not in r.mark.wet and r.mark.wet.size() == living.size() - 1, "没上场的人湿身留到他上场")
	preload("res://core/pace.gd").open_all(r)
	var full: Dictionary = _battle(r)
	for id in living:
		if id == "hero":
			continue
		ok(C.has(full, _player(full, id), "wet"), "%s 上场时补上湿身" % id)
	ok(not r.has("mark"), "全员上过场后印记清空")

func t_spring_pay() -> void:
	var r := Run.new_run("hero", "normal", 5)
	r.gold = 20
	for u in r.party:
		u.hp = maxi(1, int(u.max_hp) / 2)
	var before := {}
	for u in r.party:
		before[u.id] = u.hp
	_event(r, "frost_spring")
	ok(r.pending.plan[1].off == false, "20 金够付清水")
	var res: Dictionary = Rw.choose_event(r, 1)
	ok(r.gold == 8 and not r.has("mark"), "付 12 金,不湿也不铺冰")
	var healed := false
	for u in r.party:
		if u.hp > int(before[u.id]):
			healed = true
	ok(healed and not res.hp.is_empty(), "清水按比例回血 %s" % res.hp)
	r.gold = 3
	_event(r, "frost_spring")
	ok(r.pending.plan[1].off and not r.pending.plan[0].off, "钱不够只能下水或让伤员喝")

func t_spring_cripple() -> void:
	var r := Run.new_run("hero", "normal", 5)
	var hurt = r.party[0]
	hurt.hp = 3
	for i in range(1, r.party.size()):
		r.party[i].hp = r.party[i].max_hp
	var move0: int = C.stat(db, hurt, "move")
	_event(r, "frost_spring")
	var p: Dictionary = r.pending.plan[2]
	ok(p.low == hurt.id and p.disable.part == "leg" and p.disable.uid == hurt.id, "独饮打在血最少的人,脚残疾")
	ok("残疾" in D.plan(r, p), "文案写残疾")
	var res: Dictionary = Rw.choose_event(r, 2)
	ok(hurt.hp == 11 and res.hp[hurt.id] == [3, 11], "回 8 点血")
	ok(hurt.disabled.has("leg") and C.stat(db, hurt, "move") == move0 - 1, "脚残疾,移动 -1")
	var others_ok := true
	for i in range(1, r.party.size()):
		if r.party[i].disabled.has("leg"):
			others_ok = false
	ok(others_ok and not r.has("mark"), "不连累别人,也不改地形")
	Rw.camp(r, "mend")
	ok(hurt.disabled.is_empty() and C.stat(db, hurt, "move") == move0, "营地疗伤去掉残疾")
