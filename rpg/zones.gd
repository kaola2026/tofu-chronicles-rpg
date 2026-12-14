## 地上仍是一张可破坏连续棋盘；只有地下城按异空间单独加载。
## 入口是坐标表，不是新地块。旧水房地标(4,10)在浅滩捷径正路上，回营最短路会踏上去。
## 门改在北侧门阶(4,9)：西/北是墙，只有南邻(4,10)和东邻(5,9)可走，不在三课回营最短路上。
## 不是营地(2,3)，也不是 Session.POSITIONS 里的世界敌人出生点。旧图没有该 scenery 则没有门。
## 进入裂隙落到(6,4)，离开落到邻格(4,10)，避免一出来又踏门。
## 裂隙内没有营地。倒下救援必须先回到地上，再落在(2,3)附近；休整只在地上营地旁有效。
extends RefCounted

const Db = preload("res://core/db.gd")
const Board = preload("res://core/board.gd")
const Spawn = preload("res://core/spawn.gd")
const Haze = preload("res://rpg/haze.gd")
const Climate = preload("res://rpg/climate.gd")
const Loot = preload("res://rpg/loot.gd")

const SIZE_MIN := 8
const SIZE_MAX := 32
const OVERWORLD := "overworld"
const RIFT := "old_pump_rift"
const FOE_ID := "rift_foe_0"
const FOE_AT := Vector2i(9, 8)
const FOE_WET := Vector2i(8, 8)
const FOE_WALL := Vector2i(10, 8)
const FOE_PIECE := "copper_mail"

static func catalog() -> Dictionary:
	return {
		OVERWORLD: {
			"name": "地上世界",
			"w": 20,
			"h": 16,
			"scenery": "settlement-wetland-v1",
			"gates": [{"at": Vector2i(4, 9), "to": RIFT, "arrival": Vector2i(6, 4)}],
		},
		RIFT: {
			"name": "旧水房裂隙",
			"w": 12,
			"h": 10,
			"rows": [
				"XXXXXXXXXXXX",
				"X..........X",
				"X..~~~.....X",
				"X..........X",
				"X..........X",
				"X......##..X",
				"X..........X",
				"X..........X",
				"X.......~.#X",
				"XXXXXXXXXXXX",
			],
			"gates": [{"at": Vector2i(2, 6), "to": OVERWORLD, "arrival": Vector2i(4, 10)}],
			"foes": [{"tpl": "slime", "pos": Vector2i(9, 8), "id": "rift_foe_0"}],
		},
	}

static func known(id: String) -> bool:
	return catalog().has(id)

static func size_of(id: String) -> Vector2i:
	var zone: Dictionary = catalog()[id]
	return Vector2i(int(zone.w), int(zone.h))

static func current(s: Dictionary) -> String:
	var zone = s.get("zone", OVERWORLD)
	return zone if zone is String and zone != "" else OVERWORLD

static func title(s: Dictionary) -> String:
	var id := current(s)
	return str(catalog().get(id, {}).get("name", ""))

static func gate_at(s: Dictionary, at: Vector2i):
	var id := current(s)
	if not known(id):
		return null
	var zone: Dictionary = catalog()[id]
	if str(zone.get("scenery", "")) != "" and str(s.get("scenery", "")) != str(zone.scenery):
		return null
	if not Board.inside(s, at) or Board.solid(s, Db.get_data(), at):
		return null
	for gate in zone.gates:
		if gate.at == at:
			return gate
	return null


## 当前区段可走的门格。地上只标(4,9)入口，不把(4,10)的「旧水房」名牌当成门。
static func gate_cells(s: Dictionary) -> Array:
	var out: Array = []
	var id := current(s)
	if not known(id):
		return out
	var zone: Dictionary = catalog()[id]
	if not zone.get("gates") is Array:
		return out
	for gate in zone.gates:
		var at = gate.get("at", null)
		if at is Vector2i and gate_at(s, at) != null:
			out.append(at)
	return out

