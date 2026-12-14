extends SceneTree

const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Climate = preload("res://rpg/climate.gd")
const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const Combat = preload("res://core/combat.gd")
const Clock = preload("res://rpg/clock.gd")
const Chapters = preload("res://rpg/chapters.gd")
const Controls = preload("res://rpg/controls.gd")
const Skills = preload("res://rpg/skills.gd")
const Scenery = preload("res://rpg/scenery.gd")
const Db = preload("res://core/db.gd")
const Store = preload("res://rpg/store.gd")
const Scene = preload("res://rpg/game.tscn")

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1

func _init() -> void:
	call_deferred("run")

func run() -> void:
	_field_omits_cripple_after_chase()
	_inspect_keeps_countdown()
	_other_tells_remain()
	_countdown_drops_everywhere()
	_starting_unchanged()
	await _ui_field_and_inspect()
	print("RPG TELLONCE " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func _fresh() -> Dictionary:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	Climate.ensure(s)
	Scenery.ensure_field(s)
	return {"p": p, "s": s}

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

func _has_cripple_word(marks: Array, word: String) -> bool:
	for mark in marks:
		var m := str(mark)
		if m == word or m.begins_with(word):
			return true
	return false

func _park_others(s: Dictionary, keep: Dictionary) -> void:
	var park := Vector2i(18, 1)
	for u in s.units:
		if u is Dictionary and u != keep and u.get("team") == "enemy" and int(u.get("hp", 0)) > 0 and str(u.get("id", "")) != keep.get("id", ""):
			while Board.inside(s, park) and (Board.solid(s, Db.get_data(), park) or Board.unit_at(s, park) != null):
				park += Vector2i.LEFT
			if Board.inside(s, park) and not Board.solid(s, Db.get_data(), park):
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

func _open_chapter1(s: Dictionary) -> void:
	Chapters.open(s, 1)
	s.continuity.phase = "explore"
	s.continuity.engaged.clear()

func _stand_by(s: Dictionary, u: Dictionary, target: Vector2i) -> void:
	if Board.dist(u.pos, target) == 1:
		u.facing = target - u.pos
		return
	for d in Board.DIRS:
		var n: Vector2i = target + d
		if Board.inside(s, n) and not Board.solid(s, Db.get_data(), n) and (Board.unit_at(s, n) == null or Board.unit_at(s, n) == u):
			u.pos = n
			u.facing = target - n
			return

func _strip_and_chase_arm() -> Dictionary:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = Rules.unit(s, "world_foe_1")
	_open_chapter1(s)
	_park_others(s, foe)
	foe.pos = Scenery.SHELL_AT
	foe.facing = Vector2i.LEFT
	foe.broken = {}
	foe.dented = {}
	foe.st.erase("exposed")
	_tough(foe)
	_hold_foe(s, foe)
	h.pos = Scenery.SHELL_WET
	h.facing = Vector2i.RIGHT
	Session.detect(s)
	Session.settle(s, p)
	_strike(s, p, foe.pos)
	if not Combat.has(s, foe, "exposed"):
		h.pos = foe.pos + Vector2i.LEFT
		h.facing = Vector2i.RIGHT
		_strike(s, p, foe.pos)
	_stand_by(s, h, foe.pos)
	var follow: Dictionary = _strike(s, p, foe.pos, "torso", "outer")
	check(follow.ok and foe.get("broken", {}).has("chitin"), "瞄准可以把甲壳剥掉，才能追打裸露手臂")
	check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "甲落后仍可进入瞄准追击")
	_hold_foe(s, foe)
	_stand_by(s, h, foe.pos)
	var chase: Dictionary = _strike(s, p, foe.pos, "arm", "arm")
	check(chase.ok and Combat.crippled(s, foe, "arm"), "瞄准追击裸露手臂会致残")
	return {"p": p, "s": s, "foe": foe, "hero": h}

func _assert_once(s: Dictionary, foe: Dictionary, message: String) -> void:
	var field: Array = Climate.field_tells(s, foe)
	var chips: Array = Combat.cripple_badges(s, foe)
	check(not _has_cripple_word(field, "手残") and not _has_cripple_word(field, "脚残") and not _has_cripple_word(field, "头残"), message + "：场上短标不再写出残")
	var seen := {}
	for mark in field:
		var m := str(mark)
		check(not seen.has(m), message + "：短标本身不重复 " + m)
		seen[m] = true
	for chip in chips:
		var c := str(chip)
		check(not field.has(c), message + "：短标和徽章没有同一句 " + c)
		var word := c
		for w in ["手残", "脚残", "头残"]:
			if c.begins_with(w):
				word = w
				break
		check(not _has_cripple_word(field, word), message + "：短标和徽章没有重复的 " + word)

func _field_omits_cripple_after_chase() -> void:
	var pack: Dictionary = _strip_and_chase_arm()
	var s: Dictionary = pack.s
	var foe: Dictionary = pack.foe
	var left := Combat.cripple_left(s, foe, "arm")
	check(left > 0, "致残后还有剩余倒数")
	_assert_once(s, foe, "追击后")
	var chips: Array = Combat.cripple_badges(s, foe)
	check(("手残%d" % left) in chips, "场上徽章仍画出带倒数的手残")
	check("裸" in Climate.field_tells(s, foe), "场上短标仍保留「裸」")

func _inspect_keeps_countdown() -> void:
	var pack: Dictionary = _strip_and_chase_arm()
	var s: Dictionary = pack.s
	var foe: Dictionary = pack.foe
	var left := Combat.cripple_left(s, foe, "arm")
	var line := Climate.inspect_marks_line(s, foe)
	check("手残" in line and ("手残%d" % left) in line, "查看文字仍有「手残」和剩余倒数")
	check("裸" in line, "查看文字仍有「裸」")
	check(("手残%d" % left) in Climate.unit_tells(s, foe), "完整短标仍留给查看面板")

