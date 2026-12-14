extends SceneTree

const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Climate = preload("res://rpg/climate.gd")
const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const Combat = preload("res://core/combat.gd")
const Aim = preload("res://core/aim.gd")
const Clock = preload("res://rpg/clock.gd")
const Runtime = preload("res://rpg/runtime.gd")
const Chapters = preload("res://rpg/chapters.gd")
const Controls = preload("res://rpg/controls.gd")
const Skills = preload("res://rpg/skills.gd")
const Zones = preload("res://rpg/zones.gd")
const Scenery = preload("res://rpg/scenery.gd")
const Loot = preload("res://rpg/loot.gd")
const Db = preload("res://core/db.gd")

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1

func _init() -> void:
	_foe_and_setups()
	_wet_wall_strip_loop()
	_enter_leave_and_gates()
	_no_strip_courtesy()
	_old_saves()
	_overworld_untouched()
	_starting_skills()
	print("RPG RIFTLOOP " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func _fresh() -> Dictionary:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	Climate.ensure(s)
	Scenery.ensure_field(s)
	Zones.ensure_field(s)
	return {"p": p, "s": s}

func _tick(s: Dictionary, p: Dictionary) -> Array:
	var ev: Array = []
	ev.append_array(Climate.tick(s))
	ev.append_array(Rules.end_round(s))
	Runtime.round_start(s)
	ev.append_array(Climate.soak(s))
	Clock.sync_after_round(s)
	Session.detect(s)
	Session.settle(s, p)
	return ev

func _strike(s: Dictionary, p: Dictionary, at: Vector2i, part: String = "", aim: String = "") -> Dictionary:
	var h: Dictionary = Rules.unit(s, "hero")
	h.ready_at = Clock.time_of(s)
	h.acted = false
	var a := {"type": "skill", "id": "hero", "skill": "strike", "target": at}
	if part != "":
		a.part = part
	if aim != "":
		a.aim = aim
	return Session.apply(s, p, a)

func _has_tell(s: Dictionary, u: Dictionary, word: String) -> bool:
	for mark in Climate.unit_tells(s, u):
		var m := str(mark)
		if m == word or (word in ["手残", "脚残", "头残"] and m.begins_with(word)):
			return true
	return false

func _has_text(ev: Array, uid: String, needle: String) -> bool:
	for e in ev:
		if e is Dictionary and e.get("t") == "text" and str(e.get("id", "")) == uid:
			if needle in str(e.get("s", "")):
				return true
	return false

func _tough(u: Dictionary, n: int = 40) -> void:
	u.max_hp = maxi(int(u.get("max_hp", 1)), n)
	u.hp = u.max_hp
	u.base_hp = u.max_hp

func _hold_foe(s: Dictionary, u: Dictionary) -> void:
	u.ready_at = Clock.time_of(s) + 10000
	u.acted = true
	u.moved = true

func _stand_by(s: Dictionary, u: Dictionary, target: Vector2i) -> void:
	if Board.dist(u.pos, target) == 1 and _free_beside(s, u, u.pos):
		u.facing = target - u.pos
		return
	for d in [Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN, Vector2i.RIGHT]:
		var n: Vector2i = target + d
		if _free_beside(s, u, n):
			u.pos = n
			u.facing = target - n
			return

func _free_beside(s: Dictionary, u: Dictionary, n: Vector2i) -> bool:
	if not Board.inside(s, n) or Board.solid(s, db(), n):
		return false
	if n == Zones.FOE_WALL:
		return false
	var there = Board.unit_at(s, n)
	return there == null or there == u

func db() -> Dictionary:
	return Db.get_data()

func _enter_rift(pack: Dictionary) -> Dictionary:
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
	var trip: Dictionary = Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(4, 9)]})
	return trip

func _foe(s: Dictionary) -> Dictionary:
	var u = Rules.unit(s, Zones.FOE_ID)
	if u != null:
		return u
	if s.get("atlas") is Dictionary:
		for parked in s.atlas.values():
			if not parked is Dictionary or not parked.get("units") is Array:
				continue
			for other in parked.units:
				if other is Dictionary and str(other.get("id", "")) == Zones.FOE_ID:
					return other
	return {}

