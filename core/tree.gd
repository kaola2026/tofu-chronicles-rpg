## 技能树(st1):data/skill_trees.json 里的可玩角色。
## 升级发属性点;已分配点数达标且前置都点亮才能点亮。没有整支硬锁,混点靠高阶门槛卡住。
## 点亮学会对应技能,不另扣技能点。门槛不含模板先天三维。
## 战力(系数后测,先小):
## - skill_attr → 现有技巧(skill),处决瞄准窗口/热区走 aim.params(已接)
## - control → 现有操控,法术瞄准同上(已接)
## - power → 物理伤害 +1/点(skill_fx.tune,已接;不进魔法)
## - intel → 魔法伤害 +1/点(已接;先天智力不加这一项)
## - spirit → 并进现有精神:挨打掉专注按 config.focus.spirit_resist 减免(已接,弱)
## - speed → 每 4 点移动 +1(树点 + 开局速度,已接,弱)。先手与位移窗口待接。
extends RefCounted

const STAT_OF := {"intel": "intellect", "spirit": "spirit", "control": "control", "power": "power", "speed": "speed", "skill_attr": "skill"}
const CN := {"intel": "智力", "spirit": "精神", "control": "操控", "power": "力量", "speed": "速度", "skill_attr": "技巧"}
const FLAT_SKIP := ["skill", "power", "control", "intellect", "spirit", "speed"]

static func spec_of(db: Dictionary, tpl: String) -> Dictionary:
	var raw = db.get("skill_trees", {}).get(tpl, {})
	if tpl == "" or tpl.begins_with("_") or not raw is Dictionary or raw.is_empty() or not raw.has("branches"):
		return {}
	return raw

static func has_tree(db: Dictionary, tpl: String) -> bool:
	return not spec_of(db, tpl).is_empty()

static func skips_flat(stat_name: String) -> bool:
	return stat_name in FLAT_SKIP

static func ensure(db: Dictionary, u: Dictionary) -> void:
	if not has_tree(db, str(u.get("tpl", ""))):
		return
	if u.get("tree", {}) is Dictionary and u.get("tree", {}).has("attrs"):
		return
	var attrs := {}
	for k in spec_of(db, u.tpl).attrs:
		attrs[str(k)] = 0
	u.tree = {"attrs": attrs, "points": 0, "lit": []}

static func attr(u: Dictionary, key: String) -> int:
	return int(u.get("tree", {}).get("attrs", {}).get(key, 0))

## 加进 combat.stat。力量不从这里进,避免魔法也吃到、物理加两次。抬头在 Sign.triad 另加已分配力量点。
static func stat_add(u: Dictionary, stat_key: String) -> int:
	var n := 0
	for k in STAT_OF:
		if str(STAT_OF[k]) == stat_key and stat_key != "power":
			n += attr(u, str(k))
	return n

## 树点 + 开局 stats.speed + 升级 bonus。满 4 点移动 +1。
static func move_add(u: Dictionary) -> int:
	var n := attr(u, "speed") + int(u.get("stats", {}).get("speed", 0)) + int(u.get("bonus", {}).get("speed", 0))
	return int(n / 4.0)

static func grant(db: Dictionary, u: Dictionary, levels: int) -> void:
	if levels <= 0 or not has_tree(db, str(u.get("tpl", ""))):
		return
	ensure(db, u)
	u.tree.points = int(u.tree.points) + int(spec_of(db, u.tpl).get("points_per_level", 0)) * levels

static func spend(db: Dictionary, u: Dictionary, key: String) -> bool:
	if not has_tree(db, str(u.get("tpl", ""))):
		return false
	ensure(db, u)
	if not key in spec_of(db, u.tpl).attrs:
		return false
	if int(u.tree.points) <= 0:
		return false
	u.tree.attrs[key] = attr(u, key) + 1
	u.tree.points = int(u.tree.points) - 1
	return true

static func node_of(db: Dictionary, tpl: String, id: String) -> Dictionary:
	for b in spec_of(db, tpl).get("branches", []):
		for n in b.nodes:
			if str(n.id) == id:
				var d: Dictionary = n.duplicate(true)
				d.branch = str(b.id)
				d.branch_name = str(b.get("name", b.id))
				return d
	return {}