func _other_tells_remain() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var foe: Dictionary = Rules.unit(s, "world_foe_0")
	Combat.set_status(s, Db.get_data(), [], foe, "wet")
	foe.gear_wet = {"copper_mail": true}
	check("湿" in Climate.field_tells(s, foe) and "湿" in Climate.unit_tells(s, foe), "潮湿时场上短标仍有「湿」")
	foe.temp = 2
	check("热" in Climate.field_tells(s, foe), "过热时场上短标仍有「热」")
	if not foe.get("dented") is Dictionary:
		foe.dented = {}
	foe.dented.copper_mail = true
	check("松" in Climate.field_tells(s, foe), "甲松动时场上短标仍有「松」")
	Combat.set_status(s, Db.get_data(), [], foe, "exposed")
	check("破" in Climate.field_tells(s, foe), "破绽时场上短标仍有「破」")
	foe.broken = {"copper_mail": true}
	foe.st.erase("exposed")
	check("裸" in Climate.field_tells(s, foe) and not ("破" in Climate.field_tells(s, foe)), "甲落后场上短标仍有「裸」")
	Combat.apply_cripple(s, Db.get_data(), [], foe, "arm")
	check("裸" in Climate.field_tells(s, foe) and not _has_cripple_word(Climate.field_tells(s, foe), "手残"), "致残后场上仍有「裸」，残只走徽章")
	check(_has_cripple_word(Climate.unit_tells(s, foe), "手残"), "完整短标里还有手残，留给查看")

func _countdown_drops_everywhere() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var foe: Dictionary = Rules.unit(s, "world_foe_1")
	Combat.apply_cripple(s, Db.get_data(), [], foe, "arm")
	var first := Combat.cripple_left(s, foe, "arm")
	check(first > 0 and ("手残%d" % first) in Combat.cripple_badges(s, foe), "致残当下徽章有倒数")
	check(("手残%d" % first) in Climate.inspect_marks_line(s, foe), "致残当下查看文字有倒数")
	_assert_once(s, foe, "致残当下")
	while Combat.crippled(s, foe, "arm"):
		Rules.end_round(s)
	check(not Combat.crippled(s, foe, "arm"), "倒数结束后致残消退")
	check(Combat.cripple_badges(s, foe).is_empty(), "消退后场上徽章不再画残")
	check(not _has_cripple_word(Climate.field_tells(s, foe), "手残"), "消退后场上短标也没有残")
	check(not ("手残" in Climate.inspect_marks_line(s, foe)) and not ("残" in Climate.inspect_marks_line(s, foe)), "消退后查看文字不再有残标")

func _starting_unchanged() -> void:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	var h: Dictionary = Rules.unit(s, "hero")
	check("strike" in h.skills and h.skills.size() == 1, "新档开局只有重击")
	check(Skills.actions(p) == ["strike"], "新档技能列表只有重击")
	check(p.schema == 4, "schema 仍是 4")
	var raw := FileAccess.get_file_as_string("res://tests/fixtures/v4_exact_profile.json")
	var old: Dictionary = JSON.parse_string(raw)
	check(Growth.validate(old) and old.schema == 4, "既有 schema4 夹具仍通过校验")

func _ui_field_and_inspect() -> void:
	if FileAccess.file_exists(Store.PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Store.PATH))
	var app = Scene.instantiate()
	root.add_child(app)
	await process_frame
	await process_frame
	check(app.panel.buttons.has("new"), "标题有新档入口")
	if not app.panel.buttons.has("new"):
		app.queue_free()
		return
	app.panel.buttons["new"].pressed.emit()
	await process_frame
	await process_frame
	for _i in 10:
		if app.main != null and app.screen == "world":
			break
		await process_frame
	check(app.screen == "world" and app.main != null, "新档进入世界")
	if app.main == null:
		app.queue_free()
		return
	var s: Dictionary = app.main.s
	var foe: Dictionary = Rules.unit(s, "world_foe_1")
	check(foe != null, "世界里有可查看的敌人")
	if foe == null:
		app.queue_free()
		return
	Combat.apply_cripple(s, Db.get_data(), [], foe, "arm")
	var n := Combat.cripple_left(s, foe, "arm")
	app.main.inspect_id = str(foe.id)
	app.main._refresh()
	await process_frame
	var overlay = app.main.board.unit_tells.get(str(foe.id), [])
	check(not _has_cripple_word(overlay, "手残"), "正式棋盘短标不再重复写出残")
	check(("手残%d" % n) in Combat.cripple_badges(s, foe), "正式棋盘徽章仍画出带倒数的手残")
	var text := str(app.main.hud.info.text)
	var line := Climate.inspect_marks_line(s, foe)
	check(("手残%d" % n) in text and line in text, "正式查看面板仍写出带倒数的手残")
	for mark in overlay:
		check(str(mark) in text, "场上留下的短标仍出现在查看面板")
	while Combat.crippled(s, foe, "arm"):
		Rules.end_round(s)
	app.main._refresh()
	await process_frame
	var after_overlay = app.main.board.unit_tells.get(str(foe.id), [])
	check(not _has_cripple_word(after_overlay, "手残") and Combat.cripple_badges(s, foe).is_empty(), "倒数结束后场上短标和徽章都不再有残")
	check(not (("手残%d" % n) in str(app.main.hud.info.text)) and Climate.inspect_marks_line(s, foe) == "", "倒数结束后查看面板也不再写出残标行")
	app.queue_free()
	await process_frame
