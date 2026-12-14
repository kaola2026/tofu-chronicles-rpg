extends SceneTree
const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Scenery = preload("res://rpg/scenery.gd")
const Store = preload("res://rpg/store.gd")
const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const Db = preload("res://core/db.gd")
const Chapters = preload("res://rpg/chapters.gd")
var failures := 0
func check(value: bool, text: String) -> void:
	if not value:
		printerr("FAIL " + text)
		failures += 1
func path(s: Dictionary, start: Vector2i, goal: Vector2i, safe: bool) -> Array:
	var queue := [start]
	var previous := {start: start}
	while not queue.is_empty():
		var at: Vector2i = queue.pop_front()
		if at == goal:
			var result := []
			while at != start:
				result.push_front(at)
				at = previous[at]
			return result
		for direction in Board.DIRS:
			var next: Vector2i = at + direction
			if previous.has(next) or not Board.inside(s, next) or Board.solid(s, Db.get_data(), next) or Board.unit_at(s, next) != null:
				continue
			if safe and s.units.any(func(u): return u.team == "enemy" and u.hp > 0 and Session.sees(s, u.pos, next)):
				continue
			previous[next] = at
			queue.append(next)
	return []
func _init() -> void:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Chapters.open(s, 2)
	check(s.scenery == Scenery.ID and Session.valid(s), "新建采用开放聚落湿地")
	var south := path(s, Session.HOME, Vector2i(11, 6), true)
	var north := path(s, Session.HOME, Vector2i(9, 2), false)
	print("ROUTES south=", south, " north=", north)
	check(not south.is_empty() and not north.is_empty(), "穿驿舍遮线的湿地绕路与暴露北岸路均可达")
	check(Session.sees(s, Vector2i(9, 3), Vector2i(9, 2)) and not Session.sees(s, Vector2i(5, 7), Vector2i(2, 7)), "建筑遮线，北岸开放；草不遮线")
	for u in s.units:
		check(Board.DIRS.any(func(d): return not path(s, Session.HOME, u.pos + d, false).is_empty()) or Board.dist(Session.HOME, u.pos) < 3, "既有敌人可由开放世界接近 " + u.id)
	Growth.command(p, "study:magic_art")
	for i in 4:
		Growth.command(p, "train:magic_art")
	Growth.command(p, "slot:magic_art")
	Session.sync_build(s, p)
	var h: Dictionary = Rules.unit(s, "hero")
	h.pos = Vector2i(8, 8)
	var before: int = Rules.step_cost(s, h, Vector2i(10, 8), false)
	check(Session.apply(s, p, {"type": "skill", "id": "hero", "skill": "splash", "target": Vector2i(10, 8)}).ok, "探索在湿地原生施水")
	check(s.tiles[8][10].type == "mud" and Rules.step_cost(s, h, Vector2i(10, 8), false) > before, "浇土成泥真实改变战斗移动预算")
	var q := Growth.fresh()
	var building: Dictionary = Session.decode(q.continuum)
	Chapters.open(building, 2)
	Rules.unit(building, "hero").pos = Vector2i(5, 10)
	check(not Session.sees(building, Vector2i(5, 12), Vector2i(5, 10)), "旧水房结构先挡敌人视线")
	var board = building.tiles
	var hp: int = Rules.unit(building, "world_foe_5").hp
	check(Session.apply(building, q, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(5, 11)}).ok, "重击实际拆墙")
	check(not Board.solid(building, Db.get_data(), Vector2i(5, 11)) and building.continuity.phase == "combat" and is_same(board, building.tiles) and Rules.unit(building, "world_foe_5").hp == hp and Rules.unit(building, "hero").pos == Vector2i(5, 10), "拆墙改发现线，原位开战不搬人或重置")
	var raw := FileAccess.get_file_as_string("res://tests/fixtures/v3_exact_profile.json")
	var old: Dictionary = JSON.parse_string(raw)
	var file := FileAccess.open(Store.PATH, FileAccess.WRITE)
	file.store_string(raw)
	file.close()
	var loaded := Store.load_profile()
	check(loaded.ok and loaded.profile.continuum == old.continuum and FileAccess.get_file_as_string(Store.PATH) == raw, "真实cd75643旧schema4完整快照不变，读取不写")
	var old_world: Dictionary = Session.decode(loaded.profile.continuum)
	Chapters.open(old_world, 2)
	check(not old_world.has("scenery") and old_world.tiles[4][9].type == "stone" and Rules.unit(old_world, "hero").hp == 17 and Rules.unit(old_world, "world_foe_1").hp == 7 and loaded.profile.cleared == [0], "旧地图、生命、甲损、首胜、奖励不硬套新场景")
	check(Store.save_profile(loaded.profile) == OK and Store.load_profile().profile.continuum == old.continuum, "旧档二次存取仍不换图")
	print("RPG SCENERY " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
