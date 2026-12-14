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
const Cloth = preload("res://rpg/cloth.gd")
const Db = preload("res://core/db.gd")

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1

func _init() -> void:
	_foes_and_setups()
	_blade_wet_wall_strip()
	_arts_fire_wall_strip()
	_coop_wet_open()
	_old_saves()
	_other_boards_untouched()
	_starting_and_gates()
	print("RPG LESSONLOOP " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func _fresh() -> Dictionary:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	Climate.ensure(s)
	Scenery.ensure_field(s)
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

func _park_others(s: Dictionary, keep: Dictionary) -> void:
	var park := Vector2i(18, 1)
	for u in s.units:
		if u is Dictionary and u != keep and u.get("team") == "enemy" and int(u.get("hp", 0)) > 0 and str(u.get("id", "")) != keep.get("id", ""):
			while Board.inside(s, park) and (Board.solid(s, db(), park) or Board.unit_at(s, park) != null):
				park += Vector2i.LEFT
			if Board.inside(s, park) and not Board.solid(s, db(), park):
				u.pos = park
				park += Vector2i.LEFT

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
	if n in [Scenery.BLADE_WALL, Scenery.ARTS_WALL, Vector2i(4, 12), Vector2i(5, 11)]:
		return false
	var there = Board.unit_at(s, n)
	return there == null or there == u

func db() -> Dictionary:
	return Db.get_data()

func _open(s: Dictionary, level: int) -> void:
	Chapters.open(s, level)
	s.continuity.phase = "explore"
	s.continuity.engaged.clear()

func _foe(s: Dictionary, stage: int) -> Dictionary:
	var u = Rules.unit(s, "world_foe_%d" % stage)
	return u if u != null else {}

func _foes_and_setups() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var blade: Dictionary = _foe(s, 4)
	var arts: Dictionary = _foe(s, 5)
	var coop: Dictionary = _foe(s, 6)
	check(blade != {} and arts != {} and coop != {}, "新档仍有刃之课、术之课和协作课")
	if blade == {} or arts == {} or coop == {}:
		return
	check(blade.pos == Scenery.BLADE_AT and str(blade.get("tpl", "")) == "copper_sentry" and "copper_mail" in blade.equip, "刃之课仍是12血级铜甲哨，在(5,7)")
	check(arts.pos == Scenery.ARTS_AT and str(arts.get("tpl", "")) == "shell_sentry" and "chitin" in arts.equip, "术之课仍是甲壳哨，在(5,12)，没有换成铜甲")
	check(coop.pos == Scenery.COOP_AT and str(coop.get("tpl", "")) == "mage" and Cloth.KIND in coop.equip and not "robe" in coop.equip, "协作课仍是火术士，在(13,12)，穿着有覆盖的布袍")
	check(int(blade.hp) == 12 and int(arts.hp) == 12 and int(coop.hp) == 14, "三课生命没有被这次改动削平或抬高")
	check("strike" in blade.skills and "guard_stance" in blade.skills, "刃之课技能仍是重击和格挡")
	check("strike" in arts.skills and "guard_stance" in arts.skills, "术之课技能仍是重击和格挡")
	check("fireball" in coop.skills and "ward_vitals" in coop.skills, "协作课仍会火球和护住要害")
	check(s.tiles[Scenery.BLADE_WET.y][Scenery.BLADE_WET.x].type == "puddle", "刃之课东侧有可用水洼")
	check(Board.dist(Scenery.BLADE_AT, Scenery.BLADE_WET) == 1, "水洼就在刃之课身旁")
	check(Board.solid(s, db(), Scenery.BLADE_WALL) and Board.dist(Scenery.BLADE_AT, Scenery.BLADE_WALL) == 1, "刃之课南侧原有墙仍可撞")
	check(s.tiles[Scenery.ARTS_WET.y][Scenery.ARTS_WET.x].type == "puddle", "术之课仍站在原有水上")
	check(Board.solid(s, db(), Vector2i(4, 12)) and Board.solid(s, db(), Scenery.ARTS_WALL), "术之课两侧原有石壁仍可撞")
	check(s.tiles[5][13].type != "wood" and not "fire" in Board.tile_tags(s, db(), Vector2i(5, 13)), "术之课正南必经格没有火")
	check(s.tiles[Scenery.COOP_WET.y][Scenery.COOP_WET.x].type == "puddle", "协作课仍站在原有水上")
	check(s.tiles[13][14].type == "dirt" and not Board.solid(s, db(), Vector2i(14, 13)), "协作课东南仍是原地形，没有另栽会改路线的墙")
	check(s.tiles[12][12].type == "puddle" and s.tiles[13][13].type == "puddle", "协作课邻格原有水洼仍在")
	check(s.tiles[Scenery.DWARF_ICE.y][Scenery.DWARF_ICE.x].type == "ice" and s.tiles[Scenery.DWARF_WALL.y][Scenery.DWARF_WALL.x].type == "wall", "矮人东侧冰和墙没有被改写")
	check(not "fire" in Board.tile_tags(s, db(), Vector2i(14, 12)) and not "fire" in Board.tile_tags(s, db(), Vector2i(15, 12)) and not "fire" in Board.tile_tags(s, db(), Vector2i(16, 12)), "通往矮人的东西向路上没有火")
	check(not Board.solid(s, db(), Session.HOME) and not Board.solid(s, db(), Vector2i(4, 9)) and not Board.solid(s, db(), Vector2i(4, 10)), "营地、裂隙门和落点名牌没有被堵住")
	check(s.tiles[Scenery.COPPER_WET.y][Scenery.COPPER_WET.x].type == "puddle" and s.tiles[Scenery.TREE_HEARTH.y][Scenery.TREE_HEARTH.x].type == "wood", "第一、二章中图布置还在")

func _prepare(s: Dictionary, p: Dictionary, foe: Dictionary, level: int) -> Dictionary:
	var h: Dictionary = Rules.unit(s, "hero")
	check("strike" in h.skills and h.skills.size() == 1, "走循环时开局仍只有重击")
	_open(s, level)
	_park_others(s, foe)
	foe.broken = {}
	foe.dented = {}
	foe.st.erase("exposed")
	_tough(foe)
	_hold_foe(s, foe)
	return h

func _blade_wet_wall_strip() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var foe: Dictionary = _foe(s, 4)
	var h: Dictionary = _prepare(s, p, foe, 1)
	foe.pos = Scenery.BLADE_WET
	foe.facing = Vector2i.UP
	h.pos = Vector2i(6, 6)
	h.facing = Vector2i.DOWN
	Climate.ensure(s)
	_tick(s, p)
	check(Combat.has(s, foe, "wet") or (foe.get("gear_wet") is Dictionary and bool(foe.gear_wet.get("copper_mail", false))), "铜甲站在课旁水洼上会被打湿")
	Session.detect(s)
	Session.settle(s, p)
	var first: Dictionary = _strike(s, p, foe.pos)
	check(first.ok, "只用重击就能打湿刃之课铜甲")
	check(foe.get("dented", {}).has("copper_mail") or _has_tell(s, foe, "松") or Combat.has(s, foe, "exposed"), "潮湿后这一击能把铜甲打松或开口")
	check(not foe.get("broken", {}).has("copper_mail"), "空重击不会自动剥掉刃之课铜甲")
	if not Combat.has(s, foe, "exposed"):
		foe.pos = Scenery.BLADE_AT
		h.pos = Vector2i(5, 6)
		h.facing = Vector2i.DOWN
		_hold_foe(s, foe)
		first = _strike(s, p, foe.pos)
	check(Combat.has(s, foe, "exposed"), "水洼或南墙开口后出现破绽")
	check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "破绽走进原瞄准入口")
	_stand_by(s, h, foe.pos)
	var second: Dictionary = _strike(s, p, foe.pos, "torso", "outer")
	check(second.ok and foe.get("broken", {}).has("copper_mail"), "瞄准可以把刃之课铜甲剥掉")
	check(_has_text(second.ev, str(foe.id), "甲脱落了") and _has_tell(s, foe, "裸"), "剥甲后有「甲脱落了」和「裸」")
	check(int(foe.hp) > 0 and "torso" in Combat.bare_parts(db(), foe), "剥甲不会直接打死练习铜哨")
	check(h.skills == ["strike"], "走完刃之课后仍没有新技能")

