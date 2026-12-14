## 破绽出现后的三选：逃跑、反击，或原地修整消除破绽。不改破绽持续回合数。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const Combat = preload("res://core/combat.gd")
const Aim = preload("res://core/aim.gd")
const AI = preload("res://core/ai.gd")
const Db = preload("res://core/db.gd")
const Chapters = preload("res://rpg/chapters.gd")

const RECOVER_TELL := "破绽消除了"
const COUNTER_TELL := "带破绽反击"
const FLEE_TELL := "带破绽撤离"
# 开口后先留给对方一次追击窗口，避免当场修整把破绽抹掉。
const REACT_DELAY := 1.5


static func is_open(s: Dictionary, u) -> bool:
	if u == null or not u is Dictionary or int(u.get("hp", 0)) <= 0:
		return false
	if Chapters.is_opening(u):
		return false
	return Combat.has(s, u, "exposed")


static func exposed_ids(s: Dictionary) -> Array:
	var out := []
	if s.is_empty() or not s.get("units") is Array:
		return out
	for u in s.units:
		if is_open(s, u):
			out.append(str(u.id))
	return out


static func arm(s: Dictionary, ev: Array) -> void:
	if s.is_empty() or ev == null:
		return
	var ids: Array = []
	for e in ev:
		if not e is Dictionary:
			continue
		if str(e.get("t", "")) == "status" and str(e.get("s", "")) == "exposed":
			var id := str(e.get("id", ""))
			if id != "" and id not in ids:
				ids.append(id)
	_arm_ids(s, ids)


static func arm_fresh(s: Dictionary, before: Array) -> void:
	if s.is_empty():
		return
	var ids: Array = []
	for id in exposed_ids(s):
		if id not in before:
			ids.append(id)
	_arm_ids(s, ids)


static func _arm_ids(s: Dictionary, ids: Array) -> void:
	var now := float(s.get("clock", 0.0))
	for id in ids:
		var u = Rules.unit(s, str(id))
		if u == null or Chapters.is_opening(u):
			continue
		u.open_react_at = now + REACT_DELAY


static func plan(s: Dictionary, id: String) -> Array:
	var u = Rules.unit(s, id)
	if not is_open(s, u):
		return []
	if float(s.get("clock", 0.0)) + 0.0001 < float(u.get("open_react_at", 0.0)):
		return []
	var db := Db.get_data()
	var foes = s.units.filter(func(v): return v.team != u.team and int(v.get("hp", 0)) > 0)
	if foes.is_empty():
		return _recover_act(u)
	var foe = AI.pick_target(s, db, u, foes)
	if _can_finish(s, db, u, foe):
		return _counter_plan(s, db, u, foe)
	if _restricted(s, db, foe):
		var flee := _flee_act(s, db, u, foe)
		return flee if not flee.is_empty() else _recover_act(u)
	if _ally_covers(s, u, foe):
		return _recover_act(u)
	if _can_strike(s, db, u, foe):
		return _recover_act(u)
	var away := _flee_act(s, db, u, foe)
	return away if not away.is_empty() else _recover_act(u)


static func after(s: Dictionary, a: Dictionary, ev: Array) -> void:
	if s.is_empty() or ev == null:
		return
	var u = Rules.unit(s, str(a.get("id", "")))
	if u == null or Chapters.is_opening(u):
		return
	var kind := str(a.get("type", ""))
	if kind == "wait":
		if Combat.has(s, u, "exposed"):
			u.st.erase("exposed")
			u.open_mend = true
			u.erase("open_react_at")
			ev.append({"t": "text", "id": u.id, "s": RECOVER_TELL})
		return
	if not Combat.has(s, u, "exposed"):
		return
	if kind == "skill":
		ev.append({"t": "text", "id": u.id, "s": COUNTER_TELL})
		return
	if kind == "move":
		if _moved_away(s, u, a):
			ev.append({"t": "text", "id": u.id, "s": FLEE_TELL})


static func clear_mend(s: Dictionary) -> void:
	if s.is_empty() or not s.get("units") is Array:
		return
	for u in s.units:
		if u is Dictionary:
			u.erase("open_mend")


static func _recover_act(u: Dictionary) -> Array:
	if bool(u.get("acted", false)):
		return []
	return [{"type": "wait", "id": u.id}]


