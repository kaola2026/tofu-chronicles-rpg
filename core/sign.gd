## 开局三维与招牌被动。opening 写入单位 stats,界面读 combat.stat,和开战后的点数同一条路。
## 招牌记在 skill_trees.passive,效果在 skills.json 的 hooks / 已有规则(解析)。不占起步技能栏。
extends RefCounted

const SkTree = preload("res://core/tree.gd")

static func passive_id(db: Dictionary, tpl: String) -> String:
	return str(db.get("skill_trees", {}).get(tpl, {}).get("passive", ""))

static func passive_skill(db: Dictionary, tpl: String) -> Dictionary:
	var id := passive_id(db, tpl)
	if id == "" or not db.get("skills", {}).has(id):
		return {}
	return db.skills[id]

static func name_of(db: Dictionary, tpl: String) -> String:
	return str(passive_skill(db, tpl).get("name", ""))

static func effect_of(db: Dictionary, tpl: String) -> String:
	return str(passive_skill(db, tpl).get("desc", ""))

static func line(db: Dictionary, tpl: String) -> String:
	var n := name_of(db, tpl)
	if n == "":
		return ""
	return "招牌 %s:%s" % [n, effect_of(db, tpl)]

static func hook(db: Dictionary, u: Dictionary, key: String, default = null):
	var h: Dictionary = passive_skill(db, str(u.get("tpl", ""))).get("hooks", {})
	if not h.has(key):
		return default
	return h[key]

## 火系专注消耗。fire_focus 是少耗的点数,不会低于 0。
static func paid_focus(db: Dictionary, u: Dictionary, sk: Dictionary) -> int:
	var c := int(sk.get("focus_cost", 0))
	if str(sk.get("element", "")) == "fire":
		c -= int(hook(db, u, "fire_focus", 0))
	return maxi(c, 0)

static func apply_opening(db: Dictionary, u: Dictionary) -> void:
	var op = db.get("skill_trees", {}).get(str(u.get("tpl", "")), {}).get("opening", {})
	if not op is Dictionary or op.is_empty():
		return
	if not u.get("stats") is Dictionary:
		u.stats = {}
	for k in op:
		u.stats[str(SkTree.STAT_OF.get(str(k), str(k)))] = int(op[k])

## 该职业三维:[{key, cn, n}]。技巧/速度/智力/精神/操控的 n = combat.stat(已含已分配点)。
## 力量点不进 combat.stat:skill_fx 先把 stat("power") 加进所有伤害,再由 tune_power 只给物理加力量。
## 若力量点也进 stat,魔法会吃到、物理会加两次。抬头仍要和其它维一样显示开局基值 + 已分配。
static func triad(db: Dictionary, u: Dictionary) -> Array:
	var C = load("res://core/combat.gd")
	var spec: Dictionary = SkTree.spec_of(db, str(u.get("tpl", "")))
	var out: Array = []
	for k in spec.get("attrs", []):
		var sk: String = str(SkTree.STAT_OF[str(k)])
		var n: int = C.stat(db, u, sk)
		if sk == "power":
			n += SkTree.attr(u, "power")
		out.append({"key": sk, "cn": str(SkTree.CN[str(k)]), "n": n})
	return out

## 抬头用。名字与雷达相同。力量 = combat.stat("power") + 已分配力量点;其余维就是 combat.stat。
static func triad_text(db: Dictionary, u: Dictionary) -> String:
	var bits: Array = []
	for b in triad(db, u):
		bits.append("%s%d" % [str(b.cn), int(b.n)])
	if bits.is_empty():
		return ""
	return "当前:" + " ".join(bits)
