## 瞄准小游戏(纯函数,数据见 data/aim.json):正面剪影分区、Scheme A 准星、技巧/操控 → 窗口/手感/热区、攻击形状覆盖判定、模拟玩家。
## 只决定"打中哪个部位/子区";伤害、护甲、元素材质反应仍走 combat.hit / element_unit。
## Scheme A:准星不自动晃,玩家用全屏摇杆放形状;松手按虚影覆盖结算。超时或完全盖不中 = miss(0 伤,不敞门)。
extends RefCounted

const C = preload("res://core/combat.gd")
const Binds = preload("res://core/binds.gd")
const Ranges = preload("res://core/ranges.gd")
const Mods = preload("res://core/mods.gd")

## 落点区 → 部位。glance/miss = 不命中任何热区。outer = 躯干外圈(大、现行要害)。
const PART_OF := {"core": "torso", "outer": "torso", "head": "head", "eye": "head", "seam": "torso",
	"arm_seam_l": "arm", "arm_seam_r": "arm", "leg_seam_l": "leg", "leg_seam_r": "leg",
	"arm": "arm", "leg": "leg", "glance": "", "miss": ""}
const EMPTY := ["glance", "miss"]
## 眼孔=头;seam=躯干甲缝;arm/leg_seam=四肢甲上的窄缝。突刺友好,斩/砸蹭甲就作废。
const GAPS := ["eye", "seam", "arm_seam_l", "arm_seam_r", "leg_seam_l", "leg_seam_r"]
const STYLE_CN := {"slash": "斜斩", "thrust": "突刺", "smash": "砸", "thrust_5": "五连突刺",
	"twin_slash": "双排斜斩", "line": "线", "cross": "十字", "row": "横排", "square": "方阵"}
const MULTI_PRIMS := ["thrust_5", "twin_slash"]
const AREA_SHAPES := ["slash", "smash", "line", "cross", "row", "square"]

## 敌方瞄准落点统计(模拟输出用)。
static var enemy_log := {}

static func part_of(zone: String) -> String:
	return PART_OF.get(zone, "")

static func gap_name(gid: String) -> String:
	if gid == "eye":
		return "眼孔"
	if "seam" in gid:
		return "甲缝"
	return gid

static func is_empty(zone: String) -> bool:
	return zone in EMPTY

## 物理用技巧(skill),魔法用操控(control)。
static func stat_key(sk: Dictionary) -> String:
	return "control" if sk.get("category", "") == "magic" else "skill"

## 点数 → 窗口时长(秒)、旧 sway 速度(Scheme A 不用)、热区放大、摇杆手感。
static func params(db: Dictionary, points: int) -> Dictionary:
	var p: Dictionary = db.aim.params
	var k := clampi(points, 0, int(p.max_points))
	var z: Dictionary = db.aim.get("zoom", {})
	return {"time": float(p.base_time) + float(p.time_per_point) * k,
		"speed": float(p.speed_base) * pow(float(p.speed_decay), k),
		"hot": minf(1.0 + float(p.hot_per_point) * k, float(p.hot_cap)),
		"ease": float(p.get("ease_base", 0.86)) * pow(float(p.get("ease_grow", 1.08)), k),
		"zoom_near": float(z.get("near", 0.11)) + float(z.get("near_per", 0.04)) * k,
		"zoom_max": minf(float(z.get("max", 1.35)) + float(z.get("max_per", 0.14)) * k, float(z.get("cap", 2.2))),
		"points": k}

