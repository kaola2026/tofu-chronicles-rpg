## 范围计算(纯函数,AI/表现层共用):单位潜在移动范围、技能攻击范围、威胁区(移动+技能)。
## 不看本回合 moved/acted 标记,看的是"下次行动"能力:移动力(含残疾/下限)、缠绕/扎根、墙与单位阻挡。
## shape: square(默认有 radius)|cross|line|row — 见 aoe_cells。
extends RefCounted

const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Binds = preload("res://core/binds.gd")
const Mods = preload("res://core/mods.gd")

## 仅供 need_clear 光射使用:四正向加四条45度斜向。不改 Board.DIRS / 曼哈顿距离。
const OCT_DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

static func oct_dir(a: Vector2i, b: Vector2i) -> Vector2i:
	var d := b - a
	if d == Vector2i.ZERO:
		return Vector2i.ZERO
	if d.x == 0 or d.y == 0 or absi(d.x) == absi(d.y):
		return Vector2i(signi(d.x), signi(d.y))
	return Vector2i.ZERO

static func oct_steps(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(b.x - a.x), absi(b.y - a.y))

## 斜向一步时,相邻两正交格任一块实心即视为穿墙角,不允许。正向不受影响。界外按实心计。
static func cuts_corner(s: Dictionary, db: Dictionary, at: Vector2i, dir: Vector2i) -> bool:
	if dir.x == 0 or dir.y == 0:
		return false
	return Board.solid(s, db, at + Vector2i(dir.x, 0)) or Board.solid(s, db, at + Vector2i(0, dir.y))

## 技能射程。跛足猎:腿残疾或失能时,远程再远 1 格。近战不加。
static func skill_range(s: Dictionary, u: Dictionary, sk: Dictionary) -> int:
	var n := int(sk.get("range", 1))
	if str(sk.get("kind", "")) != "ranged":
		return n
	var extra := int(Mods.get_mod(s, str(u.get("team", "")), "hunt_range", 0))
	if extra <= 0:
		return n
	if u.get("disabled", {}).has("leg") or Binds.bound(s, Db.get_data(), u, "leg"):
		return n + extra
	return n

## 可移动到的格(不含当前位置)。
static func move_range(s: Dictionary, u: Dictionary) -> Array:
	var db := Db.get_data()
	if C.flag(s, db, u, "no_move"):
		return []
	return Board.reachable(s, db, u.pos, C.stat(db, u, "move", s), Mods.get_mod(s, u.team, "ignore_cost", []), int(Mods.get_mod(s, u.team, "wet_discount", 0)), bool(Mods.get_mod(s, u.team, "rubble_mud", false)), bool(Mods.get_mod(s, u.team, "mud_free", false)), int(Mods.get_mod(s, u.team, "danger_tax", 0))).keys()

## 技能 shape 名:显式 shape,否则有 radius→square,否则 single。
static func shape_of(sk: Dictionary) -> String:
	if sk.has("shape"):
		return str(sk.shape)
	if sk.has("radius"):
		return "square"
	return "single"

## 以 from 施法、瞄准 center 时实际命中的格子(含空地)。
static func aoe_cells(from: Vector2i, center: Vector2i, sk: Dictionary) -> Array:
	var shape := shape_of(sk)
	var out: Array = []
	match shape:
		"square":
			var r: int = int(sk.get("radius", 0))
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					out.append(center + Vector2i(dx, dy))
		"cross":
			var r: int = int(sk.get("radius", 1))
			out.append(center)
			for d in Board.DIRS:
				for i in range(1, r + 1):
					out.append(center + d * i)
		"line":
			var length: int = int(sk.get("length", sk.get("range", 1)))
			var dir := Board.line_dir(from, center)
			if dir == Vector2i.ZERO:
				dir = Board.toward(from, center)
			if dir == Vector2i.ZERO:
				return out
			for i in range(1, length + 1):
				out.append(from + dir * i)
		"row":
			var width: int = int(sk.get("width", 3))
			var dir := Board.toward(from, center)
			if dir == Vector2i.ZERO:
				return [center]
			var mid: Vector2i = center
			# 近战横扫:若目标非贴身,取面向第一格为中心
			if sk.kind == "melee" and Board.dist(from, center) > 1:
				mid = from + dir
			var perp := Vector2i(-dir.y, dir.x)
			@warning_ignore("integer_division")
			var half: int = int(width) / 2
			for i in range(-half, half + 1):
				out.append(mid + perp * i)
		_:
			out.append(center)
	return out