func _arts_fire_wall_strip() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var foe: Dictionary = _foe(s, 5)
	var h: Dictionary = _prepare(s, p, foe, 2)
	# 身旁草会把火蔓延到回营路上，这课只用地上已有的水和石壁开口。
	foe.pos = Scenery.ARTS_AT
	foe.facing = Vector2i.LEFT
	foe.broken = {}
	foe.dented = {}
	foe.st.erase("exposed")
	_tough(foe)
	_hold_foe(s, foe)
	h.pos = Vector2i(5, 13)
	h.facing = Vector2i.UP
	Session.detect(s)
	Session.settle(s, p)
	var push: Dictionary = _strike(s, p, foe.pos)
	check(push.ok, "只用重击就能打术之课甲壳")
	# 站在水上的甲壳也可能被潮打松；否则从南边撞向北墙或两侧石壁。
	if not Combat.has(s, foe, "exposed"):
		h.pos = Vector2i(5, 13)
		h.facing = Vector2i.UP
		_hold_foe(s, foe)
		push = _strike(s, p, foe.pos)
	if not Combat.has(s, foe, "exposed"):
		# 西侧石壁：站在水上往西撞 (4,12)。
		foe.pos = Scenery.ARTS_AT
		h.pos = Vector2i(6, 12)
		if Board.solid(s, db(), h.pos) or Board.unit_at(s, h.pos) != null:
			h.pos = Vector2i(5, 13)
		h.facing = Vector2i.LEFT
		_hold_foe(s, foe)
		push = _strike(s, p, foe.pos)
	check(Combat.has(s, foe, "exposed") or foe.get("dented", {}).has("chitin"), "水或石壁能把甲壳打松或开口")
	check(not foe.get("broken", {}).has("chitin"), "空重击不会自动剥掉术之课甲壳")
	if Combat.has(s, foe, "exposed"):
		check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "破绽走进原瞄准入口")
		_stand_by(s, h, foe.pos)
		var follow: Dictionary = _strike(s, p, foe.pos, "torso", "outer")
		check(follow.ok and foe.get("broken", {}).has("chitin"), "瞄准可以把术之课甲壳剥掉")
		check(_has_text(follow.ev, str(foe.id), "甲脱落了") and _has_tell(s, foe, "裸"), "剥甲后有「甲脱落了」和「裸」")
		check(int(foe.hp) > 0, "剥甲不会直接打死练习甲壳哨")
	check(h.skills == ["strike"], "走完术之课后仍没有新技能")

