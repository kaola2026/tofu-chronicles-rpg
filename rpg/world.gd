## 仅用于旧档校验与一次性地形迁移；运行时唯一世界见session.gd。
extends RefCounted

const Db = preload("res://core/db.gd")
const Board = preload("res://core/board.gd")
const Combat = preload("res://core/combat.gd")
const SIZE := Vector2i(20, 16)
const HOME := Vector2i(2, 3)
const NODES := [Vector2i(9, 3), Vector2i(14, 4), Vector2i(16, 8), Vector2i(17, 12), Vector2i(3, 5), Vector2i(5, 5), Vector2i(7, 5)]
const MENTOR := Vector2i(3, 2)
const CACHE := Vector2i(16, 12)
const ENTRY := Vector2i(8, 3)

static func fresh() -> Dictionary:
	return {"pos": [HOME.x, HOME.y], "changes": {}, "found": [], "in_world": false, "battle_stage": -1}

static func key(c: Vector2i) -> String:
	return "%d,%d" % [c.x, c.y]

static func position(w: Dictionary) -> Vector2i:
	return Vector2i(int(w.pos[0]), int(w.pos[1]))

static func terrain(w: Dictionary) -> Dictionary:
	var s := {"w": SIZE.x, "h": SIZE.y, "round": 1, "units": [], "tiles": []}
	for y in SIZE.y:
		var row := []
		for x in SIZE.x:
			var c := Vector2i(x, y)
			var type := "floor"
			if x == 0 or y == 0 or x == SIZE.x - 1 or y == SIZE.y - 1 or (x == 9 and y > 0 and y < 15 and not y in [3, 8, 12]):
				type = "stone"
			elif c == Vector2i(9, 8):
				type = "wall"
			elif (x in [7, 8] and y in [10, 11]) or (x in [12, 13] and y == 6):
				type = "puddle"
			elif (x >= 6 and x <= 8 and y in [2, 3]) or c == Vector2i(9, 12):
				type = "grass"
			elif x >= 12 and x <= 15 and y in [9, 10]:
				type = "dirt"
			row.append({"type": type, "st": {}})
		s.tiles.append(row)
	Combat.element_tile(s, Db.get_data(), [], Vector2i(9, 12), "fire")
	for k in w.changes:
		var bits: PackedStringArray = k.split(",")
		var c := Vector2i(int(bits[0]), int(bits[1]))
		s.tiles[c.y][c.x] = w.changes[k].duplicate(true)
	return s

static func node_at(c: Vector2i) -> int:
	return NODES.find(c)

static func walkable(s: Dictionary, c: Vector2i) -> bool:
	if not Board.inside(s, c) or node_at(c) >= 0:
		return false
	var tags := Board.tile_tags(s, Db.get_data(), c)
	return not "solid" in tags and not "fire" in tags

static func path(w: Dictionary, target: Vector2i) -> Array:
	var s := terrain(w)
	if not walkable(s, target):
		return []
	var start := position(w)
	var queue := [start]
	var previous := {start: start}
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if c == target:
			var out := []
			while c != start:
				out.push_front(c)
				c = previous[c]
			return out
		for d in Board.DIRS:
			var n: Vector2i = c + d
			if not previous.has(n) and walkable(s, n):
				previous[n] = c
				queue.append(n)
	return []

static func valid(w) -> bool:
	if not w is Dictionary or not w.get("changes") is Dictionary or not w.get("found") is Array or not w.get("in_world") is bool:
		return false
	if not w.get("battle_stage") is int and not w.get("battle_stage") is float:
		return false
	if float(w.battle_stage) != floorf(float(w.battle_stage)) or int(w.battle_stage) < -1 or int(w.battle_stage) >= NODES.size():
		return false
	if w.found.size() > 1 or (not w.found.is_empty() and w.found != ["cache"]):
		return false
	for k in w.changes:
		if not k is String:
			return false
		var bits: PackedStringArray = k.split(",")
		if bits.size() != 2 or not bits[0].is_valid_int() or not bits[1].is_valid_int():
			return false
		var c := Vector2i(int(bits[0]), int(bits[1]))
		if c.x <= 0 or c.y <= 0 or c.x >= SIZE.x - 1 or c.y >= SIZE.y - 1:
			return false
		var tile = w.changes[k]
		if not tile is Dictionary or not tile.get("type") in ["floor", "dirt", "mud", "grass", "puddle"] or not tile.get("st") is Dictionary:
			return false
		for state in tile.st:
			if not state in ["wet", "fire", "rubble"] or not (tile.st[state] is int or tile.st[state] is float) or not is_finite(float(tile.st[state])):
				return false
	return valid_position(w)

static func valid_position(w: Dictionary) -> bool:
	if not w.get("pos") is Array or w.pos.size() != 2:
		return false
	for n in w.pos:
		if not (n is int or n is float) or not is_finite(float(n)) or float(n) != floorf(float(n)):
			return false
	var c := position(w)
	if not walkable(terrain(w), c):
		return false
	var home := w.duplicate(true)
	home.pos = [HOME.x, HOME.y]
	return c == HOME or not path(home, c).is_empty()

static func repair_position(w: Dictionary) -> bool:
	var candidate := w.duplicate(true)
	candidate.pos = [HOME.x, HOME.y]
	if not valid(candidate):
		return false
	if not valid_position(w):
		w.pos = [HOME.x, HOME.y]
		return true
	return false
