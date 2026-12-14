extends RefCounted

const Db = preload("res://core/db.gd")
const Board = preload("res://core/board.gd")
const Rules = preload("res://core/rules.gd")
const AI = preload("res://core/ai.gd")
const Spawn = preload("res://core/spawn.gd")
const Mimic = preload("res://rpg/mimic.gd")
const Skills = preload("res://rpg/skills.gd")
const Runtime = preload("res://rpg/runtime.gd")
const Legacy = preload("res://rpg/world.gd")
const Zones = preload("res://rpg/zones.gd")
const Haze = preload("res://rpg/haze.gd")
const Clock = preload("res://rpg/clock.gd")
const Combat = preload("res://core/combat.gd")
const Chapters = preload("res://rpg/chapters.gd")
const OpenAct = preload("res://rpg/open_act.gd")
const Climate = preload("res://rpg/climate.gd")
const Scenery = preload("res://rpg/scenery.gd")
const Loot = preload("res://rpg/loot.gd")
const Cloth = preload("res://rpg/cloth.gd")
const EXPLORE_FIRE := 12
const HOME := Vector2i(2, 3)
const POSITIONS := [Vector2i(9, 3), Vector2i(14, 4), Vector2i(16, 8), Vector2i(17, 12), Vector2i(5, 7), Vector2i(5, 12), Vector2i(13, 12)]

static func catalog() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://rpg/campaign.json"))

static func encode(s: Dictionary) -> String:
	return Marshalls.raw_to_base64(var_to_bytes(s))

static func decode(text: String):
	if text.length() > 2000000 or text.length() < 8:
		return null
	return bytes_to_var(Marshalls.base64_to_raw(text))

static func valid(s) -> bool:
	Cloth.install()
	if not s is Dictionary or not s.get("units") is Array or not s.get("tiles") is Array:
		return false
	if s.has("zone") and not s.zone is String:
		return false
	if s.has("atlas") and not s.atlas is Dictionary:
		return false
	var zone := Zones.current(s)
	if not Zones.known(zone):
		return false
	var span: Vector2i = Zones.size_of(zone)
	if s.get("w") != span.x or s.get("h") != span.y or not _valid_tiles(s.tiles, span.x, span.y):
		return false
	if not s.get("round") is int or s.round < 1 or not s.get("continuity") is Dictionary or not s.get("rpg") is Dictionary:
		return false
	if not s.rpg.get("mimic", "") in ["", "water", "fire", "earth"] or not s.rpg.get("mimic_ready", 0) is int or int(s.rpg.get("mimic_ready", 0)) < 0:
		return false
	if s.rpg.has("sustains"):
		if not s.rpg.sustains is Dictionary:
			return false
		for sid in s.rpg.sustains:
			if not sid is String or not s.rpg.sustains[sid] is bool:
				return false
	var c: Dictionary = s.continuity
	if not c.get("phase") in ["explore", "combat", "downed"] or not c.get("engaged") is Array or not c.get("claimed") is Array:
		return false
	if s.units.size() > 128 or not s.get("over") is String:
		return false
	for key in ["slots", "levels", "echoes"]:
		if typeof(s.rpg.get(key)) != (TYPE_ARRAY if key == "slots" else TYPE_DICTIONARY):
			return false
	for key in ["extra_round", "extra_used", "pulse_round"]:
		if not s.rpg.get(key) is int:
			return false
	if not s.rpg.get("summoned") is bool or not c.get("deaths") is int or not c.get("cache") is bool:
		return false
	if (c.phase == "explore" and not c.engaged.is_empty()) or (c.phase == "combat" and c.engaged.is_empty()):
		return false
	var ids := []
	for u in s.units:
		if not u is Dictionary or not u.get("id") is String or u.id in ids or not u.get("pos") is Vector2i or not Board.inside(s, u.pos):
			return false
		if not u.get("team") in ["player", "enemy"] or not u.get("hp") is int or not u.get("st") is Dictionary or not u.get("equip") is Array:
			return false
		for key in ["max_hp", "focus", "temp", "spent_move", "level", "xp", "base_hp", "mass_mod"]:
			if not u.get(key) is int:
				return false
		if not Climate.unit_keys_ok(u):
			return false
		for key in ["wounds", "disabled", "broken", "dented", "dent_scar", "cd", "ai_flags", "bonus", "stats", "sockets"]:
			if not u.get(key) is Dictionary:
				return false
		if not u.get("skills") is Array or not u.get("acted") is bool or not u.get("moved") is bool or not u.get("facing") is Vector2i:
			return false
		if not Db.get_data().races.has(u.get("race")) or not Db.get_data().units.has(u.get("tpl")) or not u.get("name") is String:
			return false
		for gear in u.equip:
			if not Db.get_data().equipment.has(gear):
				return false
		for skill in u.skills:
			if not Db.get_data().skills.has(skill):
				return false
		if u.id == "hero" and u.hp > 0 and Board.solid(s, Db.get_data(), u.pos):
			return false
		ids.append(u.id)
	var occupied := []
	for u in s.units:
		if u.hp > 0:
			if u.pos in occupied:
				return false
			occupied.append(u.pos)
	if not "hero" in ids:
		return false
	if not _valid_atlas(s, zone, ids):
		return false
	for id in s.rpg.echoes:
		if not id in ids or not s.rpg.echoes[id] is int:
			return false
	for id in c.engaged:
		if not id in ids or Rules.unit(s, id).team != "enemy":
			return false
	for id in c.claimed:
		if not id is int or id < 0 or id >= 7:
			return false
	if not Haze.valid_on(s):
		return false
	if not Loot.valid_on(s):
		return false
	return true