func _foe_and_setups() -> void:
	var pack: Dictionary = _fresh()
	var trip: Dictionary = _enter_rift(pack)
	var s: Dictionary = pack.s
	check(trip.ok and Zones.current(s) == Zones.RIFT, "新档可以进入旧水房裂隙")
	var foe: Dictionary = _foe(s)
	var copper: Dictionary = Rules.unit(s.atlas.overworld, "world_foe_0") if s.atlas.has("overworld") else {}
	var shell: Dictionary = Rules.unit(s.atlas.overworld, "world_foe_1") if s.atlas.has("overworld") else {}
	check(foe != {} and foe.pos == Zones.FOE_AT and str(foe.id) == Zones.FOE_ID, "裂隙敌人仍在(9,8)，编号还是 rift_foe_0")
	check(Chapters.foe_chapter(foe) == 2, "裂隙敌人仍算第二章")
	check(Zones.FOE_PIECE in foe.equip and Combat.armor(db(), foe, "torso") > 0, "活着的裂隙敌人穿着真正的铜甲")
	check(str(db().equipment.copper_mail.get("material", "")) == "copper", "这件甲仍是导电铜甲")
	check("strike" in foe.skills and "guard_stance" in foe.skills, "技能仍简单：重击和格挡")
	check(not "entangle" in foe.skills and not "anchor" in foe.skills and not "patch_gear" in foe.skills, "没有树精缠绕或矮人补甲")
	if copper != {} and shell != {}:
		check(int(foe.hp) > int(copper.hp) and int(foe.hp) > int(shell.hp), "裂隙铜卫生命高于第一章哨兵")
	check(s.tiles[Zones.FOE_WET.y][Zones.FOE_WET.x].type == "puddle", "敌人西侧有可用水洼")
	check(Board.dist(Zones.FOE_AT, Zones.FOE_WET) == 1, "水洼就在身旁")
	check(Board.solid(s, db(), Zones.FOE_WALL) and Board.dist(Zones.FOE_AT, Zones.FOE_WALL) == 1, "东侧有可撞的墙")
	check(s.tiles[2][3].type == "puddle" and s.tiles[2][4].type == "puddle" and s.tiles[2][5].type == "puddle", "北侧原有水洼还在")
	check(s.tiles[5][7].type == "wall" and s.tiles[5][8].type == "wall", "中部原有土墙还在")
	check(not Board.solid(s, db(), Vector2i(6, 4)) and not Board.solid(s, db(), Vector2i(2, 6)), "落点和离开门没有被堵住")
	check(not "fire" in Board.tile_tags(s, db(), Vector2i(6, 4)), "落点上没有火")
	check(not "fire" in Board.tile_tags(s, db(), Vector2i(7, 4)) and not "fire" in Board.tile_tags(s, db(), Vector2i(7, 8)) and not "fire" in Board.tile_tags(s, db(), Vector2i(8, 8)), "从落点走向敌人的路上没有火")
	check(db().units.slime.equip.is_empty(), "共用的史莱姆模板仍不穿甲")

