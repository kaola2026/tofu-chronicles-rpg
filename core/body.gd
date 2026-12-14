## 单位身体属性:总重、基础移动、体温、专注。纯计算,不发事件(由 combat 发)。
extends RefCounted

## 总重 = 种族体重 + 体重修正(史莱姆遇火缩小) + 未碎装备重量。
static func weight(db: Dictionary, u: Dictionary) -> int:
	var w: int = int(db.races[u.race].mass) + int(u.mass_mod)
	for e in u.equip:
		if not u.broken.has(e):
			w += int(db.equipment[e].get("weight", 0))
	return maxi(w, 0)

## 由总重阈值得到的基础移动 + 种族 move_mod。
static func base_move(db: Dictionary, u: Dictionary) -> int:
	var w := weight(db, u)
	var mv := 1
	for st in db.config.weight_move.steps:
		if w <= int(st[0]):
			mv = int(st[1])
			break
	return mv + int(db.races[u.race].get("move_mod", 0))

## 体温变化;到达阈值返回要施加的状态(并归零),否则 ""。
static func add_temp(db: Dictionary, u: Dictionary, n: int) -> String:
	u.temp = int(u.temp) + n
	for lim in db.config.temp.limits:
		var at: int = int(lim[0])
		if (at > 0 and u.temp >= at) or (at < 0 and u.temp <= at):
			u.temp = 0
			return lim[1]
	return ""

static func focus_max(db: Dictionary, u: Dictionary) -> int:
	return int(db.races[u.race].get("focus", 3)) + int(u.get("bonus", {}).get("focus", 0))

## 专注:magic/counter 至少要 1 点;另若技能 focus_cost>0 则需专注>=该值。
static func can_cast(db: Dictionary, u: Dictionary, sk: Dictionary) -> bool:
	var cost: int = load("res://core/sign.gd").paid_focus(db, u, sk)
	var foc: int = int(u.focus)
	if sk.get("category", "physical") in ["magic", "counter"]:
		return foc > 0 and foc >= cost
	return cost <= 0 or foc >= cost

static func focus_cost(sk: Dictionary) -> int:
	return int(sk.get("focus_cost", 0))