static func params_for(db: Dictionary, u: Dictionary, sk: Dictionary, s: Dictionary = {}) -> Dictionary:
	var p: Dictionary = params(db, C.stat(db, u, stat_key(sk), s))
	if stat_key(sk) == "skill":
		var extra := int(load("res://core/sign.gd").hook(db, u, "skill_window", 0))
		if extra > 0:
			p.time = float(p.time) + float(db.aim.params.time_per_point) * extra
	if s.is_empty():
		return p
	var team := str(u.get("team", ""))
	var extra_t := float(Mods.get_mod(s, team, "aim_time", 0.0))
	if extra_t > 0.0:
		p.time = float(p.time) + extra_t
	# 弃刃祭坛:这一场玩家追击破绽/甲缝时,瞄准窗口更长。杂兵不吃。
	if team == "player" and float(s.get("exec_extra", 0.0)) > 0.0:
		p.time = float(p.time) + float(s.exec_extra)
	var ease_m := float(Mods.get_mod(s, team, "aim_ease", 1.0))
	if ease_m > 1.001:
		p.ease = float(p.ease) * ease_m
	var hot_x := float(Mods.get_mod(s, team, "hot_extra", 0.0))
	if hot_x > 0.0:
		p.hot = float(p.hot) + hot_x
	var eye := float(Mods.get_mod(s, team, "eye_scale", 1.0))
	if eye > 1.001:
		p.eye = eye
	return p

## 出手形状:技能 strike_style > 武器 strike_style > shape 映射 > 近战斩 / 远程刺。
static func style_of(sk: Dictionary, u = null, db: Dictionary = {}) -> String:
	var tagged: String = str(sk.get("strike_style", ""))
	if tagged != "":
		return tagged
	if u != null and not db.is_empty():
		for e in u.get("equip", []):
			if u.get("broken", {}).has(e):
				continue
			var eq: Dictionary = db.equipment.get(e, {})
			if str(eq.get("slot", "")) == "weapon" and str(eq.get("strike_style", "")) != "":
				return str(eq.strike_style)
	var mapped: String = str(db.get("aim", {}).get("shape_style", {}).get(Ranges.shape_of(sk), ""))
	if mapped != "":
		return mapped
	return "slash" if sk.get("kind", "") == "melee" else "thrust"

## 镜内几何:技能 strike_shape > 双斩 / 五连 > 魔法/横斩战场形状 > strike_style。
static func shape_of(sk: Dictionary, u = null, db: Dictionary = {}) -> String:
	var tagged: String = str(sk.get("strike_shape", ""))
	if tagged != "":
		return tagged
	if int(sk.get("parallel", 1)) > 1:
		return "twin_slash"
	var st: String = style_of(sk, u, db)
	if int(sk.get("hits", 1)) >= 5 and st == "thrust":
		return "thrust_5"
	var field: String = Ranges.shape_of(sk)
	if field in ["line", "cross", "row", "square"]:
		if sk.get("category", "") == "magic" or (sk.get("kind", "") == "melee" and field == "row"):
			return field
	return st if st != "" else "thrust"

## 这招会不会在追击破绽/裸露时进处决镜(排除束缚/撬甲/必中要害技)。
static func can_execute(sk: Dictionary) -> bool:
	if int(sk.get("power", 0)) <= 0:
		return false
	if not sk.get("kind", "") in ["melee", "ranged", "area"]:
		return false
	return not sk.has("bind") and not sk.get("vital_strike", false) and not sk.get("pry", false)

## 处决配置。缺字段时回落到普通 shape/style、全局 hot_mult、gap_shapes。
static func execute_of(sk: Dictionary, u = null, db: Dictionary = {}) -> Dictionary:
	var raw: Dictionary = sk.get("execute", {})
	if raw.is_empty() and sk.has("execute") and sk.execute is Dictionary:
		raw = sk.execute
	var shape: String = str(raw.get("shape", ""))
	if shape == "":
		shape = shape_of(sk, u, db)
	var hits: int = int(raw.get("hits", sk.get("hits", sk.get("parallel", 1))))
	if hits < 1:
		hits = 1
	if shape == "thrust" and hits >= 5:
		shape = "thrust_5"
	var style: String = str(raw.get("style", ""))
	if style == "":
		style = str(db.get("aim", {}).get("shape_style", {}).get(shape, ""))
	if style == "":
		if shape in ["thrust", "thrust_5", "line"]:
			style = "thrust"
		elif shape in ["slash", "twin_slash", "row", "cross"]:
			style = "slash"
		elif shape in ["smash", "square"]:
			style = "smash"
		else:
			style = style_of(sk, u, db)
	var gaps = raw.get("gaps", null)
	if gaps == null:
		gaps = shape in db.get("aim", {}).get("gap_shapes", ["thrust", "thrust_5", "line"])
	var mult: float = float(raw.get("mult", db.get("aim", {}).get("hot_mult", 3.5)))
	var out: Dictionary = raw.duplicate(true)
	out.shape = shape
	out.style = style
	out.hits = hits
	out.gaps = bool(gaps)
	out.mult = mult
	return out

