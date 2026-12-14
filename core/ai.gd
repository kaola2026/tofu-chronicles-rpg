## 敌人 AI:只读状态,输出动作列表(与玩家同一套动作)。技能使用条件来自 skills.json 的 ai 字段。
## 随机由 (回合, id) 哈希决定,结果写进动作,可重放。
extends RefCounted

const Board = preload("res://core/board.gd")
const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Binds = preload("res://core/binds.gd")
const Aim = preload("res://core/aim.gd")
const Mods = preload("res://core/mods.gd")

const MEND_DIVERT_TELL := "还有别人可打，没有优先打正在修整的人"

static func plan(s: Dictionary, id: String) -> Array:
	var db := Db.get_data()
	var u = Rules.unit(s, id)
	var foes = s.units.filter(func(v): return v.team != u.team and v.hp > 0)
	if foes.is_empty() or u.hp <= 0:
		return []
	var foe = pick_target(s, db, u, foes)
	if C.wants_shed(s, db, u):
		return [{"type": "shed", "id": id}]
	var def := _defend(s, db, u, foe)
	if not def.is_empty():
		return def
	var start: Vector2i = u.pos
	var cells: Array = [start] + Rules.move_cells(s, u).keys()
	var rt: Dictionary = db.config.retreat
	if u.ai_flags.get("retreat", false) and Board.dist(start, foe.pos) <= int(rt.trigger_dist):
		cells = cells.filter(func(c): return Board.dist(start, c) <= int(rt.steps) and Board.dist(c, foe.pos) > Board.dist(start, foe.pos))
		if cells.is_empty():
			cells = [start]
	var best := {"v": -1000.0, "c": start, "sk": "", "say": ""}
	var was_moved: bool = u.moved
	for c in cells:
		u.pos = c
		u.moved = was_moved or c != start
		var pen := _cell_pen(s, db, u, c)
		for sk in u.skills:
			var base := _value(s, db, u, sk, foe) - pen
			var say := ""
			if base > -100.0:
				say = setup_say(s, db, u, db.skills[sk], foe)
				base += _pressure_bias(s, db, u, db.skills[sk], foe)
			if base > best.v:
				best = {"v": base, "c": c, "sk": sk, "say": say}
		var approach := -Board.dist(c, foe.pos) * 0.1 - pen - 100.0
		if approach > best.v:
			best = {"v": approach, "c": c, "sk": "", "say": ""}
	u.pos = start
	u.moved = was_moved
	var acts := []
	if best.c != start:
		acts.append({"type": "move", "id": id, "to": best.c})
	if best.sk != "":
		var skd: Dictionary = db.skills[best.sk]
		var tgt: Vector2i = best.c if skd.kind in ["quake", "self"] or skd.get("self_target", false) else foe.pos
		var act := {"type": "skill", "id": id, "skill": best.sk, "target": tgt, "part": pick_part(s, db, skd, foe)}
		if str(best.say) != "":
			act.say = best.say
		if Aim.enemy_aims(s, db, u) and Aim.should_aim(s, db, u, skd, foe):
			var fl := Aim.flags(s, db, foe)
			var ex: Dictionary = Aim.execute_of(skd, u, db)
			var style := str(ex.style)
			var shape := str(ex.shape)
			var n: int = int(ex.hits)
			var gap: float = float(skd.get("parallel_gap", 0.14))
			var pr := Aim.params_for(db, u, skd, s)
			if n > 1 or shape in ["twin_slash", "thrust_5"]:
				act.aims = Aim.sim_zones(db, pr, fl, Aim.goal(fl), hash("%d:%s:aim" % [s.round, id]), style, n, gap, shape, ex)
				act.aim = act.aims[0]
				for z in act.aims:
					Aim.enemy_log[z] = int(Aim.enemy_log.get(z, 0)) + 1
			else:
				act.aims = Aim.sim_zones(db, pr, fl, Aim.goal(fl), hash("%d:%s:aim" % [s.round, id]), style, 1, gap, shape, ex)
				act.aim = act.aims[0]
				Aim.enemy_log[act.aim] = int(Aim.enemy_log.get(act.aim, 0)) + 1
			act.erase("part")
		acts.append(act)
	return acts

