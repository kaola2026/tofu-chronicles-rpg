## 技能目标校验(纯函数)。物理近战含直线助跑:未移动时可隔 run 格(<=移动力)直线冲向目标。
extends RefCounted

const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Body = preload("res://core/body.gd")
const Binds = preload("res://core/binds.gd")
const Ranges = preload("res://core/ranges.gd")
const Mods = preload("res://core/mods.gd")

## 技能此刻能否使用(冷却/专注/冻结/被动/装备条件/遗物禁用)。
static func usable(s: Dictionary, db: Dictionary, u: Dictionary, sk: Dictionary) -> bool:
	if sk.get("need_shield", false) and not C.has_shield(db, u):
		return false
	if sk.get("throw_weapon", false) and weapon(db, u) == "":
		return false
	if sk.get("into", "") == "wall" and Mods.get_mod(s, u.team, "no_walls", false):
		return false
	if sk.get("need_broken", false) and u.get("broken", {}).is_empty():
		return false
	return sk.kind != "passive" and s.round >= int(u.cd.get(sk.id, 0)) and Body.can_cast(db, u, sk) and not C.flag(s, db, u, "no_act") \
		and Binds.blocked_by(s, db, u, sk) == ""

## 手里第一件完好的武器(slot=weapon),没有返回 ""。
static func weapon(db: Dictionary, u: Dictionary) -> String:
	for e in u.equip:
		if not u.broken.has(e) and db.equipment[e].get("slot", "") == "weapon":
			return e
	return ""

## 能否助跑(物理近战、未移动、未被定身)。
static func can_run(s: Dictionary, db: Dictionary, u: Dictionary, sk: Dictionary) -> bool:
	return sk.kind == "melee" and sk.get("category", "") == "physical" and not u.moved and not C.flag(s, db, u, "no_move") \
		and not Binds.bound(s, db, u, db.config.bind.run_needs) and not C.crippled(s, u, "leg")

## 身边(含脚下)的碎石格;没有返回 null。
static func rubble_near(s: Dictionary, db: Dictionary, u: Dictionary):
	for c in [u.pos] + Board.DIRS.map(func(d): return u.pos + d):
		if Board.inside(s, c) and "rubble" in Board.tile_tags(s, db, c):
			return c
	return null

static func valid(s: Dictionary, db: Dictionary, u: Dictionary, sk: Dictionary, c: Vector2i) -> bool:
	if not usable(s, db, u, sk) or not Board.inside(s, c):
		return false
	var d := Board.dist(u.pos, c)
	var shape := Ranges.shape_of(sk)
	if sk.kind == "heal":
		var a = Board.unit_at(s, c)
		if a == null or d > int(sk.range):
			return false
		return a.team == u.team or sk.get("harm_foe", false)
	if sk.kind in ["cleanse", "mend"]:
		var a = Board.unit_at(s, c)
		return a != null and a.team == u.team and d <= int(sk.range)
	if sk.kind in ["quake", "self"] or sk.get("self_target", false):
		return d == 0
	var other = Board.unit_at(s, c)
	if sk.kind == "step":
		return d == 1 and other == null and not Board.solid(s, db, c)
	if sk.kind == "ally":
		return other != null and other.team == u.team and other.id != u.id and other.hp > 0 and d <= int(sk.get("range", 1))
	if d == 0:
		return false
	var tt := Board.tile_tags(s, db, c)
	if sk.has("need_target") and (other == null or not sk.need_target.any(func(st): return C.has(s, other, st))):
		return false
	if sk.get("wind", false) and Mods.get_mod(s, u.team, "wind_lock", false) and Board.toward(u.pos, c) != u.facing:
		return false
	match sk.kind:
		"melee":
			if shape == "line":
				return _melee_line_ok(s, db, u, sk, c, other)
			if shape == "row":
				# 横扫:瞄准贴身格(可有单位或可破物)
				if d != 1:
					return false
				return other != null or "breakable" in tt
			if other == null and not "breakable" in tt:
				return false
			if d == 1:
				return true
			var dir := Board.line_dir(u.pos, c)
			if not can_run(s, db, u, sk) or dir == Vector2i.ZERO or d - 1 > C.stat(db, u, "move", s):
				return false
			for i in range(1, d):
				var p: Vector2i = u.pos + dir * i
				if Board.solid(s, db, p) or Board.unit_at(s, p) != null:
					return false
			return true
		"terrain":
			return d <= int(sk.range) and other == null and sk.get("need_all", []).all(func(t): return t in tt) \
				and not sk.get("need_none", []).any(func(t): return t in tt)
	# line 远程/范围:必须四向直线且在长度内
	if shape == "line":
		var length: int = int(sk.get("length", sk.get("range", 1)))
		var dir := Board.line_dir(u.pos, c)
		if dir == Vector2i.ZERO or d > length or d > Ranges.skill_range(s, u, sk):
			return false
		# 瞄准线上任意一格即可(效果打整条)
		return true
	# need_clear 用八向步数,不能先用曼哈顿距离把斜向射拒掉。
	if sk.get("need_clear", false):
		return sk.kind == "ranged" and _clear_shot(s, db, u, sk, c, other)
	if d > Ranges.skill_range(s, u, sk):
		return false
	match sk.kind:
		"ranged":
			if sk.has("status") or sk.has("push") or sk.get("throw", false) or sk.get("shot", false) or sk.get("throw_weapon", false):
				return other != null and (not sk.get("throw", false) or rubble_near(s, db, u) != null)
			if sk.get("element", "") == "lightning":
				return other != null or "breakable" in tt
			return other != null or not Board.solid(s, db, c)
	return true

## 近战直线(冲刺斩):目标在 length 内四向直线,路径无墙;需腿未封(needs 已由 usable 检查)。
static func _melee_line_ok(s: Dictionary, db: Dictionary, u: Dictionary, sk: Dictionary, c: Vector2i, other) -> bool:
	var length: int = C.line_reach(s, db, u, sk)
	var dir := Board.line_dir(u.pos, c)
	var d := Board.dist(u.pos, c)
	if C.crippled(s, u, "leg"):
		length = mini(length, 1)
	if dir == Vector2i.ZERO or d < 1 or d > length:
		return false
	if other == null and not "breakable" in Board.tile_tags(s, db, c):
		# 允许瞄准空格若线上有敌人? 简化:必须瞄准有单位/可破物的格
		return false
	for i in range(1, d):
		var p: Vector2i = u.pos + dir * i
		if Board.solid(s, db, p):
			return false
	return true

## 光射一类:八向直线(四正向或45度斜向),中途不能有墙或单位,斜向不能穿墙角。目标格可以是单位或非实心空地。
static func _clear_shot(s: Dictionary, db: Dictionary, u: Dictionary, sk: Dictionary, c: Vector2i, other) -> bool:
	var dir := Ranges.oct_dir(u.pos, c)
	var steps: int = Ranges.oct_steps(u.pos, c)
	if dir == Vector2i.ZERO or steps < 1 or steps > Ranges.skill_range(s, u, sk):
		return false
	var at: Vector2i = u.pos
	for i in range(1, steps):
		if Ranges.cuts_corner(s, db, at, dir):
			return false
		at += dir
		if Board.solid(s, db, at) or Board.unit_at(s, at) != null:
			return false
	if Ranges.cuts_corner(s, db, at, dir):
		return false
	return other != null or not Board.solid(s, db, c)
