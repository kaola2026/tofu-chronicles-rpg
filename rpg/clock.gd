extends RefCounted

const Session = preload("res://rpg/session.gd")
const Skills = preload("res://rpg/skills.gd")
const Growth = preload("res://rpg/growth.gd")
const Rules = preload("res://core/rules.gd")
const AI = preload("res://core/ai.gd")
const Runtime = preload("res://rpg/runtime.gd")
const Combat = preload("res://core/combat.gd")
const Board = preload("res://core/board.gd")
const Db = preload("res://core/db.gd")
const Climate = preload("res://rpg/climate.gd")
const Aim = preload("res://core/aim.gd")
const OpenAct = preload("res://rpg/open_act.gd")

const ACTION_COST := 1.0
const BULLET_SCALE := 0.25
const ENEMY_WINDUP := 0.6

static func time_of(s: Dictionary) -> float:
	return float(s.get("clock", 0.0))

static func ready_at(u: Dictionary) -> float:
	return float(u.get("ready_at", 0.0))

static func is_ready(s: Dictionary, u: Dictionary) -> bool:
	return u != null and int(u.get("hp", 0)) > 0 and time_of(s) + 0.0001 >= ready_at(u)

static func spend(s: Dictionary, u: Dictionary, cost: float = ACTION_COST) -> void:
	if u == null:
		return
	u.ready_at = time_of(s) + cost

static func sync_after_round(s: Dictionary) -> void:
	s.clock = maxf(time_of(s), float(s.round) - 1.0)

static func scale(p: Dictionary, deciding: bool) -> float:
	if deciding and Growth.playstyle_of(p) == "rapid_thought":
		return BULLET_SCALE
	return 1.0

static func arm_engage(s: Dictionary, u: Dictionary) -> void:
	if u == null:
		return
	u.ready_at = maxf(ready_at(u), time_of(s) + ENEMY_WINDUP)

static func tick(s: Dictionary, p: Dictionary, dt: float, deciding: bool = false) -> Array:
	var ev := []
	if s.is_empty() or s.continuity.phase == "downed" or dt <= 0.0:
		return ev
	s.clock = time_of(s) + dt * scale(p, deciding)
	var guard := 0
	while time_of(s) + 0.0001 >= float(s.round) and guard < 8:
		ev.append_array(Climate.tick(s))
		ev.append_array(Rules.end_round(s))
		OpenAct.clear_mend(s)
		Runtime.round_start(s)
		ev.append_array(Climate.soak(s))
		ev.append_array(preload("res://rpg/haze.gd").expose(s, ev))
		Session.detect(s)
		Session.settle(s, p)
		sync_after_round(s)
		guard += 1
		if s.continuity.phase == "downed":
			return ev
	if s.continuity.phase == "combat":
		ev.append_array(_ready_enemies(s, p))
	ev.append_array(_try_styles(s, p))
	return ev

static func _ready_enemies(s: Dictionary, p: Dictionary) -> Array:
	var ev := []
	if s.continuity.phase != "combat":
		return ev
	for id in s.continuity.engaged.duplicate():
		var u = Rules.unit(s, id)
		if u == null or u.hp <= 0 or not is_ready(s, u) or bool(u.get("acted", false)):
			continue
		var opened_before: Array = OpenAct.exposed_ids(s)
		var acts: Array = OpenAct.plan(s, id)
		var from_ai := acts.is_empty()
		if from_ai:
			acts = AI.plan(s, id)
		var divert := AI.mend_divert_line(s, u, acts, from_ai)
		var applied := false
		for a in acts:
			s.over = ""
			var stepped_hot: bool = a.get("type") == "move" and int(u.get("temp", 0)) >= 1
			var result: Dictionary = Rules.apply(s, a)
			if result.ok:
				applied = true
				OpenAct.after(s, a, result.ev)
				OpenAct.arm(s, result.ev)
				ev.append_array(result.ev)
				if a.get("type") == "move":
					Climate.after_step(s, u, ev, stepped_hot)
		if applied and divert != "":
			ev.append({"t": "text", "id": id, "s": divert})
		OpenAct.arm_fresh(s, opened_before)
		spend(s, u)
		Session.detect(s)
		Session.settle(s, p)
		if s.continuity.phase == "downed":
			return ev
	return ev

