## 技能效果结算(按 kind 分派)。敌我同规则:击退/火焰/震地命中任何单位。
extends RefCounted

const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const React = preload("res://core/react.gd")
const Body = preload("res://core/body.gd")
const T = preload("res://core/targeting.gd")
const Mods = preload("res://core/mods.gd")
const Binds = preload("res://core/binds.gd")
const Ranges = preload("res://core/ranges.gd")
const Track = preload("res://core/track.gd")
const Aim = preload("res://core/aim.gd")
const SkTree = preload("res://core/tree.gd")

static func cast(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, sk: Dictionary, c: Vector2i, part: String) -> void:
	var tgt = Board.unit_at(s, c)
	if sk.has("bind"):
		part = sk.bind
	elif tgt != null and not part in C.aim_parts(s, db, tgt):
		var az: String = str(s.get("aim", {}).get("zone", ""))
		if not az in Aim.GAPS:
			part = ""
	var power: int = int(sk.get("power", 0)) + C.stat(db, u, "power")
	if u.team == "enemy" and int(sk.get("power", 0)) > 0:
		power = maxi(power + int(db.difficulty[db.config.difficulty].get("enemy_power_add", 0)), 1)
	power = _power_hooks(s, db, u, sk, tgt, power)
	power = SkTree.tune_power(u, sk, power)
	if u.get("late_said", false):
		ev.append({"t": "text", "id": u.id, "s": "起晚了"})
		u.erase("late_said")
	ev.append({"t": "cast", "id": u.id, "skill": sk.name, "c": c})
	if C.has(s, u, "blind") and sk.kind in ["melee", "ranged", "area", "quake"]:
		@warning_ignore("integer_division")
		power -= power / 2
		if not sk.has("bind"):
			part = ""
		ev.append({"t": "text", "id": u.id, "s": "致盲:失准"})
	# 手残:物理近战威力减半,至少还剩1。盾挡不在这里改。
	if sk.kind == "melee" and str(sk.get("category", "physical")) == "physical" and C.crippled(s, u, "arm") and power > 0:
		@warning_ignore("integer_division")
		power = maxi(int(power / 2), 1)
	if sk.kind in ["heal", "cleanse", "mend"]:
		_support(s, db, ev, u, sk, tgt)
		return
	if tgt != null and tgt != u and sk.kind == "ranged" and sk.get("category", "") == "magic" \
			and "reflect_magic" in C.tags(s, db, tgt) and not Binds.bound(s, db, tgt, "head"):
		ev.append({"t": "text", "id": tgt.id, "s": "魔镜反射!"})
		tgt = u
		c = u.pos
		part = ""
	if c != u.pos:
		u.facing = Board.toward(u.pos, c)
	var el: String = sk.get("element", "")
	var src := 1.0
	if el != "":
		var ct := C.tags(s, db, u)
		if el == "fire" and Mods.actor_mod(s, "fire_ignores_wet", false):
			ct = ct.filter(func(x): return x != "wet")
		var cr := React.resolve(db, el, "caster", ct)
		src = cr.mult
		for t in cr.texts:
			ev.append({"t": "text", "id": u.id, "s": t})
	if tgt != null and tgt != u and sk.kind in ["melee", "ranged"] and C.blocked(db, tgt, u.pos if Board.dist(u.pos, c) <= 1 or sk.kind == "ranged" else c - Board.line_dir(u.pos, c), sk):
		if C.shield_yields(db, tgt, sk, s):
			C.crack_shield(s, db, ev, tgt)
			ev.append({"t": "dmg", "id": tgt.id, "n": 0, "mult": 0.0, "part": "torso", "armor": 0, "severe": false, "blocked": true, "cracked": true})
		else:
			ev.append({"t": "text", "id": tgt.id, "s": "盾挡!"})
			var sh := C.front_shield(db, tgt)
			if sh != "" and not tgt.get("dented", {}).has(sh):
				ev.append({"t": "text", "id": tgt.id, "s": "盾凹了!"})
			elif sh != "" and Mods.get_mod(s, tgt.team, "shield_hold", false) and not tgt.get("shield_firm", {}).has(sh):
				if not tgt.has("shield_firm"):
					tgt.shield_firm = {}
				tgt.shield_firm[sh] = true
				ev.append({"t": "text", "id": tgt.id, "s": "厚面!"})
			C.dent_shield(db, tgt)
			ev.append({"t": "dmg", "id": tgt.id, "n": 0, "mult": 0.0, "part": "torso", "armor": 0, "severe": false, "blocked": true})
		if sk.kind == "melee":   # 只有近战助跑会真的跑到对方面前;远程被挡不移动施法者(旧 bug:远程被挡会把施法者"吸"到石面前)
			_run_up(s, ev, u, c)
		return
	match sk.kind:
		"melee":
			var shape := Ranges.shape_of(sk)
			if shape in ["row", "line"]:
				_melee_shape(s, db, ev, u, sk, c, part, power)
				return
			var run := _run_up(s, ev, u, c)
			var dir := Board.line_dir(u.pos, c)
			var speed: int = int(sk.get("push_speed", db.config.physics.min_speed)) + run
			power += run * (int(db.config.physics.run_bonus_per_cell) + int(Mods.actor_mod(s, "run_bonus", 0)))
			if tgt == null:
				C.element_tile(s, db, ev, c, "impact")
				return
			_melee_one(s, db, ev, u, sk, tgt, power, part, dir, speed)
			var rx: int = int(Mods.actor_mod(s, "run_expose", 0))
			if rx > 0 and run >= rx:
				if tgt.hp > 0:
					ev.append({"t": "text", "id": tgt.id, "s": "冲势撞开架势!"})
					C.expose(s, db, ev, tgt)
				ev.append({"t": "text", "id": u.id, "s": "收不住脚"})
				C.expose(s, db, ev, u)
		"quake":
			s.blow = Aim.style_of(sk, u, db)
			for d in Board.DIRS:
				var v = Board.unit_at(s, u.pos + d)
				if v != null:
					C.hit(s, db, ev, v, power)
					if v.hp > 0:
						C.knock(s, db, ev, v, d, 0, int(sk.push_cells))
			s.erase("blow")
		"self":
			if sk.get("patch", false):
				_patch_gear(s, db, ev, u, sk)
			else:
				if str(sk.get("status", "")) == "guard_stance":
					_face_foe(s, u)
				C.set_status(s, db, ev, u, sk.status)
		"ally":
			if tgt == null or tgt.team != u.team or tgt.hp <= 0:
				return
			if sk.get("cover", false):
				u.cover_for = tgt.id
				C.set_status(s, db, ev, u, str(sk.get("status", "covering")))
				ev.append({"t": "text", "id": tgt.id, "s": "被掩护"})
		"step":
			if Board.unit_at(s, c) != null or Board.solid(s, db, c):
				return
			var path := [c]
			ev.append({"t": "move", "id": u.id, "path": path})
			u.facing = Board.toward(u.pos, c)
			u.pos = c
			u.moved = true
			if str(sk.get("status", "")) != "":
				C.set_status(s, db, ev, u, sk.status)
		"terrain":
			var t := Board.tile(s, c)
			t.type = sk.into
			t.st.clear()
			t.erase("brace")
			if sk.into == "wall":
				var brace: int = int(Mods.actor_mod(s, "wall_brace", 0))
				if brace > 0:
					t.brace = brace
			ev.append({"t": "tile", "c": c, "into": sk.into})
		"ranged":
			_ranged(s, db, ev, u, sk, c, tgt, power, part, src)
		"area":
			var cells: Array = Ranges.aoe_cells(u.pos, c, sk)
			var gusted: Array = []
			for p in cells:
				if not Board.inside(s, p):
					continue
				if el != "":
					C.element_tile(s, db, ev, p, el)
				var v = Board.unit_at(s, p)
				var wet0: bool = v != null and C.has(s, v, "wet")
				if v != null:
					if el != "":
						C.element_unit(s, db, ev, v, el, power, part if p == c else "", src)
						if el == "fire" and C.high_fire(sk):
							C.try_ignite(s, db, ev, v, wet0)
					elif power > 0:
						s.blow = Aim.style_of(sk, u, db)
						C.hit(s, db, ev, v, power, part if p == c else "")
						s.erase("blow")
					if sk.has("push") and v.hp > 0:
						C.knock(s, db, ev, v, _wind_dir(s, u, p, c, sk), 0, _wind_dist(s, sk))
						gusted.append(v)
				if el == "fire" and C.high_fire(sk):
					C.leave_fire_floor(s, db, ev, p, int(sk.get("floor_extra", 0)))
				if el == "water" and Mods.actor_mod(s, "water_freezes", false):
					C.element_tile(s, db, ev, p, "ice")
					if v != null:
						C.element_unit(s, db, ev, v, "ice", 0)
			if sk.get("wind", false) and Mods.actor_mod(s, "wind_carry", false):
				_wind_carry(s, db, ev, u, sk, c, cells)
			_gust_allies(s, db, ev, u, sk, cells, gusted)


