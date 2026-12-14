extends SceneTree

const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Climate = preload("res://rpg/climate.gd")
const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const Combat = preload("res://core/combat.gd")
const Clock = preload("res://rpg/clock.gd")
const Runtime = preload("res://rpg/runtime.gd")
const Chapters = preload("res://rpg/chapters.gd")
const Controls = preload("res://rpg/controls.gd")
const Skills = preload("res://rpg/skills.gd")
const Scenery = preload("res://rpg/scenery.gd")
const Cloth = preload("res://rpg/cloth.gd")
const Loot = preload("res://rpg/loot.gd")
const Db = preload("res://core/db.gd")

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1

func _init() -> void:
	_shared_robe_untouched()
	_fresh_mage_wears_cover()
	_wet_open_aim_strip()
	_old_saves()
	_starting_and_other_boards()
	print("RPG ROBECOVER " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func db() -> Dictionary:
	return Db.get_data()

func _fresh() -> Dictionary:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	Climate.ensure(s)
	Scenery.ensure_field(s)
	Cloth.ensure(s)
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
	var there = Board.unit_at(s, n)
	return there == null or there == u

func _open(s: Dictionary, level: int) -> void:
	Chapters.open(s, level)
	s.continuity.phase = "explore"
	s.continuity.engaged.clear()

func _foe(s: Dictionary) -> Dictionary:
	var u = Rules.unit(s, Cloth.FOE_ID)
	return u if u is Dictionary else {}

func _shared_robe_untouched() -> void:
	var raw := FileAccess.get_file_as_string("res://data/equipment.json")
	var table: Dictionary = JSON.parse_string(raw)
	check(table.has("robe") and table.robe.get("cover", {"x": 1}).is_empty(), "共享 equipment.json 里的法袍仍是空覆盖")
	check(not table.has(Cloth.KIND), "共享装备表没有写入这件 RPG 布袍")
	Cloth.install()
	var eq: Dictionary = db().equipment.robe
	check(eq.get("cover", {"x": 1}).is_empty(), "登记布袍后，共享法袍的覆盖仍是空的")
	var cloth: Dictionary = db().equipment.get(Cloth.KIND, {})
	check(int(cloth.get("cover", {}).get("torso", 0)) > 0, "RPG 布袍有躯干覆盖")
	check(str(cloth.get("material", "")) == "cloth" and "wet_absorb" in cloth.get("tags", []), "RPG 布袍仍是吸水布料")
	check(db().units.mage.equip == ["robe"], "共用的火术士模板仍穿着共享法袍")

func _fresh_mage_wears_cover() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var foe: Dictionary = _foe(s)
	check(foe != {}, "新档仍有协作课火术士")
	if foe == {}:
		return
	check(foe.pos == Scenery.COOP_AT and str(foe.get("tpl", "")) == "mage", "协作课仍在(13,12)，仍是火术士模板")
	check(int(foe.hp) == 14 and "fireball" in foe.skills and "ward_vitals" in foe.skills, "生命和技能没有被这次改动削平或换掉")
	check(Cloth.KIND in foe.equip and not "robe" in foe.equip, "新档协作课穿着有覆盖的布袍，不再穿空覆盖法袍")
	check(int(db().equipment[Cloth.KIND].cover.torso) > 0, "这件布袍的覆盖能被核心战斗读到")
	check(Combat.armor(db(), foe, "torso") > 0, "核心把布袍算作挡在躯干上")
	check(s.tiles[13][12].type == "puddle" and s.tiles[12][12].type == "puddle", "协作课身旁原有水洼还在")

func _wet_open_aim_strip() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var foe: Dictionary = _foe(s)
	var h: Dictionary = Rules.unit(s, "hero")
	check("strike" in h.skills and h.skills.size() == 1, "走循环时开局仍只有重击")
	_open(s, 2)
	_park_others(s, foe)
	foe.broken = {}
	foe.dented = {}
	foe.st.erase("exposed")
	_tough(foe)
	_hold_foe(s, foe)
	foe.pos = Scenery.COOP_WET
	h.pos = Vector2i(13, 11)
	if Board.solid(s, db(), h.pos) or Board.unit_at(s, h.pos) != null:
		h.pos = Vector2i(12, 12)
	h.facing = foe.pos - h.pos
	Climate.ensure(s)
	_tick(s, p)
	Session.detect(s)
	Session.settle(s, p)
	check(Loot.items_at(s, foe.pos).is_empty() and Loot.items_at(s, h.pos).is_empty(), "还没剥掉时地上没有脱落的布袍")
	var first: Dictionary = _strike(s, p, foe.pos)
	check(first.ok, "只用重击就能打到站在水上的火术士")
	check(_has_text(first.ev, str(foe.id), "湿衣") or Combat.has(s, foe, "exposed") or foe.get("dented", {}).has(Cloth.KIND), "打湿后这一击能松衣或开口")
	check(not foe.get("broken", {}).has(Cloth.KIND), "空重击不会自动剥掉布袍")
	check(Controls.followup_aim(s, h, "strike", foe.pos).is_empty() or Combat.has(s, foe, "exposed"), "没开口时不会无故进瞄准，开口后可以进")
	if not Combat.has(s, foe, "exposed"):
		_hold_foe(s, foe)
		first = _strike(s, p, foe.pos)
	check(Combat.has(s, foe, "exposed"), "水洼能把罩身布袍打开到可瞄准")
	check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "破绽走进原瞄准入口")
	var blank: Dictionary = _strike(s, p, foe.pos)
	check(blank.ok and not foe.get("broken", {}).has(Cloth.KIND), "破绽窗口里空重击仍然不会自动剥袍")
	_stand_by(s, h, foe.pos)
	var follow: Dictionary = _strike(s, p, foe.pos, "torso", "outer")
	check(follow.ok and foe.get("broken", {}).has(Cloth.KIND), "瞄准可以把布袍剥掉")
	check(_has_text(follow.ev, str(foe.id), "甲脱落了") and _has_tell(s, foe, "裸"), "剥袍后有「甲脱落了」和「裸」")
	check(int(foe.hp) > 0, "剥袍不会直接打死练习火术士")
	var drop_at := Vector2i(-1, -1)
	for it in s.get("loot", []):
		if it is Dictionary and str(it.get("kind", "")) == Cloth.KIND:
			drop_at = it.c
			break
	check(drop_at.x >= 0, "剥下的布袍会掉成地上可捡的装备")
	check(str(foe.get("tpl", "")) == "mage" and int(foe.get("max_hp", 0)) >= 14, "剥袍后仍是原来那名火术士")
	_stand_by(s, h, foe.pos)
	var chase: Dictionary = _strike(s, p, foe.pos, "torso", "flesh")
	check(chase.ok, "剥袍后可以瞄准追打裸露躯干")
	check(not Combat.crippled(s, foe, "arm") and not Combat.crippled(s, foe, "leg") and not Combat.crippled(s, foe, "head"), "瞄准打裸躯干不会致残")
	check(not _has_tell(s, foe, "手残") and not _has_tell(s, foe, "脚残") and not _has_tell(s, foe, "头残"), "打裸躯干后没有残标")
	check(h.skills == ["strike"], "走完拆袍循环后仍没有新技能")

