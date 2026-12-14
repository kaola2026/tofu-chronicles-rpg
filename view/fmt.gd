## 文本格式化:把规则事件翻译成"精简"(方向性词语)或"详细"(数字)描述。纯函数。
extends RefCounted

const STATUS := {"wet": "湿", "burning": "燃", "exposed": "破绽", "shocked": "触电", "rooted": "缠绕", "anchored": "扎根", "frozen": "冻结", "chilled": "鳞冷",
	"bind_head": "头失能", "bind_arm": "手失能", "bind_leg": "脚失能", "crip_head": "头残", "crip_arm": "手残", "crip_leg": "脚残", "blind": "致盲", "opened": "敞门",
	"guard_stance": "格挡", "ward_vitals": "护要害", "covering": "掩护", "dodge_next": "闪避", "riposte": "反咬"}
const BIND := {"head": "头失能", "arm": "手失能", "leg": "脚失能"}
const PART := {"head": "头", "torso": "躯干", "arm": "手", "leg": "脚"}
const TILE_TAGS := {"wall": "墙", "solid": "阻挡", "breakable": "可破坏", "dirt": "土", "mud": "泥", "wet": "湿(导电)", "flammable": "易燃", "fire": "燃烧", "ice": "冰", "slippery": "滑", "rubble": "碎石"}
const DIR_NAME := {Vector2i(0, -1): "↑", Vector2i(0, 1): "↓", Vector2i(-1, 0): "←", Vector2i(1, 0): "→"}
const TAGS := {"headless": "无头", "four_arms": "四臂", "reflect_magic": "魔镜", "beast": "野兽", "resist_ice": "抗冰", "absorb_lightning": "吸雷", "amphibious": "两栖", "stone": "石", "gel": "凝胶", "conductive": "导电", "ethereal": "虚体", "short": "矮小", "resist_fire": "抗火", "cold_blood": "冷血", "flammable_gear": "可燃装", "wet_absorb": "吸水", "insulated": "绝缘", "fire_heal": "火愈", "resist_lightning": "抗雷", "weak_fire": "怕火", "heavy": "重", "plant": "植物"}

static func verdict(db: Dictionary, mult: float) -> String:
	if mult >= float(db.config.verdict.great):
		return "效果拔群"
	if mult <= float(db.config.verdict.weak):
		return "效果不佳"
	return "命中"

## 单个事件的飘字;返回 "" 表示不飘字。
static func float_text(db: Dictionary, e: Dictionary, detailed: bool) -> String:
	match e.t:
		"dmg":
			if e.get("immune", false):
				return "无效"
			if e.get("blocked", false):
				return ""
			var s: String = ("-%d" % e.n) if detailed else verdict(db, e.mult)
			return s + (" 重伤" if e.severe else "") + (" 裸露" if e.get("bare", false) else "")
		"status":
			return STATUS.get(e.s, e.s) if e.s != "exposed" else "破绽!"
		"text":
			return e.s
		"disable":
			return db.parts[e.part].name + "残疾!"
		"knock":
			return "撞墙!" if e.wall else ""
		"tile_text":
			return e.s
		"heal":
			return "+%d" % e.n
		"bind":
			return PART[e.part] + "部受伤失能!"
		"mend":
			return "上限+%d" % e.n
		"shatter":
			return _shatter_line(db, e)
	return ""

## 碎甲飘字:裸露与露里层分开。单层破了只报裸露,不说里层还在。
static func _shatter_line(db: Dictionary, e: Dictionary) -> String:
	var verb := "碎裂!"
	if e.get("burnt", false):
		verb = "烧毁!"
	elif e.get("pried", false):
		verb = "被撬落!"
	var s: String = db.equipment[e.equip].name + verb
	if not e.get("bare", []).is_empty():
		s += " " + "".join(e.bare.map(func(p): return PART[p])) + "裸露!"
	if not e.get("inner", []).is_empty():
		var mat: String = preload("res://core/combat.gd").mat_short(str(e.get("inner_mat", "")))
		s += " 外甲脱落! " + ("里层" + mat if mat != "" else "里层仍挡")
	return s

