extends SceneTree

const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Climate = preload("res://rpg/climate.gd")
const Rules = preload("res://core/rules.gd")
const Clock = preload("res://rpg/clock.gd")
const Chapters = preload("res://rpg/chapters.gd")
const Zones = preload("res://rpg/zones.gd")
const Loot = preload("res://rpg/loot.gd")

const OVER_CELL := Vector2i(3, 3)
const RIFT_LEFT := Vector2i(3, 3)
const RIFT_PICK := Vector2i(7, 4)
const RIFT_RESCUE := Vector2i(5, 4)

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1

func _init() -> void:
	_sides_stay_apart()
	_picked_comes_home()
	_persist_and_old_saves()
	_rescue_keeps_rift_loot()
	_starting_schema()
	print("RPG RIFTLOOT " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func _fresh() -> Dictionary:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	Climate.ensure(s)
	Loot.ensure(s)
	return {"p": p, "s": s}

func _kinds(p: Dictionary) -> Array:
	var out: Array = []
	for it in p.get("inventory", []):
		if it is Dictionary:
			out.append(str(it.get("kind", "")))
	return out

func _has_kind(list, kind: String) -> bool:
	if not list is Array:
		return false
	for it in list:
		if it is Dictionary and str(it.get("kind", "")) == kind:
			return true
	return false

func _kind_cell(list, kind: String) -> Vector2i:
	if not list is Array:
		return Vector2i(-1, -1)
	for it in list:
		if it is Dictionary and str(it.get("kind", "")) == kind and it.get("c") is Vector2i:
			return it.c
	return Vector2i(-1, -1)

func _parked_loot(s: Dictionary, zone: String) -> Array:
	if not s.get("atlas") is Dictionary:
		return []
	var parked = s.atlas.get(zone, {})
	if not parked is Dictionary:
		return []
	Loot.ensure(parked)
	return parked.loot

func _enter(pack: Dictionary) -> Dictionary:
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	Chapters.open(s, 2)
	s.continuity.phase = "explore"
	s.continuity.engaged.clear()
	var h: Dictionary = Rules.unit(s, "hero")
	h.pos = Vector2i(4, 10)
	h.acted = false
	h.spent_move = 0
	h.moved = false
	h.ready_at = Clock.time_of(s)
	return Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(4, 9)]})

func _leave(pack: Dictionary) -> Dictionary:
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	s.continuity.phase = "explore"
	s.continuity.engaged.clear()
	var h: Dictionary = Rules.unit(s, "hero")
	h.pos = Vector2i(2, 5)
	h.acted = false
	h.spent_move = 0
	h.moved = false
	h.ready_at = Clock.time_of(s)
	return Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(2, 6)]})

func _plant(s: Dictionary, kind: String, at: Vector2i) -> void:
	Loot.ensure(s)
	s.loot.append({"c": at, "kind": kind})

func _sides_stay_apart() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	_plant(s, "leather", OVER_CELL)
	check(_enter(pack).ok and Zones.current(s) == Zones.RIFT, "可以从地上走进裂隙")
	check(not _has_kind(s.get("loot", []), "leather"), "地上没捡的掉落不会跟进裂隙")
	check(_has_kind(_parked_loot(s, Zones.OVERWORLD), "leather"), "没捡的地上掉落停在地上那一边")
	_plant(s, "copper_mail", RIFT_LEFT)
	check(_leave(pack).ok and Zones.current(s) == Zones.OVERWORLD, "可以从裂隙走回地上")
	check(_kind_cell(s.get("loot", []), "leather") == OVER_CELL, "回到地上时，地上没捡的东西还在原地")
	check(not _has_kind(s.get("loot", []), "copper_mail"), "回到地上时，地上不应出现裂隙里没捡的东西")
	check(_kind_cell(_parked_loot(s, Zones.RIFT), "copper_mail") == RIFT_LEFT, "没捡的裂隙掉落仍留在裂隙里")
	check(_enter(pack).ok and Zones.current(s) == Zones.RIFT, "可以再进同一裂隙")
	check(_kind_cell(s.get("loot", []), "copper_mail") == RIFT_LEFT, "再进裂隙时，没捡的东西还在原格")
	check(not _has_kind(s.get("loot", []), "leather"), "再进裂隙时，地上没捡的东西不会出现在裂隙地上")