static func landing(board: Dictionary, home: Vector2i) -> Vector2i:
	var found := Vector2i(-1, -1)
	var best := 1000
	for y in int(board.h):
		for x in int(board.w):
			var cell := Vector2i(x, y)
			var distance := Board.dist(cell, home)
			if distance < best and Board.inside(board, cell) and not Board.solid(board, Db.get_data(), cell) and Board.unit_at(board, cell) == null and not board.tiles[y][x].st.has("fire"):
				found = cell
				best = distance
	return found

static func swap(s: Dictionary, dest: String, arrival: Vector2i) -> Dictionary:
	if not known(dest):
		return {"ok": false, "ev": [], "why": "未知区域"}
	if not s.get("atlas") is Dictionary:
		s.atlas = {}
	var incoming: Dictionary
	if s.atlas.has(dest):
		incoming = s.atlas[dest]
	else:
		incoming = _fresh(dest)
		if incoming.is_empty():
			return {"ok": false, "ev": [], "why": "无法生成目标区域"}
	var probe := {"w": incoming.w, "h": incoming.h, "tiles": incoming.tiles, "units": incoming.units, "round": s.get("round", 1)}
	if not Board.inside(probe, arrival) or Board.solid(probe, Db.get_data(), arrival) or Board.unit_at(probe, arrival) != null:
		return {"ok": false, "ev": [], "why": "落点不可用"}
	var hero = null
	for u in s.units:
		if u.id == "hero":
			hero = u
			break
	if hero == null:
		return {"ok": false, "ev": [], "why": "没有可旅行的本体"}
	var from := current(s)
	if from == dest:
		hero.pos = arrival
		s.erase("undo")
		Climate.break_local_hint(s)
		var ev: Array = []
		Climate._announce_local(s, hero, ev)
		return {"ok": true, "ev": ev}
	var parked := {"w": s.w, "h": s.h, "tiles": s.tiles, "units": [], "scenery": s.get("scenery", ""), "haze": Haze.park(s), "loot": Loot.park(s)}
	for u in s.units:
		if u.id != "hero":
			parked.units.append(u)
	s.atlas[from] = parked
	s.atlas.erase(dest)
	s.zone = dest
	s.w = incoming.w
	s.h = incoming.h
	s.tiles = incoming.tiles
	s.units = incoming.units
	s.scenery = incoming.get("scenery", "")
	Haze.restore(s, incoming)
	Loot.restore(s, incoming)
	hero.pos = arrival
	s.units.append(hero)
	s.erase("undo")
	Climate.break_local_hint(s)
	ensure_field(s)
	var ev: Array = []
	Climate._announce_local(s, hero, ev)
	return {"ok": true, "ev": ev}

static func return_overworld(s: Dictionary, home: Vector2i) -> Dictionary:
	if current(s) == OVERWORLD:
		return {"ok": true, "ev": []}
	if not s.get("atlas") is Dictionary or not s.atlas.has(OVERWORLD):
		return {"ok": false, "ev": [], "why": "找不到地上世界"}
	var incoming: Dictionary = s.atlas[OVERWORLD]
	var board := {"w": incoming.w, "h": incoming.h, "tiles": incoming.tiles, "units": incoming.units, "round": s.get("round", 1)}
	var at := landing(board, home)
	if at.x < 0:
		return {"ok": false, "ev": [], "why": "营地附近没有可用救援落点"}
	var trip := swap(s, OVERWORLD, at)
	if trip.ok:
		trip.ev.append({"t": "text", "id": "hero", "s": "离开异空间"})
	return trip

static func travel(s: Dictionary) -> Dictionary:
	if not s.get("continuity") is Dictionary or s.continuity.get("phase", "") != "explore":
		return {"ok": false, "ev": [], "why": "仅探索时可进入或离开异空间"}
	var hero = null
	for u in s.units:
		if u.id == "hero":
			hero = u
			break
	if hero == null or int(hero.get("hp", 0)) <= 0:
		return {"ok": false, "ev": [], "why": "没有可旅行的本体"}
	var gate = gate_at(s, hero.pos)
	if gate == null:
		return {"ok": false, "ev": [], "why": "此处不是异空间入口"}
	var dest: String = gate.to
	var trip := swap(s, dest, gate.arrival)
	if not trip.ok:
		return trip
	if dest == OVERWORLD:
		trip.ev.append({"t": "text", "id": "hero", "s": "离开异空间"})
	else:
		trip.ev.append({"t": "text", "id": "hero", "s": "进入异空间：%s" % catalog()[dest].name})
	return trip

