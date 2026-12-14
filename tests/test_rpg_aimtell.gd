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
	_clean_line_empty()
	_bare_parts_named()
	_cripple_countdown_in_line()
	_countdown_leaves_line()
	_starting_and_old_save()
	await _ui_aim_shows_tells()
	print("RPG AIMTELL " + ("OK" if failures == 0 else "FAIL"))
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

func _clean_line_empty() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var foe: Dictionary = Rules.unit(s, "world_foe_1")
	check(Climate.aim_marks_line(s, foe) == "", "完好单位瞄准短标为空")
	var h: Dictionary = Rules.unit(s, "hero")
	check(Climate.aim_marks_line(s, h) == "", "新档英雄瞄准短标为空")
	check(not ("残" in Climate.aim_marks_line(s, foe)) and not ("裸露" in Climate.aim_marks_line(s, foe)), "完好时不写残也不写裸露")

func _bare_parts_named() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = Rules.unit(s, "world_foe_1")
	_strip_shell(s, p, foe)
	var line := Climate.aim_marks_line(s, foe)
	var bare: Array = Combat.bare_parts(Db.get_data(), foe)
	check(not bare.is_empty(), "剥甲后有裸露部位")
	check(line.begins_with("短标："), "瞄准短标用已有「短标：」前缀")
	for part in bare:
		var nm := str(Db.get_data().parts[part].name)
		check((nm + "(裸露)") in line, "瞄准短标写出可追的裸露部位 " + nm)
	check(not ("手残" in line), "刚剥甲时还没有残标")
	check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "甲落后仍可进入瞄准追击")

func _cripple_countdown_in_line() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var foe: Dictionary = Rules.unit(s, "world_foe_1")
	_strip_shell(s, p, foe)
	var arm: Dictionary = _chase(s, p, foe, "arm")
	check(arm.ok and Combat.crippled(s, foe, "arm"), "瞄准追击裸露手臂会致残")
	var left := Combat.cripple_left(s, foe, "arm")
	var line := Climate.aim_marks_line(s, foe)
	check(("手残%d" % left) in line, "瞄准短标有「手残」和剩余倒数")
	check("手(裸露)" in line or "躯干(裸露)" in line or "头(裸露)" in line or "脚(裸露)" in line, "致残后仍标出可追的裸露部位")
	var badges: Array = Combat.cripple_badges(s, foe)
	for mark in badges:
		check(str(mark) in line, "瞄准短标含有残标 " + str(mark))
	for mark in Climate.unit_tells(s, foe):
		var m := str(mark)
		if m.begins_with("手残") or m.begins_with("脚残") or m.begins_with("头残"):
			check(m in line, "瞄准残标与场上 unit_tells 用同一写法")

func _countdown_leaves_line() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var foe: Dictionary = Rules.unit(s, "world_foe_1")
	Combat.apply_cripple(s, Db.get_data(), [], foe, "arm")
	var first := Combat.cripple_left(s, foe, "arm")
	check(first > 0 and ("手残%d" % first) in Climate.aim_marks_line(s, foe), "致残当下瞄准短标带当前倒数")
	Rules.end_round(s)
	var mid := Combat.cripple_left(s, foe, "arm")
	if mid > 0:
		check(("手残%d" % mid) in Climate.aim_marks_line(s, foe), "倒数未完时瞄准短标跟着剩下的数字走")
	while Combat.crippled(s, foe, "arm"):
		Rules.end_round(s)
	check(not Combat.crippled(s, foe, "arm"), "倒数结束后致残消退")
	check(not ("手残" in Climate.aim_marks_line(s, foe)) and not ("残" in Climate.aim_marks_line(s, foe)), "消退后瞄准短标不再有残")

func _starting_and_old_save() -> void:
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
	var world: Dictionary = Session.decode(old.continuum)
	Session.sync_build(world, old)
	Climate.ensure(world)
	for u in world.units:
		if u is Dictionary and int(u.get("hp", 0)) > 0:
			var line := Climate.aim_marks_line(world, u)
			check(not ("残" in line), "旧档缺省瞄准短标没有残")
			if Combat.bare_parts(Db.get_data(), u).is_empty():
				check(not ("裸露" in line), "旧档没有裸露部位时瞄准短标不写裸露")

func _idle(app, frames := 90) -> void:
	for _i in frames:
		if app.main != null and not app.main.busy:
			break
		await process_frame

func _ready_hero(app) -> void:
	while app.main != null and (app.main.busy or not Clock.is_ready(app.main.s, Rules.unit(app.main.s, "hero"))):
		await process_frame
	var h: Dictionary = Rules.unit(app.main.s, "hero")
	h.ready_at = Clock.time_of(app.main.s)
	h.acted = false

func _ui_aim_shows_tells() -> void:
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
	var p: Dictionary = app.profile
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = Rules.unit(s, "world_foe_1")
	check(foe != null, "世界里有可打的敌人")
	if foe == null:
		app.queue_free()
		return
	_strip_shell(s, p, foe)
	app.main._refresh()
	await process_frame
	_stand_by(s, h, foe.pos)
	Session.detect(s)
	Session.settle(s, p)
	await _ready_hero(app)
	app.main.press_attack()
	await process_frame
	check(app.main.aim_view.visible, "剥甲后可打开瞄准窗口")
	var note := str(app.main.aim_view.note)
	var expect := Climate.aim_marks_line(s, foe)
	check(expect != "" and expect == note, "瞄准窗口短标与 Climate.aim_marks_line 一致")
	var bare: Array = Combat.bare_parts(Db.get_data(), foe)
	for part in bare:
		var nm := str(Db.get_data().parts[part].name)
		check((nm + "(裸露)") in note, "瞄准窗口写出可追裸露部位 " + nm)
	var hp0 := int(foe.hp)
	var broken0: bool = foe.get("broken", {}).has("chitin")
	app.main.aim_view.cancel()
	await process_frame
	check(not app.main.aim_view.visible, "取消瞄准后窗口关上")
	check(app.main.skill == "", "取消瞄准后不会留在技能模式")
	check(int(foe.hp) == hp0 and foe.get("broken", {}).has("chitin") == broken0, "取消瞄准不会自动打出或改甲")
	var arm: Dictionary = _chase(s, p, foe, "arm")
	check(arm.ok and Combat.crippled(s, foe, "arm"), "窗口外的追击仍可使手残，规则未改")
	_stand_by(s, h, foe.pos)
	Session.detect(s)
	Session.settle(s, p)
	await _ready_hero(app)
	app.main.press_attack()
	await process_frame
	var left := Combat.cripple_left(s, foe, "arm")
	var note2 := str(app.main.aim_view.note)
	check(app.main.aim_view.visible, "手残后仍可打开瞄准窗口")
	check(("手残%d" % left) in note2, "瞄准窗口写出还在倒数里的手残")
	check(note2 == Climate.aim_marks_line(s, foe), "残标窗口与 helper 一致")
	app.main.aim_view.cancel()
	await process_frame
	while Combat.crippled(s, foe, "arm"):
		Rules.end_round(s)
	await _ready_hero(app)
	_stand_by(s, h, foe.pos)
	Session.detect(s)
	Session.settle(s, p)
	app.main.press_attack()
	await process_frame
	var note3 := str(app.main.aim_view.note)
	check(not ("手残" in note3) and not ("残" in note3), "倒数结束后瞄准窗口不再写残标")
	app.main.aim_view.cancel()
	await process_frame
	app.queue_free()
	await process_frame
