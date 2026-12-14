extends RefCounted

const Skills = preload("res://rpg/skills.gd")
const Rules = preload("res://core/rules.gd")
const Spawn = preload("res://core/spawn.gd")
const Db = preload("res://core/db.gd")
const Board = preload("res://core/board.gd")
const Body = preload("res://core/body.gd")

static func install(s: Dictionary, p: Dictionary) -> void:
	s.rpg = {"slots": p.slots.duplicate(), "levels": p.levels.duplicate(), "extra_round": s.round,
		"extra_used": 0, "summoned": false, "pulse_round": 0, "echoes": {}, "sustains": {}}
	sync_mods(s)
	round_start(s)

static func has(s: Dictionary, id: String) -> bool:
	return id in s.get("rpg", {}).get("slots", [])

static func level(s: Dictionary, id: String) -> int:
	return int(s.get("rpg", {}).get("levels", {}).get(id, 1))

static func aim_seconds(s: Dictionary, actor: String) -> float:
	return 0.2 * level(s, "rapid_thought") if actor == "hero" and has(s, "rapid_thought") else 0.0

static func after_action(s: Dictionary, actor: String) -> bool:
	if s.over != "" or actor != "hero" or not has(s, "parallel_thought"):
		return false
	var h = Rules.unit(s, actor)
	if h == null or h.hp <= 0 or not h.acted:
		return false
	if int(s.rpg.extra_round) != int(s.round):
		s.rpg.extra_round = s.round
		s.rpg.extra_used = 0
	if int(s.rpg.extra_used) >= 1:
		return false
	s.rpg.extra_used += 1
	h.acted = false
	return true

static func summon_error(s: Dictionary) -> String:
	if not has(s, "mirror_self") or s.over != "":
		return "未装配分身术或战斗已结束"
	var h = Rules.unit(s, "hero")
	if h == null or h.hp <= 0 or h.acted:
		return "本体本轮已行动或已倒下"
	if s.rpg.summoned:
		return "召唤预算已用；胜利或安全营地休整后恢复"
	if summon_cell(s).x < 0:
		return "本体周围没有可站立的空地"
	return ""

static func summon_cell(s: Dictionary) -> Vector2i:
	var h = Rules.unit(s, "hero")
	if h == null:
		return Vector2i(-1, -1)
	for direction in Board.DIRS:
		var cell: Vector2i = h.pos + direction
		if Board.inside(s, cell) and Board.unit_at(s, cell) == null and not "solid" in Board.tile_tags(s, Db.get_data(), cell):
			return cell
	return Vector2i(-1, -1)

static func summon(s: Dictionary) -> String:
	var error := summon_error(s)
	if error != "":
		return error
	var cell := summon_cell(s)
	var h: Dictionary = Rules.unit(s, "hero")
	var action := Rules.apply(s, {"type": "wait", "id": "hero"})
	if not action.ok:
		return "本体当前不能行动"
	var echo := Spawn.spawn(s, Db.get_data(), "hero", cell)
	echo.name = "分身"
	echo.id = "rpg_echo"
	echo.equip = h.equip.duplicate()
	echo.broken = h.broken.duplicate()
	echo.dented = h.dented.duplicate()
	echo.dent_scar = h.dent_scar.duplicate()
	echo.skills = Skills.actions({"slots": s.rpg.slots, "levels": s.rpg.levels})
	echo.stats = h.stats.duplicate()
	echo.bonus = h.bonus.duplicate()
	echo.max_hp = maxi(1, int(h.max_hp) / 2)
	echo.base_hp = echo.max_hp
	echo.hp = echo.max_hp
	var duration := 2 + (1 if level(s, "mirror_self") >= 5 else 0) + (1 if level(s, "mirror_self") >= 10 else 0)
	s.rpg.echoes[echo.id] = int(s.round) + duration
	s.rpg.summoned = true
	after_action(s, "hero")
	return ""

static func round_start(s: Dictionary) -> void:
	for id in s.rpg.echoes.keys():
		if int(s.round) >= int(s.rpg.echoes[id]):
			var echo = Rules.unit(s, id)
			if echo != null:
				s.units.erase(echo)
			s.rpg.echoes.erase(id)
	if s.over == "":
		Rules._check_over(s)
	if int(s.rpg.pulse_round) == int(s.round):
		return
	s.rpg.pulse_round = s.round
	var h = Rules.unit(s, "hero")
	sync_mods(s)
	tick_sustains(s)
	if not has(s, "focus_aura") or h == null or h.hp <= 0 or s.over != "":
		return
	var radius := 2 if level(s, "focus_aura") >= 5 else 1
	var amount := 2 if level(s, "focus_aura") >= 10 else 1
	for ally in s.units:
		if ally.team == "player" and ally.hp > 0 and Board.dist(h.pos, ally.pos) <= radius:
			ally.focus = mini(int(ally.focus) + amount, Body.focus_max(Db.get_data(), ally))