## 近战单体结算(命中/吸血/束缚/击退/破甲技)。
static func _melee_one(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, sk: Dictionary, tgt: Dictionary, power: int, part: String, dir: Vector2i, speed: int) -> void:
	if sk.get("pry", false):
		C.pry(db, ev, tgt, part if part != "" else "torso", s)
		return
	var hp0: int = tgt.hp
	var hit_part: String = part
	if sk.get("strip_armor", false) and hit_part == "":
		hit_part = "torso"
	var force: bool = sk.get("vital_strike", false)
	if force:
		hit_part = "head" if "head" in C.bare_parts(db, tgt) and Binds.has_part(db, tgt, "head") else "torso"
	var zones: Array = s.get("aim", {}).get("zones", [])
	var n: int = int(sk.get("hits", 1))
	if s.has("aim"):
		n = maxi(n, Aim.execute_hits(sk))
	n = maxi(n, zones.size())
	var last_part: String = hit_part
	s.blow = Aim.style_of(sk, u, db)
	s.swing = "melee"
	for i in n:
		var zp: String = str(zones[i]) if i < zones.size() else ""
		if zp != "" and Aim.is_empty(zp):
			continue
		var hp: String = Aim.part_of(zp) if zp != "" else hit_part
		if s.has("aim") and zp != "":
			s.aim.zone = zp
		C.hit(s, db, ev, tgt, power, hp, 1.0, "phys", false, force)
		last_part = hp
	s.erase("blow")
	s.erase("swing")
	# 引雏:抱着蛋的近战打实了,目标进入破绽。没蛋、没打中、远程不走这里。
	if u.get("egg") != null and tgt.hp > 0 and tgt.hp < hp0 and tgt.team != u.team and Mods.get_mod(s, u.team, "egg_mark", false):
		ev.append({"t": "text", "id": tgt.id, "s": "引雏!"})
		C.expose(s, db, ev, tgt)
	var steal: int = int(Mods.actor_mod(s, "melee_lifesteal", 0))
	if steal > 0 and tgt.hp < hp0 and tgt.team != u.team:
		C.heal(ev, u, steal, s)
	if tgt.hp > 0 and last_part != "" and (sk.has("bind") or db.config.bind.melee_binds):
		Binds.apply(s, db, ev, tgt, last_part)
	var swap := str(Mods.actor_mod(s, "trade_bind", ""))
	if swap != "" and tgt.team != u.team and tgt.hp < hp0:
		ev.append({"t": "text", "id": u.id, "s": "折腕!"})
		if tgt.hp > 0:
			Binds.apply(s, db, ev, tgt, swap)
		Binds.apply(s, db, ev, u, swap)
	if sk.get("strip_armor", false) and tgt.hp > 0:
		C.strip_armor(db, ev, tgt, last_part if last_part != "" else "torso", s)
	if tgt.hp > 0 and sk.has("push_fixed"):
		C.knock(s, db, ev, tgt, dir, 0, int(sk.push_fixed))
		if sk.get("push_ignite", false) and tgt.hp > 0 and "fire" in Board.tile_tags(s, db, tgt.pos) and not C.has(s, tgt, "wet"):
			ev.append({"t": "text", "id": tgt.id, "s": "推进火里!"})
			C.set_status(s, db, ev, tgt, "burning")
	elif tgt.hp > 0 and speed > 0:
		C.knock(s, db, ev, tgt, dir, Body.weight(db, u) * speed)
	_conduct_wet(s, db, ev, u, sk, tgt)
	_spark(s, db, ev, u, tgt.pos)