func _wet_wall_strip_loop() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	check(_enter_rift(pack).ok, "走拆甲循环前能进裂隙")
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _foe(s)
	check("strike" in h.skills and h.skills.size() == 1, "打裂隙铜卫时开局仍只有重击")
	s.continuity.phase = "explore"
	s.continuity.engaged.clear()
	foe.pos = Zones.FOE_WET
	foe.facing = Vector2i.RIGHT
	foe.broken = {}
	foe.dented = {}
	foe.st.erase("exposed")
	_tough(foe)
	_hold_foe(s, foe)
	h.pos = Vector2i(8, 7)
	h.facing = Vector2i.DOWN
	Climate.ensure(s)
	_tick(s, p)
	check(Combat.has(s, foe, "wet") or (foe.get("gear_wet") is Dictionary and bool(foe.gear_wet.get("copper_mail", false))), "铜甲站在身旁水洼上会被打湿")
	check(Combat.armor(db(), foe, "torso") > 0, "开口前铜甲仍在挡")
	Session.detect(s)
	Session.settle(s, p)
	var first: Dictionary = _strike(s, p, foe.pos)
	check(first.ok, "只用重击就能打湿铜甲")
	check(foe.get("dented", {}).has("copper_mail") or _has_tell(s, foe, "松") or Combat.has(s, foe, "exposed"), "潮湿后这一击能把铜甲打松或露出破绽")
	check(not foe.get("broken", {}).has("copper_mail"), "第一记空重击不会自动剥甲")
	check(not _has_tell(s, foe, "裸"), "还没剥掉时不标「裸」")
	# 若潮击还没开口，从西侧把人推进东墙。
	if not Combat.has(s, foe, "exposed"):
		foe.pos = Zones.FOE_AT
		h.pos = Zones.FOE_WET
		h.facing = Vector2i.RIGHT
		_hold_foe(s, foe)
		first = _strike(s, p, foe.pos)
	check(Combat.has(s, foe, "exposed") or foe.get("dented", {}).has("copper_mail"), "水洼或撞墙后能开口或打松")
	if Combat.has(s, foe, "exposed"):
		check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "破绽走进原瞄准入口")
	_stand_by(s, h, foe.pos)
	h.facing = foe.pos - h.pos
	var second: Dictionary = _strike(s, p, foe.pos, "torso", "outer")
	if not (second.ok and foe.get("broken", {}).has("copper_mail")) and Combat.has(s, foe, "exposed"):
		_stand_by(s, h, foe.pos)
		second = _strike(s, p, foe.pos, "torso", "outer")
	check(second.ok and foe.get("broken", {}).has("copper_mail"), "瞄准追击可以把铜甲剥掉")
	check(_has_text(second.ev, str(foe.id), "甲脱落了"), "甲脱落时场上有短报「甲脱落了」")
	check("torso" in Combat.bare_parts(db(), foe) and _has_tell(s, foe, "裸"), "甲落后躯干裸露并标「裸」")
	check(Combat.armor(db(), foe, "torso") == 0, "裸露躯干失去这件铜甲的防护")
	check(int(foe.hp) > 0, "剥甲本身不会直接打死裂隙铜卫")
	check(not Combat.crippled(s, foe, "arm") and not Combat.crippled(s, foe, "head"), "剥甲这一击不会同时致残")
	foe.st.erase("exposed")
	check(Aim.should_aim(s, db(), h, db().skills.strike, foe), "裸露部位可进原处决瞄准")
	check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "甲落后下一次重击仍走进瞄准")
	check(h.skills == ["strike"], "走完循环后仍没有新技能")

func _enter_leave_and_gates() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	Chapters.open(s, 2)
	check(Zones.gate_at(s, Vector2i(4, 9)) != null, "入口仍只在(4,9)")
	check(Vector2i(4, 9) in Zones.gate_cells(s) and not Vector2i(4, 10) in Zones.gate_cells(s), "地上仍只把(4,9)标成裂隙")
	check(_enter_rift(pack).ok and Zones.current(s) == Zones.RIFT and Rules.unit(s, "hero").pos == Vector2i(6, 4), "进入仍是(4,9)落到(6,4)")
	check(s.w == 12 and s.h == 10, "裂隙尺寸仍是 12×10")
	check(Session.rest_cells(s).is_empty(), "裂隙内没有营地")
	var h: Dictionary = Rules.unit(s, "hero")
	h.pos = Vector2i(2, 5)
	h.acted = false
	h.spent_move = 0
	h.moved = false
	h.ready_at = Clock.time_of(s)
	s.continuity.phase = "explore"
	s.continuity.engaged.clear()
	var left: Dictionary = Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(2, 6)]})
	check(left.ok and Zones.current(s) == Zones.OVERWORLD and h.pos == Vector2i(4, 10), "离开仍是(2,6)落到(4,10)")
	check(s.atlas.has(Zones.RIFT) and _foe(s) != {} and int(_foe(s).hp) > 0, "离开后裂隙敌人停在裂隙里，不跟到地上")
	# 地上掉落不会进裂隙。
	if s.get("loot") is Array:
		s.loot.append({"kind": "leather", "c": Vector2i(3, 3)})
	else:
		s.loot = [{"kind": "leather", "c": Vector2i(3, 3)}]
	h.acted = false
	h.spent_move = 0
	h.moved = false
	h.ready_at = Clock.time_of(s)
	h.pos = Vector2i(4, 10)
	var again: Dictionary = Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(4, 9)]})
	check(again.ok and Zones.current(s) == Zones.RIFT, "可以再进同一裂隙")
	var rift_loot: Array = s.get("loot", [])
	check(not rift_loot.any(func(it): return it is Dictionary and str(it.get("kind", "")) == "leather"), "地上没捡的掉落不会跟进裂隙")
	h.pos = Vector2i(2, 5)
	h.acted = false
	h.spent_move = 0
	h.moved = false
	s.continuity.phase = "explore"
	s.continuity.engaged.clear()
	Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(2, 6)]})
	check(Zones.current(s) == Zones.OVERWORLD and s.get("loot", []).any(func(it): return it is Dictionary and str(it.get("kind", "")) == "leather"), "再出来时地上掉落还在地上")