static func execute_shape(sk: Dictionary, u = null, db: Dictionary = {}) -> String:
	return str(execute_of(sk, u, db).shape)

static func execute_style(sk: Dictionary, u = null, db: Dictionary = {}) -> String:
	return str(execute_of(sk, u, db).style)

static func execute_hits(sk: Dictionary, u = null, db: Dictionary = {}) -> int:
	return int(execute_of(sk, u, db).hits)

static func execute_mult(sk: Dictionary, db: Dictionary = {}) -> float:
	return float(execute_of(sk, null, db).mult)

static func execute_gaps(sk: Dictionary, db: Dictionary = {}) -> bool:
	return bool(execute_of(sk, null, db).gaps)

static func execute_label(sk: Dictionary, db: Dictionary = {}) -> String:
	var ex: Dictionary = execute_of(sk, null, db)
	var bits: Array = [STYLE_CN.get(str(ex.shape), str(ex.shape))]
	if int(ex.hits) > 1:
		bits.append("%d段" % int(ex.hits))
	bits.append("×%.1f" % float(ex.mult))
	bits.append("能打甲缝" if ex.gaps else "难打甲缝")
	return " ".join(bits)

static func resolve_shape(style: String, n: int = 1, explicit: String = "") -> String:
	if explicit != "":
		return explicit
	if n > 1:
		return "twin_slash"
	return style if style != "" else "thrust"

## Scheme A:不再自动李萨如晃动。保留函数以免旧调用报错,位移恒为 0。
static func sway(_db: Dictionary, _t: float, _pr: Dictionary, _phase: float = 0.0) -> Vector2:
	return Vector2.ZERO

static func pos(_db: Dictionary, _t: float, _pr: Dictionary, point: Vector2, _phase: float = 0.0) -> Vector2:
	return point

## 指向点的初始位置(超时不再按这里出手,一律打空)。
static func start(db: Dictionary) -> Vector2:
	return Vector2(float(db.aim.start[0]), float(db.aim.start[1]))

## 分区矩形;热区绕中心按 pr.hot 放大;style 再绕中心拉伸。
static func rect(db: Dictionary, zone: String, pr: Dictionary, style: String = "") -> Rect2:
	var z: Dictionary = db.aim.zones[zone]
	var r := Rect2(float(z.rect[0]), float(z.rect[1]), float(z.rect[2]), float(z.rect[3]))
	# 宽瞳:只把头盔眼孔绕中心放大,心口和甲缝不动。
	if zone == "eye":
		var eye := float(pr.get("eye", 1.0))
		if eye > 1.001:
			var c0 := r.get_center()
			var eye_size := r.size * eye
			r = Rect2(c0 - eye_size * 0.5, eye_size)
	# 薄刃缝:甲缝绕中心放大。眼孔和心口不吃这个倍率。
	elif bool(z.get("gap", false)):
		var sm := float(pr.get("seam", 1.0))
		if sm > 1.001:
			var c1 := r.get_center()
			var seam_size := r.size * sm
			r = Rect2(c1 - seam_size * 0.5, seam_size)
	if z.get("hot", false):
		var g := r.size * (float(pr.hot) - 1.0) * 0.5
		r = r.grow_individual(g.x, g.y, g.x, g.y)
	if style == "" or not db.aim.get("styles", {}).has(style):
		return r
	var st: Dictionary = db.aim.styles[style]
	var key := "gap" if z.get("gap", false) else ("hot" if z.get("hot", false) else ("limb" if str(z.part) in ["arm", "leg"] else "torso"))
	var sc: Array = st.get(key, [1.0, 1.0])
	var c := r.get_center()
	var ns := Vector2(r.size.x * float(sc[0]), r.size.y * float(sc[1]))
	return Rect2(c - ns * 0.5, ns)

