extends RefCounted

const Scenery = preload("res://rpg/scenery.gd")
const Skills = preload("res://rpg/skills.gd")
const Session = preload("res://rpg/session.gd")
const Haze = preload("res://rpg/haze.gd")
const World = preload("res://rpg/world.gd")
const Chapters = preload("res://rpg/chapters.gd")
const Controls = preload("res://rpg/controls.gd")
const Db = preload("res://core/db.gd")
const Cloth = preload("res://rpg/cloth.gd")
const SLOT_CAP := 2
const CAMPAIGN_COUNT := 4
const BASE_SKILLS := ["strike"]
const PLAYSTYLES := ["", "rapid_thought", "auto_cast", "skill_link"]
const LINK_CONDS := ["", "hit", "wet", "armor_opened", "seamed", "exposed"]

static func catalog() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://rpg/campaign.json"))

static func fresh() -> Dictionary:
	var p := migrate({"schema": 1, "next_uid": 4,
		"inventory": [{"uid": 1, "kind": "leather"}, {"uid": 2, "kind": "helm"}, {"uid": 3, "kind": "copper_dagger"}],
		"equipped": [1, 2], "marks": [], "slots": [], "cleared": [],
		"active": -1, "pending_reward": -1, "last_result": "",
		"base_actions": ["strike"], "playstyle": "", "auto_skill": "", "skill_link": {"steps": []}, "radial_slots": {"up": "", "down": "", "left": "", "right": ""}})
	var world: Dictionary = Session.decode(p.continuum)
	world.tiles = Scenery.tiles()
	world.scenery = Scenery.ID
	world.zone = "overworld"
	world.atlas = {}
	Haze.seed(world)
	Chapters.install(world)
	preload("res://rpg/climate.gd").ensure(world)
	Scenery.ensure_field(world)
	Cloth.ensure(world)
	p.continuum = Session.encode(world)
	return p

static func item(p: Dictionary, uid: int) -> Dictionary:
	for it in p.inventory:
		if int(it.uid) == uid:
			return it
	return {}

static func validate(p: Dictionary) -> bool:
	Cloth.install()
	for k in ["schema", "next_uid", "inventory", "equipped", "marks", "slots", "cleared", "active", "pending_reward", "last_result"]:
		if not p.has(k):
			return false
	for k in ["schema", "next_uid", "active", "pending_reward"]:
		if not _integer(p[k]):
			return false
	if not int(p.schema) in [1, 2, 3, 4] or int(p.next_uid) < 1 or not p.last_result is String:
		return false
	for k in ["inventory", "equipped", "marks", "slots", "cleared"]:
		if not p[k] is Array:
			return false
	var data := catalog()
	var ids := []
	var max_uid := 0
	for it in p.inventory:
		if not it is Dictionary or not _integer(it.get("uid")) or not it.get("kind") is String:
			return false
		if int(it.uid) < 1 or int(it.uid) in ids or not known_gear(it.kind):
			return false
		ids.append(int(it.uid))
		max_uid = maxi(max_uid, int(it.uid))
	if int(p.next_uid) <= max_uid:
		return false
	var used := []
	var equipped_ids := []
	for uid in p.equipped:
		if not _integer(uid) or not int(uid) in ids or int(uid) in equipped_ids:
			return false
		var slot: String = str(gear_spec(item(p, int(uid)).kind).get("slot", ""))
		if slot == "" or slot in used:
			return false
		used.append(slot)
		equipped_ids.append(int(uid))
	var possible := []
	for gear in data.gear.values():
		possible.append(gear.mark)
	if int(p.schema) >= 2:
		possible = Skills.catalog().keys()
	var marks := []
	for sk in p.marks:
		if not sk is String or not sk in possible or sk in marks:
			return false
		marks.append(sk)
	var slots := []
	for sk in p.slots:
		if not sk in marks or sk in slots:
			return false
		slots.append(sk)
	if (int(p.schema) == 1 and slots.size() > SLOT_CAP) or p.cleared.size() > CAMPAIGN_COUNT:
		return false
	var cleared := []
	for i in p.cleared.size():
		var stage = p.cleared[i]
		if not _integer(stage) or int(stage) < 0 or int(stage) >= CAMPAIGN_COUNT or int(stage) in cleared or (int(p.schema) < 4 and int(stage) != i):
			return false
		cleared.append(int(stage))
	var active := int(p.active)
	var pending := int(p.pending_reward)
	if active < -1 or active >= data.stages.size() or pending < -1 or pending >= data.stages.size():
		return false
	if active >= 0 and (pending >= 0 or (int(p.schema) < 4 and not _legacy_available(p, active))):
		return false
	if pending >= CAMPAIGN_COUNT or (pending >= 0 and (pending != p.cleared.size() - 1 or active >= 0)):
		return false
	if int(p.schema) >= 2:
		for key in ["levels", "retired"]:
			if not p.get(key) is Dictionary:
				return false
		for key in ["insight", "skill_budget", "gear_budget"]:
			if not _integer(p.get(key)) or int(p[key]) < 0:
				return false
		if p.levels.size() != p.marks.size() or not p.get("lessons") is Array:
			return false
		for id in p.marks:
			if not _integer(p.levels.get(id)) or int(p.levels[id]) < 1 or int(p.levels[id]) > 10:
				return false
		for id in p.retired:
			if not id in possible or id in p.marks or not _integer(p.retired[id]) or int(p.retired[id]) != 10:
				return false
		var lessons := []
		for stage in p.lessons:
			if not _integer(stage) or int(stage) < CAMPAIGN_COUNT or int(stage) >= data.stages.size() or int(stage) in lessons:
				return false
			lessons.append(int(stage))
		if Skills.used(p) > int(p.skill_budget) or gear_used(p) > int(p.gear_budget):
			return false
	if int(p.schema) == 4:
		if p.has("legacy_world") and not World.valid(p.legacy_world):
			return false
		if p.has("legacy_active") and not _integer(p.legacy_active):
			return false
		if not p.get("continuum") is String:
			return false
		var state = Session.decode(p.continuum)
		if not Session.valid(state) or int(p.active) != (-1 if state.continuity.phase == "explore" else 0):
			return false
	if int(p.schema) == 3 and not World.valid(p.get("world")):
		return false
	if not _optional_play_keys(p):
		return false
	if not _optional_radial_keys(p):
		return false
	return true