## 部位菜单角标:裸露和里层还在挡不是同一句。
static func part_mark(is_bare: bool, is_inner: bool) -> String:
	if is_bare:
		return "(裸露)"
	if is_inner:
		return "(里层)"
	return ""

## 【解析】情报面板文字。info 来自 core/intel.gd inspect。
static func intel(db: Dictionary, u: Dictionary, info: Dictionary, short := false) -> String:
	var tags := []
	for t in info.tags:
		var nm: String = TAGS.get(t, STATUS.get(t, t))
		if not nm in tags:
			tags.append(nm)
	var arm := []
	for p in db.parts.order:
		arm.append("%s%d" % [db.parts[p].name, info.armor[p]])
	var br := "" if info.broken.is_empty() else "  已碎:" + ",".join(info.broken.map(func(e): return db.equipment[e].name))
	if not info.get("bare", []).is_empty():
		br += "  裸露:" + "".join(info.bare.map(func(p): return PART[p])) + "(可直接瞄准,无甲" + (",头=要害" if "head" in info.bare else "") + ")"
	var ly: Dictionary = preload("res://core/combat.gd").layer_read(db, u)
	var gear_name := func(eid): return db.equipment[eid].name
	if not ly.dented_outer.is_empty():
		br += "  受损外层(可撬):" + ",".join(ly.dented_outer.map(gear_name))
		if not ly.intact_inner.is_empty():
			br += "  里层完好:" + ",".join(ly.intact_inner.map(gear_name))
		var rest: Array = info.get("dented", []).filter(func(eid): return not eid in ly.dented_outer)
		if not rest.is_empty():
			br += "  受损(可撬):" + ",".join(rest.map(gear_name))
	elif not info.get("dented", []).is_empty():
		br += "  受损(可撬):" + ",".join(info.dented.map(gear_name))
	if not ly.holding.is_empty():
		br += "  里层仍挡:" + ",".join(ly.holding.map(gear_name))
	var extra := "重%d 专%d/%d 温%+d 朝%s 智%d 技%d 控%d" % [info.weight, info.focus, info.focus_max, info.temp, DIR_NAME.get(info.facing, "?"),
		preload("res://core/combat.gd").stat(db, u, "intellect"), preload("res://core/combat.gd").stat(db, u, "skill"),
		preload("res://core/combat.gd").stat(db, u, "control")]
	if info.partless:
		extra += " 无部位"
	if info.get("evade", 0) > 0:
		extra += " 闪避%d" % info.evade
	if not info.get("binds", []).is_empty():
		extra += " 失能:" + "".join(info.binds.map(func(p): return PART[p]))
	if not info.get("guard", []).is_empty():
		extra += " 防失能:" + "".join(info.guard.map(func(p): return PART[p]))
	if not info.get("no_parts", []).is_empty():
		extra += " 无" + "".join(info.no_parts.map(func(p): return PART[p]))
	for p in info.get("bind_need", {}):
		extra += " %s需伤%d次才失能" % [PART[p], info.bind_need[p]]
	if info.get("bind_break", 0) > 0:
		extra += " %d处失能即崩溃" % info.bind_break
	if not info.immune.is_empty():
		extra += " 免疫:" + ",".join(info.immune.map(func(x): return {"phys": "物理", "ice": "冰", "water": "水"}.get(x, x)))
	if short:
		return "解析:%s | %s%s" % [" ".join(tags) if not tags.is_empty() else "无抗性", " ".join(arm), br]
	return "【解析】%s HP%d/%d 移%d %s\n标签:%s\n护甲:%s%s" % [u.name, u.hp, u.max_hp, info.move, extra,
		" ".join(tags) if not tags.is_empty() else "无", " ".join(arm), br]