## 目标此刻的瞄准状况:live=能瞄准的部位,has=有这个部位,vital_*=该区是要害。
static func flags(s: Dictionary, db: Dictionary, tgt: Dictionary) -> Dictionary:
	var live: Array = C.aim_parts(s, db, tgt)
	var has := {}
	for p in db.parts.order:
		has[p] = Binds.has_part(db, tgt, p)
	var gaps := {}
	var shells := []
	for e in tgt.get("equip", []):
		if tgt.get("broken", {}).has(e):
			continue
		var sh: Dictionary = db.aim.get("shells", {}).get(e, {})
		if sh.is_empty():
			continue
		shells.append(e)
		for gid in sh.get("gaps", []):
			gaps[str(gid)] = true
	var seam := float(Mods.get_mod(s, str(tgt.get("team", "")), "seam_scale", 1.0))
	if float(tgt.get("seam_wide", 0.0)) > seam:
		seam = float(tgt.seam_wide)
	if seam > 1.001:
		if C.armor(db, tgt, "torso") > 0:
			gaps["seam"] = true
		if C.armor(db, tgt, "arm") > 0:
			gaps["arm_seam_l"] = true
			gaps["arm_seam_r"] = true
		if C.armor(db, tgt, "leg") > 0:
			gaps["leg_seam_l"] = true
			gaps["leg_seam_r"] = true
	var shut := bool(tgt.get("eye_shut", false)) and C.armor(db, tgt, "head") > 0
	if shut:
		gaps.erase("eye")
	return {"live": live, "has": has,
		"vital_torso": "torso" in live and Binds.vital(db, tgt, "torso", s),
		"vital_head": "head" in live and Binds.vital(db, tgt, "head", s),
		"gaps": gaps, "shells": shells, "seam": seam,
		"eye": float(tgt.get("eye_wide", 1.0)), "eye_shut": shut}

static func gap_friendly(db: Dictionary, shape: String, sk: Dictionary = {}) -> bool:
	if not sk.is_empty() and (sk.has("execute") or can_execute(sk)):
		var ex: Dictionary = execute_of(sk, null, db)
		if sk.has("execute") and sk.execute is Dictionary and sk.execute.has("gaps"):
			return bool(ex.gaps)
	return shape in db.aim.get("gap_shapes", ["thrust", "thrust_5", "line"])

## 落点 → 区。缝隙优先于护甲实体:完好头盔的眼孔、非一体胸甲的甲缝可绕甲。
static func zone_at(db: Dictionary, pt: Vector2, pr: Dictionary, fl: Dictionary, style: String = "") -> String:
	var gaps: Dictionary = fl.get("gaps", {})
	var spr := pr
	var sm := float(fl.get("seam", 1.0))
	var ey := float(fl.get("eye", 1.0))
	if sm > 1.001 or ey > 1.001:
		spr = pr.duplicate()
		if sm > 1.001:
			spr.seam = sm
		if ey > 1.001:
			spr.eye = maxf(float(pr.get("eye", 1.0)), ey)
	for gid in GAPS:
		if gaps.get(gid, false) and db.aim.zones.has(gid) and rect(db, gid, spr, style).has_point(pt):
			return gid
	for z in db.aim.priority:
		if z in GAPS:
			continue
		var part: String = db.aim.zones[z].part
		if not fl.has.get(part, false) or not rect(db, z, pr, style).has_point(pt):
			continue
		if not part in fl.live:
			return "glance"
		if z == "torso":
			return "outer"
		# 盔还在:头要害收成眼孔,盔面不算爆头。眼孔焊死时盔面仍不算爆头。
		if z == "head" and (gaps.get("eye", false) or fl.get("eye_shut", false)):
			return "glance"
		return z if z in ["core", "head"] else part
	return "miss"