static func upgrade(p: Dictionary) -> Dictionary:
	if int(p.schema) == 4:
		return p
	var w: Dictionary = p.get("world", Legacy.fresh())
	var s := Legacy.terrain(w)
	s.over = ""
	s.level = "continuous"
	s.node = "world"
	var h := Spawn.spawn(s, Db.get_data(), "hero", Legacy.position(w))
	var claimed: Array = p.cleared.duplicate()
	for stage in p.lessons:
		if not int(stage) in claimed:
			claimed.append(int(stage))
	for stage in 7:
		var u := Spawn.spawn(s, Db.get_data(), catalog().stages[stage].foes[0].tpl, POSITIONS[stage])
		u.id = "world_foe_%d" % stage
		u.world_stage = stage
		u.name = catalog().stages[stage].name
		if stage in claimed:
			u.hp = 0
	s.continuity = {"phase": "explore", "engaged": [], "claimed": claimed, "cache": "cache" in w.found, "deaths": 0}
	Runtime.install(s, p)
	Climate.ensure(s)
	sync_build(s, p)
	var old_active := int(p.active)
	if old_active >= 0:
		s.continuity.phase = "combat"
		s.continuity.engaged = ["world_foe_%d" % old_active]
	p.legacy_world = w.duplicate(true)
	p.legacy_active = old_active
	p.erase("world")
	p.schema = 4
	p.active = 0 if old_active >= 0 else -1
	p.continuum = encode(s)
	return p

static func sync_build(s: Dictionary, p: Dictionary) -> void:
	var h: Dictionary = Rules.unit(s, "hero")
	h.equip = []
	for uid in p.equipped:
		for it in p.inventory:
			if int(it.uid) == int(uid):
				h.equip.append(it.kind)
	s.rpg.slots = p.slots.duplicate()
	s.rpg.levels = p.levels.duplicate()
	if not s.rpg.get("sustains") is Dictionary:
		s.rpg.sustains = {}
	for sid in s.rpg.sustains.keys():
		if bool(s.rpg.sustains[sid]) and not sid in p.slots:
			s.rpg.sustains[sid] = false
	Runtime.sync_mods(s)
	Climate.ensure(s)
	Chapters.outfit(s)
	Scenery.ensure_field(s)
	Zones.ensure_field(s)
	Loot.ensure(s)
	if s.get("atlas") is Dictionary:
		for parked in s.atlas.values():
			if parked is Dictionary:
				Loot.ensure(parked)
	Mimic.sync(s, p)
	Cloth.ensure(s)

