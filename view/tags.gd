## 技能/装备/情报词条:胶囊标签 + 点开解释。纯函数,不画 UI。
extends RefCounted

const Db = preload("res://core/db.gd")
const Aim = preload("res://core/aim.gd")
const C = preload("res://core/combat.gd")
const PART := {"head": "头", "torso": "躯干", "arm": "手", "leg": "脚"}
const MAT := {"leather": "皮", "iron": "铁", "wood": "木", "cloth": "布", "chitin": "甲壳", "stone": "石", "rubber": "橡胶", "copper": "铜"}
const STN := {"skill": "技巧", "control": "操控", "intellect": "智力", "power": "力量", "spirit": "精神"}
const ELEM := {"fire": "火", "ice": "冰", "lightning": "雷", "water": "水", "wind": "风", "earth": "土"}
const KIND := {"melee": "近战", "ranged": "远程", "area": "范围", "quake": "震地", "self": "自身", "ally": "友方", "step": "位移", "heal": "治疗", "passive": "被动", "terrain": "地形", "cleanse": "净化", "mend": "包扎"}
const SHAPE := {"slash": "斜斩", "thrust": "突刺", "thrust_5": "五连突刺", "twin_slash": "双排斜斩",
	"smash": "砸", "line": "线", "cross": "十字", "row": "横排", "square": "方阵"}
const STYLE := {"slash": "斩", "thrust": "刺", "smash": "砸"}

const CAT_COLOR := {
	"range": Color("#3d7ec9"),
	"power": Color("#d9782c"),
	"elem": Color("#c94a3a"),
	"elem_fire": Color("#c94a2a"),
	"elem_ice": Color("#3d8fb8"),
	"elem_lightning": Color("#c9a020"),
	"elem_water": Color("#2f74b0"),
	"elem_wind": Color("#3d8a3d"),
	"status": Color("#b8860b"),
	"execute": Color("#b03030"),
	"defense": Color("#2f8a55"),
	"material": Color("#5c616a"),
	"cover": Color("#3d6f80"),
	"stat": Color("#6a4e96"),
	"need": Color("#7a5a30"),
	"broken": Color("#b02038"),
	"gap": Color("#b89620"),
	"misc": Color("#4a5060")
}

static func tag(id: String, label: String, cat: String, hint: String) -> Dictionary:
	return {"id": id, "label": label, "cat": cat, "hint": hint}

static func color(cat: String) -> Color:
	return CAT_COLOR.get(cat, CAT_COLOR.misc)