## 导电兵器砸/刺到湿目标或湿地时，走同一条雷反应：可触电并露出破绽。
static func _conduct_wet(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, sk: Dictionary, tgt: Dictionary) -> void:
	if tgt == null or tgt.hp <= 0 or tgt == u:
		return
	if str(sk.get("category", "physical")) != "physical" or sk.get("kind", "") != "melee":
		return
	if not _wields_conductive(db, u):
		return
	var wet: bool = C.has(s, tgt, "wet") or "wet" in Board.tile_tags(s, db, tgt.pos)
	if not wet:
		return
	ev.append({"t": "text", "id": tgt.id, "s": "刃上引雷!"})
	C.element_unit(s, db, ev, tgt, "lightning", 0)

static func _wields_conductive(db: Dictionary, u: Dictionary) -> bool:
	for e in u.equip:
		if u.get("broken", {}).has(e):
			continue
		var eq: Dictionary = db.equipment[e]
		if str(eq.get("slot", "")) != "weapon":
			continue
		if str(eq.get("material", "")) == "copper":
			return true
	return false

## 烬石:这一击在目标脚下留 1 回合火焰地板。水和泥上不留。
static func _spark(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, c: Vector2i) -> void:
	if not bool(u.get("hot", false)) or c == u.pos or not Board.inside(s, c):
		return
	var t: Dictionary = Board.tile(s, c)
	if t.type in ["puddle", "mud", "ice", "snow"]:
		return
	if db.tiles[t.type].get("tags", []).has("solid"):
		return
	if t.st.has("fire"):
		return
	t.st["fire"] = s.round + int(db.config.fire.get("floor_rounds", 1))
	ev.append({"t": "text", "id": u.id, "s": "烬石留火"})