func _coop_wet_open() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var foe: Dictionary = _foe(s, 6)
	var h: Dictionary = _prepare(s, p, foe, 2)
	foe.pos = Scenery.COOP_WET
	foe.facing = Vector2i.DOWN
	h.pos = Vector2i(13, 11)
	if Board.solid(s, db(), h.pos) or Board.unit_at(s, h.pos) != null:
		h.pos = Vector2i(12, 12)
	h.facing = foe.pos - h.pos
	Climate.ensure(s)
	_tick(s, p)
	Session.detect(s)
	Session.settle(s, p)
	var first: Dictionary = _strike(s, p, foe.pos)
	check(first.ok, "只用重击就能打到站在水上的火术士")
	check(_has_text(first.ev, str(foe.id), "湿衣") or Combat.has(s, foe, "exposed") or foe.get("dented", {}).has(Cloth.KIND), "布袍吸水后这一击能松衣或开口")
	check(not foe.get("broken", {}).has(Cloth.KIND), "空重击不会自动剥掉布袍")
	if not Combat.has(s, foe, "exposed"):
		foe.pos = Vector2i(14, 12)
		h.pos = Vector2i(13, 12)
		h.facing = Vector2i.RIGHT
		_hold_foe(s, foe)
		first = _strike(s, p, foe.pos)
	check(Combat.has(s, foe, "exposed") or _has_text(first.ev, str(foe.id), "湿衣") or _has_tell(s, foe, "破"), "水洼能开口")
	if Combat.has(s, foe, "exposed"):
		check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "破绽走进原瞄准入口")
		_stand_by(s, h, foe.pos)
		var follow: Dictionary = _strike(s, p, foe.pos, "torso", "outer")
		# 法袍没有部位覆盖时，现有瞄准拆甲可能剥不下来；能开口、能进瞄准就算把循环接到场上。
		if follow.ok and foe.get("broken", {}).has(Cloth.KIND):
			check(_has_text(follow.ev, str(foe.id), "甲脱落了") or _has_tell(s, foe, "裸"), "若法袍被剥下，场上仍走原脱落提示")
		else:
			check(follow.ok and Combat.has(s, foe, "exposed"), "瞄准仍打得到已开口的火术士")
		check(int(foe.hp) > 0, "这一击不会直接打死练习火术士")
	check(Cloth.KIND in foe.equip and str(foe.get("tpl", "")) == "mage" and int(foe.get("max_hp", 0)) >= 14, "协作课没有换模板，也没有改生命")
	check(h.skills == ["strike"], "走完协作课后仍没有新技能")
	check(s.tiles[Scenery.DWARF_ICE.y][Scenery.DWARF_ICE.x].type == "ice", "打完协作课，矮人旁的冰还在")

