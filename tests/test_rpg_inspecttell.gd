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
	_clean_unit_has_no_cripple_text()
	_inspect_after_aimed_chase()
	_countdown_leaves_inspect()
	_overlay_and_inspect_agree()
	_starting_unchanged()
	await _ui_inspect_shows_tells()
	print("RPG INSPECTTELL " + ("OK" if failures == 0 else "FAIL"))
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

func _inspect_has(s: Dictionary, u: Dictionary, word: String) -> bool:
	return word in Climate.inspect_marks_line(s, u)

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

func _strip_shell(s: Dictionary, p: Dictionary, foe: Dictionary) -> void:
	var h: Dictionary = Rules.unit(s, "hero")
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
	check(follow.ok and foe.get("broken", {}).has("chitin"), "瞄准可以把甲壳剥掉，才能追打裸露部位")

func _chase(s: Dictionary, p: Dictionary, foe: Dictionary, part: String) -> Dictionary:
	var h: Dictionary = Rules.unit(s, "hero")
	_hold_foe(s, foe)
	_stand_by(s, h, foe.pos)
	return _strike(s, p, foe.pos, part, part)

func _clean_unit_has_no_cripple_text() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var foe: Dictionary = Rules.unit(s, "world_foe_1")
	var line := Climate.inspect_marks_line(s, foe)
	check(not _has_tell(s, foe, "手残") and not _has_tell(s, foe, "脚残") and not _has_tell(s, foe, "头残"), "没有致残时场上短标不出现残")
	check(not ("残" in line), "没有致残时查看文字也不会长出残标")
	var h: Dictionary = Rules.unit(s, "hero")
	check(not ("残" in Climate.inspect_marks_line(s, h)), "新档英雄查看文字没有残标")

func _inspect_after_aimed_chase() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = Rules.unit(s, "world_foe_1")
	_strip_shell(s, p, foe)
	check(_has_tell(s, foe, "裸") and not _has_tell(s, foe, "手残"), "刚剥甲时查看短标有「裸」、还没有手残")
	check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "甲落后仍可进入瞄准追击")
	var arm: Dictionary = _chase(s, p, foe, "arm")
	check(arm.ok and Combat.crippled(s, foe, "arm"), "瞄准追击裸露手臂会致残")
	var left := Combat.cripple_left(s, foe, "arm")
	check(left > 0, "致残后还有剩余倒数")
	var line := Climate.inspect_marks_line(s, foe)
	check("手残" in line and str(left) in line and ("手残%d" % left) in line, "查看文字有「手残」和剩余倒数")
	check(_has_tell(s, foe, "手残") and _has_tell(s, foe, "裸"), "场上短标与查看都看得到手残和裸")
	var leg: Dictionary = _chase(s, p, foe, "leg")
	check(leg.ok and Combat.crippled(s, foe, "leg"), "瞄准追击裸露脚会致残")
	check("脚残" in Climate.inspect_marks_line(s, foe) and ("脚残%d" % Combat.cripple_left(s, foe, "leg")) in Climate.inspect_marks_line(s, foe), "查看文字有「脚残」和剩余倒数")
	var head: Dictionary = _chase(s, p, foe, "head")
	check(head.ok and Combat.crippled(s, foe, "head"), "瞄准追击裸露头会致残")
	check("头残" in Climate.inspect_marks_line(s, foe) and ("头残%d" % Combat.cripple_left(s, foe, "head")) in Climate.inspect_marks_line(s, foe), "查看文字有「头残」和剩余倒数")

func _countdown_leaves_inspect() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var foe: Dictionary = Rules.unit(s, "world_foe_1")
	Combat.apply_cripple(s, Db.get_data(), [], foe, "arm")
	var first := Combat.cripple_left(s, foe, "arm")
	check(first > 0 and ("手残%d" % first) in Climate.inspect_marks_line(s, foe), "致残当下查看文字带当前倒数")
	Rules.end_round(s)
	var mid := Combat.cripple_left(s, foe, "arm")
	if mid > 0:
		check(("手残%d" % mid) in Climate.inspect_marks_line(s, foe), "倒数未完时查看文字跟着剩下的数字走")
		check(not (("手残%d" % first) in Climate.inspect_marks_line(s, foe)) or mid == first, "已经减掉的倒数不会留在查看文字里")
	while Combat.crippled(s, foe, "arm"):
		Rules.end_round(s)
	check(not Combat.crippled(s, foe, "arm"), "倒数结束后致残消退")
	check(not _inspect_has(s, foe, "手残") and not ("残" in Climate.inspect_marks_line(s, foe)), "消退后查看文字不再有残标")
	check(not _has_tell(s, foe, "手残"), "消退后场上短标也不再有残")

func _overlay_and_inspect_agree() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var foe: Dictionary = Rules.unit(s, "world_foe_1")
	Combat.apply_cripple(s, Db.get_data(), [], foe, "arm")
	Combat.apply_cripple(s, Db.get_data(), [], foe, "leg")
	Combat.apply_cripple(s, Db.get_data(), [], foe, "head")
	var tells: Array = Climate.unit_tells(s, foe)
	var mapped: Dictionary = Climate.unit_mark_map(s)
	var line := Climate.inspect_marks_line(s, foe)
	check(mapped.has(str(foe.id)), "常驻单位标表里有这名敌人")
	check(mapped[str(foe.id)] == tells, "场上短标表就是 unit_tells")
	for mark in tells:
		check(str(mark) in line, "查看文字含有场上每一条短标")
	# 没有短标的单位，查看行是空的，不会凭空写出残。
	var other = Rules.unit(s, "world_foe_0")
	check(Climate.inspect_marks_line(s, other) == "" or not ("残" in Climate.inspect_marks_line(s, other)), "未致残的另一名敌人查看文字没有残标")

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

func _idle(app, frames := 90) -> void:
	for _i in frames:
		if app.main != null and not app.main.busy:
			break
		await process_frame

func _ui_inspect_shows_tells() -> void:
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
	app.main.inspect_id = str(foe.id)
	app.main._refresh()
	await process_frame
	var clean := str(app.main.hud.info.text)
	check(Climate.inspect_marks_line(s, foe) == "", "没有致残时这名敌人没有查看短标")
	check(not ("短标：" in clean), "正式查看面板在没有短标时不写短标行")
	Combat.apply_cripple(s, Db.get_data(), [], foe, "arm")
	var n := Combat.cripple_left(s, foe, "arm")
	app.main.inspect_id = str(foe.id)
	app.main._refresh()
	await process_frame
	var text := str(app.main.hud.info.text)
	var line := Climate.inspect_marks_line(s, foe)
	check(("手残%d" % n) in text, "正式查看面板在致残后写出带倒数的「手残」")
	check(line != "" and line in text, "查看面板用的是和场上同一组短标")
	for mark in Climate.unit_tells(s, foe):
		check(str(mark) in text, "查看面板含有场上每一条短标")
	var overlay = app.main.board.unit_tells.get(str(foe.id), [])
	for mark in overlay:
		check(str(mark) in text, "棋盘短标和查看面板用同一组字")
	while Combat.crippled(s, foe, "arm"):
		Rules.end_round(s)
	app.main._refresh()
	await process_frame
	var after := str(app.main.hud.info.text)
	check(Climate.inspect_marks_line(s, foe) == "", "倒数结束后这名敌人没有查看短标")
	check(not ("短标：" in after) and not (("手残%d" % n) in after), "倒数结束后正式查看面板不再写出残标行")
	app.queue_free()
	await process_frame
