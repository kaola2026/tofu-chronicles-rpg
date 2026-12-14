## 经验与升级(run.json xp):参与击杀拿该目标经验,未参与者保底 min_ratio × 本场总经验。
extends RefCounted

const SkTree = preload("res://core/tree.gd")

## 返回 {id: 获得经验}。kills 来自战斗 s.kills。
static func award(db: Dictionary, party: Array, kills: Array) -> Dictionary:
	var total := 0
	var earned := {}
	for k in kills:
		if k.team != "enemy":
			continue
		total += int(k.xp)
		for by in k.by:
			earned[by] = int(earned.get(by, 0)) + int(k.xp)
	var floor_xp := floori(total * float(db.run.xp.min_ratio))
	var out := {}
	for u in party:
		out[u.id] = maxi(int(earned.get(u.id, 0)), floor_xp)
	return out

## 候补簿:上场者经验按 ratio 向下取整,挪给没上场且还活着的替补。没有替补则原样返回。
static func bias_bench(party: Array, xp: Dictionary, deployed: Array, ratio: float) -> Dictionary:
	if ratio <= 0.0:
		return xp
	var bench: Array = []
	for u in party:
		if int(u.hp) <= 0 or u.id in deployed:
			continue
		bench.append(u)
	if bench.is_empty():
		return xp
	var pool := 0
	for u in party:
		if not u.id in deployed:
			continue
		var cut := floori(float(int(xp.get(u.id, 0))) * ratio)
		if cut <= 0:
			continue
		xp[u.id] = int(xp.get(u.id, 0)) - cut
		pool += cut
	if pool <= 0:
		return xp
	var each := floori(float(pool) / float(bench.size()))
	var rem := pool - each * bench.size()
	for i in bench.size():
		xp[bench[i].id] = int(xp.get(bench[i].id, 0)) + each + (1 if i < rem else 0)
	return xp

## 加经验并处理升级,返回升了几级。等级上限 xp.cap(超级 Boss 解锁,暂未实现)。
static func gain(db: Dictionary, u: Dictionary, n: int) -> int:
	var x: Dictionary = db.run.xp
	u.xp = int(u.xp) + n
	var ups := 0
	while int(u.level) < int(x.cap) and int(u.xp) >= int(x.levels[int(u.level)]):
		var g: Dictionary = x.gains[int(u.level)]
		u.level = int(u.level) + 1
		for k in g:
			if k == "hp":
				u.base_hp += int(g.hp)
				u.max_hp += int(g.hp)
				if db.difficulty[db.config.difficulty].get("levelup_heal", true):
					u.hp += int(g.hp)
			elif not (SkTree.has_tree(db, str(u.get("tpl", ""))) and SkTree.skips_flat(str(k))):
				u.bonus[k] = int(u.bonus.get(k, 0)) + int(g[k])
		ups += 1
	SkTree.grant(db, u, ups)
	return ups