## 选部位(破绽中全部可选,否则只能打裸露部位):要害优先(无甲躯干/裸露的头);近战选能封住对方最多技能的部位(法师封头、武者封手);远程打头。
static func pick_part(s: Dictionary, db: Dictionary, sk: Dictionary, foe: Dictionary) -> String:
	if sk.has("bind") or not sk.kind in ["melee", "ranged"]:
		return ""
	var ok := C.aim_parts(s, db, foe)
	if ok.is_empty():
		return ""
	for p in ["torso", "head"]:
		if p in ok and Binds.vital(db, foe, p, s):
			return p
	if sk.kind != "melee":
		return "head" if "head" in ok else ("torso" if "torso" in ok else ok[0])
	var best: String = "leg" if "leg" in ok else ok[0]
	var bn := -1
	for p in ["head", "arm", "leg"]:
		if not p in ok or Binds.why_not(db, foe, p) != "" or Binds.bound(s, db, foe, p):
			continue
		var n: int = foe.skills.filter(func(k): return p in Binds.needs(db, db.skills[k])).size()
		if n > bn:
			bn = n
			best = p
	return best

## 束缚该部位能封住对方几个技能(已束缚/无法束缚 = 0)。
static func bind_value(s: Dictionary, db: Dictionary, foe: Dictionary, p: String) -> int:
	if Binds.why_not(db, foe, p) != "" or Binds.bound(s, db, foe, p):
		return 0
	return foe.skills.filter(func(k): return p in Binds.needs(db, db.skills[k])).size() + (1 if p == "leg" else 0)

## 选目标:距离最近;持蛋者视为近 bias 格(run.ai_egg_bias)。困难(ai_smart):残血、治疗者/施法者再近 2~4 格。
static func pick_target(s: Dictionary, db: Dictionary, u: Dictionary, foes: Array, bias: int = -1):
	if bias < 0:
		bias = int(db.run.ai_egg_bias)
	var smart: bool = db.difficulty[db.config.difficulty].get("ai_smart", false)
	var open: Array = foes.filter(func(f): return f is Dictionary and bool(f.get("open_mend", false)))
	var others: Array = foes.filter(func(f): return f is Dictionary and not bool(f.get("open_mend", false)))
	if not others.is_empty():
		foes = others
	elif not open.is_empty():
		foes = open
	var best = null
	var bd := 9999
	for f in foes:
		var chase := int(Mods.get_mod(s, str(f.get("team", "")), "egg_chase", 0)) if f.get("egg") != null else 0
		var d := Board.dist(u.pos, f.pos) - ((bias + chase) if f.get("egg") != null else 0) - (int(db.run.get("ai_exposed_bias", 0)) if C.has(s, f, "exposed") else 0)
		if smart:
			d -= (3 if f.hp <= 8 else 0) + (2 if f.skills.any(func(k): return db.skills[k].kind == "heal") else 0)
		if d < bd:
			bd = d
			best = f
	return best

## 仅在「有人正在修整、还有别的目标、并且选了另一个人」时给出短报。不改选目标规则。
static func mend_divert_tell(foes: Array, picked) -> String:
	if picked == null or not picked is Dictionary:
		return ""
	if bool(picked.get("open_mend", false)):
		return ""
	var has_mend := false
	var has_other := false
	for f in foes:
		if not f is Dictionary:
			continue
		if bool(f.get("open_mend", false)):
			has_mend = true
		else:
			has_other = true
	return MEND_DIVERT_TELL if has_mend and has_other else ""

static func mend_divert_line(s: Dictionary, u, acts: Array, attack_plan: bool) -> String:
	if u == null or not u is Dictionary or acts == null or acts.is_empty() or s.is_empty():
		return ""
	if not s.get("units") is Array:
		return ""
	var foes = s.units.filter(func(v): return v is Dictionary and str(v.get("team", "")) != str(u.get("team", "")) and int(v.get("hp", 0)) > 0)
	var picked = pick_target(s, Db.get_data(), u, foes)
	var line := mend_divert_tell(foes, picked)
	if line == "":
		return ""
	if acts.any(func(a): return _skill_hits_mender(s, a)):
		return ""
	if attack_plan:
		return line
	if picked != null and acts.any(func(a): return a is Dictionary and str(a.get("type", "")) == "skill" and a.get("target", null) == picked.pos):
		return line
	return ""

static func _skill_hits_mender(s: Dictionary, a) -> bool:
	if not a is Dictionary or str(a.get("type", "")) != "skill":
		return false
	var at = Board.unit_at(s, a.get("target", Vector2i(-1, -1)))
	return at != null and bool(at.get("open_mend", false))