static func migrate(old: Dictionary) -> Dictionary:
	var p := old.duplicate(true)
	if int(p.schema) == 1:
		p.schema = 2
		p.levels = {}
		for id in p.marks:
			p.levels[id] = 1
		p.retired = {}
		p.insight = 6
		p.lessons = []
		p.skill_budget = 8
		p.gear_budget = maxi(10, gear_used(p))
	if int(p.schema) == 2:
		p.schema = 3
		p.world = World.fresh()
	return Session.upgrade(p)

static func gear_used(p: Dictionary) -> int:
	var amount := 0
	for uid in p.equipped:
		amount += int(gear_spec(item(p, int(uid)).kind).get("cost", 0))
	return amount

static func known_gear(kind: String) -> bool:
	Cloth.install()
	return catalog().gear.has(kind) or Db.get_data().equipment.has(kind)

static func gear_spec(kind: String) -> Dictionary:
	var data := catalog()
	if data.gear.has(kind):
		return data.gear[kind]
	if not Db.get_data().equipment.has(kind):
		return {}
	var eq: Dictionary = Db.get_data().equipment[kind]
	var cost := int(eq.get("weight", 0))
	if cost <= 0:
		cost = 1
	else:
		cost = maxi(1, ceili(float(cost) / 2.0))
	return {"slot": _loadout_slot(eq), "cost": cost, "mark": "", "route": ""}

static func _loadout_slot(eq: Dictionary) -> String:
	var slot := str(eq.get("slot", ""))
	if slot == "weapon":
		return "weapon"
	if slot == "accessory":
		return "accessory"
	var cover = eq.get("cover", {})
	if not cover is Dictionary:
		cover = {}
	if int(cover.get("head", 0)) > 0 and int(cover.get("torso", 0)) <= 0:
		return "head"
	if int(cover.get("leg", 0)) > 0 and int(cover.get("torso", 0)) <= 0:
		return "feet"
	return "body"

static func etch_block(p: Dictionary, kind: String) -> String:
	var spec: Dictionary = gear_spec(kind)
	var mark := str(spec.get("mark", ""))
	if mark == "":
		return "此装备没有析构路线"
	if mark in p.get("marks", []) or p.get("retired", {}).has(mark):
		return "已学会该印记，不消耗重复装备"
	if not Skills.catalog().has(mark):
		return ""
	var missing: Array = []
	for source in Skills.catalog()[mark].get("requires", []):
		if not source in p.get("marks", []) and not p.get("retired", {}).has(source):
			missing.append(Skills.display_name(str(source)))
	if missing.is_empty():
		return ""
	return "需先学会" + "、".join(missing)