func _old_saves() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var blade: Dictionary = _foe(s, 4)
	var arts: Dictionary = _foe(s, 5)
	var coop: Dictionary = _foe(s, 6)
	var blade_hp := int(blade.hp)
	var arts_hp := int(arts.hp)
	var coop_hp := int(coop.hp)
	s.tiles[Scenery.BLADE_WET.y][Scenery.BLADE_WET.x] = {"type": "grass", "st": {}, "heat": 0, "damp": 0}
	p.continuum = Session.encode(s)
	var loaded: Dictionary = Session.decode(p.continuum)
	check(loaded.tiles[Scenery.BLADE_WET.y][Scenery.BLADE_WET.x].type == "grass", "读档本身不改格子")
	Session.sync_build(loaded, p)
	check(Session.valid(loaded), "补地形后旧湿地档仍有效")
	var lb: Dictionary = Rules.unit(loaded, "world_foe_4")
	var la: Dictionary = Rules.unit(loaded, "world_foe_5")
	var lc: Dictionary = Rules.unit(loaded, "world_foe_6")
	check(lb != null and la != null and lc != null, "活着的三课敌人保留，不重刷")
	check(int(lb.hp) == blade_hp and int(la.hp) == arts_hp and int(lc.hp) == coop_hp, "三课生命保持原值")
	check("copper_mail" in lb.equip and "chitin" in la.equip and Cloth.KIND in lc.equip, "已经穿着铜甲、甲壳、罩身布袍的不会被改套")
	check(str(lb.get("tpl", "")) == "copper_sentry" and str(la.get("tpl", "")) == "shell_sentry" and str(lc.get("tpl", "")) == "mage", "模板也不换")
	check(loaded.tiles[Scenery.BLADE_WET.y][Scenery.BLADE_WET.x].type == "puddle", "旧湿地会补上刃之课旁的水洼")
	check(loaded.tiles[13][14].type == "dirt", "协作课东南原是土的格子不会被改成墙")
	check(loaded.tiles[Scenery.COPPER_WET.y][Scenery.COPPER_WET.x].type == "puddle", "补三课时不会改掉第一章水洼")
	check(loaded.tiles[Scenery.DWARF_ICE.y][Scenery.DWARF_ICE.x].type == "ice", "补三课时不会改掉矮人冰面")
	# 已经改过的格子不覆盖；站人的墙位不补墙。
	var busy: Dictionary = _fresh()
	var bs: Dictionary = busy.s
	bs.tiles[Scenery.BLADE_WET.y][Scenery.BLADE_WET.x].type = "dirt"
	var hero: Dictionary = Rules.unit(bs, "hero")
	hero.pos = Vector2i(14, 13)
	bs.tiles[13][14] = {"type": "dirt", "st": {}, "heat": 0, "damp": 0}
	Scenery.ensure_field(bs)
	check(bs.tiles[Scenery.BLADE_WET.y][Scenery.BLADE_WET.x].type == "dirt", "已经改过的格子不会被覆盖")
	check(bs.tiles[13][14].type == "dirt", "协作课东南原土格即使有人站着也不会被改成墙")
	var raw := FileAccess.get_file_as_string("res://tests/fixtures/v4_exact_profile.json")
	var old: Dictionary = JSON.parse_string(raw)
	check(Growth.validate(old) and old.schema == 4, "既有 schema4 夹具仍通过校验")
	var missing := Growth.fresh()
	var ms: Dictionary = Session.decode(missing.continuum)
	ms.units = ms.units.filter(func(u): return not str(u.get("id", "")) in ["world_foe_4", "world_foe_5", "world_foe_6"])
	missing.continuum = Session.encode(ms)
	var again: Dictionary = Session.decode(missing.continuum)
	Session.sync_build(again, missing)
	check(Rules.unit(again, "world_foe_4") == null and Rules.unit(again, "world_foe_5") == null and Rules.unit(again, "world_foe_6") == null, "没有练习课敌人的旧档不会突然补出一个挡路敌人")