static func sees(s: Dictionary, a: Vector2i, b: Vector2i, distance: int = 3) -> bool:
	if Board.dist(a, b) > distance:
		return false
	var delta := b - a
	var x := absi(delta.x)
	var y := absi(delta.y)
	var step := Vector2i(signi(delta.x), signi(delta.y))
	var at := a
	var ix := 0
	var iy := 0
	while ix < x or iy < y:
		var decision := (1 + 2 * ix) * y - (1 + 2 * iy) * x
		if decision == 0:
			if Board.solid(s, Db.get_data(), at + Vector2i(step.x, 0)) or Board.solid(s, Db.get_data(), at + Vector2i(0, step.y)):
				return false
			at += step
			ix += 1
			iy += 1
		elif decision < 0:
			at.x += step.x
			ix += 1
		else:
			at.y += step.y
			iy += 1
		if at != b and Board.solid(s, Db.get_data(), at):
			return false
	return true

static func detect(s: Dictionary) -> void:
	for u in s.units:
		if u.team != "enemy" or u.hp <= 0 or u.id in s.continuity.engaged:
			continue
		if not Chapters.can_detect(s, u):
			continue
		if s.units.any(func(ally): return ally.team == "player" and ally.hp > 0 and sees(s, u.pos, ally.pos)):
			engage(s, u.id)

static func engage(s: Dictionary, id: String) -> void:
	if s.continuity.phase == "explore":
		s.continuity.phase = "combat"
	if not id in s.continuity.engaged:
		s.continuity.engaged.append(id)
		Clock.arm_engage(s, Rules.unit(s, id))

static func settle(s: Dictionary, p: Dictionary) -> void:
	for u in s.units:
		if u.team != "enemy" or u.hp > 0 or not u.has("world_stage"):
			continue
		var stage := int(u.world_stage)
		if stage in s.continuity.claimed:
			continue
		s.continuity.claimed.append(stage)
		if stage >= 4:
			p.insight += 12
			if not stage in p.lessons:
				p.lessons.append(stage)
		else:
			p.inventory.append({"uid": int(p.next_uid), "kind": catalog().stages[stage].rewards[0]})
			p.next_uid += 1
	for stage in s.continuity.claimed:
		if stage < 4 and not stage in p.cleared:
			p.cleared.append(stage)
	p.cleared.sort()
	var living_allies: bool = s.units.any(func(u): return u.team == "player" and u.hp > 0)
	if not living_allies:
		s.continuity.phase = "downed"
		p.last_result = "lose"
	elif s.continuity.phase == "combat" and not s.continuity.engaged.any(func(id): return Rules.unit(s, id).hp > 0):
		s.continuity.phase = "explore"
		p.last_result = "win"
		s.continuity.engaged.clear()
		remove_echoes(s)
		s.rpg.summoned = false
		if Rules.unit(s, "hero").hp <= 0:
			s.continuity.phase = "downed"
			p.last_result = "lose"
	s.over = "lose" if s.continuity.phase == "downed" else ""
	p.active = -1 if s.continuity.phase == "explore" else 0

static func remove_echoes(s: Dictionary) -> void:
	for u in s.units.duplicate():
		if u.id == "rpg_echo":
			s.units.erase(u)
	s.rpg.echoes.clear()