## 平行斩:相对控制点沿竖直方向错开的采样点(横斩带的法线)。旧接口,双排斜斩改走 shape。
static func sample_points(pt: Vector2, gap: float, n: int) -> Array:
	if n <= 1:
		return [pt]
	var out := []
	var y0 := -gap * float(n - 1) * 0.5
	for i in n:
		out.append(pt + Vector2(0.0, y0 + gap * float(i)))
	return out

## 一次瞄准的全部落点区(n=1 时就是 [zone_at])。
static func zones_at(db: Dictionary, pt: Vector2, pr: Dictionary, fl: Dictionary, style: String = "", n: int = 1, gap: float = 0.14) -> Array:
	var out := []
	for p in sample_points(pt, gap, n):
		out.append(zone_at(db, p, pr, fl, style))
	return out

static func _cfg(db: Dictionary, shape: String) -> Dictionary:
	return db.aim.get("shapes", {}).get(shape, {})

static func _slash_dir(cfg: Dictionary) -> Vector2:
	var d: Array = cfg.get("dir", [0.3, -0.3])
	var v := Vector2(float(d[0]), float(d[1]))
	return v if v.length() > 0.001 else Vector2(0.3, -0.3)

static func _norm(v: Vector2) -> Vector2:
	return v if v.length() < 0.0001 else v.normalized()

## 五连突刺:相对准星的固定偏移(开镜种子),虚影跟着摇杆平移。
static func thrust_offsets(db: Dictionary, rng_seed: int) -> Array:
	var cfg: Dictionary = _cfg(db, "thrust_5")
	var n := maxi(int(cfg.get("n", 5)), 1)
	var spread := float(cfg.get("spread", 0.13))
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed if rng_seed != 0 else 1
	var out := []
	var guard := 0
	while out.size() < n and guard < 80:
		guard += 1
		var p := Vector2(rng.randf_range(-spread, spread), rng.randf_range(-spread, spread))
		if p.length() > spread:
			continue
		var ok := true
		for q in out:
			if p.distance_to(q) < spread * 0.28:
				ok = false
				break
		if ok:
			out.append(p)
	while out.size() < n:
		out.append(Vector2.ZERO)
	return out

## 把处决 size/段数叠到形状默认尺寸上。size 是主尺寸(点=半径,线=半长,排=宽,方=边)。
static func _shape_cfg(db: Dictionary, shape: String, exec: Dictionary = {}) -> Dictionary:
	var cfg: Dictionary = _cfg(db, shape).duplicate(true)
	if exec.is_empty():
		return cfg
	var size = exec.get("size", null)
	if size != null and typeof(size) in [TYPE_FLOAT, TYPE_INT]:
		match shape:
			"thrust", "thrust_5", "smash":
				cfg.r = float(size)
			"slash", "twin_slash", "line", "cross":
				cfg.half = float(size)
			"row":
				cfg.w = float(size)
			"square":
				cfg.s = float(size)
	for k in ["r", "half", "thick", "w", "h", "s", "spread", "n", "dir", "gap"]:
		if exec.has(k):
			cfg[k] = exec[k]
	if exec.has("hits") and shape == "thrust_5":
		cfg.n = int(exec.hits)
	return cfg