## 在当前 u.pos 使用 sk 打 foe 的价值;不可用返回 -INF。
static func _value(s: Dictionary, db: Dictionary, u: Dictionary, sk_id: String, foe: Dictionary) -> float:
	var sk: Dictionary = db.skills[sk_id]
	var ai: Dictionary = sk.get("ai", {})
	if sk.kind in ["passive", "self", "terrain", "step", "ally"] or not Rules.ready(s, u, sk_id):
		return -INF
	if sk.get("self_target", false):
		var near := 0
		for v in s.units:
			if v.hp > 0 and v.team != u.team and Board.dist(v.pos, u.pos) <= 1 + int(sk.get("radius", 0)):
				near += 1
		return 1.0 + near * 2.0 + (3.0 if not C.has(s, u, "wet") else 0.0)
	if sk.kind == "quake":
		var adj := Board.DIRS.map(func(d): return Board.unit_at(s, u.pos + d)).filter(func(uu): return uu != null)
		var foes := adj.filter(func(uu): return uu.team != u.team).size()
		if foes == 0 or (adj.size() < int(ai.get("min", 1)) and roll(s, u.id) >= float(ai.get("chance", 0))):
			return -INF
		return float(sk.power) * (foes * 2 - adj.size()) + 4.0
	if not foe.pos in Rules.targets(s, u, sk_id):
		return -INF
	if sk.get("element", "") != "":
		return _elem_value(s, u, sk_id, foe)
	var v := float(sk.get("power", 0)) * float(sk.get("hits", 1)) + (1.0 if sk.has("push") else 0.0)
	if sk.has("bind"):
		v += 2.0 * bind_value(s, db, foe, sk.bind) - (3.0 if bind_value(s, db, foe, sk.bind) == 0 else 0.0)
	if sk.has("status"):
		v += -INF if C.has(s, foe, sk.status) else 3.0
	return v

## 精英/Boss 甲还在时的最小造势:火打在干草/木上、水泼到干身、击退下一格是火。甲破后这口加分消失。
static func setup_say(s: Dictionary, db: Dictionary, u: Dictionary, sk: Dictionary, foe: Dictionary) -> String:
	if not C.climax_foe(s, db, u) or C.armor(db, u, "torso") <= 0 or foe == null:
		return ""
	var el := str(sk.get("element", ""))
	if el == "fire" and _ignitable(s, db, foe.pos):
		return "先点燃"
	if el == "water" and not C.has(s, foe, "wet") and _water_reaches(u, sk, foe):
		return "先泼湿"
	if _pushes(sk) and _land_fire(s, db, u, foe):
		return "推进火"
	return ""

static func _pressure_bias(s: Dictionary, db: Dictionary, u: Dictionary, sk: Dictionary, foe: Dictionary) -> float:
	if not C.climax_foe(s, db, u):
		return 0.0
	if C.armor(db, u, "torso") <= 0:
		if sk.kind == "melee":
			return 6.0
		if str(sk.get("element", "")) in ["fire", "water"]:
			return -4.0
		return 0.0
	return 8.0 if setup_say(s, db, u, sk, foe) != "" else 0.0

static func _cell_pen(s: Dictionary, db: Dictionary, u: Dictionary, c: Vector2i) -> float:
	var pen := 0.0
	var tags: Array = Board.tile_tags(s, db, c)
	var race: Array = db.races[u.race].get("tags", [])
	if "fire" in tags and not (C.climax_foe(s, db, u) and "fire_heal" in race):
		pen = 5.0
	if C.climax_foe(s, db, u) and C.armor(db, u, "torso") <= 0 and "amphibious" in race and ("wet" in tags or Board.tile(s, c).type == "puddle"):
		pen -= 1.5
	return pen

static func _ignitable(s: Dictionary, db: Dictionary, c: Vector2i) -> bool:
	if not Board.inside(s, c):
		return false
	var tags: Array = Board.tile_tags(s, db, c)
	return "flammable" in tags and not "wet" in tags and not "fire" in tags

static func _water_reaches(u: Dictionary, sk: Dictionary, foe: Dictionary) -> bool:
	if sk.get("self_target", false):
		return Board.dist(u.pos, foe.pos) <= 1 + int(sk.get("radius", 0))
	return true

static func _pushes(sk: Dictionary) -> bool:
	return sk.has("push") or int(sk.get("push_speed", 0)) > 0 or sk.has("push_fixed")

## 只看击退方向的下一格,不重演体重和撞人。
static func _land_fire(s: Dictionary, db: Dictionary, u: Dictionary, foe: Dictionary) -> bool:
	var dir := Board.line_dir(u.pos, foe.pos)
	if dir == Vector2i.ZERO:
		dir = Board.toward(u.pos, foe.pos)
	if dir == Vector2i.ZERO:
		return false
	var c: Vector2i = foe.pos + dir
	return Board.inside(s, c) and "fire" in Board.tile_tags(s, db, c)