static func skill_of(db: Dictionary, tpl: String, id: String) -> String:
	return str(node_of(db, tpl, id).get("skill", ""))

static func lit(u: Dictionary, id: String) -> bool:
	return id in u.get("tree", {}).get("lit", [])

static func req_met(u: Dictionary, req: Dictionary) -> bool:
	for k in req:
		if attr(u, str(k)) < int(req[k]):
			return false
	return true

static func req_line(req: Dictionary) -> String:
	var bits: Array = []
	for k in req:
		bits.append("%s≥%d" % [CN.get(str(k), str(k)), int(req[k])])
	return " ".join(bits)

## 空字符串 = 可以点亮。顺序:已会 > 未达标 > 前置。
static func why(db: Dictionary, u: Dictionary, id: String) -> String:
	ensure(db, u)
	var n := node_of(db, u.tpl, id)
	if n.is_empty():
		return "无此节点"
	if lit(u, id):
		return "已会"
	if not req_met(u, n.get("req", {})):
		return "未达标"
	for pre in n.get("requires", []):
		if not lit(u, str(pre)):
			return "前置"
	return ""

static func can_light(db: Dictionary, u: Dictionary, id: String) -> bool:
	return why(db, u, id) == ""

static func light(db: Dictionary, u: Dictionary, id: String, forget: String = "") -> bool:
	if not can_light(db, u, id):
		return false
	var n := node_of(db, u.tpl, id)
	var sk := str(n.skill)
	var Learn = load("res://core/learn.gd")
	if not sk in u.skills and u.skills.size() >= Learn.cap(db):
		if forget == "" or not forget in Learn.forgettable(db, u):
			return false
		u.skills.erase(forget)
	if not sk in u.skills:
		u.skills.append(sk)
		u.learned = sk
	u.tree.lit.append(id)
	return true

## 物理 +力量,魔法 +智力。其它类别不加。
static func tune_power(u: Dictionary, sk: Dictionary, power: int) -> int:
	if str(sk.get("category", "")) == "magic":
		return power + attr(u, "intel")
	if str(sk.get("category", "")) == "physical":
		return power + attr(u, "power")
	return power

## 模拟/截图:把当前这一名试装角色的点花掉、能点的节点点上,然后离开界面。
static func autopilot(run: Dictionary) -> bool:
	var q: Array = run.get("pending", {}).get("learn", [])
	if q.is_empty() or str(q[0].get("mode", "")) != "tree":
		return false
	var Db = load("res://core/db.gd")
	var Learn = load("res://core/learn.gd")
	var db: Dictionary = Db.get_data()
	var u = null
	for m in run.party:
		if m.id == q[0].id:
			u = m
	if u == null or not has_tree(db, str(u.tpl)):
		Learn.skip(run)
		return true
	ensure(db, u)
	var spec: Dictionary = spec_of(db, u.tpl)
	var guard := 0
	while guard < 24:
		guard += 1
		var nxt := _next_light(db, u)
		if nxt != "":
			var fg := ""
			var sk := skill_of(db, u.tpl, nxt)
			if not sk in u.skills and u.skills.size() >= Learn.cap(db):
				var fgt: Array = Learn.forgettable(db, u)
				if fgt.is_empty():
					break
				fg = str(fgt[0])
			if not light(db, u, nxt, fg):
				break
			continue
		if int(u.tree.points) <= 0:
			break
		if not spend(db, u, _autopick(db, u, spec.attrs)):
			break
	Learn.skip(run)
	return true

static func _open_branches(db: Dictionary, u: Dictionary) -> Array:
	return spec_of(db, u.tpl).branches

static func _next_light(db: Dictionary, u: Dictionary) -> String:
	for b in _open_branches(db, u):
		for n in b.nodes:
			if can_light(db, u, str(n.id)):
				return str(n.id)
	return ""

static func _autopick(db: Dictionary, u: Dictionary, keys: Array) -> String:
	if keys.is_empty():
		return ""
	for b in _open_branches(db, u):
		for n in b.nodes:
			if lit(u, str(n.id)):
				continue
			for k in n.get("req", {}):
				if attr(u, str(k)) < int(n.req[k]) and str(k) in keys:
					return str(k)
			return str(keys[0])
		break
	return str(keys[0])
