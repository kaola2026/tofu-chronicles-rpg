## 规则入口:建局、动作校验与执行、预览、回合推进、胜负。
## 表现层只调用这里:apply(s, action) 改状态并返回事件;preview 在副本上跑同一逻辑。
extends RefCounted

const Db = preload("res://core/db.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Mods = preload("res://core/mods.gd")
const Fx = preload("res://core/skill_fx.gd")
const T = preload("res://core/targeting.gd")
const Spawn = preload("res://core/spawn.gd")
const Aim = preload("res://core/aim.gd")

static func new_game(difficulty: String = "", opts: Dictionary = {}) -> Dictionary:
	return Spawn.new_game(difficulty, opts)

static func unit(s: Dictionary, id: String):
	for u in s.units:
		if u.id == id:
			return u
	return null

## 本回合剩余移动力。已出手或定身=0。已走部分格后仍可花完剩余,预览技能不扣。
static func move_left(s: Dictionary, u: Dictionary) -> int:
	if u.acted or C.flag(s, Db.get_data(), u, "no_move"):
		return 0
	return maxi(C.stat(Db.get_data(), u, "move", s) - int(u.get("spent_move", 0)), 0)

## 玩家手选路线:每步相邻、不穿墙不穿人、累计消耗不超过剩余移动力。
## 捷径钉:这一步可以是直线跳过 1 格危险,一回合只用一次。AI 仍用 move_cells 的最短路,不会跳。
static func move_path_ok(s: Dictionary, u: Dictionary, path: Array) -> bool:
	var db := Db.get_data()
	if path.is_empty() or u.acted or C.flag(s, db, u, "no_move"):
		return false
	var budget: int = move_left(s, u)
	if budget <= 0:
		return false
	var prev: Vector2i = u.pos
	var spent := 0
	var skips := 0
	var used: bool = bool(u.get("nail_used", false))
	for c in path:
		var p: Vector2i = c
		var gap := Board.dist(prev, p)
		if gap == 1:
			if Board.solid(s, db, p) or Board.unit_at(s, p) != null:
				return false
			spent += step_cost(s, u, p)
		elif gap == 2 and not used and skips < 1 and nail_gap(s, u, prev, p):
			skips += 1
			spent += step_cost(s, u, p, true)
		else:
			return false
		if spent > budget:
			return false
		prev = p
	return true

## 这一步实际消耗:地块消耗,再吃无视消耗与湿格折扣。夯泥:踩碎石按泥地算。
## as_mud:捷径钉落地会先变成泥,按泥地(含危险加耗)计价,不改格子。
static func step_cost(s: Dictionary, u: Dictionary, c: Vector2i, as_mud: bool = false) -> int:
	var db := Db.get_data()
	if as_mud and Board.inside(s, c) and not Board.solid(s, db, c) and Board.tile(s, c).type != "mud":
		return _mud_bill(s, u)
	var ignore: Array = Mods.get_mod(s, u.team, "ignore_cost", [])
	var wet: int = int(Mods.get_mod(s, u.team, "wet_discount", 0))
	return Board.cost(s, db, c, ignore, wet, _rubble_mud(s, u), _mud_free(s, u), int(Mods.get_mod(s, u.team, "danger_tax", 0)))

static func _mud_bill(s: Dictionary, u: Dictionary) -> int:
	var db := Db.get_data()
	var ignore: Array = Mods.get_mod(s, u.team, "ignore_cost", [])
	var n := 1 if "mud" in ignore else int(db.tiles.mud.get("move_cost", 2))
	if _mud_free(s, u):
		n = mini(n, 1)
	var wet := int(Mods.get_mod(s, u.team, "wet_discount", 0))
	if wet > 0:
		n = maxi(n - wet, 0)
	n += int(Mods.get_mod(s, u.team, "danger_tax", 0))
	return n

## 直线跨过中间那一格危险(火/积水/泥),落地不是墙也没人。
static func nail_gap(s: Dictionary, u: Dictionary, a: Vector2i, b: Vector2i) -> bool:
	if not bool(Mods.get_mod(s, u.team, "nail_skip", false)):
		return false
	var dir := Board.line_dir(a, b)
	if dir == Vector2i.ZERO or Board.dist(a, b) != 2:
		return false
	var db := Db.get_data()
	var mid := a + dir
	if Board.solid(s, db, mid) or Board.unit_at(s, mid) != null or not Board.is_danger(s, db, mid):
		return false
	if Board.solid(s, db, b) or Board.unit_at(s, b) != null:
		return false
	return true

## 跳过危险后的落点变成泥。已经是泥的也喊一声,人接着会湿。
static func _nail_mud(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> void:
	if not Board.inside(s, u.pos) or Board.solid(s, db, u.pos):
		return
	var t := Board.tile(s, u.pos)
	if t.type != "mud":
		t.type = "mud"
		t.st = {}
		t.erase("slick")
		t.erase("brace")
		t.erase("turns")
	ev.append({"t": "tile_text", "c": u.pos, "s": "落成泥!"})
	ev.append({"t": "tile", "c": u.pos, "into": "mud"})

static func pays_danger(s: Dictionary, u: Dictionary, c: Vector2i) -> bool:
	return int(Mods.get_mod(s, u.team, "danger_tax", 0)) > 0 and Board.is_danger(s, Db.get_data(), c)

static func move_hint(s: Dictionary, u: Dictionary) -> String:
	var bits: Array = []
	if int(Mods.get_mod(s, u.team, "danger_tax", 0)) > 0:
		bits.append("危险格多耗1")
	if bool(Mods.get_mod(s, u.team, "nail_skip", false)):
		bits.append("这回合已经跳过" if bool(u.get("nail_used", false)) else "可跳过1格危险,落地变泥")
	if bits.is_empty():
		return ""
	return " " + "。".join(bits) + "。"

static func route_cost(s: Dictionary, u: Dictionary, route: Array) -> int:
	var prev: Vector2i = u.pos
	var n := 0
	for c in route:
		n += step_cost(s, u, c, Board.dist(prev, c) == 2)
		prev = c
	return n

## 当前路线终点的合法下一步。捷径钉还能跳过紧挨着的 1 格危险。
static func route_steps(s: Dictionary, u: Dictionary, route: Array) -> Array:
	if u.acted or int(u.get("hp", 0)) <= 0:
		return []
	var db := Db.get_data()
	var end: Vector2i = route.back() if not route.is_empty() else u.pos
	var spent: int = route_cost(s, u, route)
	var budget: int = move_left(s, u)
	if budget <= 0:
		return []
	var out: Array = []
	for d in Board.DIRS:
		var n: Vector2i = end + d
		if n == u.pos or n in route or Board.solid(s, db, n) or Board.unit_at(s, n) != null:
			continue
		if spent + step_cost(s, u, n) <= budget:
			out.append(n)
	if not bool(u.get("nail_used", false)) and _jump_count(u, route) < 1 and bool(Mods.get_mod(s, u.team, "nail_skip", false)):
		for d in Board.DIRS:
			var far: Vector2i = end + d * 2
			if far == u.pos or far in route or (end + d) in route:
				continue
			if not nail_gap(s, u, end, far):
				continue
			if spent + step_cost(s, u, far, true) <= budget and not far in out:
				out.append(far)
	return out

static func _jump_count(u: Dictionary, route: Array) -> int:
	var prev: Vector2i = u.pos
	var n := 0
	for c in route:
		if Board.dist(prev, c) == 2:
			n += 1
		prev = c
	return n

static func _rubble_mud(s: Dictionary, u: Dictionary) -> bool:
	return bool(Mods.get_mod(s, u.team, "rubble_mud", false))

static func _mud_free(s: Dictionary, u: Dictionary) -> bool:
	return bool(Mods.get_mod(s, u.team, "mud_free", false))

static func move_cells(s: Dictionary, u: Dictionary) -> Dictionary:
	var left: int = move_left(s, u)
	if left <= 0:
		return {}
	var db := Db.get_data()
	return Board.reachable(s, db, u.pos, left, Mods.get_mod(s, u.team, "ignore_cost", []), int(Mods.get_mod(s, u.team, "wet_discount", 0)), _rubble_mud(s, u), _mud_free(s, u), int(Mods.get_mod(s, u.team, "danger_tax", 0)))

## 技能可选目标格。
static func targets(s: Dictionary, u: Dictionary, sk_id: String) -> Array:
	var db := Db.get_data()
	var sk: Dictionary = db.skills[sk_id]
	var out := []
	for y in s.h:
		for x in s.w:
			var c := Vector2i(x, y)
			if _valid_target(s, db, u, sk, c):
				out.append(c)
	return out

static func _valid_target(s: Dictionary, db: Dictionary, u: Dictionary, sk: Dictionary, c: Vector2i) -> bool:
	return T.valid(s, db, u, sk, c)

## 执行动作。action: {type:"move",id,to} | {type:"skill",id,skill,target,part} | {type:"shed",id} | {type:"wait",id}
static func apply(s: Dictionary, a: Dictionary) -> Dictionary:
	var db := Db.get_data()
	var ev := []
	var u = unit(s, a.id)
	if s.over != "" or u == null or u.hp <= 0:
		return {"ok": false, "ev": ev}
	if a.type == "undo":
		if not can_undo(s, u.id):
			return {"ok": false, "ev": ev}
		var snap: Dictionary = s.undo[u.id]
		var ud: Dictionary = u
		for k in snap.unit:
			ud[k] = snap.unit[k]
		s.ground_eggs = snap.eggs
		s.ground_items = snap.get("items", {})
		s.undo.erase(u.id)
		ev.append({"t": "undo", "id": a.id})
		return {"ok": true, "ev": ev}
	if a.type == "move":
		var path: Array = a.path if a.has("path") else []
		if not a.has("path"):
			var cells := move_cells(s, u)
			if not cells.has(a.to):
				return {"ok": false, "ev": ev}
			path = cells[a.to]
		elif not move_path_ok(s, u, path):
			return {"ok": false, "ev": ev}
		var snap := {"unit": u.duplicate(true), "eggs": s.get("ground_eggs", {}).duplicate(true), "items": s.get("ground_items", {}).duplicate(true)}
		var walked: Array = []
		var mv := {"t": "move", "id": u.id, "path": walked}
		ev.append(mv)
		var cost := 0
		var slipped := false
		for p in path:
			if slipped or u.hp <= 0:
				break
			var gap := Board.dist(u.pos, p)
			if gap != 1 and not (gap == 2 and not bool(u.get("nail_used", false)) and nail_gap(s, u, u.pos, p)):
				break
			var prev: Vector2i = u.pos
			var jump := gap == 2
			u.facing = Board.line_dir(prev, p) if jump else p - prev
			u.pos = p
			if jump:
				_nail_mud(s, db, ev, u)
				u.nail_used = true
			walked.append(p)
			cost += step_cost(s, u, p)
			C.enter_cell(s, db, ev, u)
			C.left_mud(s, db, ev, u, prev)
			if _slick_step(s, db, ev, u, walked):
				slipped = true
			elif _slip_on_ice(s, db, ev, u, walked):
				slipped = true
		u.spent_move = int(u.get("spent_move", 0)) + cost
		u.moved = true
		C.adj_lag(s, db, ev, u)
		if not s.has("undo"):
			s.undo = {}
		s.undo[u.id] = snap
	elif a.type == "wait":
		if u.acted or C.flag(s, db, u, "no_act"):
			return {"ok": false, "ev": ev}
		u.acted = true
		s.erase("undo")
		var wf: int = int(Mods.get_mod(s, u.team, "wait_focus", 0))
		if wf > 0:
			u.focus = mini(int(u.focus) + wf, preload("res://core/body.gd").focus_max(db, u))
			ev.append({"t": "text", "id": u.id, "s": "缓息+%d" % wf})
		if bool(Mods.get_mod(s, u.team, "wait_mute", false)):
			u.wait_mute = true
			ev.append({"t": "text", "id": u.id, "s": "不能反击"})
	elif a.type == "shed":
		if u.acted or not C.can_shed(s, db, u):
			return {"ok": false, "ev": ev}
		if not C.shed_armor(s, db, ev, u):
			return {"ok": false, "ev": ev}
		u.acted = true
		s.erase("undo")
	elif a.type == "skill":
		var skills: Array = load("res://core/learn.gd").all_skills(db, u)
		if u.acted or not a.skill in skills or not _valid_target(s, db, u, db.skills[a.skill], a.target):
			return {"ok": false, "ev": ev}
		var sk: Dictionary = db.skills[a.skill]
		# 头残:这一发魔法/反击失败,不扣专注、不进冷却,用掉这一次头残。栏里的招还在。
		if C.cripple_stops_cast(s, u, sk):
			ev.append({"t": "text", "id": u.id, "s": "头残!"})
			u.st.erase("crip_head")
			u.acted = true
			s.erase("undo")
			_check_over(s)
			return {"ok": true, "ev": ev}
		var say := str(a.get("say", ""))
		if say in ["先点燃", "先泼湿", "推进火"] and C.armor(db, u, "torso") > 0 and C.climax_foe(s, db, u):
			ev.append({"t": "text", "id": u.id, "s": say, "big": true})
		s.actor = u.id
		var part: String = a.get("part", "")
		var empty_aim := false
		var aims: Array = []
		if a.has("aims") and a.aims is Array:
			aims = a.aims
		elif a.has("aim"):
			aims = a.aim if a.aim is Array else [a.aim]
		if not aims.is_empty():
			part = Aim.part_of(str(aims[0]))
			var tu = Board.unit_at(s, a.target)
			if tu != null:
				s.aim = {"id": tu.id, "zone": aims[0], "zones": aims, "skill": a.skill}
			if aims.all(func(z): return Aim.is_empty(str(z))):
				empty_aim = true
				var tid: String = tu.id if tu != null else u.id
				ev.append({"t": "text", "id": tid, "s": db.aim.texts.glance if str(aims[0]) == "glance" else db.aim.texts.miss})
		if empty_aim:
			ev.append({"t": "cast", "id": u.id, "skill": sk.name, "c": a.target})
			# 疾准:打空或擦过不伤人,但自己进入破绽。普通命中不走这里。
			if Mods.get_mod(s, u.team, "miss_expose", false):
				ev.append({"t": "text", "id": u.id, "s": "打空露了!"})
				C.expose(s, db, ev, u)
		else:
			Fx.cast(s, db, ev, u, sk, a.target, part)
			if Mods.get_mod(s, u.team, "hit_nick", false):
				C.nick_used(s, db, ev, u, sk)
		s.erase("aim")
		var fcost: int = load("res://core/sign.gd").paid_focus(db, u, sk)
		if fcost > 0:
			u.focus = maxi(int(u.focus) - fcost, 0)
			ev.append({"t": "text", "id": u.id, "s": "专注-%d" % fcost})
		if sk.has("cooldown"):
			u.cd[a.skill] = s.round + int(sk.cooldown)
		u.acted = true
		s.actor = ""
		C.nick_weapon(s, db, ev, u)
		if u.get("trial", {}).has(str(a.skill)):
			u.trial.erase(str(a.skill))
			u.skills.erase(str(a.skill))
			ev.append({"t": "text", "id": u.id, "s": "试学用掉"})
		s.erase("undo")
	_check_over(s)
	return {"ok": true, "ev": ev}

## 技能是否可用(冷却)。
static func ready(s: Dictionary, u: Dictionary, sk_id: String) -> bool:
	var db := Db.get_data()
	return sk_id in load("res://core/learn.gd").all_skills(db, u) and T.usable(s, db, u, db.skills[sk_id])

## 撤回移动(每个单位各自):移动后、任何人使用技能/结束回合前可撤回(动作 {type:"undo",id}),
## 恢复该单位移动前的完整状态;原位置已被别人占了则不可撤回。
static func can_undo(s: Dictionary, id: String) -> bool:
	if not s.has("undo") or not s.undo.has(id) or s.over != "":
		return false
	var o = Board.unit_at(s, s.undo[id].unit.pos)
	return o == null or o.id == id

static func preview(s: Dictionary, a: Dictionary) -> Dictionary:
	return apply(s.duplicate(true), a)

## 薄冰:踩上我方冻出来的冰,沿这一步再滑 1 格,然后落地破绽。滑行不另扣移动力,后面的手选步取消。
static func _slick_step(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, walked: Array) -> bool:
	if u.hp <= 0 or not bool(Board.tile(s, u.pos).get("slick", false)):
		return false
	if not "slippery" in Board.tile_tags(s, db, u.pos):
		return false
	var dir: Vector2i = u.facing
	var prev: Vector2i = u.pos
	if dir != Vector2i.ZERO:
		var n: Vector2i = u.pos + dir
		if Board.inside(s, n) and not Board.solid(s, db, n) and Board.unit_at(s, n) == null:
			u.pos = n
			walked.append(n)
			C.enter_cell(s, db, ev, u)
			C.left_mud(s, db, ev, u, prev)
			ev.append({"t": "text", "id": u.id, "s": "薄冰滑!"})
	if u.hp > 0:
		C.slick_land(s, db, ev, u)
	return true

## 冰辙:踩上冰后沿这一步的方向再滑。滑行不另扣移动力。刹住或滑出都算已经失控,后面的手选步取消。
static func _slip_on_ice(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, walked: Array) -> bool:
	if u.hp <= 0 or not Mods.get_mod(s, u.team, "self_slip", false):
		return false
	if not "slippery" in Board.tile_tags(s, db, u.pos):
		return false
	var extra: int = int(db.config.physics.ice_slide) + int(Mods.get_mod(s, u.team, "ice_slide_bonus", 0))
	var dir: Vector2i = u.facing
	if dir == Vector2i.ZERO or extra <= 0:
		return false
	var went := false
	for _i in extra:
		var n: Vector2i = u.pos + dir
		if not Board.inside(s, n) or Board.solid(s, db, n) or Board.unit_at(s, n) != null:
			ev.append({"t": "text", "id": u.id, "s": "冰上刹住!"})
			break
		var prev: Vector2i = u.pos
		u.pos = n
		walked.append(n)
		C.enter_cell(s, db, ev, u)
		C.left_mud(s, db, ev, u, prev)
		went = true
		if u.hp <= 0:
			break
	if went:
		ev.append({"t": "text", "id": u.id, "s": "自己也滑!"})
	return true

## 敌方行动顺序(回合队列)。
static func enemy_queue(s: Dictionary) -> Array:
	return s.units.filter(func(u): return u.team == "enemy" and u.hp > 0).map(func(u): return u.id)

## 回合结束:燃烧伤害、火焰蔓延/熄灭、进入下一回合并清理过期状态。
static func end_round(s: Dictionary) -> Array:
	var db := Db.get_data()
	var ev := []
	var fire: Dictionary = db.config.fire
	var ember := Mods.any_mod(s, "ember_spread")
	var lit := []
	for u in s.units:
		C.poison_tick(s, db, ev, u)
		C.kindle_tick(s, db, ev, u)
		if u.hp > 0 and (C.has(s, u, "burning") or "fire" in Board.tile_tags(s, db, u.pos)):
			var m: float = preload("res://core/react.gd").resolve(db, "fire", "unit", C.tags(s, db, u)).mult
			C.hit(s, db, ev, u, int(fire.burn_damage), "", m, "fire")
			if ember:
				lit += C.ember_tick(s, db, ev, u)
			else:
				C.burn_gear(s, db, ev, u)
	for v in lit:
		if v.hp > 0 and not C.has(s, v, "burning"):
			ev.append({"t": "text", "id": v.id, "s": "火蔓延!"})
			v.st["burning"] = s.round + 1 + int(db.config.status_rounds.burning)
	for u in s.units:
		var race: Dictionary = db.races[u.race]
		var t: String = Board.tile(s, u.pos).type
		var n: int = int(race.get("regen", {}).get(t, 0)) + int(race.get("regen_any", 0))
		if t == "grass":
			n += int(load("res://core/sign.gd").hook(db, u, "grass_regen", 0))
		for rt in race.get("regen_tile", []):
			if rt in Board.tile_tags(s, db, u.pos) or (rt == "fire" and Board.tile(s, u.pos).st.has("fire")):
				n += 3
		# 遗物 tile_regen
		var tile_reg: Dictionary = Mods.get_mod(s, u.team, "tile_regen", {})
		if tile_reg:
			for tk in tile_reg:
				if tk == t or tk in Board.tile_tags(s, db, u.pos):
					n += int(tile_reg[tk])
		if u.hp <= 0 or n <= 0 or u.hp >= u.max_hp:
			continue
		if race.get("regen_block", []).any(func(k): return C.has(s, u, k)):
			ev.append({"t": "text", "id": u.id, "s": "再生被阻止"})
			continue
		C.heal(ev, u, n, s)
	var spread := []
	for y in s.h:
		for x in s.w:
			var c := Vector2i(x, y)
			var t := Board.tile(s, c)
			if not Board.active(t.st, "fire", s.round):
				continue
			for d in Board.DIRS:
				if Board.inside(s, c + d):
					spread.append(c + d)
			if int(t.st.fire) == s.round:
				t.type = fire.burnt_to
				t.st.erase("fire")
				ev.append({"t": "tile", "c": c})
	for c in spread:
		C.element_tile(s, db, ev, c, "fire")
	s.erase("undo")
	s.round += 1
	for u in s.units:
		u.temp = int(u.temp) - signi(int(u.temp)) * mini(absi(int(u.temp)), int(db.config.temp.decay))
		u.focus = mini(int(u.focus) + int(db.config.focus.regen), preload("res://core/body.gd").focus_max(db, u))
		u.moved = false
		u.acted = false
		u.spent_move = 0
		u.erase("nail_used")
		u.erase("wait_mute")
		var lapse_open := false
		for k in u.st.keys():
			if int(u.st[k]) < s.round:
				if k == "exposed" and u.hp > 0:
					lapse_open = true
				u.st.erase(k)
		# 追隙:敌人的破绽这一刻才超时。反咬记在擦掉之后,避免同一轮被清掉。
		if lapse_open:
			C.arm_riposte(s, db, ev, u)
		C.tick_patch(s, db, ev, u)
	for row in s.tiles:
		for t in row:
			for k in t.st.keys():
				if int(t.st[k]) < s.round:
					t.st.erase(k)
	_check_over(s)
	return ev

static func _check_over(s: Dictionary) -> void:
	var alive := func(team): return s.units.any(func(u): return u.team == team and u.hp > 0)
	if not alive.call("player"):
		s.over = "lose"
	elif not alive.call("enemy"):
		s.over = "win"
