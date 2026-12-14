extends RefCounted

const Db = preload("res://core/db.gd")
const TYPES := {"active": "主动", "passive": "被动", "aura": "光环", "sustain": "持续"}
const RECIPES := {
	"sword_master": {"name": "晋升剑圣", "sources": {"sword_art": 10}, "points": 2},
	"spellblade": {"name": "融合魔剑士", "sources": {"sword_master": 10, "magic_art": 10}, "points": 3}}

static func catalog() -> Dictionary:
	var out := {}
	var gear: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://rpg/campaign.json")).gear
	for spec in gear.values():
		var id: String = spec.mark
		if id == "" or not Db.get_data().skills.has(id):
			continue
		out[id] = {"name": Db.get_data().skills[id].name, "type": "active", "cost": 2,
			"actions": {1: [id]}, "desc": "保留原技能效果。Lv5后装配cost少1。", "study": false}
	out.merge({
		"sword_art": {"name": "剑术", "type": "active", "cost": 3, "actions": {1: ["lunge"], 5: ["cleave"], 10: ["strip"]}, "desc": "Lv1突刺，Lv5横斩，Lv10挑甲。满级可晋升剑圣。", "study": true},
		"magic_art": {"name": "魔法", "type": "active", "cost": 3, "actions": {1: ["bolt"], 5: ["splash"], 10: ["flame"]}, "desc": "Lv1雷击，Lv5水泼，Lv10火焰。满级可与剑圣融合。", "study": true},
		"sword_master": {"name": "剑圣", "type": "active", "cost": 3, "actions": {1: ["lunge", "cleave", "strip", "twin_slash"]}, "desc": "继承剑术全部动作，新增二连斩。Lv10可与魔法Lv10融合。", "study": false},
		"spellblade": {"name": "魔剑士", "type": "active", "cost": 4, "actions": {1: ["lunge", "cleave", "strip", "twin_slash", "bolt", "splash", "flame", "wind"]}, "desc": "继承剑圣与魔法的全部动作，新增风推。一次装配占4cost。", "study": false},
		"fire_floor": {"name": "火毯", "type": "active", "cost": 2, "actions": {1: ["fire_floor"]}, "desc": "主动铺出3×3火焰地板，射程3，可打空地。不打中敌人则仍在探索，可先布火再走近开战。探索中火焰带会多留十余轮，方便布阵；交战中仍按原火毯持续。耗1专注，冷却1轮。", "study": true},
		"earthwall": {"name": "土墙", "type": "active", "cost": 2, "actions": {1: ["earthwall"]}, "desc": "在空地立起土墙挡路挡视线，射程3。不能盖在单位、门或营地上，也不能堵死回营或唯一出口。探索中打空地不开战，可先造墙再选路线接战。墙可破坏，存盘和进出异空间仍在。冷却3轮。", "study": true},
		"wind_clear": {"name": "清风", "type": "active", "cost": 2, "actions": {1: ["wind_clear"]}, "desc": "吹散目标周围3×3的毒雾，射程3，可打空地。范围内敌人按原风推击退1格；不打中也不推到敌人则仍在探索。踩上毒雾会中毒，每回合微伤且不会打倒，营地休整或救援后解除。不改原风推。冷却1轮。", "study": true},
		"light_ray": {"name": "光射", "type": "active", "cost": 2, "actions": {1: ["light_ray"]}, "desc": "远程光射，射程8（按八向步数，斜向也是8格），必须四正向或45度斜向直线，中途有墙或单位则无法射出，斜向不能穿相邻墙夹角，不能拐弯或打任意角度。可打空地，不打中敌人则仍在探索；打中则只与该敌开战，不会把全图敌人拉进来。新立的土墙会挡住光线，拆掉后恢复。冷却1轮。", "study": true},
		"dark_veil": {"name": "暗蔽", "type": "active", "cost": 2, "actions": {1: ["dark_veil"]}, "desc": "远程暗蔽，射程4，须指定单位，不可打空地。给目标加上原规则致盲（持续1轮：攻击类技能威力减半，无法瞄准处决）。探索中命中敌人时先落下减益，再原地开战，只拉该敌入战；不会在探索里无风险连叠。冷却1轮。不改原暗弹，不做隐身。", "study": true},
		"environment_mimic": {"name": "环境拟态", "type": "active", "cost": 3, "actions": {}, "desc": "汲取脚下或邻格：消耗1专注、一次行动与真实环境，单槽存一发原技。Lv1水洼→水泼，Lv5燃烧→火焰，Lv10土→土墙。汲取冷却4/3/2轮。释放照付原技代价，失败的不合法操作不耗储能。储能时同名原技也会消耗储能。Lv5装配cost降1，其余等级无额外效果。", "study": true},
		"water_reflux": {"name": "水相回流", "type": "passive", "cost": 2, "actions": {}, "desc": "仅装配生效。释放储存的水时，以原生水反应同步覆湿本体，灭身上火并利用原湿身防火；也更怕雷冰，不增加护甲。Lv5装配cost降1，Lv10覆湿一格内全部己方，其余等级无额外效果。", "study": true},
		"rapid_thought": {"name": "高速思考", "type": "passive", "cost": 2, "actions": {}, "desc": "学会后可在营地选用为唯一打法。选技或瞄准时世界进入子弹时间：时间仍在走，只是变慢，拖太久仍会被打到。装配后瞄准窗口每级仍延长0.2秒。不能与自动释放、技能连携同时启用。", "study": true},
		"parallel_thought": {"name": "并列思考", "type": "passive", "cost": 3, "actions": {}, "desc": "学会后可在营地选用自动释放为唯一打法。指定一个技能，就绪且有合法目标时自动施放；更粗，可能打空或错过破绽。未选用该打法时，本体每轮仍可多执行一次技能行动。不能与高速思考、技能连携同时启用。", "study": true},
		"skill_link": {"name": "技能连携", "type": "passive", "cost": 2, "actions": {}, "desc": "学会后可在营地选用为唯一打法。预先安排短链：A命中且世界条件仍成立时才接下一个技能；地形或破绽变了就会断。不是A命中就无脑放完。不能与高速思考、自动释放同时启用。", "study": true},
		"mirror_self": {"name": "分身术", "type": "active", "cost": 3, "actions": {}, "desc": "连续交战一次；胜利或安全营地休整重置，脱战/重启不补回。在邻近空地召出可独立操作的己方分身，消耗本体一次行动。存在2轮，Lv5为3轮，Lv10为4轮。分身不继承思考被动或召唤。", "study": true},
		"focus_aura": {"name": "专注光环", "type": "aura", "cost": 2, "actions": {}, "desc": "每轮开始为本体及距离1内己方额外回1专注。Lv5范围2，Lv10回2。受上限约束，来源倒下即停止。", "study": true},
		"wall_sense": {"name": "撞墙识破", "type": "passive", "cost": 2, "actions": {}, "desc": "仅装配生效。把敌人撞上墙或障碍时，破绽更明显且稍长，碰撞也略重。Lv5碰撞再强一点，Lv10破绽再多留一轮。", "study": true, "requires": []},
		"guard_flow": {"name": "守势", "type": "sustain", "cost": 2, "actions": {}, "desc": "持续技能。装配后可放入四向槽开关。开启后维持原格挡架势，直到再开一次关闭、倒下或专注不够。每轮耗1专注；专注耗尽则中断。建立在原格挡上，不是第二枚防御键。", "study": true, "requires": ["wall_sense"]},
		"spring_trail": {"name": "涌泉", "type": "sustain", "cost": 2, "actions": {}, "desc": "持续技能。装配后可放入四向槽开关。开启期间脚下慢慢覆湿，走动留下短湿迹，便于用铜器打潮湿反应。每两轮耗1专注，专注不足则中断。再开一次或倒下也会停。不会把湿地标成电。", "study": true, "requires": []},
		"residual_favor": {"name": "余烬亲地", "type": "passive", "cost": 2, "actions": {}, "desc": "仅装配生效。利用场上已有的火或湿时，残留更久；走过火焰时也不容易立刻被引燃。不把湿地自动标成电。", "study": true, "requires": ["spring_trail"]},
		"wet_step": {"name": "踏潮", "type": "passive", "cost": 2, "actions": {}, "desc": "仅装配生效。从湿地走上或踏过湿地时，下一次就绪稍快。前置是余烬亲地。", "study": true, "requires": ["residual_favor"]},
		"heat_conduct": {"name": "导热", "type": "passive", "cost": 2, "actions": {}, "desc": "仅装配生效。金属甲更导热：站在热格上体温升得更快，也能更快烘干湿甲；太热时有灼伤风险。热金属踏进水会起汽。不直接加伤害。前置是余烬亲地。", "study": true, "requires": ["residual_favor"]},
		"tide_open": {"name": "潮热开甲", "type": "passive", "cost": 2, "actions": {}, "desc": "仅装配生效。打在已布置的湿导电甲或过热金属上时，破绽多留一轮；受热且已松动的板甲还会裂开甲缝，方便追部位。不直接加伤害。前置是导热。", "study": true, "requires": ["heat_conduct"]},
		"focus_chant": {"name": "凝神", "type": "sustain", "cost": 2, "actions": {}, "desc": "持续技能。装配后可放入四向槽开关。开启后每轮慢回1专注，但就绪会推迟。再开一次、倒下或卸下即停。不占用打法栏，也不打破三种打法互斥。", "study": true, "requires": ["focus_aura"]}
	}, true)
	return out