static func _legacy_available(p: Dictionary, stage: int) -> bool:
	if stage < 0 or stage >= catalog().stages.size():
		return false
	if stage >= CAMPAIGN_COUNT:
		return int(p.schema) >= 2
	return stage <= p.cleared.size()

static func _integer(value) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floor(float(value))

static func command(p: Dictionary, key: String) -> String:
	var bits := key.split(":")
	if bits.size() < 2 or bits[0] == "" or bits[1] == "":
		return "未知操作"
	var action := bits[0]
	var arg := key.substr(action.length() + 1)
	if int(p.active) >= 0:
		return "交战/倒下期间构筑锁定；先胜利、脱战或救援"
	if int(p.pending_reward) >= 0 and action != "reward":
		return "先选择已保存的首胜奖励"
	if action in ["world", "begin"]:
		return "连续世界不使用旧野外工具或独立遭遇"
	if action in ["study", "train", "trainmax", "evolve"]:
		return Skills.command(p, action, arg)
	match action:
		"equip", "etch":
			if not arg.is_valid_int():
				return "装备编号无效"
			var it := item(p, int(arg))
			if it.is_empty():
				return "装备已不在库存"
			var spec: Dictionary = gear_spec(it.kind)
			if spec.is_empty():
				return "无法识别这件装备"
			if action == "equip":
				if int(it.uid) in p.equipped:
					p.equipped.erase(int(it.uid))
				else:
					var chosen: Array = p.equipped.duplicate()
					for other in chosen.duplicate():
						if gear_spec(item(p, int(other)).kind).get("slot", "") == spec.slot:
							chosen.erase(other)
					chosen.append(int(it.uid))
					var candidate := p.duplicate(true)
					candidate.equipped = chosen
					if gear_used(candidate) > int(p.gear_budget):
						return "装备cost超支，先卸下其他装备"
					p.equipped = chosen
			else:
				var blocked := etch_block(p, it.kind)
				if blocked != "":
					return blocked
				p.equipped.erase(int(it.uid))
				p.inventory.erase(it)
				p.marks.append(spec.mark)
				p.levels[spec.mark] = 1
				if Skills.used(p) + Skills.cost(p, spec.mark) <= int(p.skill_budget):
					p.slots.append(spec.mark)
		"slot":
			if not arg in p.marks:
				return "未学会此印记"
			if arg in p.slots:
				p.slots.erase(arg)
			elif Skills.used(p) + Skills.cost(p, arg) <= int(p.skill_budget):
				p.slots.append(arg)
			else:
				return "技能cost超支，先卸下其他技能"
		"reward":
			var stage := int(p.pending_reward)
			if stage < 0 or not arg in catalog().stages[stage].rewards:
				return "没有这份待领奖励"
			p.inventory.append({"uid": int(p.next_uid), "kind": arg})
			p.next_uid = int(p.next_uid) + 1
			p.pending_reward = -1
		"playstyle":
			return set_playstyle(p, arg)
		"auto_skill":
			return set_auto_skill(p, arg)
		"link":
			return set_skill_link_text(p, arg)
		"radial":
			return set_radial_text(p, arg)
		_:
			return "未知操作"
	return ""

static func playstyle_of(p: Dictionary) -> String:
	var style := str(p.get("playstyle", ""))
	return style if style in PLAYSTYLES else ""

static func set_playstyle(p: Dictionary, style: String) -> String:
	if style == "none":
		style = ""
	if not style in PLAYSTYLES:
		return "未知打法"
	if style == "rapid_thought" and not "rapid_thought" in p.marks:
		return "需要先学会高速思考"
	if style == "auto_cast" and not "parallel_thought" in p.marks:
		return "需要先学会并列思考"
	if style == "skill_link" and not "skill_link" in p.marks:
		return "需要先学会技能连携"
	p.playstyle = style
	return ""

static func set_auto_skill(p: Dictionary, skill: String) -> String:
	if skill in ["", "none"]:
		p.auto_skill = ""
		return ""
	if not _known_skill(skill):
		return "不是可指定的技能"
	p.auto_skill = skill
	return ""