## 虚影图元(归一化坐标)。绘制与覆盖采样共用,保证「看见的就是结算的」。
## 每项: {kind: line|circle|rect, a, b, w, c, r, rect, hits}
## exec: 处决尺寸覆盖(size/thick/dir/hits…)。
static func ghost_prims(db: Dictionary, origin: Vector2, shape: String, rng_seed: int = 1, gap: float = 0.14, exec: Dictionary = {}) -> Array:
	var cfg: Dictionary = _shape_cfg(db, shape, exec)
	match shape:
		"slash":
			var half := float(cfg.get("half", 0.28))
			var d := _norm(_slash_dir(cfg)) * half
			return [{"kind": "line", "a": origin + d, "b": origin - d, "w": float(cfg.get("thick", 0.042)), "hits": 0}]
		"twin_slash":
			var half := float(cfg.get("half", 0.26))
			var thick := float(cfg.get("thick", 0.038))
			var g := gap if gap > 0.0 else float(cfg.get("gap", 0.14))
			var d := _norm(_slash_dir(cfg))
			var nrm := Vector2(-d.y, d.x) * (g * 0.5)
			var along := d * half
			return [
				{"kind": "line", "a": origin + nrm + along, "b": origin + nrm - along, "w": thick, "hits": 0},
				{"kind": "line", "a": origin - nrm + along, "b": origin - nrm - along, "w": thick, "hits": 1}]
		"thrust":
			return [{"kind": "circle", "c": origin, "r": float(cfg.get("r", 0.03)), "hits": 0}]
		"thrust_5":
			var r := float(cfg.get("r", 0.028))
			var out := []
			var i := 0
			for off in thrust_offsets(db, rng_seed):
				out.append({"kind": "circle", "c": origin + off, "r": r, "hits": i})
				i += 1
			return out
		"smash":
			return [{"kind": "circle", "c": origin, "r": float(cfg.get("r", 0.20)), "hits": 0}]
		"line":
			var half := float(cfg.get("half", 0.42))
			var thick := float(cfg.get("thick", 0.04))
			return [{"kind": "line", "a": origin + Vector2(-half, 0), "b": origin + Vector2(half, 0), "w": thick, "hits": 0}]
		"cross":
			var half := float(cfg.get("half", 0.34))
			var thick := float(cfg.get("thick", 0.04))
			return [
				{"kind": "line", "a": origin + Vector2(-half, 0), "b": origin + Vector2(half, 0), "w": thick, "hits": 0},
				{"kind": "line", "a": origin + Vector2(0, -half), "b": origin + Vector2(0, half), "w": thick, "hits": 0}]
		"row":
			var w := float(cfg.get("w", 0.78))
			var h := float(cfg.get("h", 0.10))
			return [{"kind": "rect", "rect": Rect2(origin - Vector2(w, h) * 0.5, Vector2(w, h)), "hits": 0}]
		"square":
			var s := float(cfg.get("s", 0.28))
			return [{"kind": "rect", "rect": Rect2(origin - Vector2(s, s) * 0.5, Vector2(s, s)), "hits": 0}]
	return [{"kind": "circle", "c": origin, "r": 0.03, "hits": 0}]

static func _sample_line(a: Vector2, b: Vector2, w: float, n: int = 9) -> Array:
	var out := []
	var tang := b - a
	var nrm := _norm(Vector2(-tang.y, tang.x)) * (w * 0.5)
	for i in n:
		var t := float(i) / float(maxi(n - 1, 1))
		var p: Vector2 = a.lerp(b, t)
		out.append(p)
		out.append(p + nrm)
		out.append(p - nrm)
	return out

static func _sample_circle(c: Vector2, r: float) -> Array:
	var out := [c]
	for i in 8:
		var a := TAU * float(i) / 8.0
		out.append(c + Vector2(cos(a), sin(a)) * r)
	out.append(c + Vector2(r * 0.5, 0))
	out.append(c + Vector2(0, r * 0.5))
	return out

static func _sample_rect(r: Rect2) -> Array:
	var out := []
	for iy in 3:
		for ix in 3:
			out.append(r.position + Vector2(r.size.x * float(ix) / 2.0, r.size.y * float(iy) / 2.0))
	return out

static func prim_samples(prim: Dictionary) -> Array:
	match str(prim.get("kind", "")):
		"line":
			return _sample_line(prim.a, prim.b, float(prim.w))
		"circle":
			return _sample_circle(prim.c, float(prim.r))
		"rect":
			return _sample_rect(prim.rect)
	return []