static func labels(tags: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for t in tags:
		out.append(str(t.label))
	return out

static func has_label(tags: Array, s: String) -> bool:
	for t in tags:
		if str(t.label) == s or str(t.label).contains(s):
			return true
	return false

static func join(tags: Array) -> String:
	var bits: Array = []
	for t in tags:
		bits.append(str(t.label))
	return " ".join(bits)

static func skill_tags(id: String) -> Array:
	var out: Array = normal_tags(id)
	out.append_array(execute_tags(id))
	return out

static func normal_tags(id: String) -> Array:
	var db := Db.get_data()
	var sk: Dictionary = db.skills[id]
	var out: Array = []
	var kind: String = str(sk.get("kind", ""))
	if kind == "melee":
		out.append(tag("melee", "近战", "range", "只能打相邻一格。不消耗专注。"))
	elif int(sk.get("range", 0)) > 0:
		out.append(tag("range", "射程%d" % int(sk.range), "range", "最远打到 %d 格外的目标。" % int(sk.range)))
	if KIND.has(kind) and kind != "melee":
		out.append(tag("kind", KIND[kind], "range", "招式类型:%s。" % KIND[kind]))
	if int(sk.get("power", 0)) > 0:
		out.append(tag("power", "威力%d" % int(sk.power), "power", "基础威力 %d。护甲、元素、要害会再乘。" % int(sk.power)))
	var shape: String = str(sk.get("shape", ""))
	if shape == "line":
		out.append(tag("shape", "直线%d" % int(sk.get("length", sk.get("range", 1))), "range", "沿一条直线打出去,穿过格子。"))
	elif shape == "cross":
		out.append(tag("shape", "十字r%d" % int(sk.get("radius", 1)), "range", "以落点为心的十字。"))
	elif shape == "row":
		out.append(tag("shape", "横%d" % int(sk.get("width", 3)), "range", "横向扫一片。"))
	elif shape == "square" or sk.has("radius"):
		out.append(tag("shape", "方r%d" % int(sk.get("radius", 0)), "range", "方形范围。"))
	var el: String = str(sk.get("element", ""))
	if el != "":
		out.append(tag("elem", ELEM.get(el, el), "elem_" + el if CAT_COLOR.has("elem_" + el) else "elem",
			_elem_hint(el)))
	if sk.get("ignite", false):
		out.append(tag("ignite", "可引燃", "status", "未湿身的目标会被点燃。木/皮装备遇火会破绽或烧毁。"))
	if sk.get("fire_floor", false):
		out.append(tag("fire_floor", "火焰地板", "status", "非水地形留下火焰,站上去会受伤或点燃。"))
	if sk.get("strip_armor", false):
		out.append(tag("strip", "破甲", "status", "这次命中无视护甲。"))
	if int(sk.get("focus_cost", 0)) > 0:
		out.append(tag("focus", "耗专%d" % int(sk.focus_cost), "need", "出手要消耗 %d 点专注。" % int(sk.focus_cost)))
	if int(sk.get("cooldown", 0)) > 0:
		out.append(tag("cd", "冷却%d" % int(sk.cooldown), "need", "用完要等 %d 回合。" % int(sk.cooldown)))
	if sk.get("strike_shape", "") != "":
		out.append(tag("style", SHAPE.get(sk.strike_shape, sk.strike_shape), "misc", "普通出手的镜内形状。"))
	elif sk.get("strike_style", "") != "":
		out.append(tag("style", STYLE.get(sk.strike_style, sk.strike_style), "misc", "普通出手手感:斩宽、刺准、砸大。"))
	if int(sk.get("min_intellect", 0)) > 0:
		out.append(tag("int", "需智力%d" % int(sk.min_intellect), "need", "智力不到 %d 学不会、也放不出。" % int(sk.min_intellect)))
	if int(sk.get("parallel", 1)) > 1:
		out.append(tag("par", "平行%d斩" % int(sk.parallel), "misc", "一次瞄、%d 条平行斩带同时判定。" % int(sk.parallel)))
	if sk.get("parry_expose", false) or sk.get("block_front", 0):
		out.append(tag("guard", "正面减伤", "defense", "本回合正面近战伤害减半;被贴身打中可弹反,让对方破绽。"))
	if sk.get("ward_parts", []).size() > 0:
		out.append(tag("ward", "防处决", "defense", "本回合头/躯干不会被处决(心口、爆头、眼孔、甲缝不进镜)。"))
	if sk.get("cover", false):
		out.append(tag("cover", "替挡", "defense", "替相邻队友承受攻击,用你的护甲挡。"))
	if sk.get("patch", false):
		out.append(tag("patch", "修甲", "defense", "临时修好一件破损护甲,到期再裂开。"))
	if sk.get("step", false):
		out.append(tag("step", "闪一步", "defense", "移到相邻空格,闪过下一次敌方打击。"))
	var needs: Array = preload("res://core/binds.gd").needs(db, sk)
	if needs.is_empty():
		out.append(tag("need", "无需部位", "need", "手脚头失能也不妨碍这招。"))
	else:
		out.append(tag("need", "需" + "".join(needs.map(func(p): return PART[p])), "need", "这些部位失能就放不出。"))
	return out

static func execute_tags(id: String) -> Array:
	var db := Db.get_data()
	var sk: Dictionary = db.skills[id]
	if not Aim.can_execute(sk) and not sk.has("execute"):
		return []
	var ex: Dictionary = Aim.execute_of(sk, null, db)
	var shape: String = str(ex.shape)
	var nm: String = SHAPE.get(shape, shape)
	var short := "处决:" + nm
	if shape in ["thrust", "thrust_5"]:
		short = "处决:突刺点"
	var bits: Array = [nm]
	if int(ex.hits) > 1:
		bits.append("%d段" % int(ex.hits))
	bits.append("×%.1f" % float(ex.mult))
	var gap_s: String = "能打甲缝" if ex.gaps else "难打甲缝"
	var hint: String = "破绽或裸露时进处决镜。形状 %s,%s,倍率 ×%.1f。%s" % [nm, " / ".join(bits), float(ex.mult),
		"细点能戳眼孔和甲缝。" if ex.gaps else "宽而浅,不好穿甲缝/眼孔。"]
	return [
		tag("exec", short, "execute", hint),
		tag("exec_gap", gap_s, "gap" if ex.gaps else "misc", "完好头盔的眼孔、非一体胸甲的甲缝" + ("可以被这招处决戳到。" if ex.gaps else "很难被这招盖住。"))
	]

static func equip_tags(id: String, u = null) -> Array:
	var db := Db.get_data()
	var e: Dictionary = db.equipment[id]
	var out: Array = []
	var mat: String = str(e.get("material", ""))
	if mat != "":
		out.append(tag("mat", MAT.get(mat, mat), "material", "铁火不着、湿铁引雷;木怕火会烧凹;皮较耐火,油皮闷烧;布吸水;石不燃不引雷。干铜引雷且火不着;橡胶绝缘,湿身或落点有金属则失效;甲壳怕火,先烧凹再烧毁,砸会凹。"))
	for p in e.get("cover", {}):
		out.append(tag("cover_" + p, "%s甲%d" % [PART[p], int(e.cover[p])], "cover",
			"覆盖%s,物防 %d。外层掉了才露底下;没有里层,该部位才裸露。" % [PART[p], int(e.cover[p])]))
	if int(e.get("mdef", 0)) > 0:
		out.append(tag("mdef", "魔防%d" % int(e.mdef), "cover", "抵挡魔法/元素伤害。金属甲被雷打中时可能无视魔防。"))
	out.append(tag("wt", "重%d" % int(e.get("weight", 0)), "stat", "计入体重。太重会少移动。"))
	for sk in e.get("skills", []):
		out.append(tag("sk_" + sk, "附技·" + db.skills[sk].name, "misc", "穿在身上期间可以使用 %s。" % db.skills[sk].name))
	if e.has("bind_guard"):
		out.append(tag("bg", "%s防失能" % "".join(e.bind_guard.map(func(p): return PART[p])), "defense", "这些部位不容易被打得失能。"))
	if e.has("evade"):
		out.append(tag("ev", "闪避+%d" % int(e.evade), "defense", "闪避点数提高,确定性减伤。"))
	if e.has("heal_bonus"):
		out.append(tag("hb", "治疗+%d" % int(e.heal_bonus), "stat", "治疗量额外 +%d。" % int(e.heal_bonus)))
	for k in e.get("stats", {}):
		out.append(tag("st_" + k, "%s+%d" % [STN.get(k, k), int(e.stats[k])], "stat", "完好时加上这些三维。碎了就没了。"))
	if e.get("block_front", false):
		out.append(tag("block", "挡正面近战", "defense", "只挡面朝方向的近战。侧面和背后打得到。砸凹后再砸、撬或破甲会击破。"))
	var tags: Array = e.get("tags", []) + preload("res://core/combat.gd").MAT_TAGS.get(mat, [])
	if "conductive" in tags:
		out.append(tag("cond", "导电", "elem_lightning", "挨雷会破绽。金属盖住处引雷,无视魔防。"))
	if "insulated" in tags:
		out.append(tag("ins", "绝缘", "defense", "雷伤减半,飘橡胶绝缘。湿身,或这一下落在露出的金属上,绝缘失效。"))
	if "wet_absorb" in tags:
		out.append(tag("abs", "吸水", "elem_water", "踩水或被泼到会湿,而且比别人湿得更久。湿身导电、怕雷。"))
	if "flammable_gear" in tags:
		out.append(tag("flam", "可燃", "elem_fire", "遇火破绽。木会先烧凹再烧毁;油皮闷烧,要燃烧才烧毁。"))
	if u != null and u.get("broken", {}).has(id):
		out.append(tag("brk", "已损坏", "broken", "这件已经碎了或被撬掉:不再提供护甲和材质。底下还有甲就不算裸露。"))
	elif u != null and u.get("dented", {}).has(id):
		out.append(tag("dent", "受损", "broken", "被打凹了,撬甲可以撬掉。营地手工修和商店按件修都留凹痕。"))
	if u != null:
		var role: String = C.layer_role(db, u, id)
		if role == "outer":
			out.append(tag("ly_out", "外层可撬", "broken", "凹的是外层。撬掉之后里层还在挡,部位先不裸露。"))
		elif role == "inner":
			out.append(tag("ly_in", "里层完好", "cover", "这件在底下,还完好。外层撬落或烧毁后才轮到它。"))
		elif role == "holding":
			out.append(tag("ly_hold", "里层仍挡", "cover", "外层已经脱落,这件还在护住部位,材质按这件算。"))
	var sh: Dictionary = preload("res://view/silhouette.gd").shell_of(db, id)
	var seen := {}
	for gid in sh.get("gaps", []):
		var gn: String = Aim.gap_name(str(gid))
		if seen.has(gn):
			continue
		seen[gn] = true
		out.append(tag("gap_" + gn, gn, "gap", "完好护甲上仍能被突刺类处决戳到的缺口。"))
	return out

const RELIC_TAG := {
	"physical": "力", "fire": "火", "ice": "冰", "lightning": "雷", "water": "水",
	"wind": "风", "earth": "土", "wood": "木", "heal": "疗", "bind": "缚",
	"egg": "蛋", "hybrid": "杂", "guard": "守"
}

## 遗物同系标签(拼图可见)。点开说明这是凑套用的系。
static func relic_tags(id: String) -> Array:
	var r: Dictionary = Db.get_data().relics.get(id, {})
	var out: Array = []
	for tg in r.get("tags", []):
		var lab: String = RELIC_TAG.get(str(tg), str(tg))
		var cat := "elem_" + str(tg) if CAT_COLOR.has("elem_" + str(tg)) else "misc"
		out.append(tag("rt_" + str(tg), lab, cat, "同系「%s」:商店/掉落会偏这系,货架标·同系。" % lab))
	out.append(tag("hook", preload("res://view/desc.gd").hooks_text(id), "misc", str(r.get("desc", ""))))
	return out

static func intel_tags(db: Dictionary, u: Dictionary, info: Dictionary) -> Array:
	var out: Array = []
	out.append(tag("hp", "HP%d/%d" % [u.hp, u.max_hp], "stat", "当前生命 / 上限。灰段是重伤扣掉的上限。"))
	out.append(tag("mv", "移%d" % int(info.move), "stat", "这一回合能走的格数,受体重和状态影响。"))
	out.append(tag("wt", "重%d" % int(info.weight), "stat", "种族体重 + 完好装备。"))
	for p in db.parts.order:
		out.append(tag("arm_" + p, "%s甲%d" % [PART[p], int(info.armor[p])], "cover", "该部位当前物防。碎甲不计。"))
	for t in info.tags:
		var nm: String = preload("res://view/fmt.gd").TAGS.get(t, preload("res://view/fmt.gd").STATUS.get(t, t))
		out.append(tag("tg_" + str(t), nm, "status", "抗性或种族标签,影响元素和特殊规则。"))
	for e in info.broken:
		out.append(tag("bk_" + str(e), "碎:" + db.equipment[e].name, "broken", "已经碎了,不再护身。"))
	for p in info.get("bare", []):
		out.append(tag("bare_" + p, "裸" + PART[p], "broken", "该部位无甲,可直接瞄准。" + ("头裸露=要害。" if p == "head" else "")))
	var ly: Dictionary = C.layer_read(db, u)
	if not ly.dented_outer.is_empty():
		out.append(tag("ly_out", "外层可撬", "broken", "受损可撬的是外层:" + ",".join(ly.dented_outer.map(func(e): return db.equipment[e].name))))
	if not ly.intact_inner.is_empty() and not ly.dented_outer.is_empty():
		out.append(tag("ly_in", "里层完好", "cover", "底下还完好:" + ",".join(ly.intact_inner.map(func(e): return db.equipment[e].name))))
	if not ly.holding.is_empty():
		out.append(tag("ly_hold", "里层仍挡", "cover", "外层脱落,里层还在:" + ",".join(ly.holding.map(func(e): return db.equipment[e].name))))
	return out

static func _elem_hint(el: String) -> String:
	return {
		"fire": "火。打湿身会蒸发水分;可点燃、留火焰地板。",
		"ice": "冰。能冻结或冻脆金属甲。",
		"lightning": "雷。打湿身会触电+破绽;金属甲引雷。",
		"water": "水。让目标或地块湿身,导电。",
		"wind": "风。吹动火与水。",
		"earth": "土。和地形互动。"
	}.get(el, "元素属性。")