func _no_strip_courtesy() -> void:
	var pack: Dictionary = _fresh()
	_enter_rift(pack)
	var s: Dictionary = pack.s
	var foe: Dictionary = _foe(s)
	foe.hp = 0
	foe.broken = {"copper_mail": true}
	var ev: Array = [{"t": "shatter", "id": foe.id, "bare": ["torso"]}, {"t": "death", "id": foe.id}]
	s.over = "win"
	Chapters.hold_first_strip(s, ev)
	check(int(foe.hp) <= 0, "第一次剥甲优待不会把已死的裂隙铜卫救活")
	check(ev.any(func(e): return e is Dictionary and str(e.get("t", "")) == "death" and str(e.get("id", "")) == foe.id), "也不会抹掉裂隙铜卫的死亡")
	check(str(s.get("over", "")) == "win", "也不会清掉这一次击倒")

func _old_saves() -> void:
	var pack: Dictionary = _fresh()
	check(_enter_rift(pack).ok, "准备旧档前能进裂隙")
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var foe: Dictionary = _foe(s)
	var keep_hp := 11
	# 模拟旧裂隙：敌人还是无甲史莱姆，身旁仍是地板。
	foe.tpl = "slime"
	foe.race = "slime"
	foe.name = "史莱姆"
	foe.equip = []
	foe.skills = ["strike"]
	foe.hp = keep_hp
	foe.max_hp = 16
	s.tiles[Zones.FOE_WET.y][Zones.FOE_WET.x] = {"type": "floor", "st": {}, "heat": 0, "damp": 0}
	s.tiles[Zones.FOE_WALL.y][Zones.FOE_WALL.x] = {"type": "floor", "st": {}, "heat": 0, "damp": 0}
	p.continuum = Session.encode(s)
	var loaded: Dictionary = Session.decode(p.continuum)
	check(loaded.tiles[Zones.FOE_WET.y][Zones.FOE_WET.x].type == "floor", "读档本身不改格子")
	var raw_foe = Rules.unit(loaded, Zones.FOE_ID)
	check(raw_foe != null and raw_foe.equip.is_empty() and int(raw_foe.hp) == keep_hp, "读档时仍是原来那只无甲史莱姆")
	Session.sync_build(loaded, p)
	check(Session.valid(loaded), "补地形和换甲后旧裂隙档仍有效")
	var live: Dictionary = Rules.unit(loaded, Zones.FOE_ID)
	check(live != null and str(live.id) == Zones.FOE_ID and int(live.hp) == keep_hp, "就地换甲时保留当前生命和编号")
	check(Zones.FOE_PIECE in live.equip and live.equip.size() == 1, "无甲裂隙史莱姆会就地穿上铜甲")
	check(str(live.get("tpl", "")) == "copper_sentry" and str(live.get("race", "")) == "human", "无甲史莱姆就地换成有部位的铜卫，不是另刷一只")
	check("guard_stance" in live.skills and "strike" in live.skills, "就地换甲后仍是简单的重击和格挡")
	check(loaded.tiles[Zones.FOE_WET.y][Zones.FOE_WET.x].type == "puddle", "旧裂隙会补上身侧水洼")
	check(loaded.tiles[Zones.FOE_WALL.y][Zones.FOE_WALL.x].type == "wall", "旧裂隙会补上身侧撞墙点")
	# 已有护甲的不改；已改过的格子不覆盖；站人的墙位不补墙。
	var busy: Dictionary = _fresh()
	check(_enter_rift(busy).ok, "准备占用格前能进裂隙")
	var bs: Dictionary = busy.s
	var armored: Dictionary = _foe(bs)
	armored.equip = ["copper_mail", "helm"]
	armored.name = "已有铜甲"
	var parked_hp := int(armored.hp)
	bs.tiles[Zones.FOE_WET.y][Zones.FOE_WET.x].type = "dirt"
	var hero: Dictionary = Rules.unit(bs, "hero")
	var wall_spot := Zones.FOE_WALL
	hero.pos = wall_spot
	bs.tiles[wall_spot.y][wall_spot.x] = {"type": "floor", "st": {}, "heat": 0, "damp": 0}
	Zones.ensure_field(bs)
	check(armored.equip == ["copper_mail", "helm"] and armored.name == "已有铜甲" and int(armored.hp) == parked_hp, "已经穿着护甲的裂隙敌人不会被改套")
	check(bs.tiles[Zones.FOE_WET.y][Zones.FOE_WET.x].type == "dirt", "已经改过的格子不会被覆盖")
	check(bs.tiles[wall_spot.y][wall_spot.x].type != "wall", "有人站着时不把格子改成墙")
	# 没有或已清掉的裂隙敌人不重刷。
	var missing := Growth.fresh()
	var ms: Dictionary = Session.decode(missing.continuum)
	Chapters.open(ms, 2)
	Session.sync_build(ms, missing)
	Rules.unit(ms, "hero").pos = Vector2i(4, 10)
	Session.apply(ms, missing, {"type": "move", "id": "hero", "path": [Vector2i(4, 9)]})
	ms.units = ms.units.filter(func(u): return str(u.get("id", "")) != Zones.FOE_ID)
	missing.continuum = Session.encode(ms)
	var again: Dictionary = Session.decode(missing.continuum)
	Session.sync_build(again, missing)
	check(Rules.unit(again, Zones.FOE_ID) == null, "没有裂隙敌人的旧档不会突然补出一个挡路敌人")
	var dead_pack: Dictionary = _fresh()
	_enter_rift(dead_pack)
	var ds: Dictionary = dead_pack.s
	var dead: Dictionary = _foe(ds)
	dead.hp = 0
	dead.equip = []
	Zones.ensure_field(ds)
	check(int(dead.hp) <= 0 and dead.equip.is_empty() and Rules.unit(ds, Zones.FOE_ID) != null, "已死的裂隙敌人不复活，也不另刷一只")
	var raw := FileAccess.get_file_as_string("res://tests/fixtures/v4_exact_profile.json")
	var old: Dictionary = JSON.parse_string(raw)
	check(Growth.validate(old) and old.schema == 4, "既有 schema4 夹具仍通过校验")