## 近战形状:row 横扫 / line 冲刺斩(沿途全打,并助跑到目标前)。
static func _melee_shape(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, sk: Dictionary, c: Vector2i, part: String, power: int) -> void:
	var shape := Ranges.shape_of(sk)
	var dir := Board.line_dir(u.pos, c)
	if dir == Vector2i.ZERO:
		dir = Board.toward(u.pos, c)
	var run := 0
	if shape == "line" and Board.dist(u.pos, c) > 1:
		run = _run_up(s, ev, u, c)
		power += run * (int(db.config.physics.run_bonus_per_cell) + int(Mods.actor_mod(s, "run_bonus", 0)))
	elif shape == "row" and c != u.pos:
		u.facing = dir
	var cells: Array = Ranges.aoe_cells(u.pos, c, sk)
	# line: 助跑后仍按原瞄准方向的整条线(从起跑前位置算过则用当前面向)
	if shape == "line":
		var length: int = C.line_reach(s, db, u, sk)
		if length > int(sk.get("length", sk.get("range", 2))):
			ev.append({"t": "text", "id": u.id, "s": "弃盔冲!"})
		var origin: Vector2i = u.pos - dir * run if run > 0 else u.pos
		cells = []
		for i in range(1, length + 1):
			cells.append(origin + dir * i)
	var speed: int = int(sk.get("push_speed", 0))
	var primary = Board.unit_at(s, c)
	for p in cells:
		if not Board.inside(s, p):
			continue
		var v = Board.unit_at(s, p)
		if v == null:
			continue
		var use_part: String = part if v == primary else ""
		_melee_one(s, db, ev, u, sk, v, power, use_part, dir, speed)

