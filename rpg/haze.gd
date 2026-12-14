## RPG 层毒雾表。不是核心地块状态，不进入 tile.st / tile_tags。
extends RefCounted

const Scenery = preload("res://rpg/scenery.gd")
const Board = preload("res://core/board.gd")
const Db = preload("res://core/db.gd")

const SKILL := "wind_clear"
const RADIUS := 1
const PATCH := [Vector2i(0, 4), Vector2i(1, 4), Vector2i(0, 5)]

static func key(c: Vector2i) -> String:
	return "%d,%d" % [c.x, c.y]

static func parse_key(text) -> Vector2i:
	if not text is String:
		return Vector2i(-1, -1)
	var bits: PackedStringArray = text.split(",")
	if bits.size() != 2 or not bits[0].is_valid_int() or not bits[1].is_valid_int():
		return Vector2i(-1, -1)
	return Vector2i(int(bits[0]), int(bits[1]))

static func table(s: Dictionary) -> Dictionary:
	return s.haze if s.get("haze") is Dictionary else {}

static func valid(haze) -> bool:
	if haze == null:
		return true
	if not haze is Dictionary or haze.size() > 512:
		return false
	for item in haze:
		if not item is String or not haze[item] is int or int(haze[item]) < 0:
			return false
		if parse_key(item) == Vector2i(-1, -1):
			return false
	return true

static func valid_on(s: Dictionary) -> bool:
	return not s.has("haze") or valid(s.haze)

static func has_at(s: Dictionary, c: Vector2i) -> bool:
	return int(table(s).get(key(c), 0)) > 0

static func cells(s: Dictionary) -> Array:
	var out := []
	for item in table(s):
		if int(table(s)[item]) <= 0:
			continue
		var c := parse_key(item)
		if c.x >= 0:
			out.append(c)
	return out

static func seed(s: Dictionary) -> void:
	if str(s.get("scenery", "")) != Scenery.ID:
		return
	if s.has("haze"):
		return
	s.haze = {}
	for c in PATCH:
		if Board.inside(s, c) and not Board.solid(s, Db.get_data(), c):
			s.haze[key(c)] = 1

static func park(s: Dictionary) -> Dictionary:
	return table(s).duplicate()

static func restore(s: Dictionary, incoming: Dictionary) -> void:
	if incoming.get("haze") is Dictionary:
		s.haze = incoming.haze
	else:
		s.erase("haze")

static func clear_area(s: Dictionary, center, radius: int = RADIUS) -> void:
	if not center is Vector2i or not s.get("haze") is Dictionary:
		return
	var at: Vector2i = center
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			s.haze.erase(key(at + Vector2i(dx, dy)))

static func _remember(cells: Array, c) -> void:
	if c is Vector2i and not c in cells:
		cells.append(c)

static func _visits(s: Dictionary, ev: Array) -> Dictionary:
	var visits := {}
	for u in s.units:
		if not u is Dictionary or not u.get("id") is String:
			continue
		visits[u.id] = [u.pos]
	for e in ev:
		if not e is Dictionary:
			continue
		var id := str(e.get("id", ""))
		if id == "":
			continue
		if not visits.has(id):
			visits[id] = []
		var cells: Array = visits[id]
		var t := str(e.get("t", ""))
		if t == "move":
			for c in e.get("path", []):
				_remember(cells, c)
		elif t == "knock":
			var from = e.get("from")
			var to = e.get("to")
			if from is Vector2i and to is Vector2i:
				var d: Vector2i = to - from
				if d != Vector2i.ZERO and (d.x == 0 or d.y == 0):
					var step := Vector2i(signi(d.x), signi(d.y))
					var at: Vector2i = from + step
					while true:
						_remember(cells, at)
						if at == to:
							break
						at += step
				else:
					_remember(cells, to)
			for c in e.get("slide_cells", []):
				_remember(cells, c)
	return visits

## 站在毒雾上，或本段行动实际踏过/被推过毒雾，即暴露中毒；终点离开也算。
static func expose(s: Dictionary, ev = null) -> Array:
	var out := []
	var visits := _visits(s, ev if ev is Array else [])
	for u in s.units:
		if int(u.get("hp", 0)) <= 0:
			continue
		var hit := false
		for c in visits.get(u.id, [u.pos]):
			if has_at(s, c):
				hit = true
				break
		if not hit:
			continue
		if not bool(u.get("poison", false)):
			out.append({"t": "text", "id": u.id, "s": "吸入毒雾"})
		u.poison = true
	return out