static func apply(s: Dictionary, p: Dictionary, action: Dictionary) -> Dictionary:
	if action.type == "travel":
		var gate_why := _travel_block(s)
		if gate_why != "":
			return {"ok": false, "ev": [], "why": gate_why}
		var trip := Zones.travel(s)
		if trip.ok:
			detect(s)
			settle(s, p)
		return trip
	if s.continuity.phase == "downed":
		return {"ok": false, "ev": []}
	var events := []
	var actions := [action]
	if s.continuity.phase == "explore" and action.type == "move" and action.has("path"):
		actions = []
		for c in action.path:
			actions.append({"type": "move", "id": action.id, "path": [c]})
	var ok := false
	for a in actions:
		var was_exploring: bool = s.continuity.phase == "explore"
		var before := {}
		for u in s.units:
			if u.team == "enemy":
				before[u.id] = var_to_bytes(u)
		s.over = ""
		var actor = Rules.unit(s, str(a.get("id", "")))
		if actor != null and a.type in ["move", "skill", "wait", "absorb"] and not Clock.is_ready(s, actor):
			return {"ok": ok, "ev": events, "why": "尚未就绪"}
		if a.type == "move" and a.has("path"):
			for cell in a.path:
				var gate_why := Chapters.blocked(s, cell)
				if gate_why != "":
					return {"ok": ok, "ev": events, "why": gate_why}
		if a.type == "skill" and a.has("target"):
			var marked = Board.unit_at(s, a.target)
			if marked != null:
				s.rpg.link_target = marked.id
		var charged: bool = a.type == "skill" and a.get("id") == "hero" and a.get("skill", "") == Mimic.action(s) and Mimic.action(s) != ""
		if a.type == "skill" and str(a.get("skill", "")) == "earthwall" and a.has("target"):
			var site := wall_site_error(s, a.target)
			if site != "":
				return {"ok": ok, "ev": events, "why": site}
		var opened_before: Array = OpenAct.exposed_ids(s)
		var result: Dictionary
		var burned_before := false
		var stepped_wet := false
		var stepped_hot := false
		if a.type == "move" and actor != null:
			stepped_hot = int(actor.get("temp", 0)) >= 1
			if actor.id == "hero":
				burned_before = Combat.has(s, actor, "burning")
				stepped_wet = "wet" in Board.tile_tags(s, Db.get_data(), actor.pos)
		if a.type == "loot":
			result = Loot.take(s, p, a.get("target", null))
		elif a.type == "absorb":
			result = Mimic.absorb(s, a)
		elif charged:
			result = Mimic.release(s, a)
		elif a.type == "skill" and Skills.is_sustain(str(a.get("skill", ""))):
			result = Runtime.toggle(s, str(a.skill))
		elif a.type == "skill" and str(a.get("skill", "")) == "mirror_self":
			var err := Runtime.summon(s)
			result = {"ok": err == "", "ev": [] if err != "" else [{"t": "text", "id": "hero", "s": "分身术"}], "why": err}
		else:
			result = Rules.apply(s, a)
		if not result.ok:
			return {"ok": ok, "ev": events, "why": result.get("why", "不合法的目标、行动或资源不足")}
		Chapters.hold_first_strip(s, result.ev)
		Chapters.hold_first_open(s, result.ev, a)
		OpenAct.after(s, a, result.ev)
		OpenAct.arm(s, result.ev)
		if a.type == "absorb" or charged:
			Mimic.sync(s, p)
		ok = true
		var ev_from := events.size()
		events.append_array(result.ev)
		if a.type == "move" and actor != null and actor.id == "hero" and result.ok:
			Loot.pick_all(s, p, events, actor.pos)
			if Runtime.is_on(s, "spring_trail"):
				Runtime.leave_wet(s, actor.pos, events)
			if Runtime.has(s, "residual_favor") and not burned_before and Combat.has(s, actor, "burning") and "fire" in Board.tile_tags(s, Db.get_data(), actor.pos):
				actor.st.erase("burning")
				events.append({"t": "text", "id": "hero", "s": "小心落步，未引燃"})
			if Runtime.has(s, "wet_step"):
				var now_wet: bool = "wet" in Board.tile_tags(s, Db.get_data(), actor.pos)
				if stepped_wet or now_wet:
					events.append({"t": "text", "id": "hero", "s": "踏潮"})
					s.rpg.wet_step = true
		if actor != null and a.type in ["skill", "wait", "absorb"]:
			var closed: bool = a.type == "skill" and Skills.is_sustain(str(a.get("skill", ""))) and not Runtime.is_on(s, str(a.skill))
			if not closed:
				Clock.spend(s, actor)
		elif actor != null and a.type == "move" and s.continuity.phase == "explore":
			# 探索步进会马上结算一轮并同步时钟；交战中的走位仍占用同一段就绪窗口，便于接技能。
			Clock.spend(s, actor)
		if actor != null and bool(s.rpg.get("wet_step", false)):
			s.rpg.wet_step = false
			actor.ready_at = maxf(Clock.time_of(s), float(actor.get("ready_at", 0.0)) - 0.25)
		if a.type == "skill":
			Clock.note_skill(s, p, a, result.ev, true)
			events.append_array(Clock.take_link_tell(s))
		if was_exploring and a.type == "skill" and a.get("skill", "") == "fire_floor":
			hold_explore_fire(s, a.target)
		if a.type == "skill" and a.get("skill", "") == Haze.SKILL:
			Haze.clear_area(s, a.target)
		var skill_id := str(a.get("skill", "")) if a.type == "skill" else ""
		var produced: Array = events.slice(ev_from)
		var seen := produced.size()
		Climate.after_action(s, produced, skill_id, a.get("target", null))
		if produced.size() > seen:
			events.append_array(produced.slice(seen))
		Loot.drop_from(s, produced)
		if a.type == "move" and actor != null:
			Climate.after_step(s, actor, events, stepped_hot)
		var touched := {}
		for u in s.units:
			if u.team == "enemy":
				touched[u.id] = var_to_bytes(u)
		events.append_array(Haze.expose(s, result.ev))
		if a.type == "skill" and a.has("target"):
			var target = Board.unit_at(s, a.target)
			if target != null and target.team == "enemy":
				engage(s, target.id)
		for u in s.units:
			if u.team == "enemy" and before.has(u.id) and touched.has(u.id) and before[u.id] != touched[u.id]:
				engage(s, u.id)
		detect(s)
		if s.continuity.phase == "combat":
			Runtime.after_action(s, a.id)
		settle(s, p)
		OpenAct.arm_fresh(s, opened_before)
		if was_exploring and s.continuity.phase == "explore":
			var trip := Zones.travel(s)
			if trip.ok:
				events.append_array(trip.ev)
				if actor != null:
					actor.ready_at = Clock.time_of(s)
				detect(s)
				settle(s, p)
				break
			events.append_array(Climate.tick(s))
			events.append_array(Rules.end_round(s))
			Runtime.round_start(s)
			events.append_array(Climate.soak(s))
			Clock.sync_after_round(s)
			if actor != null:
				actor.ready_at = Clock.time_of(s)
			detect(s)
			settle(s, p)
		if was_exploring and s.continuity.phase != "explore":
			if actor != null:
				actor.ready_at = Clock.time_of(s)
			break
	return {"ok": ok, "ev": events}

