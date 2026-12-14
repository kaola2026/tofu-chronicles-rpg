## 战斗记录:击杀参与(经验用)、蛋的掉落/拾取。全部写在战斗状态 s 上,确定性。
## s.actor = 当前行动单位 id(Rules.apply 设置);s.contrib[目标][行动者] = 伤害;s.kills = [{id,tpl,team,by}]。
extends RefCounted

const Board = preload("res://core/board.gd")

static func _unit(s: Dictionary, id: String):
	for v in s.units:
		if v.id == id:
			return v
	return null

static func damage(s: Dictionary, u: Dictionary, dmg: int) -> void:
	var a: String = s.get("actor", "")
	if dmg <= 0 or a == "" or a == u.id:
		return
	var src = _unit(s, a)
	if src == null or src.team == u.team:
		return
	if not s.has("contrib"):
		s.contrib = {}
	var c: Dictionary = s.contrib.get(u.id, {})
	c[a] = int(c.get(a, 0)) + dmg
	s.contrib[u.id] = c

static func death(s: Dictionary, db: Dictionary, u: Dictionary) -> void:
	if not s.has("kills"):
		s.kills = []
	s.kills.append({"id": u.id, "tpl": u.get("tpl", ""), "team": u.team,
		"xp": int(db.units.get(u.get("tpl", ""), {}).get("xp", 0)), "by": s.get("contrib", {}).get(u.id, {}).keys()})
	if u.get("egg") != null:
		_drop_egg(s, [], u, "death")

## 持蛋者被撞墙(此时已进入破绽):按 run.egg.on_slam 掉落(落在原地,我方踩上拾取)或破碎。
static func slam_egg(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> void:
	if u.get("egg") == null:
		return
	if db.run.egg.on_slam == "break":
		ev.append({"t": "egg_break", "id": u.id})
		ev.append({"t": "text", "id": u.id, "s": "蛋碎了!"})
		u.egg = null
	else:
		_drop_egg(s, ev, u, "slam")

static func _drop_egg(s: Dictionary, ev: Array, u: Dictionary, why: String) -> void:
	if not s.has("ground_eggs"):
		s.ground_eggs = {}
	s.ground_eggs[u.pos] = u.egg
	u.egg = null
	ev.append({"t": "egg_drop", "id": u.id, "c": u.pos, "why": why})
	ev.append({"t": "text", "id": u.id, "s": "蛋掉了!"})

## 掷出的武器落在地上:s.ground_items[格] = [{id, owner}]。金属武器 = 避雷针(该格导电,站在上面的单位导电)。
static func drop_item(s: Dictionary, ev: Array, c: Vector2i, equip_id: String, owner_id: String) -> void:
	if not s.has("ground_items"):
		s.ground_items = {}
	var a: Array = s.ground_items.get(c, [])
	a.append({"id": equip_id, "owner": owner_id})
	s.ground_items[c] = a
	ev.append({"t": "tile", "c": c, "into": ""})

static func rod_at(s: Dictionary, db: Dictionary, c: Vector2i) -> bool:
	for it in s.get("ground_items", {}).get(c, []):
		var eq: Dictionary = db.equipment[it.id]
		if "conductive" in eq.get("tags", []) or eq.get("material", "") in ["iron", "copper"]:
			return true
	return false

## 主人走到/被推到武器所在格时拾回(只能拾回自己的)。
static func pick_item(s: Dictionary, ev: Array, u: Dictionary) -> void:
	var a: Array = s.get("ground_items", {}).get(u.pos, [])
	for it in a.duplicate():
		if it.owner == u.id:
			u.equip.append(it.id)
			a.erase(it)
			ev.append({"t": "text", "id": u.id, "s": "拾回武器"})
	if a.is_empty():
		s.get("ground_items", {}).erase(u.pos)

## 战斗结束:地上的武器还给主人(无论死活)。
static func return_items(s: Dictionary) -> void:
	for c in s.get("ground_items", {}):
		for it in s.ground_items[c]:
			var o = _unit(s, it.owner)
			if o != null:
				o.equip.append(it.id)
	s.ground_items = {}

## 我方单位走到/被推到落蛋的格子上自动拾取(已持蛋则不拾)。
static func pick_egg(s: Dictionary, ev: Array, u: Dictionary) -> void:
	if not s.has("ground_eggs") or not s.ground_eggs.has(u.pos) or u.team != "player" or u.get("egg") != null:
		return
	u.egg = s.ground_eggs[u.pos]
	s.ground_eggs.erase(u.pos)
	ev.append({"t": "text", "id": u.id, "s": "拾起蛋"})