static func set_skill_link(p: Dictionary, steps: Array) -> String:
	if steps.size() > 4:
		return "连携最多四步"
	var clean: Array = []
	for i in steps.size():
		var step = steps[i]
		if not step is Dictionary or not step.get("skill") is String:
			return "连携步骤无效"
		var cond := str(step.get("when", ""))
		if not cond in LINK_CONDS:
			return "连携条件无效"
		if not _known_skill(step.skill):
			return "连携技能未知"
		if i == 0:
			cond = ""
		clean.append({"skill": str(step.skill), "when": cond})
	p.skill_link = {"steps": clean}
	return ""

static func set_skill_link_text(p: Dictionary, text: String) -> String:
	if text in ["", "none", "clear"]:
		return set_skill_link(p, [])
	var steps: Array = []
	for chunk in text.split(","):
		if chunk == "":
			continue
		var bits: PackedStringArray = chunk.split(":")
		if bits.is_empty() or bits[0] == "":
			return "连携步骤无效"
		var cond := bits[1] if bits.size() > 1 else ""
		steps.append({"skill": bits[0], "when": cond})
	return set_skill_link(p, steps)

static func _known_skill(id: String) -> bool:
	if id == "":
		return false
	if Skills.catalog().has(id):
		return true
	return FileAccess.file_exists("res://data/skills.json") and JSON.parse_string(FileAccess.get_file_as_string("res://data/skills.json")).has(id)

static func _optional_play_keys(p: Dictionary) -> bool:
	if p.has("playstyle"):
		if not p.playstyle is String or not p.playstyle in PLAYSTYLES:
			return false
		if p.playstyle == "rapid_thought" and not "rapid_thought" in p.get("marks", []):
			return false
		if p.playstyle == "auto_cast" and not "parallel_thought" in p.get("marks", []):
			return false
		if p.playstyle == "skill_link" and not "skill_link" in p.get("marks", []):
			return false
	if p.has("auto_skill"):
		if not p.auto_skill is String:
			return false
		if p.auto_skill != "" and not _known_skill(p.auto_skill):
			return false
	if p.has("skill_link"):
		if not p.skill_link is Dictionary or not p.skill_link.get("steps") is Array:
			return false
		if p.skill_link.steps.size() > 4:
			return false
		for i in p.skill_link.steps.size():
			var step = p.skill_link.steps[i]
			if not step is Dictionary or not step.get("skill") is String or not _known_skill(step.skill):
				return false
			var cond := str(step.get("when", ""))
			if not cond in LINK_CONDS or (i == 0 and cond != "" and cond != "hit"):
				return false
	if p.has("base_actions"):
		if not p.base_actions is Array or p.base_actions.is_empty() or not "strike" in p.base_actions:
			return false
		var seen := []
		for id in p.base_actions:
			if not id is String or id in seen or not _known_skill(id):
				return false
			seen.append(id)
	return true


static func radial_of(p: Dictionary) -> Dictionary:
	var out := {"up": "", "down": "", "left": "", "right": ""}
	var raw = p.get("radial_slots", {})
	if not raw is Dictionary:
		return out
	for key in out:
		var skill = raw.get(key, "")
		out[key] = str(skill) if skill is String else ""
	return out


static func set_radial(p: Dictionary, key: String, skill: String) -> String:
	if not key in Controls.KEYS:
		return "没有这个方向槽"
	if skill in ["", "none", "clear"]:
		skill = ""
	elif not _known_skill(skill):
		return "不是可装配的技能"
	elif skill == "strike":
		return "重击在攻击键上，不必放进四向槽"
	elif not skill in Skills.actions(p) and not skill in Skills.radial_ids(p):
		return "只能装配已学会并生效的技能"
	var slots := radial_of(p)
	for other in slots:
		if other != key and slots[other] == skill and skill != "":
			slots[other] = ""
	slots[key] = skill
	p.radial_slots = slots
	return ""


static func set_radial_text(p: Dictionary, text: String) -> String:
	var bits: PackedStringArray = text.split(":")
	if bits.is_empty() or bits[0] == "":
		return "技能槽无效"
	var skill := bits[1] if bits.size() > 1 else ""
	return set_radial(p, bits[0], skill)


static func _optional_radial_keys(p: Dictionary) -> bool:
	if not p.has("radial_slots"):
		return true
	if not p.radial_slots is Dictionary:
		return false
	for key in p.radial_slots:
		if not key in Controls.KEYS or not p.radial_slots[key] is String:
			return false
		var skill: String = p.radial_slots[key]
		if skill != "" and (not _known_skill(skill) or skill == "strike"):
			return false
	return true