static func end_turn(s: Dictionary, p: Dictionary) -> Array:
	var events := []
	if s.continuity.phase == "downed":
		return events
	if s.continuity.phase == "combat":
		var done := []
		while true:
			var pending: Array = s.continuity.engaged.filter(func(id): return not id in done and Rules.unit(s, id).hp > 0)
			if pending.is_empty():
				break
			var id: String = pending[0]
			done.append(id)
			var opened_before: Array = OpenAct.exposed_ids(s)
			var u = Rules.unit(s, id)
			var acts: Array = OpenAct.plan(s, id)
			var from_ai := acts.is_empty()
			if from_ai:
				acts = AI.plan(s, id)
			var divert := AI.mend_divert_line(s, u, acts, from_ai)
			var applied := false
			for a in acts:
				s.over = ""
				var result: Dictionary = Rules.apply(s, a)
				if result.ok:
					applied = true
					OpenAct.after(s, a, result.ev)
					OpenAct.arm(s, result.ev)
				events.append_array(result.ev)
				detect(s)
				settle(s, p)
			if applied and divert != "":
				events.append({"t": "text", "id": id, "s": divert})
			OpenAct.arm_fresh(s, opened_before)
			if s.continuity.phase == "downed":
				return events
	events.append_array(Haze.expose(s, events))
	events.append_array(Climate.tick(s))
	events.append_array(Rules.end_round(s))
	OpenAct.clear_mend(s)
	Runtime.round_start(s)
	events.append_array(Climate.soak(s))
	Clock.sync_after_round(s)
	for id in s.continuity.get("engaged", []):
		var foe = Rules.unit(s, id)
		if foe != null:
			Clock.spend(s, foe)
	detect(s)
	settle(s, p)
	return events