## 治疗/净化/包扎:目标为我方单位。
static func _support(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, sk: Dictionary, tgt) -> void:
	if tgt == null:
		return
	match sk.kind:
		"heal":
			if tgt.team != u.team:
				if sk.get("harm_foe", false):
					C.hit(s, db, ev, tgt, int(sk.power) + C.stat(db, u, "power"), "", 1.0, "magic")
				return
			var bonus: int = int(Mods.actor_mod(s, "heal_bonus", 0))
			for e in u.equip:
				if not u.broken.has(e):
					bonus += int(db.equipment[e].get("heal_bonus", 0))
			C.heal(ev, tgt, int(sk.power) + bonus, s)
			if Mods.actor_mod(s, "heal_wet", false) and tgt.hp > 0:
				ev.append({"t": "text", "id": tgt.id, "s": "潮疗!"})
				C.set_status(s, db, ev, tgt, "wet")
			if Mods.actor_mod(s, "heal_sprout", false) and Board.tile(s, tgt.pos).type in ["floor", "dirt"]:
				Board.tile(s, tgt.pos).type = "grass"
				Board.tile(s, tgt.pos).st.clear()
				ev.append({"t": "tile", "c": tgt.pos, "into": "grass"})
		"cleanse":
			var n := 0
			for k in db.config.cleanse:
				if tgt.st.has(k):
					tgt.st.erase(k)
					n += 1
			ev.append({"t": "text", "id": tgt.id, "s": "净化" if n > 0 else "无异常"})
		"mend":
			var n := mini(int(sk.power), int(tgt.base_hp) - int(tgt.max_hp))
			tgt.max_hp += n
			tgt.hp += n
			var worst := ""
			for p in tgt.wounds:
				if worst == "" or int(tgt.wounds[p]) > int(tgt.wounds[worst]):
					worst = p
			if worst != "":
				tgt.wounds[worst] = int(tgt.wounds[worst]) - 1
				if int(tgt.wounds[worst]) < int(db.config.wound.threshold):
					tgt.disabled.erase(worst)
				if int(tgt.wounds[worst]) <= 0:
					tgt.wounds.erase(worst)
			ev.append({"t": "mend", "id": tgt.id, "n": n, "part": worst})

## 遗物"连锁":额外打 n 个 2 格内的敌方单位(按距离)。
static func _chain(s: Dictionary, u: Dictionary, c: Vector2i, hit: Array, n: int) -> Array:
	if n <= 0:
		return []
	var cand: Array = s.units.filter(func(v): return v.hp > 0 and v.team != u.team and not v in hit and Board.dist(v.pos, c) <= 2)
	cand.sort_custom(func(a, b): return Board.dist(a.pos, c) < Board.dist(b.pos, c))
	return cand.slice(0, n)

## 助跑:沿直线移动到目标前一格,算作本回合移动。返回助跑格数。
static func _run_up(s: Dictionary, ev: Array, u: Dictionary, c: Vector2i) -> int:
	if C.crippled(s, u, "leg"):
		return 0
	var run := Board.dist(u.pos, c) - 1
	if run <= 0:
		return 0
	var dir := Board.line_dir(u.pos, c)
	var path := []
	for i in range(1, run + 1):
		path.append(u.pos + dir * i)
	ev.append({"t": "move", "id": u.id, "path": path})
	u.pos = c - dir
	u.moved = true
	return run

