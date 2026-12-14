extends RefCounted

## 剥甲或弃甲后，脱落的那一件留在格上，走近或邻格拾进现有库存。不自动穿上。
const Board = preload("res://core/board.gd")
const Db = preload("res://core/db.gd")

const CAP := 128

static func ensure(s: Dictionary) -> void:
	if s.is_empty():
		return
	if not s.get("loot") is Array:
		s.loot = []
	_sanitize(s, s.loot)


static func park(s: Dictionary) -> Array:
	ensure(s)
	return s.loot.duplicate(true)


static func restore(s: Dictionary, incoming: Dictionary) -> void:
	if incoming.get("loot") is Array:
		s.loot = incoming.loot.duplicate(true)
	else:
		s.loot = []
	ensure(s)


static func valid_on(s: Dictionary) -> bool:
	if not s.has("loot"):
		return true
	return valid(s.loot, s)


static func valid(list, board: Dictionary) -> bool:
	if list == null:
		return true
	if not list is Array or list.size() > CAP:
		return false
	var db := Db.get_data()
	for it in list:
		if not it is Dictionary or not it.get("c") is Vector2i or not it.get("kind") is String:
			return false
		var c: Vector2i = it.c
		if board.has("w") and board.has("h"):
			if c.x < 0 or c.y < 0 or c.x >= int(board.w) or c.y >= int(board.h):
				return false
		if it.kind == "" or not db.equipment.has(it.kind):
			return false
	return true


static func items_at(s: Dictionary, c: Vector2i) -> Array:
	ensure(s)
	var out: Array = []
	for it in s.loot:
		if it is Dictionary and it.get("c") == c:
			out.append(it)
	return out


static func label(kind: String) -> String:
	var db := Db.get_data()
	if not db.equipment.has(kind):
		return kind
	return str(db.equipment[kind].get("name", kind))


static func drop_from(s: Dictionary, ev: Array) -> void:
	if s.is_empty() or ev.is_empty():
		return
	ensure(s)
	for e in ev:
		if not e is Dictionary or str(e.get("t", "")) != "shatter":
			continue
		var kind := str(e.get("equip", ""))
		if kind == "" or not Db.get_data().equipment.has(kind):
			continue
		var at := _cell_of(s, e)
		if at.x < 0:
			continue
		if s.loot.size() >= CAP:
			return
		s.loot.append({"c": at, "kind": kind})


static func pick_all(s: Dictionary, p: Dictionary, ev: Array, c: Vector2i) -> int:
	var n := 0
	while true:
		var got := take(s, p, c)
		if not got.ok:
			break
		ev.append_array(got.ev)
		n += 1
	return n


static func take(s: Dictionary, p: Dictionary, target) -> Dictionary:
	if not target is Vector2i:
		return {"ok": false, "ev": [], "why": "没有可拾的装备"}
	var c: Vector2i = target
	ensure(s)
	var h = _hero(s)
	if h == null or int(h.get("hp", 0)) <= 0:
		return {"ok": false, "ev": [], "why": "没有可拾取的本体"}
	if Board.dist(h.pos, c) > 1:
		return {"ok": false, "ev": [], "why": "离那件装备太远"}
	var idx := _index_at(s, c)
	if idx < 0:
		return {"ok": false, "ev": [], "why": "这里没有脱落的装备"}
	if not p.get("inventory") is Array or not p.has("next_uid"):
		return {"ok": false, "ev": [], "why": "库存无法收下"}
	var kind: String = str(s.loot[idx].kind)
	s.loot.remove_at(idx)
	p.inventory.append({"uid": int(p.next_uid), "kind": kind})
	p.next_uid = int(p.next_uid) + 1
	var ev: Array = [{"t": "text", "id": "hero", "s": "拾到%s" % label(kind)}]
	return {"ok": true, "ev": ev, "why": ""}


static func reachable(s: Dictionary, from: Vector2i) -> Array:
	ensure(s)
	var out: Array = []
	var seen := {}
	for it in s.loot:
		if not it is Dictionary or not it.get("c") is Vector2i:
			continue
		var c: Vector2i = it.c
		if seen.has(c) or Board.dist(from, c) > 1:
			continue
		seen[c] = true
		out.append(c)
	return out


static func _hero(s: Dictionary):
	for u in s.get("units", []):
		if u is Dictionary and str(u.get("id", "")) == "hero":
			return u
	return null


static func _cell_of(s: Dictionary, e: Dictionary) -> Vector2i:
	var u = null
	var id := str(e.get("id", ""))
	for unit in s.get("units", []):
		if unit is Dictionary and str(unit.get("id", "")) == id:
			u = unit
			break
	var start: Vector2i = u.pos if u != null and u.get("pos") is Vector2i else Vector2i(-1, -1)
	if start.x >= 0 and _free_for_loot(s, start):
		return start
	if start.x >= 0:
		for d in Board.DIRS:
			var n: Vector2i = start + d
			if _free_for_loot(s, n):
				return n
	return start


static func _free_for_loot(s: Dictionary, c: Vector2i) -> bool:
	if not s.has("w") or not Board.inside(s, c):
		return false
	return not Board.solid(s, Db.get_data(), c)


static func _index_at(s: Dictionary, c: Vector2i) -> int:
	for i in s.loot.size():
		var it = s.loot[i]
		if it is Dictionary and it.get("c") == c:
			return i
	return -1


static func _sanitize(s: Dictionary, list: Array) -> void:
	var db := Db.get_data()
	var i := list.size() - 1
	while i >= 0:
		var it = list[i]
		if not it is Dictionary or not it.get("c") is Vector2i or not it.get("kind") is String or not db.equipment.has(it.kind):
			list.remove_at(i)
		elif s.has("w") and s.has("h"):
			var c: Vector2i = it.c
			if c.x < 0 or c.y < 0 or c.x >= int(s.w) or c.y >= int(s.h):
				list.remove_at(i)
		i -= 1