## 元素技能按副本上的实际结算打分:反应倍率、导电误伤自己人、吸雷回血、破绽/冻结/燃烧都算进去。
static func _elem_value(s: Dictionary, u: Dictionary, sk_id: String, foe: Dictionary) -> float:
	var r := Rules.preview(s, {"type": "skill", "id": u.id, "skill": sk_id, "target": foe.pos, "part": ""})
	var v := 0.0
	for e in r.ev:
		var t = Rules.unit(s, e.get("id", ""))
		if t == null:
			continue
		var sgn := 1.0 if t.team != u.team else -1.0
		match e.t:
			"dmg":
				v += sgn * float(e.n)
			"heal":
				v -= sgn * float(e.n)
			"status":
				if e.s in ["exposed", "frozen", "burning"]:
					v += sgn * 3.0
	return v

static func roll(s: Dictionary, id: String) -> float:
	return float(hash("%d:%s" % [s.round, id]) % 1000) / 1000.0

## 防御招:受威胁格挡/闪避,残血护要害,破甲加固,邻友掩护。带 chance,避免永远不出手。
static func _defend(s: Dictionary, db: Dictionary, u: Dictionary, foe) -> Array:
	if C.climax_foe(s, db, u) and C.armor(db, u, "torso") <= 0 and _melee_ready(s, db, u, foe):
		return []
	for sk in u.skills:
		var d: Dictionary = db.skills[sk]
		var ai: Dictionary = d.get("ai", {})
		var when: String = str(ai.get("when", ""))
		if when == "" or not Rules.ready(s, u, sk):
			continue
		if roll(s, "%s:%s" % [u.id, sk]) >= float(ai.get("chance", 1.0)):
			continue
		match when:
			"threatened":
				if foe == null or not threatened(s, db, u, foe):
					continue
				if d.kind == "step":
					var dest = _step_away(s, db, u, foe)
					if dest != null:
						return [{"type": "skill", "id": u.id, "skill": sk, "target": dest}]
				elif d.kind == "self":
					return [{"type": "skill", "id": u.id, "skill": sk, "target": u.pos}]
			"wounded":
				if d.kind == "self" and int(u.hp) * 2 <= int(u.max_hp):
					return [{"type": "skill", "id": u.id, "skill": sk, "target": u.pos}]
			"broken":
				if d.kind == "self" and not u.get("broken", {}).is_empty():
					return [{"type": "skill", "id": u.id, "skill": sk, "target": u.pos}]
			"ally_adjacent":
				var ally = _cover_ally(s, u, foe)
				if ally != null:
					return [{"type": "skill", "id": u.id, "skill": sk, "target": ally.pos}]
	return []

static func _melee_ready(s: Dictionary, db: Dictionary, u: Dictionary, foe) -> bool:
	if foe == null:
		return false
	for sk in u.skills:
		var d: Dictionary = db.skills[sk]
		if d.kind == "melee" and Rules.ready(s, u, sk) and foe.pos in Rules.targets(s, u, sk):
			return true
	return false

static func _step_away(s: Dictionary, db: Dictionary, u: Dictionary, foe) -> Variant:
	var best = null
	var bd := Board.dist(u.pos, foe.pos) if foe != null else 0
	for dir in Board.DIRS:
		var c: Vector2i = u.pos + dir
		if not Board.inside(s, c) or Board.solid(s, db, c) or Board.unit_at(s, c) != null:
			continue
		var d: int = Board.dist(c, foe.pos) if foe != null else 1
		if d > bd:
			bd = d
			best = c
	return best

static func _cover_ally(s: Dictionary, u: Dictionary, foe) -> Variant:
	var best = null
	var bd := 99
	for v in s.units:
		if v.hp <= 0 or v.team != u.team or v.id == u.id:
			continue
		if Board.dist(u.pos, v.pos) != 1:
			continue
		var d: int = Board.dist(v.pos, foe.pos) if foe != null else 1
		if d < bd:
			bd = d
			best = v
	return best if best != null and bd <= 2 else null

## 受威胁:敌人与我同行/列且中间无阻挡(可被冲刺),或我紧贴墙。
static func threatened(s: Dictionary, db: Dictionary, u: Dictionary, foe: Dictionary) -> bool:
	for d in Board.DIRS:
		if Board.solid(s, db, u.pos + d) and Board.dist(u.pos, foe.pos) <= 5:
			return true
	var dir := Board.line_dir(foe.pos, u.pos)
	var n := Board.dist(foe.pos, u.pos)
	if dir == Vector2i.ZERO or n > 5:
		return false
	for i in range(1, n):
		var p: Vector2i = foe.pos + dir * i
		if Board.solid(s, db, p) or Board.unit_at(s, p) != null:
			return false
	return true