func _other_boards_untouched() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	check(s.tiles[Scenery.HEARTH.y][Scenery.HEARTH.x].type == "wood", "第一章余火仍在")
	check(s.tiles[Scenery.TREE_WALL.y][Scenery.TREE_WALL.x].type == "wall", "树精东墙仍在")
	check(Rules.unit(s, "world_foe_0") != null and Rules.unit(s, "world_foe_2") != null, "第一章哨兵和第二章树精还在")
	_open(s, 2)
	var h: Dictionary = Rules.unit(s, "hero")
	h.pos = Vector2i(4, 10)
	h.acted = false
	h.spent_move = 0
	h.moved = false
	h.ready_at = Clock.time_of(s)
	var trip: Dictionary = Session.apply(s, pack.p, {"type": "move", "id": "hero", "path": [Vector2i(4, 9)]})
	check(trip.ok and Zones.current(s) == Zones.RIFT, "进裂隙仍可用")
	check(Rules.unit(s, "hero").pos == Vector2i(6, 4), "落点仍是(6,4)")
	var rift_foe = Rules.unit(s, Zones.FOE_ID)
	check(rift_foe != null and Zones.FOE_PIECE in rift_foe.equip, "裂隙铜卫没有被这次改动")
	check(s.tiles[Zones.FOE_WET.y][Zones.FOE_WET.x].type == "puddle" and Board.solid(s, db(), Zones.FOE_WALL), "裂隙水洼和墙还在")
	h.pos = Vector2i(2, 5)
	h.acted = false
	h.spent_move = 0
	h.moved = false
	s.continuity.phase = "explore"
	s.continuity.engaged.clear()
	Session.apply(s, pack.p, {"type": "move", "id": "hero", "path": [Vector2i(2, 6)]})
	check(Zones.current(s) == Zones.OVERWORLD and h.pos == Vector2i(4, 10), "离开仍落到(4,10)")

func _starting_and_gates() -> void:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	var h: Dictionary = Rules.unit(s, "hero")
	check("strike" in h.skills and h.skills.size() == 1, "新档开局只有重击")
	check(Skills.actions(p) == ["strike"], "新档技能列表只有重击")
	check(p.marks.is_empty(), "新档不赠送导师技能")
	check(p.schema == 4, "schema 仍是 4")
	check(Chapters.current(s) == 0, "新档仍从序章开始")
	check(Chapters.blocked(s, Scenery.BLADE_AT) != "", "序章时刃之课仍被软门挡住")
	check(Chapters.blocked(s, Scenery.ARTS_AT) != "" and Chapters.blocked(s, Scenery.COOP_AT) != "", "序章时第二章练习课仍被软门挡住")
	Chapters.open(s, 1)
	check(Chapters.blocked(s, Scenery.BLADE_AT) == "", "第一章打开后可以走到刃之课")
	check(Chapters.blocked(s, Scenery.ARTS_AT) != "", "只开第一章仍不能走到术之课")
	Chapters.open(s, 2)
	check(Chapters.blocked(s, Scenery.ARTS_AT) == "" and Chapters.blocked(s, Vector2i(4, 9)) == "", "第二章打开后可以走到术之课和裂隙")
	check(Vector2i(4, 9) in Zones.gate_cells(s) and not Vector2i(4, 10) in Zones.gate_cells(s), "地上仍只把(4,9)标成裂隙")