func _old_saves() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var foe: Dictionary = _foe(s)
	var keep_hp := 11
	var keep_pos: Vector2i = foe.pos
	foe.equip = ["robe"]
	foe.hp = keep_hp
	foe.max_hp = 14
	foe.tpl = "mage"
	foe.skills = ["fireball", "ward_vitals"]
	foe.name = "协作课"
	p.continuum = Session.encode(s)
	var loaded: Dictionary = Session.decode(p.continuum)
	var raw = Rules.unit(loaded, Cloth.FOE_ID)
	check(raw != null and "robe" in raw.equip and int(raw.hp) == keep_hp, "读档本身还是穿着空覆盖法袍的原单位")
	Session.sync_build(loaded, p)
	check(Session.valid(loaded), "就地换袍后旧湿地档仍有效")
	var live: Dictionary = Rules.unit(loaded, Cloth.FOE_ID)
	check(live != null and str(live.id) == Cloth.FOE_ID and int(live.hp) == keep_hp, "就地换袍时保留当前生命和编号")
	check(live.pos == keep_pos and str(live.get("tpl", "")) == "mage", "位置和模板不变")
	check(Cloth.KIND in live.equip and not "robe" in live.equip, "仍穿着空覆盖法袍的活着火术士会就地换上罩身布袍")
	check("fireball" in live.skills and "ward_vitals" in live.skills, "技能仍是火球和护住要害")
	# 已经穿着罩身布袍的不改套。
	var busy: Dictionary = _fresh()
	var bs: Dictionary = busy.s
	var armored: Dictionary = _foe(bs)
	armored.equip = [Cloth.KIND, "helm"]
	armored.name = "已有布袍"
	var parked_hp := int(armored.hp)
	Cloth.ensure(bs)
	check(armored.equip == [Cloth.KIND, "helm"] and armored.name == "已有布袍" and int(armored.hp) == parked_hp, "已经穿着罩身布袍的不会被改套")
	# 没有或已死的不重刷。
	var missing := Growth.fresh()
	var ms: Dictionary = Session.decode(missing.continuum)
	ms.units = ms.units.filter(func(u): return str(u.get("id", "")) != Cloth.FOE_ID)
	missing.continuum = Session.encode(ms)
	var again: Dictionary = Session.decode(missing.continuum)
	Session.sync_build(again, missing)
	check(Rules.unit(again, Cloth.FOE_ID) == null, "没有协作课敌人的旧档不会突然补出一个挡路敌人")
	var dead_pack: Dictionary = _fresh()
	var ds: Dictionary = dead_pack.s
	var dead: Dictionary = _foe(ds)
	dead.hp = 0
	dead.equip = ["robe"]
	Cloth.ensure(ds)
	check(int(dead.hp) <= 0 and "robe" in dead.equip and Rules.unit(ds, Cloth.FOE_ID) != null, "已死的火术士不复活，也不另刷一只或改套")
	var profile := FileAccess.get_file_as_string("res://tests/fixtures/v4_exact_profile.json")
	var old: Dictionary = JSON.parse_string(profile)
	check(Growth.validate(old) and old.schema == 4, "既有 schema4 夹具仍通过校验")

func _starting_and_other_boards() -> void:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	var h: Dictionary = Rules.unit(s, "hero")
	check("strike" in h.skills and h.skills.size() == 1, "新档开局只有重击")
	check(Skills.actions(p) == ["strike"], "新档技能列表只有重击")
	check(p.marks.is_empty(), "新档不赠送导师技能")
	check(p.schema == 4, "schema 仍是 4")
	check(s.tiles[Scenery.BLADE_WET.y][Scenery.BLADE_WET.x].type == "puddle", "刃之课水洼没有被这次改动")
	check(s.tiles[Scenery.COPPER_WET.y][Scenery.COPPER_WET.x].type == "puddle", "第一章水洼没有被这次改动")
	check(s.tiles[Scenery.DWARF_ICE.y][Scenery.DWARF_ICE.x].type == "ice", "矮人冰面没有被这次改动")
	var blade = Rules.unit(s, "world_foe_4")
	check(blade != null and "copper_mail" in blade.equip, "刃之课铜甲哨没有被这次改套")