## 预览汇总:按单位聚合事件,返回多行文字。
static func summary(s: Dictionary, db: Dictionary, ev: Array, detailed: bool) -> String:
	var per := {}
	var order := []
	for e in ev:
		if not e.has("id") or e.t in ["cast", "move"]:
			continue
		if not per.has(e.id):
			per[e.id] = []
			order.append(e.id)
		per[e.id].append(e)
	var lines := []
	for id in order:
		var name: String = id
		for u in s.units:
			if u.id == id:
				name = u.name
		var parts := []
		var total := 0
		var best := 1.0
		for e in per[id]:
			match e.t:
				"dmg":
					if e.get("blocked", false):
						parts.append("盾会被砸破" if e.get("cracked", false) else "会被盾挡(正面近战无效)")
						continue
					total += e.n
					best = maxf(best, e.mult) if e.mult >= 1 else minf(best, e.mult)
				"knock":
					var k := "撞%s" % ("墙" if e.wall else "击") if e.to != e.from or e.wall else ""
					parts.append(("击退%d格 " % (absi(e.to.x - e.from.x) + absi(e.to.y - e.from.y)) if detailed else "击退 ") + k)
				"wound":
					parts.append("重伤(上限%d)" % e.cap if detailed else "重伤")
				"death":
					parts.append("击倒!")
				_:
					var t := float_text(db, e, detailed)
					if t != "" and t != "盾挡!" and not t in parts:
						parts.append(t)
		if total > 0:
			parts.push_front(("伤害 %d" % total) if detailed else verdict(db, best))
		lines.append("%s: %s" % [name, " / ".join(parts)])
	var tiles := {}
	for e in ev:
		if e.t == "tile":
			tiles[e.c] = e.get("into", "")
	if not tiles.is_empty():
		var into := tiles.values().filter(func(x): return x != "").map(func(x): return db.tiles[x].name)
		lines.append("地块: %d格受影响%s" % [tiles.size(), ("(→" + ",".join(into) + ")") if not into.is_empty() else ""])
	return "\n".join(lines) if not lines.is_empty() else "无效果"

## 部位菜单的一行:对目标的伤害/重伤/击倒。
static func part_line(db: Dictionary, ev: Array, id: String, detailed: bool) -> String:
	var n := 0
	var mult := 1.0
	var tags := []
	for e in ev:
		if e.get("id", "") != id:
			continue
		if e.t == "dmg":
			if e.get("blocked", false):
				tags.append("盾会被砸破" if e.get("cracked", false) else "会被盾挡")
			if e.get("bare", false) and not "裸露" in tags:
				tags.append("裸露")
			n += e.n
			mult = maxf(mult, e.mult)
		elif e.t == "wound" and not "重伤" in tags:
			tags.append("重伤")
		elif e.t == "disable":
			tags.append(db.parts[e.part].name + "残疾")
		elif e.t == "death":
			tags.append("击倒")
		elif e.t == "shatter":
			tags.append(float_text(db, e, detailed))
		elif e.t == "bind":
			tags.append(BIND[e.part])
		elif e.t == "text" and e.s in ["要害!", "处决!", "心口!", "爆头!", "眼孔!", "甲缝!", "金属甲引雷(无视魔防)", "护具防失能", "无此部位", "闪避!", "冻脆碎甲!", "浸透:皮/布甲失效", "致盲:失准", "没有受损的装备", "格挡!", "弹反!", "护住要害!", "掩护!", "替挡!", "闪避步!", "加固消退", "盾挡!", "盾凹了!", "盾破了!", "木怕火!", "湿铁引雷!", "油皮闷烧", "皮耐火", "铁不着", "布吸水!", "石不燃", "石不引雷", "橡胶绝缘!", "铜引雷!", "铜不着", "甲壳怕火!", "头残!", "手残!", "脚残!"] or (e.t == "text" and e.s.begins_with("失能")):
			tags.append(e.s)
	if "处决!" in tags:
		tags.erase("处决!")
		return " ".join(["处决(击倒)"] + tags)
	return " ".join([("伤害%d" % n) if detailed else verdict(db, mult)] + tags)
