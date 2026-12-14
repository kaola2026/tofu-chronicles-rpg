extends RefCounted

const Session = preload("res://rpg/session.gd")
const Skills = preload("res://rpg/skills.gd")
const Growth = preload("res://rpg/growth.gd")
const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const Db = preload("res://core/db.gd")
const Combat = preload("res://core/combat.gd")
const Aim = preload("res://core/aim.gd")

const DEADZONE := 18.0
const HOLD := 0.5
const SNAP := 0.16
const FADE := 0.12
const KEYS := ["up", "down", "left", "right"]

static func card_dir(delta: Vector2) -> Vector2i:
	if absf(delta.x) >= absf(delta.y):
		return Vector2i.RIGHT if delta.x >= 0.0 else Vector2i.LEFT
	return Vector2i.DOWN if delta.y >= 0.0 else Vector2i.UP


static func dir_key(d: Vector2i) -> String:
	if d == Vector2i.UP:
		return "up"
	if d == Vector2i.DOWN:
		return "down"
	if d == Vector2i.LEFT:
		return "left"
	return "right"


static func key_dir(key: String) -> Vector2i:
	return {"up": Vector2i.UP, "down": Vector2i.DOWN, "left": Vector2i.LEFT, "right": Vector2i.RIGHT}.get(key, Vector2i.ZERO)


static func facing_of(h: Dictionary) -> Vector2i:
	var face: Vector2i = h.facing if h.get("facing") is Vector2i else Vector2i.RIGHT
	return face if face != Vector2i.ZERO else Vector2i.RIGHT


static func strike_action(h: Dictionary) -> Dictionary:
	return {"type": "skill", "id": "hero", "skill": "strike", "target": h.pos + facing_of(h)}


static func can_strike(s: Dictionary, h: Dictionary) -> bool:
	if h == null or s.is_empty():
		return false
	var action: Dictionary = strike_action(h)
	return action.target in Session.targets(s, h, "strike")


## 破绽还在，或甲已经脱落露出部位时，下一次合法进攻走进原瞄准，而不是直接打出空重击。完好甲上的甲缝不会单独打开这个入口。
static func followup_aim(s: Dictionary, h: Dictionary, skill: String, cell) -> Dictionary:
	if h == null or s.is_empty() or not cell is Vector2i or not Db.get_data().skills.has(skill):
		return {}
	var t = Board.unit_at(s, cell)
	if t == null or not t is Dictionary or int(t.get("hp", 0)) <= 0 or t.get("team", "") == h.get("team", ""):
		return {}
	var db := Db.get_data()
	var opened: bool = Combat.has(s, t, "exposed") or not Combat.bare_parts(db, t).is_empty()
	if not opened:
		return {}
	if not Aim.should_aim(s, db, h, db.skills[skill], t):
		return {}
	return t


static func slot_action(s: Dictionary, p: Dictionary, d: Vector2i) -> Dictionary:
	var skill := str(Growth.radial_of(p).get(dir_key(d), ""))
	if skill == "":
		return {"ok": false, "action": {}, "why": "该方向没有装配技能"}
	var h: Dictionary = Rules.unit(s, "hero")
	if h == null:
		return {"ok": false, "action": {}, "why": "没有可行动的本体"}
	if not skill in Skills.actions(p) and not skill in h.skills and not skill in Skills.radial_ids(p):
		return {"ok": false, "action": {}, "why": "未装备该技能"}
	if Skills.is_sustain(skill) or skill == "mirror_self":
		var why0 := Session.skill_block_reason(s, h, skill)
		if why0 != "":
			return {"ok": false, "action": {}, "why": why0}
		return {"ok": true, "action": {"type": "skill", "id": "hero", "skill": skill, "target": h.pos}, "why": ""}
	var why := Session.skill_block_reason(s, h, skill)
	if why != "":
		return {"ok": false, "action": {}, "why": why}
	var cells: Array = Session.targets(s, h, skill)
	if cells.is_empty():
		return {"ok": false, "action": {}, "why": "现在没有可施放目标"}
	if h.pos in cells and cells.size() == 1:
		return {"ok": true, "action": {"type": "skill", "id": "hero", "skill": skill, "target": h.pos}, "why": ""}
	var pick = _nearest(s, h.pos, d, cells)
	if pick == null:
		var adj: Vector2i = h.pos + d
		var miss := Session.target_error(s, h, skill, adj) if Board.inside(s, adj) else "该方向没有可施放目标"
		return {"ok": false, "action": {}, "why": miss if miss != "" else "该方向没有可施放目标"}
	return {"ok": true, "action": {"type": "skill", "id": "hero", "skill": skill, "target": pick}, "why": ""}


static func _nearest(s: Dictionary, origin: Vector2i, d: Vector2i, cells: Array):
	var best = null
	var best_dist := 1000
	var best_unit := false
	for c in cells:
		if c == origin:
			continue
		var delta: Vector2i = c - origin
		if _dominant(delta) != d:
			continue
		var dist := Board.dist(origin, c)
		var is_unit: bool = Board.unit_at(s, c) != null
		if dist < best_dist or (dist == best_dist and is_unit and not best_unit):
			best = c
			best_dist = dist
			best_unit = is_unit
	return best


static func _dominant(delta: Vector2i) -> Vector2i:
	if delta == Vector2i.ZERO:
		return Vector2i.ZERO
	if absi(delta.x) >= absi(delta.y):
		return Vector2i.RIGHT if delta.x > 0 else Vector2i.LEFT
	return Vector2i.DOWN if delta.y > 0 else Vector2i.UP