static func escape(s: Dictionary, p: Dictionary) -> String:
	if s.continuity.phase != "combat":
		return "当前不在交战"
	var h: Dictionary = Rules.unit(s, "hero")
	for id in s.continuity.engaged:
		var u: Dictionary = Rules.unit(s, id)
		if u.hp > 0 and Board.dist(u.pos, h.pos) <= 6:
			return "须与所有参战存活敌人距离超过6格才能原地脱战"
	if s.units.any(func(u): return u.team == "enemy" and u.hp > 0 and sees(s, u.pos, h.pos)):
		return "附近仍有敌人能发现你，不能脱战"
	s.continuity.phase = "explore"
	p.last_result = "retreat"
	s.continuity.engaged.clear()
	remove_echoes(s)
	settle(s, p)
	return ""

static func rescue(s: Dictionary, p: Dictionary, ev: Array = []) -> String:
	if s.continuity.phase != "downed":
		return "仅倒下后可请求营地救援"
	if Zones.current(s) != Zones.OVERWORLD:
		var back := Zones.return_overworld(s, HOME)
		if not back.ok:
			return str(back.get("why", "无法返回地上营地"))
	var h: Dictionary = Rules.unit(s, "hero")
	var landing: Vector2i = Zones.landing(s, HOME)
	if landing.x < 0:
		return "营地附近没有可用救援落点"
	remove_echoes(s)
	h.pos = landing
	Climate.break_local_hint(s)
	Climate._announce_local(s, h, ev)
	h.hp = h.max_hp
	h.wounds.clear()
	h.disabled.clear()
	h.st.clear()
	h.erase("poison")
	h.acted = false
	h.spent_move = 0
	p.insight = maxi(0, int(p.insight) - 2)
	s.continuity.deaths += 1
	s.continuity.phase = "explore"
	s.continuity.engaged.clear()
	detect(s)
	settle(s, p)
	return ""



static func targets(s: Dictionary, u: Dictionary, sk_id: String) -> Array:
	var out := []
	for c in Rules.targets(s, u, sk_id):
		if sk_id == "earthwall" and wall_site_error(s, c) != "":
			continue
		out.append(c)
	return out

static func skill_block_reason(s: Dictionary, u: Dictionary, sk_id: String) -> String:
	if Skills.is_sustain(sk_id):
		if not Runtime.has(s, sk_id) and not Runtime.is_on(s, sk_id):
			return "未装备该持续技能"
		if Runtime.is_on(s, sk_id):
			return ""
	if sk_id == "mirror_self":
		return Runtime.summon_error(s)
	if not Clock.is_ready(s, u):
		return "尚未就绪"
	if bool(u.get("acted", false)):
		return "本轮已行动"
	if int(s.round) < int(u.cd.get(sk_id, 0)):
		return "冷却中"
	if Skills.is_sustain(sk_id):
		return ""
	if not Rules.ready(s, u, sk_id):
		return "现在不能使用"
	return ""

## 非法目标的短原因。不改射程或合法性，只说明为何不在 targets 里。
static func target_error(s: Dictionary, u: Dictionary, sk_id: String, c: Vector2i) -> String:
	if c in targets(s, u, sk_id):
		return ""
	if not Board.inside(s, c):
		return "目标超出地图"
	if sk_id == "earthwall":
		var site := wall_site_error(s, c)
		if site != "":
			return site
	if not Db.get_data().skills.has(sk_id):
		return "不是当前技能的合法目标"
	var sk: Dictionary = Db.get_data().skills[sk_id]
	var reach := int(sk.get("range", 0))
	if sk.get("need_clear", false):
		var Ranges = load("res://core/ranges.gd")
		if Ranges.oct_dir(u.pos, c) == Vector2i.ZERO:
			return "须沿四正向或45度斜向直线"
		if Ranges.oct_steps(u.pos, c) > reach:
			return "超出射程（%d格）" % reach
		return "中途有墙或单位挡住"
	if str(sk.get("status", "")) != "" and Board.unit_at(s, c) == null:
		return "须指定单位，不能打空地"
	if Board.dist(u.pos, c) > reach:
		return "超出射程（%d格）" % reach
	return "不是当前技能的合法目标"