static func _try_styles(s: Dictionary, p: Dictionary) -> Array:
	var ev := []
	var style := Growth.playstyle_of(p)
	if style == "auto_cast":
		var action := auto_action(s, p)
		if not action.is_empty():
			var result: Dictionary = Session.apply(s, p, action)
			if result.ok:
				ev.append_array(result.ev)
	elif style == "skill_link":
		var action := link_action(s, p)
		if not action.is_empty():
			var result: Dictionary = Session.apply(s, p, action)
			if result.ok:
				ev.append_array(result.ev)
			else:
				var target = _link_target(s)
				var h = Rules.unit(s, "hero")
				var skill := str(action.get("skill", ""))
				if target == null or int(target.get("hp", 0)) <= 0 or h == null or not target.pos in Session.targets(s, h, skill):
					_break_link(s, "目标已不在")
				else:
					_break_link(s)
	ev.append_array(take_link_tell(s))
	return ev

static func auto_action(s: Dictionary, p: Dictionary) -> Dictionary:
	if Growth.playstyle_of(p) != "auto_cast" or not "parallel_thought" in p.get("marks", []):
		return {}
	var skill := str(p.get("auto_skill", ""))
	if skill == "":
		return {}
	var h = Rules.unit(s, "hero")
	if h == null or not is_ready(s, h) or bool(h.get("acted", false)):
		return {}
	if not skill in h.skills or not Rules.ready(s, h, skill):
		return {}
	var cells: Array = Session.targets(s, h, skill)
	if cells.is_empty():
		return {}
	var pick = _coarse_target(s, cells)
	# 粗：不进处决瞄准，即使目标已破绽也只做普通施放。
	return {"type": "skill", "id": "hero", "skill": skill, "target": pick, "source": "auto"}

static func _coarse_target(s: Dictionary, cells: Array):
	var plain = null
	for c in cells:
		var u = Board.unit_at(s, c)
		if u != null and u.team == "enemy" and u.hp > 0 and not Combat.has(s, u, "exposed"):
			plain = c
			break
	return plain if plain != null else cells[0]

static func link_steps(p: Dictionary) -> Array:
	var raw = p.get("skill_link", {})
	if not raw is Dictionary or not raw.get("steps") is Array:
		return []
	return raw.steps

static func link_action(s: Dictionary, p: Dictionary) -> Dictionary:
	if Growth.playstyle_of(p) != "skill_link" or not "skill_link" in p.get("marks", []):
		return {}
	var steps := link_steps(p)
	var idx := int(s.rpg.get("link_step", 0))
	if steps.is_empty() or idx <= 0 or idx >= steps.size():
		return {}
	var h = Rules.unit(s, "hero")
	if h == null or not is_ready(s, h) or bool(h.get("acted", false)):
		return {}
	var step: Dictionary = steps[idx]
	var skill := str(step.skill)
	if not skill in h.skills or not Rules.ready(s, h, skill):
		return {}
	var target = _link_target(s)
	var cond := str(step.get("when", ""))
	if target == null or not cond_holds(s, cond, target):
		_break_link(s, _miss_reason(s, cond, target))
		return {}
	if not target.pos in Session.targets(s, h, skill):
		_break_link(s, "目标已不在")
		return {}
	return {"type": "skill", "id": "hero", "skill": skill, "target": target.pos, "source": "link"}