static func _fresh(id: String) -> Dictionary:
	var zone: Dictionary = catalog()[id]
	if not zone.has("rows"):
		return {}
	var by_char := {}
	for tile_id in Db.get_data().tiles:
		if not str(tile_id).begins_with("_"):
			by_char[Db.get_data().tiles[tile_id].ch] = tile_id
	var tiles := []
	for row in zone.rows:
		var line := []
		for ch in row:
			line.append({"type": by_char[ch], "st": {}})
		tiles.append(line)
	var board := {"w": int(zone.w), "h": int(zone.h), "tiles": tiles, "units": [], "round": 1, "over": ""}
	for foe in zone.get("foes", []):
		var u: Dictionary = Spawn.spawn(board, Db.get_data(), foe.tpl, foe.pos)
		if foe.has("id"):
			u.id = str(foe.id)
	Climate.ensure(board)
	var built := {"w": board.w, "h": board.h, "tiles": tiles, "units": board.units, "scenery": zone.get("scenery", "")}
	ensure_field(built)
	return built

## 只给旧水房裂隙补水泵房布置：铜甲敌人旁的水洼和撞墙点。已改过的格子不覆盖；活着的无甲裂隙史莱姆就地换甲，不重刷、不清档。
static func ensure_field(s: Dictionary) -> void:
	if s.is_empty():
		return
	_ensure_board(s)
	if s.get("units") is Array:
		_outfit_list(s.units)
	if not s.get("atlas") is Dictionary:
		return
	for parked in s.atlas.values():
		if not parked is Dictionary:
			continue
		_ensure_board(parked)
		if parked.get("units") is Array:
			_outfit_list(parked.units)


static func _is_rift_board(board: Dictionary) -> bool:
	if str(board.get("zone", "")) == RIFT:
		return true
	if str(board.get("scenery", "")) != "":
		return false
	return int(board.get("w", 0)) == int(catalog()[RIFT].w) and int(board.get("h", 0)) == int(catalog()[RIFT].h)


static func _ensure_board(board: Dictionary) -> void:
	if not _is_rift_board(board) or not board.get("tiles") is Array:
		return
	if not board.has("w") or not board.has("h"):
		return
	_patch(board, FOE_WET, ["floor", "grass"], "puddle", false)
	_patch(board, FOE_WALL, ["floor", "grass"], "wall", true)
	Climate.ensure(board)


static func _view(board: Dictionary) -> Dictionary:
	return {"w": int(board.w), "h": int(board.h), "tiles": board.tiles, "units": board.get("units", []), "round": int(board.get("round", 1))}


static func _patch(board: Dictionary, c: Vector2i, from_types: Array, typ: String, solid: bool) -> void:
	var view := _view(board)
	if not Board.inside(view, c):
		return
	var t: Dictionary = Board.tile(view, c)
	var now := str(t.get("type", ""))
	if now == typ:
		return
	if not now in from_types:
		return
	if solid:
		var standing = Board.unit_at(view, c)
		if standing != null:
			return
	if not t.get("st") is Dictionary:
		t.st = {}
	t.type = typ
	if typ == "puddle":
		t.st.erase("fire")
		t.heat = -1
		t.damp = 2
	elif typ == "wall":
		t.st = {}
		t.heat = 0
		t.damp = 0


static func _outfit_list(units: Array) -> void:
	for u in units:
		if u is Dictionary:
			_outfit_unit(u)


static func _outfit_unit(u: Dictionary) -> void:
	if str(u.get("id", "")) != FOE_ID or int(u.get("hp", 0)) <= 0:
		return
	if not u.get("equip", []).is_empty():
		return
	if str(u.get("tpl", "")) != "slime" and str(u.get("race", "")) != "slime":
		return
	# 史莱姆无部位，不能瞄准拆甲。就地换成有部位的泵房铜卫，保留当前生命和编号。
	u.tpl = "copper_sentry"
	u.race = "human"
	u.equip = [FOE_PIECE]
	u.skills = ["strike", "guard_stance"]
	u.ai = "melee"
	u.name = "铜甲泵卫"
	u.erase("split")