static func level(p: Dictionary, id: String) -> int:
	return int(p.get("levels", {}).get(id, 1))

static func cost(p: Dictionary, id: String) -> int:
	var base := int(catalog()[id].cost)
	return base - (1 if level(p, id) >= 5 and id != "spellblade" else 0)

static func used(p: Dictionary) -> int:
	var total := 0
	for id in p.slots:
		total += cost(p, id)
	return total

static func legacy_base() -> Array:
	return ["strike", "guard_stance", "analyze"]

static func base_actions(p: Dictionary) -> Array:
	var raw = p.get("base_actions")
	if raw is Array and not raw.is_empty():
		var out: Array = []
		for id in raw:
			if id is String and not id in out:
				out.append(id)
		if "strike" in out:
			return out
	return legacy_base()

static func actions(p: Dictionary) -> Array:
	var out: Array = base_actions(p)
	var specs := catalog()
	for id in p.slots:
		for gate in specs[id].actions:
			if level(p, id) >= int(gate):
				for action in specs[id].actions[gate]:
					if not action in out:
						out.append(action)
	return out

static func recipe_error(p: Dictionary, target: String) -> String:
	if not RECIPES.has(target):
		return "没有此晋升或融合"
	if target in p.marks or p.retired.has(target):
		return "已经完成这项传承"
	var recipe: Dictionary = RECIPES[target]
	for source in recipe.sources:
		if not source in p.marks or level(p, source) < int(recipe.sources[source]):
			return "前置不足，需要" + catalog()[source].name + " Lv%d" % int(recipe.sources[source])
	if int(p.insight) < int(recipe.points):
		return "研习点不足"
	return ""