static func _ranged(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, sk: Dictionary, c: Vector2i, tgt, power: int, part: String, src: float) -> void:
	if part == "" and s.has("aim"):
		var zp: String = str(s.aim.get("zone", ""))
		if zp != "" and not Aim.is_empty(zp):
			part = Aim.part_of(zp)
	var el: String = sk.get("element", "")
	if sk.get("shot", false):
		C.hit(s, db, ev, tgt, power, part)
	elif sk.get("throw_weapon", false):
		var w := T.weapon(db, u)
		C.hit(s, db, ev, tgt, power, part)
		u.equip.erase(w)
		ev.append({"t": "text", "id": u.id, "s": "掷出" + db.equipment[w].name})
		Track.drop_item(s, ev, c, w, u.id)
	elif sk.get("throw", false):
		var r = T.rubble_near(s, db, u)
		Board.tile(s, r).st.erase("rubble")
		ev.append({"t": "tile", "c": r, "into": ""})
		C.hit(s, db, ev, tgt, power, part)
	elif sk.has("push"):
		var gusted: Array = []
		if tgt != null and tgt.hp > 0:
			C.knock(s, db, ev, tgt, _wind_dir(s, u, c, c, sk), 0, _wind_dist(s, sk))
			gusted.append(tgt)
		if sk.get("wind", false) and Mods.actor_mod(s, "wind_carry", false):
			_wind_carry(s, db, ev, u, sk, c, [c])
		_gust_allies(s, db, ev, u, sk, [c], gusted)
	elif sk.has("status"):
		if power > 0:
			C.hit(s, db, ev, tgt, power, part, 1.0, "magic")
		C.set_status(s, db, ev, tgt, sk.status)
	elif el == "lightning":
		var cells := []
		var hit := conducted(s, db, c, cells)
		hit += _chain(s, u, c, hit, int(Mods.actor_mod(s, "chain_lightning", 0)))
		for v in hit:
			C.element_unit(s, db, ev, v, el, power, part if v == tgt else "", src)
		# 雷把沿途的水电干(水洼→空地,湿状态消失;泥仍是泥)
		if not c in cells:
			cells.append(c)
		for p in cells:
			C.element_tile(s, db, ev, p, el)
	else:
		var wet0: bool = tgt != null and C.has(s, tgt, "wet")
		C.element_tile(s, db, ev, c, el)
		if tgt != null:
			C.element_unit(s, db, ev, tgt, el, power, part, src)
		if el == "fire" and C.high_fire(sk):
			C.leave_fire_floor(s, db, ev, c)
			if tgt != null:
				C.try_ignite(s, db, ev, tgt, wet0)

## 雷的传导:从目标格出发,沿"湿"地块/湿或导电单位(铁甲/史莱姆)扩散,返回被击中的单位。
static func conducted(s: Dictionary, db: Dictionary, c: Vector2i, cells: Array = []) -> Array:
	var tag: String = db.reactions.elements.lightning.conduct
	var hit := []
	var first = Board.unit_at(s, c)
	if first != null:
		hit.append(first)
	var conductive := func(p: Vector2i) -> bool:
		var v = Board.unit_at(s, p)
		if tag in Board.tile_tags(s, db, p) or Track.rod_at(s, db, p):
			return true
		if v == null:
			return false
		var vt := C.tags(s, db, v)
		return tag in vt or "conductive" in vt
	if not conductive.call(c):
		return hit
	var seen := {c: true}
	var q := [c]
	while not q.is_empty():
		var p: Vector2i = q.pop_front()
		cells.append(p)
		var v = Board.unit_at(s, p)
		if v != null and not v in hit:
			hit.append(v)
		for d in Board.DIRS:
			var n: Vector2i = p + d
			if Board.inside(s, n) and not seen.has(n):
				seen[n] = true
				if conductive.call(n) or (Board.unit_at(s, n) != null and Board.unit_at(s, p) != null and "conductive" in C.tags(s, db, Board.unit_at(s, p))):
					if conductive.call(n):
						q.append(n)
					elif not Board.unit_at(s, n) in hit:
						hit.append(Board.unit_at(s, n))
	return hit


