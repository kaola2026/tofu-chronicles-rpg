extends SceneTree
const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Rules = preload("res://core/rules.gd")
const Store = preload("res://rpg/store.gd")
const Zones = preload("res://rpg/zones.gd")
const Scenery = preload("res://rpg/scenery.gd")
const Chapters = preload("res://rpg/chapters.gd")
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1
func foe_ids(units: Array) -> int:
	var n := 0
	for stage in 7:
		for u in units:
			if u.id == "world_foe_%d" % stage:
				n += 1
	return n
func walk(s: Dictionary, p: Dictionary, path: Array) -> Dictionary:
	return Session.apply(s, p, {"type": "move", "id": "hero", "path": path})
func _init() -> void:
	var raw := FileAccess.get_file_as_string("res://tests/fixtures/v4_exact_profile.json")
	var old: Dictionary = JSON.parse_string(raw)
	var wetland: Dictionary = Session.decode(old.continuum)
	Chapters.open(wetland, 2)
	wetland.erase("zone")
	wetland.erase("atlas")
	check(not wetland.has("zone") and not wetland.has("atlas") and Session.valid(wetland) and Zones.current(wetland) == Zones.OVERWORLD, "旧连续快照缺 zone/atlas 仍有效并当作地上")
	check(Growth.validate(old) and old.schema == 4, "既有 schema4 档案仍通过 Growth.validate")
	check(wetland.get("scenery", "") == Scenery.ID and Zones.gate_at(wetland, Vector2i(4, 9)) != null, "已有湿地精确保留门")
	var raw_old := FileAccess.get_file_as_string("res://tests/fixtures/v3_exact_profile.json")
	var pre: Dictionary = JSON.parse_string(raw_old)
	var legacy: Dictionary = Session.decode(pre.continuum)
	Chapters.open(legacy, 2)
	legacy.erase("zone")
	legacy.erase("atlas")
	check(Session.valid(legacy) and Growth.validate(pre) and not legacy.has("scenery") and Zones.gate_at(legacy, Vector2i(4, 9)) == null, "没有 settlement-wetland-v1 的旧图没有门")
	var still := Growth.fresh()
	var play: Dictionary = Session.decode(still.continuum)
	Chapters.open(play, 2)
	play.erase("zone")
	play.erase("atlas")
	check(Session.valid(play) and Zones.current(play) == "overworld", "去掉新区段字段的新图仍按地上可玩")
	check(walk(play, still, [Vector2i(3, 3)]).ok and Rules.unit(play, "hero").pos == Vector2i(3, 3) and Zones.current(play) == "overworld", "缺字段的地上世界仍可移动")

	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Chapters.open(s, 2)
	check(s.zone == "overworld" and s.atlas.is_empty() and s.scenery == Scenery.ID and Session.valid(s), "新建档案带地上区段")
	check(s.tiles[9][4].type == "dirt" and not load("res://core/board.gd").solid(s, load("res://core/db.gd").get_data(), Vector2i(4, 9)), "旧水房门阶(4,9)可行走")
	Rules.unit(s, "hero").pos = Vector2i(4, 10)
	var entered := walk(s, p, [Vector2i(4, 9)])
	check(entered.ok, "探索踏上门口立即旅行")
	check(Zones.current(s) == Zones.RIFT and s.w == 12 and s.h == 10, "进入后区段与目录尺寸一致")
	check(Rules.unit(s, "hero").pos == Vector2i(6, 4), "英雄出现在指定入口格而非回程门")
	check(s.atlas.has("overworld") and s.atlas.overworld.w == 20 and s.atlas.overworld.h == 16, "地上棋盘停在 atlas")
	check(foe_ids(s.atlas.overworld.units) == 7 and foe_ids(s.units) == 0, "七名世界敌人随地上停放，不在裂隙现场")
	check(entered.ev.any(func(e): return str(e.get("s", "")) == "进入异空间：旧水房裂隙"), "旅行带进入异空间日志")
	check(Session.valid(s) and not "hero" in s.atlas.overworld.units.map(func(u): return u.id), "裂隙快照有效且本体不在停放名单")
	p.continuum = Session.encode(s)
	check(p.continuum.length() < 2000000 and Growth.validate(p), "编码未超过 2MB 且 schema4 仍有效")

	var wall := Vector2i(7, 5)
	check(s.tiles[wall.y][wall.x].type == "wall", "裂隙内有可破坏土墙")
	Rules.unit(s, "hero").pos = Vector2i(7, 4)
	Rules.unit(s, "hero").spent_move = 0
	Rules.unit(s, "hero").moved = false
	Rules.unit(s, "hero").acted = false
	check(Session.apply(s, p, {"type": "skill", "id": "hero", "skill": "strike", "target": wall}).ok, "裂隙内重击拆墙")
	check(s.tiles[wall.y][wall.x].type != "wall", "墙上的破坏已发生")
	var broken: String = s.tiles[wall.y][wall.x].type
	Rules.unit(s, "hero").pos = Vector2i(2, 5)
	Rules.unit(s, "hero").acted = false
	Rules.unit(s, "hero").spent_move = 0
	Rules.unit(s, "hero").moved = false
	check(walk(s, p, [Vector2i(2, 6)]).ok and Zones.current(s) == "overworld", "从裂隙出口回到地上")
	check(Rules.unit(s, "hero").pos == Vector2i(4, 10), "离开落到邻接接近格而不是门格")
	check(s.atlas.has(Zones.RIFT) and s.atlas[Zones.RIFT].tiles[wall.y][wall.x].type == broken, "裂隙破坏停在 atlas")
	Rules.unit(s, "hero").spent_move = 0
	Rules.unit(s, "hero").moved = false
	check(walk(s, p, [Vector2i(4, 9)]).ok and Zones.current(s) == Zones.RIFT, "再次踏门进入同一裂隙")
	check(Rules.unit(s, "hero").pos == Vector2i(6, 4) and s.tiles[wall.y][wall.x].type == broken, "再进入时拆墙结果仍在")
	check(not s.atlas.has(Zones.RIFT), "当前区段不重复停在 atlas")

	Rules.unit(s, "hero").pos = Vector2i(2, 5)
	Rules.unit(s, "hero").spent_move = 0
	Rules.unit(s, "hero").moved = false
	Rules.unit(s, "hero").acted = false
	check(walk(s, p, [Vector2i(2, 6)]).ok and Zones.current(s) == "overworld", "再次回到地上")
	var house := Vector2i(1, 9)
	check(s.tiles[house.y][house.x].type == "wall", "驿舍旁有可拆土墙")
	Rules.unit(s, "hero").pos = Vector2i(2, 9)
	Rules.unit(s, "hero").spent_move = 0
	Rules.unit(s, "hero").moved = false
	Rules.unit(s, "hero").acted = false
	check(s.continuity.phase == "explore", "拆墙前仍在探索")
	check(Session.apply(s, p, {"type": "skill", "id": "hero", "skill": "strike", "target": house}).ok, "地上重击拆墙")
	check(s.tiles[house.y][house.x].type != "wall" and s.continuity.phase == "explore", "地上破坏已发生且未开战")
	var house_type: String = s.tiles[house.y][house.x].type
	Rules.unit(s, "hero").pos = Vector2i(4, 10)
	Rules.unit(s, "hero").spent_move = 0
	Rules.unit(s, "hero").moved = false
	Rules.unit(s, "hero").acted = false
	check(walk(s, p, [Vector2i(4, 9)]).ok and Zones.current(s) == Zones.RIFT, "改地后再进裂隙")
	Rules.unit(s, "hero").pos = Vector2i(2, 5)
	Rules.unit(s, "hero").spent_move = 0
	Rules.unit(s, "hero").moved = false
	var exited := walk(s, p, [Vector2i(2, 6)])
	check(exited.ok and Zones.current(s) == "overworld" and s.tiles[house.y][house.x].type == house_type, "离开后地上改动仍在")
	check(Rules.unit(s, "hero").pos == Vector2i(4, 10) and Zones.gate_at(s, Rules.unit(s, "hero").pos) == null, "落在接近格，不会自动再进")
	check(Session.valid(s) and foe_ids(s.units) == 7, "回到地上后世界敌人仍在现场")

	var battle := Growth.fresh()
	var fighting: Dictionary = Session.decode(battle.continuum)
	Chapters.open(fighting, 2)
	Rules.unit(fighting, "hero").pos = Vector2i(4, 9)
	Session.engage(fighting, "world_foe_0")
	Session.settle(fighting, battle)
	check(fighting.continuity.phase == "combat", "门上进入交战")
	var refused := Session.apply(fighting, battle, {"type": "travel"})
	check(not refused.ok and refused.get("why", "") != "" and Zones.current(fighting) == "overworld", "交战中显式旅行拒绝并说明原因")
	Rules.unit(fighting, "hero").spent_move = 0
	Rules.unit(fighting, "hero").moved = false
	var sidestep := walk(fighting, battle, [Vector2i(4, 10)])
	check(sidestep.ok and Zones.current(fighting) == "overworld" and Rules.unit(fighting, "hero").pos == Vector2i(4, 10), "交战中站在门上不会旅行")
	var downed := Growth.fresh()
	var fallen: Dictionary = Session.decode(downed.continuum)
	Chapters.open(fallen, 2)
	Rules.unit(fallen, "hero").pos = Vector2i(4, 9)
	Rules.unit(fallen, "hero").hp = 0
	Session.settle(fallen, downed)
	check(fallen.continuity.phase == "downed", "门上倒下")
	var no_rescue_travel := Session.apply(fallen, downed, {"type": "travel"})
	check(not no_rescue_travel.ok and no_rescue_travel.get("why", "") != "" and Zones.current(fallen) == "overworld", "倒下时旅行拒绝并说明原因")
	var camp := Growth.fresh()
	var rift: Dictionary = Session.decode(camp.continuum)
	Chapters.open(rift, 2)
	Rules.unit(rift, "hero").pos = Vector2i(4, 10)
	check(walk(rift, camp, [Vector2i(4, 9)]).ok and Zones.current(rift) == Zones.RIFT, "进裂隙准备救援")
	Rules.unit(rift, "hero").pos = Vector2i(2, 3)
	check(Session.rest(rift, camp) != "" and Zones.current(rift) == Zones.RIFT, "裂隙内假营地格不能休整")
	check(Session.rest_cells(rift).is_empty(), "裂隙内不标休整格")
	Rules.unit(rift, "hero").hp = 0
	Session.settle(rift, camp)
	check(rift.continuity.phase == "downed", "裂隙内倒下")
	check(Session.rescue(rift, camp) == "" and Zones.current(rift) == Zones.OVERWORLD, "救援送回地上世界")
	check(Rules.unit(rift, "hero").pos == Vector2i(2, 3), "救援落在地上营地")
	check(rift.atlas.has(Zones.RIFT) and foe_ids(rift.units) == 7, "裂隙停放且世界敌人回到现场")
	check(Rules.unit(rift, "hero").hp == Rules.unit(rift, "hero").max_hp and rift.continuity.phase == "explore", "救援恢复并回到探索")
	check(Session.valid(rift) and Growth.validate(camp), "救援后快照仍有效")

	var marks := Growth.fresh()
	var world: Dictionary = Session.decode(marks.continuum)
	Chapters.open(world, 2)
	var cells: Array = Session.rest_cells(world)
	check(Vector2i(2, 3) in cells and Vector2i(1, 3) in cells and Vector2i(2, 2) in cells, "默认近敌存活时，营地格与西/北邻可休整")
	check(not Vector2i(3, 3) in cells and not Vector2i(2, 4) in cells and not Vector2i(3, 4) in cells, "东/南邻与浅井营地名牌格默认不能休整")
	check(Session.restable(world, Vector2i(2, 3)) and not Session.restable(world, Vector2i(3, 4)), "站在营地格可休整，站在名牌格不行")
	Rules.unit(world, "world_foe_0").hp = 0
	Rules.unit(world, "world_foe_4").hp = 0
	var opened: Array = Session.rest_cells(world)
	check(Vector2i(3, 3) in opened and Vector2i(2, 4) in opened, "近敌倒下后东/南邻也可休整")

	p.continuum = Session.encode(s)
	check(Session.valid(s) and Growth.validate(p) and Store.save_profile(p) == OK and Store.load_profile().profile.continuum == p.continuum, "含 atlas 的快照可存取")
	print("RPG ZONES " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