static func wall_site_error(s: Dictionary, cell) -> String:
	if not cell is Vector2i:
		return "需要指定一格"
	var at: Vector2i = cell
	if not Board.inside(s, at):
		return "不在棋盘内"
	if Zones.current(s) == Zones.OVERWORLD and at == HOME:
		return "不能盖住营地"
	if Zones.gate_at(s, at) != null:
		return "不能盖住异空间入口"
	if not _keeps_exit(s, at):
		return "不能堵死唯一出口"
	return ""

static func _exits(s: Dictionary) -> Array:
	var out := []
	var db: Dictionary = Db.get_data()
	if Zones.current(s) == Zones.OVERWORLD and Board.inside(s, HOME) and not Board.solid(s, db, HOME):
		out.append(HOME)
	var zone_id := Zones.current(s)
	if not Zones.known(zone_id):
		return out
	var zone: Dictionary = Zones.catalog()[zone_id]
	if str(zone.get("scenery", "")) != "" and str(s.get("scenery", "")) != str(zone.scenery):
		return out
	for gate in zone.get("gates", []):
		var at: Vector2i = gate.at
		if at in out:
			continue
		if Board.inside(s, at) and not Board.solid(s, db, at):
			out.append(at)
	return out

static func _can_reach(s: Dictionary, start: Vector2i, goal: Vector2i, blocked) -> bool:
	if start == goal:
		return true
	var db: Dictionary = Db.get_data()
	var seen := {start: true}
	var q := [start]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		for d in Board.DIRS:
			var n: Vector2i = c + d
			if seen.has(n) or not Board.inside(s, n) or Board.solid(s, db, n):
				continue
			if blocked is Vector2i and n == blocked:
				continue
			if n == goal:
				return true
			seen[n] = true
			q.append(n)
	return false

static func _keeps_exit(s: Dictionary, blocked: Vector2i) -> bool:
	var hero = Rules.unit(s, "hero")
	if hero == null:
		return true
	var open := []
	for cell in _exits(s):
		if cell != blocked and _can_reach(s, hero.pos, cell, null):
			open.append(cell)
	if open.is_empty():
		return true
	for cell in open:
		if _can_reach(s, hero.pos, cell, blocked):
			return true
	return false

static func hold_explore_fire(s: Dictionary, center) -> void:
	if center == null:
		return
	var at: Vector2i = center
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var cell := at + Vector2i(dx, dy)
			if not Board.inside(s, cell):
				continue
			var tile: Dictionary = Board.tile(s, cell)
			if tile.st.has("fire"):
				tile.st.fire = maxi(int(tile.st.fire), int(s.round) + EXPLORE_FIRE)

static func restable(s: Dictionary, at: Vector2i) -> bool:
	if s.is_empty() or not s.get("continuity") is Dictionary:
		return false
	if s.continuity.phase != "explore" or Zones.current(s) != Zones.OVERWORLD:
		return false
	if Board.dist(at, HOME) > 1 or Board.solid(s, Db.get_data(), at):
		return false
	var occupant = Board.unit_at(s, at)
	if occupant != null and occupant.id != "hero":
		return false
	for u in s.units:
		if u.team == "enemy" and int(u.hp) > 0 and u.id != Chapters.ID and Board.dist(u.pos, at) <= 6:
			return false
	return true

static func rest_cells(s: Dictionary) -> Array:
	var cells := []
	if s.is_empty():
		return cells
	var spots := [HOME]
	for d in Board.DIRS:
		spots.append(HOME + d)
	for at in spots:
		if restable(s, at):
			cells.append(at)
	return cells

static func rest(s: Dictionary, p: Dictionary) -> String:
	var h: Dictionary = Rules.unit(s, "hero")
	if not restable(s, h.pos):
		return "仅营地旁且6格内无存活敌人可休整"
	for i in 3:
		end_turn(s, p)
		if s.continuity.phase != "explore":
			return "休整被危险中断"
	h.hp = h.max_hp
	h.wounds.clear()
	h.disabled.clear()
	h.erase("poison")
	h.broken.clear()
	h.dented.clear()
	h.dent_scar.clear()
	s.rpg.summoned = false
	return ""

