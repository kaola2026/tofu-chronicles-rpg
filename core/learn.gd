## 升级学技能(宝可梦式容量)。装备附带技能不占 skill_cap。
extends RefCounted

const Db = preload("res://core/db.gd")
const C = preload("res://core/combat.gd")
const SkTree = preload("res://core/tree.gd")

static func min_intellect(db: Dictionary, sk: String) -> int:
	return int(db.skills.get(sk, {}).get("min_intellect", 0))

static func can_learn(db: Dictionary, u: Dictionary, sk: String) -> bool:
	return C.stat(db, u, "intellect") >= min_intellect(db, sk)

static func cap(db: Dictionary) -> int:
	return int(db.run.get("skill_cap", 5))

static func all_skills(db: Dictionary, u: Dictionary) -> Array:
	var out: Array = u.skills.duplicate()
	for e in u.equip:
		if u.broken.has(e):
			continue
		for sk in db.equipment[e].get("skills", []):
			if not sk in out:
				out.append(sk)
	return out

static func gear_skills(db: Dictionary, u: Dictionary) -> Array:
	var out: Array = []
	for e in u.equip:
		if u.broken.has(e):
			continue
		for sk in db.equipment[e].get("skills", []):
			if not sk in out:
				out.append(sk)
	return out

static func forgettable(db: Dictionary, u: Dictionary) -> Array:
	var gear: Array = gear_skills(db, u)
	return u.skills.filter(func(sk): return not sk in gear)

static func pool(db: Dictionary, u: Dictionary, run: Dictionary = {}) -> Array:
	var ls: Dictionary = db.get("learnsets", {})
	if not ls.has(u.tpl):
		return []
	var Pace = load("res://core/pace.gd")
	var known: Array = all_skills(db, u)
	var out: Array = []
	for row in ls[u.tpl]:
		if int(u.level) < int(row.at):
			continue
		for sk in row.skills:
			if not run.is_empty() and not Pace.skill_ok(run, sk, u):
				continue
			if not sk in known and not sk in out and can_learn(db, u, sk):
				out.append(sk)
	return out

## 等级够但智力不够的上层咒文(界面灰显,不进 choices)。
static func locked(db: Dictionary, u: Dictionary, run: Dictionary = {}) -> Array:
	var ls: Dictionary = db.get("learnsets", {})
	if not ls.has(u.tpl):
		return []
	var Pace = load("res://core/pace.gd")
	var known: Array = all_skills(db, u)
	var out: Array = []
	for row in ls[u.tpl]:
		if int(u.level) < int(row.at):
			continue
		for sk in row.skills:
			if not run.is_empty() and not Pace.skill_ok(run, sk, u):
				continue
			if not sk in known and not sk in out and not can_learn(db, u, sk):
				out.append(sk)
	return out

static func queue_for(run: Dictionary, ups: Dictionary) -> Array:
	var db := Db.get_data()
	var q: Array = []
	for u in run.party:
		if int(ups.get(u.id, 0)) <= 0:
			continue
		if SkTree.has_tree(db, str(u.tpl)):
			SkTree.ensure(db, u)
			q.append({"id": u.id, "mode": "tree", "choices": [], "locked": [], "need_forget": u.skills.size() >= cap(db)})
			continue
		var p: Array = pool(db, u, run)
		var lk: Array = locked(db, u, run)
		if p.is_empty() and lk.is_empty():
			continue
		# 全池自选(不随机抽 2):外部地图/掉落已够随机,内部养成给可选性
		q.append({"id": u.id, "choices": p.duplicate(), "locked": lk.duplicate(), "need_forget": u.skills.size() >= cap(db)})
	return q

## 任何来源的升级(战后、事件经验等)都走同一条学技能界面。有可学/锁着的技能才进相。
static func enter(run: Dictionary, ups: Dictionary, after: String, payload = {}) -> bool:
	var q: Array = queue_for(run, ups)
	if q.is_empty():
		return false
	run.pending = {"learn": q, "after_learn": after, "after_payload": payload if payload != null else {}}
	run.phase = "learn"
	return true

static func apply(run: Dictionary, skill: String, forget: String = "") -> bool:
	var db := Db.get_data()
	var q: Array = run.pending.get("learn", [])
	if q.is_empty():
		return false
	var item: Dictionary = q[0]
	if str(item.get("mode", "")) == "tree":
		return false
	var u = null
	for m in run.party:
		if m.id == item.id:
			u = m
	if u == null or not skill in item.choices or not can_learn(db, u, skill):
		return false
	if u.skills.size() >= cap(db) and not skill in u.skills:
		if forget == "" or not forget in forgettable(db, u):
			return false
		u.skills.erase(forget)
	if not skill in u.skills:
		u.skills.append(skill)
		u.learned = skill
	q.pop_front()
	if q.is_empty():
		_after_learn(run)
	return true

static func skip(run: Dictionary) -> void:
	var q: Array = run.pending.get("learn", [])
	if q.is_empty():
		return
	q.pop_front()
	if q.is_empty():
		_after_learn(run)

static func _after_learn(run: Dictionary) -> void:
	var nxt: String = run.pending.get("after_learn", "map")
	var payload = run.pending.get("after_payload", {})
	run.pending = payload if payload != null else {}
	run.phase = nxt