static func _flee_act(s: Dictionary, db: Dictionary, u: Dictionary, foe) -> Array:
	if bool(u.get("moved", false)) or Combat.flag(s, db, u, "no_move"):
		return []
	var dest = AI._step_away(s, db, u, foe)
	if dest == null:
		return []
	return [{"type": "move", "id": u.id, "to": dest}]


static func _counter_plan(s: Dictionary, db: Dictionary, u: Dictionary, foe) -> Array:
	if foe == null:
		return []
	var start: Vector2i = u.pos
	var was_moved: bool = bool(u.get("moved", false))
	var cells: Array = [start] + Rules.move_cells(s, u).keys()
	var best := {"c": start, "sk": ""}
	for c in cells:
		u.pos = c
		u.moved = was_moved or c != start
		for sk in u.skills:
			if _can_finish(s, db, u, foe):
				best = {"c": c, "sk": sk}
				break
		if best.sk != "":
			break
	u.pos = start
	u.moved = was_moved
	var acts := []
	if best.c != start:
		acts.append({"type": "move", "id": u.id, "to": best.c})
	if best.sk != "":
		acts.append({"type": "skill", "id": u.id, "skill": best.sk, "target": foe.pos})
	return acts if not acts.is_empty() else _recover_act(u)


static func _can_strike(s: Dictionary, db: Dictionary, u: Dictionary, foe) -> bool:
	if foe == null:
		return false
	for sk in u.skills:
		var d: Dictionary = db.skills.get(sk, {})
		if int(d.get("power", 0)) <= 0:
			continue
		if not Rules.ready(s, u, sk):
			continue
		if foe.pos in Rules.targets(s, u, sk):
			return true
	return false


static func _can_finish(s: Dictionary, db: Dictionary, u: Dictionary, foe) -> bool:
	if foe == null or int(foe.get("hp", 0)) <= 0:
		return false
	for sk in u.skills:
		var d: Dictionary = db.skills.get(sk, {})
		var power := int(d.get("power", 0)) * int(d.get("hits", 1))
		if power <= 0 or not Rules.ready(s, u, sk):
			continue
		if not foe.pos in Rules.targets(s, u, sk):
			continue
		if power >= int(foe.hp):
			return true
		if Aim.should_aim(s, db, u, d, foe) and power * 2 >= int(foe.hp):
			return true
	return false


static func _restricted(s: Dictionary, db: Dictionary, u) -> bool:
	if u == null or not u is Dictionary:
		return false
	return Combat.flag(s, db, u, "no_move") or Combat.has(s, u, "frozen") or Combat.has(s, u, "rooted") or Combat.has(s, u, "anchored")


static func _ally_covers(s: Dictionary, u: Dictionary, foe) -> bool:
	if foe == null:
		return false
	var mine := Board.dist(u.pos, foe.pos)
	for v in s.units:
		if v == null or str(v.get("id", "")) == str(u.get("id", "")):
			continue
		if str(v.get("team", "")) != str(u.get("team", "")) or int(v.get("hp", 0)) <= 0:
			continue
		if Board.dist(v.pos, foe.pos) < mine or Board.dist(v.pos, foe.pos) <= 1:
			return true
	return false


static func _moved_away(s: Dictionary, u: Dictionary, a: Dictionary) -> bool:
	var dest: Vector2i = u.pos
	var from = a.get("to", dest)
	if a.has("path") and a.path is Array and not a.path.is_empty():
		from = a.path[0]
		# path starts at first step, not origin; infer origin as first-step neighbor is messy.
		# Use last known undo snapshot if present.
	if s.get("undo") is Dictionary and s.undo.has(u.id) and s.undo[u.id].get("unit") is Dictionary:
		var prev = s.undo[u.id].unit.get("pos", dest)
		from = prev
	elif a.has("to"):
		# no snapshot: treat dest vs nearest foe after move; already at dest, can't compare.
		from = dest
	var before := _nearest_foe_dist(s, u, from)
	var after := _nearest_foe_dist(s, u, dest)
	return after > before


static func _nearest_foe_dist(s: Dictionary, u: Dictionary, at: Vector2i) -> int:
	var best := 99
	for v in s.units:
		if str(v.get("team", "")) == str(u.get("team", "")) or int(v.get("hp", 0)) <= 0:
			continue
		var d := Board.dist(at, v.pos)
		if d < best:
			best = d
	return best