func _picked_comes_home() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	_plant(s, "leather", OVER_CELL)
	var start_helm := _kinds(p).count("helm")
	var start_mail := _kinds(p).count("copper_mail")
	check(_enter(pack).ok, "准备拾取前能进裂隙")
	_plant(s, "copper_mail", RIFT_LEFT)
	_plant(s, "helm", RIFT_PICK)
	var grabbed: Dictionary = Session.apply(s, p, {"type": "loot", "id": "hero", "target": RIFT_PICK})
	check(grabbed.ok, "站在邻格可以拾起裂隙里的头盔")
	check(_kinds(p).count("helm") == start_helm + 1, "拾到的头盔进了背包")
	check(not _has_kind(s.get("loot", []), "helm"), "拾走后裂隙地上不再留这顶头盔")
	check(_kind_cell(s.get("loot", []), "copper_mail") == RIFT_LEFT, "没拾的铜甲仍在裂隙地上")
	check(_leave(pack).ok and Zones.current(s) == Zones.OVERWORLD, "拾过之后可以走回地上")
	check(_kinds(p).count("helm") == start_helm + 1, "已捡进背包的头盔被带回大地图")
	check(_kinds(p).count("copper_mail") == start_mail, "没捡的铜甲不会凭空进背包")
	check(_kind_cell(s.get("loot", []), "leather") == OVER_CELL, "地上原来没捡的皮甲还在")
	check(not _has_kind(s.get("loot", []), "helm") and not _has_kind(s.get("loot", []), "copper_mail"), "大地图地上没有裂隙里那件没捡的，也没有已捡走的")
	check(_kind_cell(_parked_loot(s, Zones.RIFT), "copper_mail") == RIFT_LEFT, "没捡的铜甲仍停在裂隙那一边")
	check(not _has_kind(_parked_loot(s, Zones.RIFT), "helm"), "已捡走的头盔不会再留在裂隙地上")
	check(_enter(pack).ok, "带着背包再进裂隙")
	check(_kinds(p).count("helm") == start_helm + 1, "再进裂隙也不会弄丢已捡的头盔")
	check(_kind_cell(s.get("loot", []), "copper_mail") == RIFT_LEFT, "再进时没捡的铜甲还在")
	check(not _has_kind(s.get("loot", []), "helm"), "再进时已捡的头盔不会重新掉在裂隙地上")

func _persist_and_old_saves() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	_plant(s, "leather", OVER_CELL)
	check(_enter(pack).ok, "存档前能进裂隙")
	_plant(s, "copper_mail", RIFT_LEFT)
	_plant(s, "helm", RIFT_PICK)
	check(Session.apply(s, p, {"type": "loot", "id": "hero", "target": RIFT_PICK}).ok, "存档前能拾起头盔")
	check(_leave(pack).ok, "存档前能回到地上")
	p.continuum = Session.encode(s)
	p.active = -1
	check(Growth.validate(p) and p.schema == 4, "分边保存后档案仍是 schema 4 且有效")
	var loaded: Dictionary = Session.decode(p.continuum)
	Session.sync_build(loaded, p)
	check(Session.valid(loaded), "读档后战场仍有效")
	check(Zones.current(loaded) == Zones.OVERWORLD, "读档时人还在地上")
	check(_kind_cell(loaded.get("loot", []), "leather") == OVER_CELL, "读档后地上没捡的皮甲还在原地")
	check(not _has_kind(loaded.get("loot", []), "copper_mail") and not _has_kind(loaded.get("loot", []), "helm"), "读档后地上不会冒出裂隙里的掉落")
	check(_kind_cell(_parked_loot(loaded, Zones.RIFT), "copper_mail") == RIFT_LEFT, "读档后没捡的裂隙掉落仍在裂隙那一边")
	check("helm" in _kinds(p), "读档后已捡的头盔还在背包")
	# 旧档：停着的裂隙口袋没有 loot 字段。
	var legacy: Dictionary = Session.decode(p.continuum)
	if legacy.get("atlas") is Dictionary and legacy.atlas.get(Zones.RIFT) is Dictionary:
		legacy.atlas[Zones.RIFT].erase("loot")
	check(Session.valid(legacy), "裂隙口袋没有 loot 字段的旧档仍有效")
	Session.sync_build(legacy, p)
	check(not _has_kind(legacy.get("loot", []), "copper_mail"), "旧档不会把裂隙掉落补到地上")
	check(_kind_cell(legacy.get("loot", []), "leather") == OVER_CELL, "旧档仍保留地上那件没捡的皮甲")
	var rift_side: Array = _parked_loot(legacy, Zones.RIFT)
	check(rift_side.is_empty() or not _has_kind(rift_side, "leather"), "旧档缺字段时不会凭空在裂隙里长出地上的皮甲")

func _rescue_keeps_rift_loot() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	_plant(s, "leather", OVER_CELL)
	check(_enter(pack).ok, "救援前能进裂隙")
	_plant(s, "chitin", RIFT_RESCUE)
	var trip: Dictionary = Zones.return_overworld(s, Session.HOME)
	check(trip.ok and Zones.current(s) == Zones.OVERWORLD, "可以从裂隙救援回到地上")
	check(_kind_cell(s.get("loot", []), "leather") == OVER_CELL, "救援回地上时，地上没捡的皮甲还在")
	check(not _has_kind(s.get("loot", []), "chitin"), "救援回地上时，地上不应出现裂隙里没捡的甲壳")
	check(_kind_cell(_parked_loot(s, Zones.RIFT), "chitin") == RIFT_RESCUE, "救援也不会弄丢裂隙里没捡的甲壳")
	check(_enter(pack).ok, "救援之后还能再进裂隙")
	check(_kind_cell(s.get("loot", []), "chitin") == RIFT_RESCUE, "再进时那件甲壳还在裂隙原格")

func _starting_schema() -> void:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	check(p.schema == 4, "schema 仍是 4")
	check(not s.has("loot") or s.loot.is_empty(), "新档开局地上没有脱落装备")
	check(Session.valid(s) and Growth.validate(p), "新档仍有效")
