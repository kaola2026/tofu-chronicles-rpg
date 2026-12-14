## 击退:格数 = floor(冲量/目标总重),冰面额外滑行,撞墙/撞人碰撞伤害(物理,封顶)+破绽,土墙被撞碎。
extends RefCounted

const Board = preload("res://core/board.gd")
const Body = preload("res://core/body.gd")
const C = preload("res://core/combat.gd")
const Track = preload("res://core/track.gd")
const Mods = preload("res://core/mods.gd")

## 击退:格数 = floor(冲量 / 目标总重);撞墙/撞人 -> 碰撞伤害(物理) + 破绽;冰面额外滑行。
## fixed >= 0 时无视重量固定推 fixed 格(震地/风推)。no_knock(扎根/幽灵)免疫。
static func run(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, dir: Vector2i, impulse: int, fixed: int = -1) -> void:
	var ph: Dictionary = db.config.physics
	if C.flag(s, db, u, "no_knock"):
		ev.append({"t": "text", "id": u.id, "s": "纹丝不动"})
		return
	@warning_ignore("integer_division")
	var cells := mini(impulse / maxi(Body.weight(db, u), 1), int(ph.knock_max)) if fixed < 0 else fixed
	if fixed < 0:
		cells += int(Mods.actor_mod(s, "knock_bonus", 0))
	if cells > 0:
		cells += int(Mods.get_mod(s, u.team, "knocked_extra", 0))
	if int(s.get("wind_left", 0)) > 0 and Mods.actor_team(s) == "player" and str(s.get("actor", "")) != str(u.id):
		s.wind_left = int(s.wind_left) - 1
		cells = mini(maxi(cells, 0) + 1, int(ph.knock_max))
		ev.append({"t": "text", "id": u.id, "s": "顺风!"})
	var from: Vector2i = u.pos
	var slid := false
	var slick_used := false
	var slide_cells: Array = []
	var i := 0
	while i < cells:
		var n: Vector2i = u.pos + dir
		var other = Board.unit_at(s, n)
		if Board.solid(s, db, n) or other != null:
			var cd: float = mini(int(ph.collide_base) + (cells - i) * int(ph.collide_per_cell), int(ph.get("collide_max", 99)))
			for e in u.equip:
				cd *= float(db.equipment[e].get("collide_mult", 1.0))
			cd *= float(s.get("team_mods", {}).get(u.team, {}).get("collide_mult", 1.0))
			ev.append({"t": "knock", "id": u.id, "from": from, "to": u.pos, "wall": other == null, "cells": cells, "slide": slid, "slide_cells": slide_cells.duplicate()})
			C.expose(s, db, ev, u)
			C.hit(s, db, ev, u, roundi(cd))
			if other == null and Board.inside(s, n):
				C.element_tile(s, db, ev, n, "impact")
			if other == null and not _egg_shell(s, db, ev, u):
				Track.slam_egg(s, db, ev, u)
			if Mods.actor_mod(s, "collide_ignite", false) and Mods.actor_team(s) != u.team:
				ev.append({"t": "text", "id": u.id, "s": "撞出火花!"})
				C.element_unit(s, db, ev, u, "fire", 1)
			if other != null:
				@warning_ignore("integer_division")
				C.hit(s, db, ev, other, int(cd) / 2)
			_thorns(s, db, ev, u)
			if other != null:
				_thorns(s, db, ev, other)
			if slick_used:
				C.slick_land(s, db, ev, u)
			return
		var prev: Vector2i = u.pos
		u.pos = n
		C.enter_cell(s, db, ev, u)
		C.left_mud(s, db, ev, u, prev)
		if not slid and "slippery" in Board.tile_tags(s, db, n):
			slid = true
			cells += int(ph.ice_slide) + int(Mods.actor_mod(s, "ice_slide_bonus", 0))
			ev.append({"t": "text", "id": u.id, "s": "滑!"})
		if slid and bool(Board.tile(s, n).get("slick", false)) and not slick_used:
			slick_used = true
			cells += 1
			ev.append({"t": "text", "id": u.id, "s": "薄冰滑!"})
		if slid:
			slide_cells.append(n)
		i += 1
	if slick_used:
		C.slick_land(s, db, ev, u)
	if cells > 0:
		ev.append({"t": "knock", "id": u.id, "from": from, "to": u.pos, "wall": false, "cells": cells, "slide": slid, "slide_cells": slide_cells.duplicate()})

## 预览用:击退事件里实际滑过的格(冰面以及多滑出去的落点)。没滑返回空。不改结算。
static func slide_cells_of(ev: Array) -> Array:
	var out: Array = []
	for e in ev:
		if str(e.get("t", "")) != "knock":
			continue
		for c in e.get("slide_cells", []):
			if not c in out:
				out.append(c)
	return out

## 壳抱:完好躯干甲替蛋裂开,蛋留在身上。没有这件甲就交给原来的掉蛋/碎蛋。
static func _egg_shell(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> bool:
	if u.get("egg") == null or not Mods.get_mod(s, u.team, "egg_shell", false):
		return false
	var plate := C.outer_gear(db, u, "torso")
	if plate == "":
		return false
	ev.append({"t": "text", "id": u.id, "s": "壳抱住了!"})
	C.break_gear(db, ev, u, plate, {}, s)
	return true

## 荆棘甲:持有方单位在碰撞中受撞(被推去撞,或被撞到)时,发动击退的人受反伤。
static func _thorns(s: Dictionary, db: Dictionary, ev: Array, v: Dictionary) -> void:
	var n: int = int(Mods.get_mod(s, v.team, "collide_reflect", 0))
	if n <= 0:
		return
	for a in s.units:
		if a.id == s.get("actor", "") and a.hp > 0 and a.team != v.team:
			ev.append({"t": "text", "id": a.id, "s": "荆棘反伤!"})
			C.hit(s, db, ev, a, n)
			return