## 站在 from 时技能能覆盖的格(几何范围,不要求格上有单位)。run=是否计入助跑直线(物理近战)。
static func skill_cells(s: Dictionary, u: Dictionary, sk_id: String, from: Vector2i, run: bool = true) -> Array:
	var db := Db.get_data()
	var sk: Dictionary = db.skills[sk_id]
	var out := []
	if sk.get("need_clear", false):
		var length: int = skill_range(s, u, sk)
		for d in OCT_DIRS:
			var at: Vector2i = from
			for i in range(1, length + 1):
				if cuts_corner(s, db, at, d):
					break
				var p: Vector2i = at + d
				if not Board.inside(s, p) or Board.solid(s, db, p):
					break
				out.append(p)
				if Board.unit_at(s, p) != null:
					break
				at = p
		return out
	var shape := shape_of(sk)
	match sk.kind:
		"passive":
			return out
		"self":
			return [from]
		"ally":
			for d in Board.DIRS:
				if Board.inside(s, from + d):
					out.append(from + d)
			return out
		"step":
			for d in Board.DIRS:
				var p: Vector2i = from + d
				if Board.inside(s, p) and not Board.solid(s, db, p) and Board.unit_at(s, p) == null:
					out.append(p)
			return out
		"quake":
			for d in Board.DIRS:
				if Board.inside(s, from + d):
					out.append(from + d)
			return out
		"melee":
			if shape == "line":
				var length: int = C.line_reach(s, db, u, sk)
				if C.crippled(s, u, "leg"):
					length = mini(length, 1)
				for d in Board.DIRS:
					for i in range(1, length + 1):
						var p: Vector2i = from + d * i
						if not Board.inside(s, p) or Board.solid(s, db, p):
							break
						out.append(p)
						var o = Board.unit_at(s, p)
						if o != null and o != u:
							break
				return out
			if shape == "row":
				for d in Board.DIRS:
					var mid: Vector2i = from + d
					if not Board.inside(s, mid):
						continue
					for p in aoe_cells(from, mid, sk):
						if Board.inside(s, p) and not p in out:
							out.append(p)
				return out
			var reach := 1
			if run and sk.get("category", "") == "physical" and not C.flag(s, db, u, "no_move") and not C.crippled(s, u, "leg"):
				reach += C.stat(db, u, "move", s)
			for d in Board.DIRS:
				for i in range(1, reach + 1):
					var p: Vector2i = from + d * i
					if not Board.inside(s, p):
						break
					out.append(p)
					var o = Board.unit_at(s, p)
					if Board.solid(s, db, p) or (o != null and o != u):
						break
			return out
	# line 远程/范围:威胁=四向射线
	if shape == "line":
		var length: int = int(sk.get("length", sk.get("range", 1)))
		for d in Board.DIRS:
			for i in range(1, length + 1):
				var p: Vector2i = from + d * i
				if not Board.inside(s, p):
					break
				out.append(p)
		return out
	var area := sk.has("radius") or shape in ["square", "cross"]
	var skill_reach := skill_range(s, u, sk)
	var r: int = skill_reach + int(sk.get("radius", 0))
	for y in range(from.y - r, from.y + r + 1):
		for x in range(from.x - r, from.x + r + 1):
			var p := Vector2i(x, y)
			if not Board.inside(s, p) or p == from:
				continue
			if area:
				if _covers(from, p, sk, skill_reach):
					out.append(p)
			elif Board.dist(from, p) <= skill_reach:
				out.append(p)
	return out

## p 是否可被某合法中心的 AOE 覆盖(用于威胁区)。
static func _covers(from: Vector2i, p: Vector2i, sk: Dictionary, rng: int = -1) -> bool:
	if rng < 0:
		rng = int(sk.range)
	for y in range(from.y - rng, from.y + rng + 1):
		for x in range(from.x - rng, from.x + rng + 1):
			var c := Vector2i(x, y)
			if Board.dist(from, c) > rng or c == from:
				continue
			if p in aoe_cells(from, c, sk):
				return true
	return false

## 威胁区:{"now": 原地可打到的格, "all": 移动后可打到的格(含 now)}。
static func threat(s: Dictionary, u: Dictionary, sk_id: String) -> Dictionary:
	var now := skill_cells(s, u, sk_id, u.pos)
	var all := {}
	for c in now:
		all[c] = true
	var start: Vector2i = u.pos
	for m in move_range(s, u):
		u.pos = m
		for c in skill_cells(s, u, sk_id, m, false):
			all[c] = true
	u.pos = start
	if Db.get_data().skills[sk_id].get("element", "") == "lightning":
		return {"now": conduct_extend(s, now), "all": conduct_extend(s, all.keys())}
	return {"now": now, "all": all.keys()}

## 雷的威胁沿导电网络外扩(湿地块/湿身或导电单位):站在连通水里的人同样危险。
static func conduct_extend(s: Dictionary, cells: Array) -> Array:
	var Fx = load("res://core/skill_fx.gd")
	var out := {}
	for c in cells:
		out[c] = true
	for c in cells:
		var net := []
		for v in Fx.conducted(s, Db.get_data(), c, net):
			out[v.pos] = true
		for p in net:
			out[p] = true
	return out.keys()