static func _best_zone(zones: Array) -> String:
	if zones.is_empty():
		return "miss"
	for z in ["eye", "seam", "arm_seam_l", "arm_seam_r", "leg_seam_l", "leg_seam_r", "core", "head", "outer", "arm", "leg", "glance"]:
		if z in zones:
			return z
	return "miss"

static func _unique_priority(zones: Array) -> Array:
	var out := []
	for z in ["eye", "seam", "arm_seam_l", "arm_seam_r", "leg_seam_l", "leg_seam_r", "core", "head", "outer", "arm", "leg", "glance", "miss"]:
		if z in zones and not z in out:
			out.append(z)
	for z in zones:
		if not z in out:
			out.append(z)
	return out

## 斩/砸盖到缝隙又蹭到甲片 = 缝隙作废。突刺/细线允许轻擦甲片仍算穿缝。
## exec.gaps 显式关掉时,盖到缝也一律作废。
static func _filter_gaps(db: Dictionary, zs: Array, shape: String, exec: Dictionary = {}) -> Array:
	var hit_gap := zs.any(func(z): return z in GAPS)
	if not hit_gap:
		return zs
	var ok: bool = bool(exec.gaps) if exec.has("gaps") else gap_friendly(db, shape)
	if not ok:
		return zs.filter(func(z): return not z in GAPS)
	if "glance" in zs:
		return zs
	return zs

## 一个图元盖住的全部区。
static func prim_zones(db: Dictionary, prim: Dictionary, pr: Dictionary, fl: Dictionary, style: String = "", shape: String = "", exec: Dictionary = {}) -> Array:
	var zs := []
	for p in prim_samples(prim):
		var z: String = zone_at(db, p, pr, fl, style)
		if not z in zs:
			zs.append(z)
	return _filter_gaps(db, zs, shape, exec)

## 按虚影覆盖结算。多图元(五连/双斩)每个图元独立一击;面积形状返回焦点 + 其余盖中的活区。
static func cover_zones(db: Dictionary, origin: Vector2, pr: Dictionary, fl: Dictionary, shape: String, rng_seed: int = 1, gap: float = 0.14, style: String = "", exec: Dictionary = {}) -> Array:
	var prims: Array = ghost_prims(db, origin, shape, rng_seed, gap, exec)
	if shape in MULTI_PRIMS:
		var out := []
		for prim in prims:
			out.append(_best_zone(prim_zones(db, prim, pr, fl, style, shape, exec)))
		return out
	var covered := []
	for prim in prims:
		for z in prim_zones(db, prim, pr, fl, style, shape, exec):
			if not z in covered:
				covered.append(z)
	if covered.is_empty():
		return ["miss"]
	var focus: String = zone_at(db, origin, pr, fl, style)
	var live := []
	for z in _unique_priority(covered):
		if not is_empty(z):
			live.append(z)
	if live.is_empty():
		return [_best_zone(covered)]
	if shape in AREA_SHAPES:
		if focus != "" and not is_empty(focus) and focus in live:
			var rest: Array = live.filter(func(z): return z != focus)
			return [focus] + rest
		return live
	if focus != "" and not is_empty(focus) and focus in live:
		return [focus]
	return [live[0]]

## 这一击要不要弹瞄准:对已裸露/破绽中的任何部位追击都进镜(含四肢)。杂兵瞄不瞄由 enemy_aims 另判。
static func should_aim(s: Dictionary, db: Dictionary, u: Dictionary, sk: Dictionary, tgt) -> bool:
	if tgt == null or tgt.team == u.team or tgt.hp <= 0 or int(sk.get("power", 0)) <= 0:
		return false
	if not can_execute(sk):
		return false
	if C.has(s, u, "blind"):
		return false
	var fl := flags(s, db, tgt)
	return not fl.live.is_empty() or not fl.get("gaps", {}).is_empty()

## 精英/Boss 战的敌人也会瞄准(普通战斗的杂兵不瞄)。
static func enemy_aims(s: Dictionary, db: Dictionary, u: Dictionary) -> bool:
	if u.team != "enemy" or u.hp <= 0:
		return false
	var tpl: Dictionary = db.units.get(u.get("tpl", ""), {})
	return tpl.get("boss", false) or tpl.get("elite", false) or str(s.get("node", "")) in ["elite", "boss"]