## 条件威力钩子(遗物/装备)。无条件平坦加攻不走这里。
static func _power_hooks(s: Dictionary, db: Dictionary, u: Dictionary, sk: Dictionary, tgt, power: int) -> int:
	if int(sk.get("power", 0)) <= 0 and sk.kind not in ["melee", "ranged", "area", "quake"]:
		return power
	if Mods.actor_mod(s, "power_if_full_hp", 0) and u.hp >= u.max_hp:
		power += int(Mods.actor_mod(s, "power_if_full_hp", 0))
	if Mods.actor_mod(s, "power_if_hurt_melee", 0) and sk.kind == "melee" and u.hp * 2 <= u.max_hp:
		power += int(Mods.actor_mod(s, "power_if_hurt_melee", 0))
	if Mods.actor_mod(s, "power_if_wet_lightning", 0) and sk.get("element", "") == "lightning" and C.has(s, u, "wet"):
		power += int(Mods.actor_mod(s, "power_if_wet_lightning", 0))
	if tgt != null and Mods.actor_mod(s, "power_vs_conductive", 0) and "conductive" in C.tags(s, db, tgt):
		power += int(Mods.actor_mod(s, "power_vs_conductive", 0))
	if Mods.actor_mod(s, "first_hit_power", 0) and not s.get("first_hit_done", {}).get(u.team, false):
		power += int(Mods.actor_mod(s, "first_hit_power", 0))
		if not s.has("first_hit_done"):
			s.first_hit_done = {}
		s.first_hit_done[u.team] = true
	if int(u.get("late", 0)) > 0:
		power = maxi(0, power - int(u.late))
		u.late = 0
		u.late_said = true
	if sk.kind == "melee":
		power += int(load("res://core/sign.gd").hook(db, u, "melee_power", 0))
	return power

## 风推格数。裂风:风技再多推 wind_bonus 格。非风的固定推不受影响。
static func _wind_dist(s: Dictionary, sk: Dictionary) -> int:
	var n := int(sk.get("push", 0))
	if sk.get("wind", false):
		n += int(Mods.actor_mod(s, "wind_bonus", 0))
	return n

## 裂风:目标格四邻的友军也被同一阵风推开。已经在风里的不再推第二次。
static func _gust_allies(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, sk: Dictionary, cells: Array, gusted: Array) -> void:
	if not sk.get("wind", false) or not Mods.actor_mod(s, "wind_allies", false):
		return
	var dist := _wind_dist(s, sk)
	if dist <= 0:
		return
	var extra: Array = []
	for p in cells:
		if not Board.inside(s, p):
			continue
		for d in Board.DIRS:
			var v = Board.unit_at(s, p + d)
			if v == null or v.hp <= 0 or v.id == u.id or v.team != u.team:
				continue
			if _gusted_id(gusted, v.id) or _gusted_id(extra, v.id):
				continue
			extra.append(v)
	for v in extra:
		ev.append({"t": "text", "id": v.id, "s": "友军挨风!"})
		C.knock(s, db, ev, v, _wind_dir(s, u, v.pos, v.pos, sk), 0, dist)

static func _gusted_id(arr: Array, id: String) -> bool:
	for g in arr:
		if g.id == id:
			return true
	return false

## 风向:默认从施法者吹向该格;逆风旗锁定为施法者面朝方向。
static func _wind_dir(s: Dictionary, u: Dictionary, p: Vector2i, c: Vector2i, sk: Dictionary) -> Vector2i:
	if sk.get("wind", false) and Mods.actor_mod(s, "wind_lock", false):
		return u.facing
	var kd := Board.toward(u.pos, p)
	return kd if kd != Vector2i.ZERO else Board.toward(u.pos, c)

