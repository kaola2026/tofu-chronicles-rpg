## 分裂(races.json split):HP 低于 below*上限时一次性分成 count 个 into 模板,HP 平分。
extends RefCounted

const Board = preload("res://core/board.gd")
const Spawn = preload("res://core/spawn.gd")

static func check(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> void:
	var sp: Dictionary = db.races[u.race].get("split", {})
	if sp.is_empty() or u.split_done or u.hp >= u.base_hp * float(sp.below):
		return
	u.split_done = true
	var tpl: Dictionary = db.units[sp.into]
	var total: int = u.hp
	@warning_ignore("integer_division")
	var per: int = maxi(total / int(sp.count), 1)
	u.race = tpl.race
	u.name = tpl.name
	u.hp = per
	u.max_hp = maxi(per, int(db.races[tpl.race].hp))
	u.base_hp = u.max_hp
	u.mass_mod = 0
	var made := []
	for i in int(sp.count) - 1:
		for d in Board.DIRS:
			var c: Vector2i = u.pos + d
			if not Board.solid(s, db, c) and Board.unit_at(s, c) == null:
				var v := Spawn.spawn(s, db, sp.into, c, per)
				v.team = u.team
				v.split_done = true
				made.append(v.id)
				break
	ev.append({"t": "split", "id": u.id, "new": made})