## 棋盘"瞄"预告:这名敌人现在能对某名玩家打出瞄准(裸露/破绽部位)。
static func telegraph(s: Dictionary, db: Dictionary, u: Dictionary) -> bool:
	if not enemy_aims(s, db, u):
		return false
	for foe in s.units:
		if foe.team == u.team or foe.hp <= 0:
			continue
		for sk in u.skills:
			if should_aim(s, db, u, db.skills[sk], foe):
				return true
	return false

## 模拟玩家想打的区:裸头 > 心口 > 第一只活的四肢 > 躯干。
static func goal(fl: Dictionary) -> String:
	if fl.vital_head:
		return "head"
	if fl.vital_torso:
		return "core"
	if fl.get("gaps", {}).get("eye", false):
		return "eye"
	if fl.get("gaps", {}).get("seam", false):
		return "seam"
	for gid in ["arm_seam_l", "arm_seam_r", "leg_seam_l", "leg_seam_r"]:
		if fl.get("gaps", {}).get(gid, false):
			return gid
	for p in ["arm", "leg"]:
		if p in fl.live:
			return p
	return "torso"

## 虚影焦点靠近要害/缝隙时的自动变焦。点数越高:更早触发、倍率更大。
static func zoom_at(db: Dictionary, pr: Dictionary, origin: Vector2, fl: Dictionary, style: String = "") -> Dictionary:
	var near: float = float(pr.get("zoom_near", 0.11))
	var mx: float = float(pr.get("zoom_max", 1.35))
	var best_id := ""
	var best_c := origin
	var best_d := INF
	var cands := []
	if fl.get("vital_head", false):
		cands.append("head")
	if fl.get("vital_torso", false):
		cands.append("core")
	for gid in GAPS:
		if fl.get("gaps", {}).get(gid, false):
			cands.append(gid)
	for z in cands:
		if not db.aim.zones.has(z):
			continue
		var c: Vector2 = rect(db, z, pr, style).get_center()
		var d: float = origin.distance_to(c)
		if d < best_d:
			best_d = d
			best_c = c
			best_id = z
	if best_id == "" or best_d >= near:
		return {"scale": 1.0, "focus": origin, "amount": 0.0, "id": "", "dist": best_d}
	var t: float = 1.0 - best_d / near
	return {"scale": 1.0 + (mx - 1.0) * t, "focus": best_c, "amount": t, "id": best_id, "dist": best_d}

## 模拟玩家:把形状焦点放在目标区中心,加反应抖动。Scheme A 不再挑晃动谷。返回落点区。
static func sim_zone(db: Dictionary, pr: Dictionary, fl: Dictionary, want: String, rng_seed: int, style: String = "") -> String:
	return sim_zones(db, pr, fl, want, rng_seed, style, 1, 0.0)[0]

## 同上,但按形状/平行带返回全部落点。
static func sim_zones(db: Dictionary, pr: Dictionary, fl: Dictionary, want: String, rng_seed: int, style: String = "", n: int = 1, gap: float = 0.14, shape: String = "", exec: Dictionary = {}) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var sm: Dictionary = db.aim.sim
	var zid: String = "torso" if want == "torso" else want
	if zid == "arm":
		zid = "arm_l"
	elif zid == "leg":
		zid = "leg_l"
	elif zid == "outer":
		zid = "torso"
	var center := rect(db, zid, pr, style).get_center()
	var j: float = float(sm.jitter) * pow(float(sm.get("jitter_decay", 0.78)), float(pr.points))
	var origin := center + Vector2(rng.randf_range(-j, j), rng.randf_range(-j, j))
	var sh: String = resolve_shape(style, n, shape)
	var g: float = gap if gap > 0.0 else 0.14
	return cover_zones(db, origin, pr, fl, sh, rng_seed, g, style, exec)