func _overworld_untouched() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	check(s.tiles[Scenery.COPPER_WET.y][Scenery.COPPER_WET.x].type == "puddle", "地上第一章水洼没有被这次改动")
	check(s.tiles[Scenery.HEARTH.y][Scenery.HEARTH.x].type == "wood", "地上第一章余火没有被这次改动")
	check(s.tiles[Scenery.TREE_HEARTH.y][Scenery.TREE_HEARTH.x].type == "wood", "地上第二章树精余火没有被这次改动")
	check(s.tiles[Scenery.DWARF_ICE.y][Scenery.DWARF_ICE.x].type == "ice", "地上第二章冰面没有被这次改动")
	check(Rules.unit(s, "world_foe_2") != null and Rules.unit(s, "world_foe_3") != null, "地上树精和矮人还在")
	var trip: Dictionary = _enter_rift(pack)
	check(trip.ok, "进裂隙后地上布置仍停在 atlas")
	var over: Dictionary = pack.s.atlas.overworld
	check(over.tiles[Scenery.COPPER_WET.y][Scenery.COPPER_WET.x].type == "puddle", "进裂隙不会改写地上第一章格子")
	check(over.tiles[Scenery.TREE_WALL.y][Scenery.TREE_WALL.x].type == "wall", "进裂隙不会改写地上第二章格子")
	check(Rules.unit(over, "world_foe_0") != null and Rules.unit(over, "world_foe_2") != null, "地上敌人仍停在地上")

func _starting_skills() -> void:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	var h: Dictionary = Rules.unit(s, "hero")
	check("strike" in h.skills and h.skills.size() == 1, "新档开局只有重击")
	check(Skills.actions(p) == ["strike"], "新档技能列表只有重击")
	check(p.marks.is_empty(), "新档不赠送导师技能")
	check(p.schema == 4, "schema 仍是 4")
	check(Chapters.current(s) == 0, "新档仍从序章开始")
	check(Chapters.blocked(s, Vector2i(4, 9)) != "", "序章时裂隙仍被软门挡住")
	Chapters.open(s, 1)
	check(Chapters.blocked(s, Vector2i(4, 9)) != "", "只开第一章仍不能进裂隙")
	Chapters.open(s, 2)
	check(Chapters.blocked(s, Vector2i(4, 9)) == "", "第二章打开后可以走到入口")