static func command(p: Dictionary, action: String, id: String) -> String:
	var specs := catalog()
	if not specs.has(id):
		return "未知技能"
	match action:
		"study":
			if not specs[id].study or id in p.marks or p.retired.has(id):
				return "不能再次学习此技能"
			var need := require_error(p, id)
			if need != "":
				return need
			if int(p.insight) < 1:
				return "需要1研习点，可完成导师演练获得"
			p.insight -= 1
			p.marks.append(id)
			p.levels[id] = 1
		"train", "trainmax":
			if not id in p.marks or level(p, id) >= 10:
				return "未学会或已满Lv10"
			var amount := 10 - level(p, id) if action == "trainmax" else 1
			if int(p.insight) < amount:
				return "研习点不足，需要%d点" % amount
			p.insight -= amount
			p.levels[id] = level(p, id) + amount
		"evolve":
			var error := recipe_error(p, id)
			if error != "":
				return error
			var recipe: Dictionary = RECIPES[id]
			p.insight -= int(recipe.points)
			for source in recipe.sources:
				p.retired[source] = level(p, source)
				p.levels.erase(source)
				p.marks.erase(source)
				p.slots.erase(source)
			p.marks.append(id)
			p.levels[id] = 1
		_:
			return "未知成长操作"
	return ""


const TREE := [
	{"id": "body", "name": "体术", "nodes": ["sword_art", "sword_master", "spellblade", "wall_sense", "guard_flow"]},
	{"id": "env", "name": "环境", "nodes": ["fire_floor", "earthwall", "wind_clear", "light_ray", "dark_veil", "environment_mimic", "water_reflux", "spring_trail", "residual_favor", "wet_step", "heat_conduct", "tide_open"]},
	{"id": "mind", "name": "术法", "nodes": ["magic_art", "focus_aura", "focus_chant", "rapid_thought", "parallel_thought", "skill_link", "mirror_self"]}
]


static func is_sustain(id: String) -> bool:
	return catalog().get(id, {}).get("type", "") == "sustain"


static func display_name(id: String) -> String:
	if catalog().has(id):
		return str(catalog()[id].name)
	var data: Dictionary = Db.get_data().skills
	return str(data[id].name) if data.has(id) else id


static func require_error(p: Dictionary, id: String) -> String:
	if not catalog().has(id):
		return "未知技能"
	for source in catalog()[id].get("requires", []):
		if not source in p.get("marks", []) and not p.get("retired", {}).has(source):
			return "前置不足，需要" + display_name(str(source))
	return ""


static func node_state(p: Dictionary, id: String) -> String:
	if id in p.get("marks", []) or p.get("retired", {}).has(id):
		return "learned"
	if RECIPES.has(id):
		return "open" if recipe_error(p, id) == "" else "locked"
	if not catalog().get(id, {}).get("study", false):
		return "locked"
	return "open" if require_error(p, id) == "" else "locked"


static func radial_ids(p: Dictionary) -> Array:
	var out: Array = []
	for id in actions(p):
		if id != "strike" and not id in out:
			out.append(id)
	var specs := catalog()
	for id in p.get("slots", []):
		if not specs.has(id):
			continue
		if (specs[id].type == "sustain" or id == "mirror_self") and not id in out:
			out.append(id)
	return out