static func note_skill(s: Dictionary, p: Dictionary, action: Dictionary, ev: Array, ok: bool) -> void:
	if not ok or action.get("type") != "skill" or str(action.get("id", "")) != "hero":
		return
	if Growth.playstyle_of(p) != "skill_link":
		return
	var steps := link_steps(p)
	if steps.is_empty():
		return
	var skill := str(action.get("skill", ""))
	var idx := int(s.rpg.get("link_step", 0))
	if action.has("target"):
		var target = Board.unit_at(s, action.target)
		if target != null:
			s.rpg.link_target = target.id
	var hit := _skill_connected(ev, action)
	s.rpg.link_hit = hit
	if idx == 0 and skill == str(steps[0].skill):
		if hit and steps.size() > 1:
			s.rpg.link_step = 1
			_clear_link_tell(s)
		else:
			_break_link(s, "" if hit else "命中后")
		return
	if idx > 0 and idx < steps.size() and skill == str(steps[idx].skill):
		if hit and idx + 1 < steps.size():
			s.rpg.link_step = idx + 1
			_clear_link_tell(s)
		else:
			_break_link(s, "" if hit else "命中后")
		return
	if str(action.get("source", "")) != "link":
		_break_link(s)

static func _skill_connected(ev: Array, action: Dictionary) -> bool:
	for e in ev:
		if e.get("t") in ["dmg", "knock"] and int(e.get("n", 1)) >= 0:
			if e.get("t") != "dmg" or int(e.get("n", 0)) > 0 or e.get("cracked", false):
				return true
		if e.get("t") == "text" and str(e.get("s", "")).contains("触电"):
			return true
	# 地形/状态类技能：能改变目标格或命中单位即算接上。
	if action.has("target"):
		return true
	return false

static func _link_target(s: Dictionary):
	var id := str(s.rpg.get("link_target", ""))
	if id == "":
		return null
	return Rules.unit(s, id)

static func cond_label(cond: String) -> String:
	return str({"hit": "命中后", "wet": "仍潮湿", "exposed": "仍有破绽", "armor_opened": "甲已打开", "seamed": "甲缝已现", "": "命中后"}.get(cond, cond))


static func take_link_tell(s: Dictionary) -> Array:
	if s.is_empty() or not bool(s.rpg.get("link_tell_pending", false)):
		return []
	s.rpg.erase("link_tell_pending")
	var text := str(s.rpg.get("link_tell", ""))
	if text == "":
		return []
	return [{"t": "text", "id": "hero", "s": text}]


static func _clear_link_tell(s: Dictionary) -> void:
	s.rpg.erase("link_tell")
	s.rpg.erase("link_tell_pending")


static func _miss_reason(s: Dictionary, cond: String, target) -> String:
	if target == null or int(target.get("hp", 0)) <= 0:
		return "目标已不在"
	if not cond_holds(s, cond, target):
		return cond_label(cond)
	return "目标已不在"


static func _break_link(s: Dictionary, reason: String = "") -> void:
	s.rpg.link_step = 0
	s.rpg.erase("link_hit")
	if reason == "":
		_clear_link_tell(s)
		return
	s.rpg.link_tell = "连携中断：" + reason
	s.rpg.link_tell_pending = true

static func cond_holds(s: Dictionary, cond: String, target) -> bool:
	if target == null or int(target.get("hp", 0)) <= 0:
		return false
	match cond:
		"", "hit":
			return bool(s.rpg.get("link_hit", false))
		"wet":
			return Combat.has(s, target, "wet") or "wet" in Board.tile_tags(s, Db.get_data(), target.pos)
		"exposed":
			return Combat.has(s, target, "exposed")
		"armor_opened":
			return _armor_opened(target)
		"seamed":
			return not target.get("dented", {}).is_empty() or not target.get("broken", {}).is_empty() or Combat.has(s, target, "exposed")
		_:
			return false

static func _armor_opened(u: Dictionary) -> bool:
	if not u.get("broken", {}).is_empty() or not u.get("dented", {}).is_empty():
		return true
	return Combat.armor(Db.get_data(), u, "torso") <= 0

static func can_execute(s: Dictionary, actor: Dictionary, skill: String, target) -> bool:
	if target == null or not Db.get_data().skills.has(skill):
		return false
	return Aim.should_aim(s, Db.get_data(), actor, Db.get_data().skills[skill], target)
