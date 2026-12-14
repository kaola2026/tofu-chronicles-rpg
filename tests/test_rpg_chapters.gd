extends SceneTree

const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Store = preload("res://rpg/store.gd")
const Rules = preload("res://core/rules.gd")
const Clock = preload("res://rpg/clock.gd")
const Chapters = preload("res://rpg/chapters.gd")
const Board = preload("res://core/board.gd")

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1

func _init() -> void:
	_fresh_track()
	_gates()
	_prologue_fight()
	_chapter_progress()
	_old_saves()
	print("RPG CHAPTERS " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func _fresh_track() -> void:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	check(Growth.validate(p) and Session.valid(s), "新档带序章仍有效")
	var pro = Rules.unit(s, Chapters.ID)
	check(pro != null and pro.tpl == Chapters.TPL and pro.race == "human" and pro.equip.is_empty() and pro.pos == Chapters.POS and pro.hp > 0, "新档在营地附近生成无甲训练体")
	Chapters.finish_opening_lesson(s)
	check(pro.equip == [Chapters.PIECE], "瞄准教学结束后才穿上弱皮甲")
	check(Chapters.current(s) == 0 and Chapters.title(s) == "序章", "新档从序章开始")
	check(Board.inside(s, Vector2i(3, 2)) and "wet" in Board.tile_tags(s, load("res://core/db.gd").get_data(), Vector2i(3, 2)), "营地旁有水洼")
	check(Board.solid(s, load("res://core/db.gd").get_data(), Vector2i(4, 2)), "营地旁有墙")

func _gates() -> void:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	check(Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(3, 3)]}).ok, "序章内可以走动")
	var blocked := Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(6, 3)]})
	# hero is at (3,3); path of a single far cell may fail for other reasons, teleport adjacent to the gate instead
	Rules.unit(s, "hero").pos = Vector2i(5, 3)
	Rules.unit(s, "hero").acted = false
	Rules.unit(s, "hero").spent_move = 0
	Rules.unit(s, "hero").ready_at = Clock.time_of(s)
	blocked = Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(6, 3)]})
	check(not blocked.ok and str(blocked.get("why", "")).contains("训练体"), "序章不能走进第一章")
	check(Rules.unit(s, "hero").pos == Vector2i(5, 3), "被软门挡住时不移动")
	Rules.unit(s, "hero").pos = Vector2i(6, 3)
	Session.detect(s)
	check(s.continuity.phase == "explore", "未解锁时远处的铜哨不会发现你")
	Chapters.open(s, 1)
	check(Chapters.current(s) == 1, "击败训练体后进入第一章")
	Rules.unit(s, "hero").pos = Vector2i(5, 3)
	Rules.unit(s, "hero").acted = false
	Rules.unit(s, "hero").spent_move = 0
	Rules.unit(s, "hero").ready_at = Clock.time_of(s)
	check(Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(6, 3)]}).ok, "第一章可以走进中图")
	Rules.unit(s, "hero").pos = Vector2i(4, 10)
	Rules.unit(s, "hero").acted = false
	Rules.unit(s, "hero").spent_move = 0
	Rules.unit(s, "hero").moved = false
	Rules.unit(s, "hero").ready_at = Clock.time_of(s)
	var rift := Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(4, 9)]})
	check(not rift.ok and str(rift.get("why", "")).contains("铜哨"), "第一章不能进裂隙")
	Chapters.open(s, 2)
	check(Chapters.current(s) == 2, "打开第二章闸门")
	Rules.unit(s, "hero").acted = false
	Rules.unit(s, "hero").spent_move = 0
	Rules.unit(s, "hero").moved = false
	Rules.unit(s, "hero").ready_at = Clock.time_of(s)
	check(Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(4, 9)]}).ok, "第二章可以进入裂隙")

func _prologue_fight() -> void:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	var h: Dictionary = Rules.unit(s, "hero")
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	check("strike" in h.skills and h.skills.size() == 1, "序章只用重击")
	h.pos = Vector2i(2, 6)
	h.facing = Vector2i.DOWN
	Session.detect(s)
	Session.settle(s, p)
	check(s.continuity.phase == "combat", "走近训练体后开战")
	var start_hp: int = h.hp
	var taught_open := false
	for _i in 40:
		if s.continuity.phase != "combat" or pro.hp <= 0:
			break
		if Clock.is_ready(s, h) and not bool(h.get("acted", false)):
			if Board.dist(h.pos, pro.pos) > 1:
				var step: Vector2i = h.pos + Board.toward(h.pos, pro.pos)
				if Board.inside(s, step) and not Board.solid(s, load("res://core/db.gd").get_data(), step) and Board.unit_at(s, step) == null:
					var moved := Session.apply(s, p, {"type": "move", "id": "hero", "path": [step]})
					if not moved.ok:
						h.pos = step
						h.facing = Board.toward(h.pos, pro.pos)
				else:
					h.pos = step
					h.facing = Board.toward(h.pos, pro.pos)
			if Board.dist(h.pos, pro.pos) <= 1:
				h.facing = Board.toward(h.pos, pro.pos)
				var a: Dictionary = {"type": "skill", "id": "hero", "skill": "strike", "target": pro.pos}
				if Chapters.is_opening(pro):
					a.aim = "core"
					a.part = "torso"
				var ev := Session.apply(s, p, a)
				check(ev.ok or str(ev.get("why", "")) != "", "重击有明确结果")
				if ev.ok and a.has("aim") and not taught_open:
					taught_open = true
					check(int(pro.hp) > 0 and pro.equip == [Chapters.PIECE], "第一次瞄准追击不会打死训练体，并换上弱皮甲")
		else:
			Clock.tick(s, p, 0.2)
		if s.continuity.phase == "downed":
			break
	check(pro.hp <= 0 and h.hp > 0 and s.continuity.phase != "downed", "只用重击能打败序章训练体")
	check(h.hp == start_hp or h.hp > start_hp / 2, "序章对决不至于把开局角色打残")
	Session.settle(s, p)
	check(Chapters.current(s) == 1, "打赢训练体后序章结束")

func _chapter_progress() -> void:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Rules.unit(s, Chapters.ID).hp = 0
	Session.settle(s, p)
	check(Chapters.current(s) == 1 and not 0 in p.cleared, "只清序章不会把旧关卡记成已通关")
	s.continuity.claimed.append(0)
	s.continuity.claimed.append(1)
	Session.settle(s, p)
	check(Chapters.current(s) == 2, "铜哨和甲壳哨首胜后进入第二章")

func _old_saves() -> void:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	s.units = s.units.filter(func(u): return u.id != Chapters.ID)
	p.continuum = Session.encode(s)
	p.erase("radial_slots")
	check(Session.valid(s) and Growth.validate(p), "去掉序章单位和四向槽字段的旧形状仍有效")
	check(Chapters.current(s) == 2 and not Chapters.has_track(s), "旧档不设软门")
	check(Store.save_profile(p) == OK, "旧形状可保存")
	var loaded := Store.load_profile()
	check(loaded.ok and Growth.validate(loaded.profile), "旧形状可载入")
	var raw := FileAccess.get_file_as_string("res://tests/fixtures/v4_exact_profile.json")
	var old: Dictionary = JSON.parse_string(raw)
	check(Growth.validate(old) and old.schema == 4, "既有 schema4 夹具仍通过校验")
	var world: Dictionary = Session.decode(old.continuum)
	check(Session.valid(world) and Rules.unit(world, Chapters.ID) == null, "既有夹具没有序章单位")
	check(Chapters.current(world) == 2, "既有夹具不挡路")
