## 情报:被动【解析】(skills.json kind=passive, id=analyze)让观察者看到目标的抗性标签与各部位护甲。
extends RefCounted

const C = preload("res://core/combat.gd")
const Body = preload("res://core/body.gd")
const Binds = preload("res://core/binds.gd")

static func can_analyze(viewer: Dictionary) -> bool:
	return "analyze" in viewer.skills

## 返回 {} 表示无权查看。armor: 部位 -> 当前护甲(已碎装备不计);broken: 已碎装备名。
static func inspect(s: Dictionary, db: Dictionary, viewer: Dictionary, u: Dictionary) -> Dictionary:
	if not can_analyze(viewer):
		return {}
	var armor := {}
	for p in db.parts.order:
		armor[p] = C.armor(db, u, p)
	return {"tags": C.tags(s, db, u), "armor": armor, "broken": u.broken.keys(),
		"bare": C.bare_parts(db, u).filter(func(p): return Binds.has_part(db, u, p)),
		"dented": u.get("dented", {}).keys().filter(func(e): return not u.broken.has(e)),
		"weight": Body.weight(db, u), "move": C.stat(db, u, "move", s), "temp": u.temp, "focus": u.focus,
		"focus_max": Body.focus_max(db, u), "facing": u.facing, "partless": C.partless(db, u),
		"immune": db.races[u.race].get("immune", []), "binds": Binds.parts(s, db, u), "evade": Binds.evade(s, db, u),
		"guard": ["head", "arm", "leg"].filter(func(p): return Binds.guarded(db, u, p)),
		"no_parts": db.races[u.race].get("no_parts", []), "bind_need": db.races[u.race].get("bind_need", {}),
		"bind_break": int(db.races[u.race].get("bind_break", 0))}