static func sync_mods(s: Dictionary) -> void:
	if not s.has("team_mods"):
		s.team_mods = {"player": {}, "enemy": {}}
	elif not s.team_mods.get("player") is Dictionary:
		s.team_mods.player = {}
	var m: Dictionary = s.team_mods.player
	for key in ["expose_rounds", "collide_mult", "floor_extra"]:
		m.erase(key)
	if has(s, "wall_sense"):
		m.expose_rounds = 2 if level(s, "wall_sense") >= 10 else 1
		m.collide_mult = 1.2 if level(s, "wall_sense") >= 5 else 1.1
	if has(s, "residual_favor"):
		m.floor_extra = 2 if level(s, "residual_favor") >= 10 else 1


static func sustains_of(s: Dictionary) -> Dictionary:
	var raw = s.get("rpg", {}).get("sustains", {})
	return raw if raw is Dictionary else {}


static func is_on(s: Dictionary, id: String) -> bool:
	return has(s, id) and bool(sustains_of(s).get(id, false))


static func active_ids(s: Dictionary) -> Array:
	var out: Array = []
	for id in sustains_of(s):
		if is_on(s, id):
			out.append(id)
	return out


static func turn_off(s: Dictionary, id: String, ev: Array, why: String = "") -> void:
	if not s.get("rpg", {}).get("sustains") is Dictionary:
		return
	if not bool(s.rpg.sustains.get(id, false)):
		return
	s.rpg.sustains[id] = false
	if why != "":
		ev.append({"t": "text", "id": "hero", "s": why})
	else:
		ev.append({"t": "text", "id": "hero", "s": Skills.display_name(id) + "已关闭"})


static func toggle(s: Dictionary, id: String) -> Dictionary:
	var ev := []
	if not Skills.is_sustain(id):
		return {"ok": false, "ev": ev, "why": "不是持续技能"}
	if not has(s, id):
		return {"ok": false, "ev": ev, "why": "未装配该持续技能"}
	var h = Rules.unit(s, "hero")
	if h == null or int(h.get("hp", 0)) <= 0 or s.get("over", "") != "" or s.get("continuity", {}).get("phase", "") == "downed":
		return {"ok": false, "ev": ev, "why": "倒下时不能开关持续技能"}
	if is_on(s, id):
		turn_off(s, id, ev)
		return {"ok": true, "ev": ev, "why": ""}
	if not s.rpg.get("sustains") is Dictionary:
		s.rpg.sustains = {}
	s.rpg.sustains[id] = true
	if not s.rpg.get("sustain_started") is Dictionary:
		s.rpg.sustain_started = {}
	s.rpg.sustain_started[id] = int(s.round)
	ev.append({"t": "text", "id": "hero", "s": Skills.display_name(id) + "已开启"})
	_apply_sustain(s, id, ev, true)
	return {"ok": true, "ev": ev, "why": ""}


static func tick_sustains(s: Dictionary) -> Array:
	var ev := []
	if not s.get("rpg") is Dictionary:
		return ev
	sync_mods(s)
	if not s.rpg.get("sustains") is Dictionary:
		return ev
	var h = Rules.unit(s, "hero")
	for id in s.rpg.sustains.keys():
		if not bool(s.rpg.sustains[id]):
			continue
		if not has(s, id) or h == null or int(h.get("hp", 0)) <= 0 or s.get("over", "") != "" or s.get("continuity", {}).get("phase", "") == "downed":
			turn_off(s, id, ev, Skills.display_name(id) + "已中断")
			continue
		if not _apply_sustain(s, id, ev, false):
			turn_off(s, id, ev, Skills.display_name(id) + "已中断")
	return ev


static func _apply_sustain(s: Dictionary, id: String, ev: Array, opening: bool) -> bool:
	var h = Rules.unit(s, "hero")
	if h == null:
		return false
	var Combat = load("res://core/combat.gd")
	var Clock = load("res://rpg/clock.gd")
	match id:
		"guard_flow":
			if not opening and int(h.focus) < 1:
				return false
			if not opening:
				h.focus -= 1
			Combat.set_status(s, Db.get_data(), ev, h, "guard_stance")
			return true
		"spring_trail":
			var started := int(s.rpg.get("sustain_started", {}).get("spring_trail", s.round))
			var elapsed := int(s.round) - started
			if not opening and elapsed > 0 and elapsed % 2 == 0:
				if int(h.focus) < 1:
					return false
				h.focus -= 1
			leave_wet(s, h.pos, ev)
			return true
		"focus_chant":
			if not opening:
				h.focus = mini(int(h.focus) + 1, Body.focus_max(Db.get_data(), h))
				Clock.spend(s, h, 0.5)
			return true
		_:
			return false


static func leave_wet(s: Dictionary, c: Vector2i, ev: Array = []) -> void:
	if not Board.inside(s, c) or Board.solid(s, Db.get_data(), c):
		return
	var t: Dictionary = Board.tile(s, c)
	var extra := 2 if has(s, "residual_favor") else 0
	if has(s, "residual_favor") and level(s, "residual_favor") >= 10:
		extra += 1
	var until := int(s.round) + 3 + extra
	if t.st.has("wet"):
		until = maxi(int(t.st.wet), until)
	t.st["wet"] = until
	if ev != null:
		ev.append({"t": "tile", "c": c, "into": ""})
	preload("res://rpg/climate.gd").after_action(s, ev if ev != null else [])
