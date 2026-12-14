## 开局节奏:系统都保留,只控制内容首次出现。不弹教程。沙盒/试玩场不读这里。
extends RefCounted

const Db = preload("res://core/db.gd")

static func cfg() -> Dictionary:
	return Db.get_data().pace

static func battles_done(run: Dictionary) -> int:
	return int(run.get("battles_done", 0))

## 测试或调试:一次打开全部入口。
static func open_all(run: Dictionary) -> void:
	run.pace_all = true
	run.battles_done = maxi(battles_done(run), 99)
	run.seen_elite = true

static func open(run: Dictionary, flag: String) -> bool:
	if run.is_empty() or run.get("pace_all", false):
		return true
	match flag:
		"analyze":
			return true
		"party":
			return battles_done(run) >= int(cfg().early_battles) or bool(run.get("seen_elite", false)) or int(run.get("floor", 1)) >= 2
		"map":
			return true
	var f: Dictionary = cfg().get("flags", {}).get(flag, {})
	if f.is_empty():
		return true
	if int(run.get("floor", 1)) < int(f.get("floor", 1)):
		return false
	if battles_done(run) < int(f.get("after_battles", 0)):
		return false
	if f.get("elite", false) and not run.get("seen_elite", false):
		return false
	return true

static func is_plain_floor(run: Dictionary) -> bool:
	return int(run.get("floor", 1)) == 1 and not run.get("pace_all", false)

static func is_early_battle(run: Dictionary, n: Dictionary) -> bool:
	if not is_plain_floor(run):
		return false
	if n.get("type", "") != "battle":
		return false
	return battles_done(run) < int(cfg().early_battles)

static func flatten_floor1(run: Dictionary) -> bool:
	return is_plain_floor(run)

static func is_first_elite(run: Dictionary, n: Dictionary) -> bool:
	return is_plain_floor(run) and n.get("type", "") == "elite" and not run.get("seen_elite", false)

## 一局开局技能。空数组=不改模板(沙盒/幼体/未登记)。
static func starter_skills(run: Dictionary, tpl: String) -> Array:
	if run.get("pace_all", false):
		return []
	var raw = cfg().get("starters", {}).get(tpl, null)
	if raw == null or not raw is Array:
		return []
	return raw.duplicate()

static func apply_starter(run: Dictionary, u: Dictionary) -> void:
	var kit: Array = starter_skills(run, u.tpl)
	if not kit.is_empty():
		u.skills = kit

## 该模板的本属性基础元素招(开局就可学可用)。
static func native_skills(tpl: String) -> Array:
	return cfg().get("native_element", {}).get(tpl, [])

static func skill_ok(run: Dictionary, id: String, u: Dictionary = {}) -> bool:
	if run.is_empty() or run.get("pace_all", false):
		return true
	var p: Dictionary = cfg()
	if id == "analyze":
		return open(run, "analyze")
	if id in p.early.skills:
		return true
	if id in p.element_skills:
		var tpl: String = str(u.get("tpl", ""))
		if tpl != "" and id in native_skills(tpl):
			return true
		return open(run, "element_skills")
	if id in p.high_skills:
		return open(run, "high_skills")
	if id in p.get("learn_early", []):
		return true
	return open(run, "high_skills")

static func relic_ok(run: Dictionary, id: String) -> bool:
	if run.is_empty() or run.get("pace_all", false) or open(run, "complex_relics"):
		return true
	return id in cfg().simple_relics

static func filter_relic_weights(run: Dictionary, w: Dictionary) -> Dictionary:
	var out := {}
	for id in w:
		if relic_ok(run, id):
			out[id] = w[id]
	return out

static func pick_foes(run: Dictionary, n: Dictionary, _theme: Dictionary, _r: RandomNumberGenerator, fallback: Array) -> Array:
	if is_first_elite(run, n):
		return cfg().first_elite.foes.duplicate()
	if is_early_battle(run, n):
		return cfg().early.foes.duplicate()
	if n.get("type", "") != "battle":
		return fallback
	return fallback

## 第1层敌人朴素:1-2 招,布/皮或破衣裸露。第2层起用主题模板(铁甲/元素招)。
static func apply_foe(run: Dictionary, n: Dictionary, u: Dictionary) -> void:
	if not is_plain_floor(run):
		return
	if n.get("type", "") == "boss":
		_cap_foe_skills(u, 2)
		return
	_cap_foe_skills(u, 2)
	if n.get("type", "") != "elite" and bool(cfg().early.get("tattered", false)):
		u.equip = ["leather"]
		u.broken = {"leather": true}
		u.dented = {}
		u.skills = ["strike", "guard_stance"]
		return
	_strip_heavy(u)

static func _cap_foe_skills(u: Dictionary, cap: int) -> void:
	var p: Dictionary = cfg()
	var out: Array = []
	for sk in u.skills:
		if sk in p.element_skills or sk in p.high_skills:
			continue
		out.append(sk)
		if out.size() >= cap:
			break
	u.skills = out if not out.is_empty() else ["strike"]

static func _strip_heavy(u: Dictionary) -> void:
	var light: Array = cfg().get("light_gear", ["leather", "robe"])
	u.equip = u.equip.filter(func(e): return e in light)
	if u.equip.is_empty() and not preload("res://core/combat.gd").partless(Db.get_data(), u):
		u.equip = ["leather"]

## 一层普战压扁成土墙;精英偷偷换带水洼/草/木的权重,好打出湿与火破绽。
static func tile_p(run: Dictionary, n: Dictionary) -> Variant:
	if flatten_floor1(run):
		if str(n.get("type", "")) == "elite":
			return cfg().get("elite_tiles", cfg().early.tiles)
		return cfg().early.tiles
	return null
