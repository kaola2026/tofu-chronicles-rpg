## 部位束缚(敌我对等):头=施法、臂=武器技、腿=助跑/移动/闪避。规则参数在 config.bind,技能 needs 声明需要的部位。
## 另含:闪避(确定性减伤)与"要害"判定辅助。
extends RefCounted

const Board = preload("res://core/board.gd")
const Mods = preload("res://core/mods.gd")

static func status_of(db: Dictionary, part: String) -> String:
	return db.config.bind.status.get(part, "")

static func bound(s: Dictionary, db: Dictionary, u: Dictionary, part: String) -> bool:
	var st := status_of(db, part)
	return st != "" and Board.active(u.st, st, s.round)

## 当前被束缚的部位列表。
static func parts(s: Dictionary, db: Dictionary, u: Dictionary) -> Array:
	return db.config.bind.status.keys().filter(func(p): return bound(s, db, u, p))

## 技能需要的部位。
static func needs(db: Dictionary, sk: Dictionary) -> Array:
	return sk.get("needs", db.config.bind.default_needs.get(sk.get("category", ""), []))

## 技能因束缚不可用时返回被束缚的部位,否则 ""。
static func blocked_by(s: Dictionary, db: Dictionary, u: Dictionary, sk: Dictionary) -> String:
	for p in needs(db, sk):
		if bound(s, db, u, p):
			return p
	return ""

## 该部位是否存在(无头者没有头;无部位种族都没有)。
static func has_part(db: Dictionary, u: Dictionary, part: String) -> bool:
	var r: Dictionary = db.races[u.race]
	return not r.get("partless", false) and not part in r.get("no_parts", [])

## 装备防束缚。
static func guarded(db: Dictionary, u: Dictionary, part: String, s: Dictionary = {}) -> bool:
	if not s.is_empty() and Mods.actor_mod(s, "bind_ignore_guard", false):
		return false
	return u.equip.any(func(e): return not u.broken.has(e) and part in db.equipment[e].get("bind_guard", []))

## 能否被束缚(不含多臂进度)。返回原因,"" = 可以。
static func why_not(db: Dictionary, u: Dictionary, part: String, s: Dictionary = {}) -> String:
	if status_of(db, part) == "":
		return "no_part"
	if not has_part(db, u, part):
		return "无此部位"
	if guarded(db, u, part, s):
		return "护具防失能"
	return ""

## 施加束缚。actor 阵营的遗物 bind_rounds / bind_expose 生效。返回是否成功束缚。
static func apply(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, part: String) -> bool:
	var C = load("res://core/combat.gd")
	if u.hp <= 0:
		return false
	var why := why_not(db, u, part, s)
	if why != "":
		if why != "no_part":
			ev.append({"t": "text", "id": u.id, "s": why})
		return false
	var need: int = int(db.races[u.race].get("bind_need", {}).get(part, 1))
	if need > 1:
		if not u.has("bind_prog"):
			u.bind_prog = {}
		u.bind_prog[part] = int(u.bind_prog.get(part, 0)) + 1
		if u.bind_prog[part] < need:
			ev.append({"t": "text", "id": u.id, "s": "失能%d/%d" % [u.bind_prog[part], need]})
			return false
		u.bind_prog[part] = 0
	var rounds: int = int(db.config.status_rounds.get(status_of(db, part), 2))
	if Mods.actor_team(s) != u.team:
		rounds += int(Mods.actor_mod(s, "bind_rounds", 0))
	u.st[status_of(db, part)] = s.round + rounds
	ev.append({"t": "bind", "id": u.id, "part": part})
	if Mods.actor_team(s) != u.team and Mods.actor_mod(s, "bind_expose", false):
		C.expose(s, db, ev, u)
	var brk: int = int(db.races[u.race].get("bind_break", 0))
	if brk > 0 and parts(s, db, u).size() >= brk and not C.has(s, u, "exposed"):
		ev.append({"t": "text", "id": u.id, "s": "架势崩溃!"})
		C.expose(s, db, ev, u)
	return true

## 闪避:种族 + 装备 + 加成;腿被束缚/定身/冻结时为 0。
static func evade(s: Dictionary, db: Dictionary, u: Dictionary) -> int:
	var C = load("res://core/combat.gd")
	if C.flag(s, db, u, "no_evade"):
		return 0
	if Board.inside(s, u.pos) and "rubble" in Board.tile_tags(s, db, u.pos) and Mods.get_mod(s, u.team, "rubble_no_evade", false):
		return 0
	var v: int = int(db.races[u.race].get("evade", 0)) + int(u.get("bonus", {}).get("evade", 0))
	for e in u.equip:
		if not u.broken.has(e):
			v += int(db.equipment[e].get("evade", 0))
	v += int(load("res://core/sign.gd").hook(db, u, "evade", 0))
	return maxi(v, 0)

## 瞄准躯干且躯干护甲为 0 = 要害。护甲按破绽折算后再判(1 点甲在破绽时也挡不住要害)。
## 头盔被打碎/撬掉而裸露的头 = 要害(没戴过头盔的头不算)。
static func vital(db: Dictionary, u: Dictionary, part: String, s: Dictionary = {}) -> bool:
	var C = load("res://core/combat.gd")
	if part == "head" and has_part(db, u, "head"):
		return "head" in C.bare_parts(db, u)
	if part != "torso" or not has_part(db, u, "torso"):
		return false
	var a: int = C.armor(db, u, "torso")
	if not s.is_empty() and C.has(s, u, "exposed"):
		a = floori(a * float(db.races[u.race].get("exposed_armor_mult", db.config.wound.exposed_armor_mult)))
	return a == 0