## 逆风旗:风把受风格上的火与水(湿地面/水洼)沿风向吹出 1 格。先收集再落地,避免同一阵风连吹多格。
static func _wind_carry(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, sk: Dictionary, c: Vector2i, cells: Array) -> void:
	var moves := []
	for p in cells:
		if not Board.inside(s, p):
			continue
		var n: Vector2i = p + _wind_dir(s, u, p, c, sk)
		if n == p or not Board.inside(s, n) or Board.solid(s, db, n):
			continue
		if Board.tile(s, p).st.has("fire"):
			moves.append([p, n, "fire"])
		if "wet" in Board.tile_tags(s, db, p):
			moves.append([p, n, "water"])
	for m in moves:
		Board.tile(s, m[0]).st.erase("fire" if m[2] == "fire" else "wet")
		ev.append({"t": "tile", "c": m[0], "into": ""})
		ev.append({"t": "tile_text", "c": m[1], "s": "风卷火!" if m[2] == "fire" else "风卷水!"})
		# 被吹来的火星不挑地面(湿地会被蒸干而不着)
		if m[2] == "fire" and not "wet" in Board.tile_tags(s, db, m[1]):
			Board.tile(s, m[1]).st["fire"] = s.round + int(db.config.fire.tile_rounds)
			ev.append({"t": "tile", "c": m[1], "into": ""})
		else:
			C.element_tile(s, db, ev, m[1], m[2])
		var v = Board.unit_at(s, m[1])
		if v != null:
			C.element_unit(s, db, ev, v, m[2], 0)

## 雷技能瞄准 center 时,只标结构性导电:连通水面、避雷针,以及铁甲等导电单位。
## 只是湿(湿地状态、泥的湿标签、湿身)不标电,湿+雷留给玩家自己发现。结算不改。
## 干燥且不导电的单位即使被邻格溅到也不算。范围雷只看形状内,不沿网络再外扩。
static func volt_marks(s: Dictionary, db: Dictionary, u: Dictionary, sk: Dictionary, center: Vector2i) -> Dictionary:
	var out := {"cells": [], "ids": []}
	if sk.get("element", "") != "lightning":
		return out
	var seen_c := {}
	var seen_i := {}
	var add_cell := func(p: Vector2i) -> void:
		if seen_c.has(p) or not Board.inside(s, p):
			return
		if not (C.is_water_tile(s, db, p) or Track.rod_at(s, db, p)):
			return
		seen_c[p] = true
		out.cells.append(p)
	var add_unit := func(v) -> void:
		if v == null or seen_i.has(v.id):
			return
		if not ("conductive" in C.tags(s, db, v)):
			return
		seen_i[v.id] = true
		out.ids.append(v.id)
	if sk.kind == "ranged":
		var c := center
		var tgt = Board.unit_at(s, c)
		if tgt != null and tgt != u and sk.get("category", "") == "magic" \
				and "reflect_magic" in C.tags(s, db, tgt) and not Binds.bound(s, db, tgt, "head"):
			c = u.pos
		var net: Array = []
		var hit: Array = conducted(s, db, c, net)
		for p in net:
			add_cell.call(p)
			add_unit.call(Board.unit_at(s, p))
		for v in hit:
			add_unit.call(v)
	elif sk.kind == "area":
		for p in Ranges.aoe_cells(u.pos, center, sk):
			if not Board.inside(s, p):
				continue
			add_cell.call(p)
			add_unit.call(Board.unit_at(s, p))
	return out

static func _face_foe(s: Dictionary, u: Dictionary) -> void:
	var best = null
	var bd := 99
	for v in s.units:
		if v.hp <= 0 or v.team == u.team:
			continue
		var d := Board.dist(u.pos, v.pos)
		if d < bd:
			bd = d
			best = v
	if best != null:
		u.facing = Board.toward(u.pos, best.pos)

static func _patch_gear(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, sk: Dictionary) -> void:
	var rounds: int = int(sk.get("patch_rounds", db.config.get("defense", {}).get("patch_rounds", 2)))
	if not u.has("patch"):
		u.patch = {}
	for e in u.equip:
		if not u.broken.has(e):
			continue
		u.broken.erase(e)
		u.patch[e] = s.round + rounds
		ev.append({"t": "text", "id": u.id, "s": "加固" + str(db.equipment.get(e, {}).get("name", e))})
		return
	ev.append({"t": "text", "id": u.id, "s": "没有破损的装备"})