static func _travel_block(s: Dictionary) -> String:
	var h = Rules.unit(s, "hero")
	if h == null:
		return ""
	return Chapters.blocked(s, h.pos)


static func _valid_tiles(tiles, w, h) -> bool:

	if not w is int or not h is int or w < Zones.SIZE_MIN or w > Zones.SIZE_MAX or h < Zones.SIZE_MIN or h > Zones.SIZE_MAX:
		return false
	if not tiles is Array or tiles.size() != h:
		return false
	for row in tiles:
		if not row is Array or row.size() != w:
			return false
		for tile in row:
			if not tile is Dictionary or not Db.get_data().tiles.has(tile.get("type")) or not tile.get("st") is Dictionary:
				return false
			if not Climate.tile_keys_ok(tile):
				return false
	return true

static func _valid_unit_record(u, board: Dictionary, ids: Array) -> bool:
	if not u is Dictionary or not u.get("id") is String or u.id in ids or not u.get("pos") is Vector2i or not Board.inside(board, u.pos):
		return false
	if not u.get("team") in ["player", "enemy"] or not u.get("hp") is int or not u.get("st") is Dictionary or not u.get("equip") is Array:
		return false
	for key in ["max_hp", "focus", "temp", "spent_move", "level", "xp", "base_hp", "mass_mod"]:
		if not u.get(key) is int:
			return false
	if not Climate.unit_keys_ok(u):
		return false
	for key in ["wounds", "disabled", "broken", "dented", "dent_scar", "cd", "ai_flags", "bonus", "stats", "sockets"]:
		if not u.get(key) is Dictionary:
			return false
	if not u.get("skills") is Array or not u.get("acted") is bool or not u.get("moved") is bool or not u.get("facing") is Vector2i:
		return false
	if not Db.get_data().races.has(u.get("race")) or not Db.get_data().units.has(u.get("tpl")) or not u.get("name") is String:
		return false
	for gear in u.equip:
		if not Db.get_data().equipment.has(gear):
			return false
	for skill in u.skills:
		if not Db.get_data().skills.has(skill):
			return false
	return true

static func _valid_atlas(s: Dictionary, zone: String, live_ids: Array) -> bool:
	var atlas: Dictionary = s.atlas if s.get("atlas") is Dictionary else {}
	if atlas.has(zone):
		return false
	var seen: Array = live_ids.duplicate()
	for key in atlas:
		if not key is String or not Zones.known(key) or key == zone:
			return false
		var parked = atlas[key]
		if not parked is Dictionary or not parked.get("units") is Array or not parked.get("tiles") is Array:
			return false
		if parked.has("scenery") and not parked.scenery is String:
			return false
		if parked.has("haze") and not Haze.valid(parked.haze):
			return false
		if parked.has("loot") and not Loot.valid(parked.loot, parked):
			return false
		var span: Vector2i = Zones.size_of(key)
		if parked.get("w") != span.x or parked.get("h") != span.y or not _valid_tiles(parked.tiles, span.x, span.y):
			return false
		if parked.units.size() > 128:
			return false
		var board := {"w": span.x, "h": span.y, "tiles": parked.tiles, "units": parked.units, "round": s.round}
		var ids := []
		for u in parked.units:
			if not _valid_unit_record(u, board, ids):
				return false
			if u.id == "hero" or u.id in seen:
				return false
			ids.append(u.id)
			seen.append(u.id)
		var occupied := []
		for u in parked.units:
			if u.hp > 0:
				if u.pos in occupied:
					return false
				occupied.append(u.pos)
	if zone == Zones.OVERWORLD:
		for stage in 7:
			if not "world_foe_%d" % stage in live_ids:
				return false
	else:
		var parked = atlas.get(Zones.OVERWORLD, {})
		if not parked is Dictionary or not parked.get("units") is Array:
			return false
		var parked_ids := []
		for u in parked.units:
			parked_ids.append(u.id)
		for stage in 7:
			if not "world_foe_%d" % stage in parked_ids:
				return false
	return true
