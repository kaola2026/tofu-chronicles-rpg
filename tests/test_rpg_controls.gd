extends SceneTree

const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Store = preload("res://rpg/store.gd")
const Rules = preload("res://core/rules.gd")
const Clock = preload("res://rpg/clock.gd")
const Controls = preload("res://rpg/controls.gd")
const Chapters = preload("res://rpg/chapters.gd")
const Board = preload("res://core/board.gd")
const Skills = preload("res://rpg/skills.gd")
const Scene = preload("res://rpg/game.tscn")

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1

func _init() -> void:
	call_deferred("run")

func run() -> void:
	_slots()
	_actions()
	await _ui()
	print("RPG CONTROLS " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func _slots() -> void:
	var p := Growth.fresh()
	check(Growth.validate(p), "新档带空四向槽仍有效")
	check(Growth.radial_of(p) == {"up": "", "down": "", "left": "", "right": ""}, "默认四向槽为空")
	check(Growth.command(p, "radial:up:bolt") != "", "未学会时不能装配雷击")
	check(Growth.command(p, "study:magic_art") == "", "学会魔法")
	check(Growth.command(p, "slot:magic_art") == "", "装配魔法")
	check(Growth.command(p, "radial:up:bolt") == "" and Growth.radial_of(p).up == "bolt", "上槽装上雷击")
	check(Growth.command(p, "radial:left:bolt") == "" and Growth.radial_of(p).left == "bolt" and Growth.radial_of(p).up == "", "同一技能改到左槽时腾出上槽")
	check(Growth.command(p, "radial:left:none") == "" and Growth.radial_of(p).left == "", "可以清空槽")
	check(Growth.command(p, "radial:down:strike") != "", "重击不能放进四向槽")
	p.radial_slots.down = "bolt"
	check(Store.save_profile(p) == OK, "四向槽可保存")
	var loaded := Store.load_profile()
	check(loaded.ok and Growth.radial_of(loaded.profile).down == "bolt", "读档保留四向槽")
	var bare := Growth.fresh()
	bare.erase("radial_slots")
	check(Growth.validate(bare) and Growth.radial_of(bare).up == "", "缺四向槽字段的旧档仍可通过校验并视为空槽")

func _actions() -> void:
	check(Controls.card_dir(Vector2(40, 8)) == Vector2i.RIGHT, "摇杆主方向向右")
	check(Controls.card_dir(Vector2(-4, 50)) == Vector2i.DOWN, "摇杆主方向向下")
	var p := Growth.fresh()
	Growth.command(p, "study:magic_art")
	Growth.command(p, "slot:magic_art")
	Growth.command(p, "radial:right:bolt")
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	Chapters.open(s, 1)
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = Rules.unit(s, "world_foe_0")
	h.pos = Vector2i(8, 3)
	h.facing = Vector2i.RIGHT
	foe.pos = Vector2i(9, 3)
	Session.detect(s)
	Session.settle(s, p)
	var strike: Dictionary = Controls.strike_action(h)
	check(strike.skill == "strike" and strike.target == Vector2i(9, 3), "攻击键打向当前朝向邻格")
	check(Session.apply(s, p, strike).ok, "攻击键动作就是一次重击")
	h.acted = false
	h.ready_at = Clock.time_of(s)
	var slot: Dictionary = Controls.slot_action(s, p, Vector2i.RIGHT)
	check(slot.ok and slot.action.skill == "bolt" and slot.action.target == foe.pos, "向右滑出已装配的雷击并选该方向最近目标")
	var empty: Dictionary = Controls.slot_action(s, p, Vector2i.UP)
	check(not empty.ok and str(empty.why).contains("没有装配"), "空槽安静取消并给出原因")

func _ui() -> void:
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
	for _i in 8:
		await process_frame
	check(app.main.attack_btn == null or not app.main.attack_btn.visible, "新档不再显示攻击按钮")
	check(app.main.has_node("AttackButton") == false and (app.main.hud.get_node_or_null("AttackButton") == null or not app.main.hud.get_node("AttackButton").visible), "HUD 上没有攻击键")
	check(not app.main.hud.end_btn.visible and not app.main.hud.skill_box.visible, "等待键和底部技能栏已隐藏")
	if app.main.skill_scroll != null:
		check(not app.main.skill_scroll.visible, "技能滚动栏已隐藏")
	var compact_h: float = app.main.map_clip.size.y
	app.main.hud.play_compact = false
	app.main.hud.layout_battle_chrome()
	app.main._fit_board()
	var roomy_h: float = app.main.map_clip.size.y
	app.main.hud.play_compact = true
	app.main.hud.layout_battle_chrome()
	app.main._fit_board()
	check(app.main.map_clip.size.y == compact_h and compact_h > roomy_h + 40.0, "去掉底栏后格子板变高")
	var start: Vector2i = Rules.unit(app.main.s, "hero").pos
	var from: Vector2 = app.main.map_clip.size / 2
	app.main._pointer_begin(from)
	app.main._pointer_move(from + Vector2(80, 0))
	check(app.main.stick_on, "拉动超过死区后进入虚拟摇杆")
	if app.main.stick_on:
		app.main._try_stick_step()
	for _i in 90:
		if not app.main.busy:
			break
		await process_frame
	check(Rules.unit(app.main.s, "hero").pos == start + Vector2i.RIGHT, "摇杆发出向右的移动")
	var release_at: Vector2 = from + Vector2(80, 0)
	app.main._pointer_end(release_at)
	check(not app.main.stick_on, "松开后立即停止移动")
	check(app.main.last_gesture == "stick", "拖动松手不是轻击")
	check(app.main.stick_vis and app.main.stick_snap > 0.0 and app.main.stick_knob.length() > 1.0, "摇杆可见回正，不是立刻隐藏在偏心位置")
	var knob0: Vector2 = app.main.stick_knob
	app.main._tick_stick(0.08)
	check(app.main.stick_vis and app.main.stick_knob.length() < knob0.length(), "回正过程中旋钮移向原点")
	app.main._tick_stick(0.2)
	check(app.main.stick_knob.length() <= 0.01, "回正结束时旋钮在原点")
	# hold still to open radial; must not strike
	while not Clock.is_ready(app.main.s, Rules.unit(app.main.s, "hero")) or app.main.busy:
		await process_frame
	app.main.last_gesture = ""
	app.main._pointer_begin(from)
	app.main.hold_time = 0.49
	app.main._process(0.02)
	await process_frame
	check(app.main.radial_on, "按住0.5秒且不超出死区会打开四向轮盘")
	app.main._pointer_move(from + Vector2(0, -70))
	check(app.main.radial_pick == Vector2i.UP, "滑动指向上槽")
	# assign a slot then release
	Growth.command(app.profile, "study:magic_art")
	Growth.command(app.profile, "slot:magic_art")
	Growth.command(app.profile, "radial:up:bolt")
	Session.sync_build(app.main.s, app.profile)
	app.main.use_radial(Vector2i.UP)
	for _i in 90:
		if not app.main.busy:
			break
		await process_frame
	check(app.main.s.continuity.phase in ["explore", "combat"], "轮盘释放不会把会话打崩")
	app.main._pointer_end(from + Vector2(0, -70))
	check(app.main.last_gesture == "radial", "打开或使用轮盘不会打出重击")
	await process_frame
	while not Clock.is_ready(app.main.s, Rules.unit(app.main.s, "hero")) or app.main.busy:
		await process_frame
	var h0: Dictionary = Rules.unit(app.main.s, "hero")
	h0.facing = Vector2i.RIGHT
	if Board.unit_at(app.main.s, h0.pos + h0.facing) != null:
		h0.facing = Vector2i.LEFT
	app.main._refresh()
	await process_frame
	app.main.last_gesture = ""
	app.main.hold_time = 0.0
	var ready0 := float(h0.get("ready_at", 0.0))
	var acted0: bool = bool(h0.get("acted", false))
	app.main._pointer_begin(from)
	app.main._pointer_end(from + Vector2(2, 0))
	check(app.main.last_gesture == "strike", "死区内短按是轻击重击")
	await process_frame
	var info0 := str(app.main.hud.info.text)
	var illegal := info0.begins_with("须指定单位") or info0.begins_with("不合法") or info0.begins_with("不是当前技能") or info0.begins_with("不能打")
	check(app.main.last_gesture == "strike" and not illegal, "空地轻点不会打出非法目标提示")
	check(float(h0.get("ready_at", 0.0)) == ready0 and bool(h0.get("acted", false)) == acted0, "空地轻点不会尝试出招")
	# 面前有合法目标时，轻点仍打出重击。
	h0.facing = Vector2i.RIGHT
	var foe = Rules.unit(app.main.s, "world_foe_prologue")
	if foe == null:
		foe = Rules.unit(app.main.s, Chapters.ID)
	if foe != null:
		Chapters.finish_opening_lesson(app.main.s)
		foe.pos = h0.pos + Vector2i.RIGHT
		Session.detect(app.main.s)
		Session.settle(app.main.s, app.profile)
	while not Clock.is_ready(app.main.s, Rules.unit(app.main.s, "hero")) or app.main.busy:
		await process_frame
	var hp0 := int(foe.hp) if foe != null else 0
	app.main.last_gesture = ""
	app.main.hold_time = 0.0
	app.main._pointer_begin(from)
	app.main._pointer_end(from + Vector2(1, 0))
	for _j in 90:
		if not app.main.busy:
			break
		await process_frame
	check(app.main.last_gesture == "strike", "面前有目标时轻点仍是重击")
	if foe != null:
		check(int(foe.hp) < hp0, "面前有目标时轻点会打出重击")
	# 键盘空格在同样没有目标时仍尝试出招并给出原因，不改手感。
	if foe != null:
		foe.pos = h0.pos + Vector2i(3, 0)
	Rules.unit(app.main.s, "hero").facing = Vector2i.LEFT
	while not Clock.is_ready(app.main.s, Rules.unit(app.main.s, "hero")) or app.main.busy:
		await process_frame
	app.main._refresh()
	await process_frame
	var info1 := str(app.main.hud.info.text)
	app.main.press_attack()
	for _j in 90:
		if not app.main.busy:
			break
		await process_frame
	var info2 := str(app.main.hud.info.text)
	check(info2.begins_with("不合法") or info2.begins_with("须指定单位") or info2.begins_with("不是当前技能") or info2.begins_with("不能打") or (info2 != info1 and (info2.contains("不合法") or info2.contains("须指定单位") or info2.contains("不是当前技能的合法目标"))), "键盘空格在无目标时仍提示，不默改手感")
	if foe != null:
		foe.pos = Vector2i(2, 7)
	app.main.s.continuity.phase = "explore"
	app.main.s.continuity.engaged.clear()
	Session.settle(app.main.s, app.profile)
	while app.main.busy:
		await process_frame
	app.main.hud.map_btn.pressed.emit()
	await process_frame
	await process_frame
	check(app.screen == "camp" and app.panel.buttons.has("radials") and app.panel.buttons.has("tree"), "营地能打开四向技能槽和技能树")
	if app.panel.buttons.has("tree"):
		app.panel.buttons["tree"].pressed.emit()
		await process_frame
		await process_frame
		check(app.screen == "tree", "技能树页打开")
		var texts: PackedStringArray = [str(app.panel.title.text), str(app.panel.body.text)]
		_collect_text(app.panel.box, texts)
		var joined := " ".join(texts)
		check(joined.contains("体术") and joined.contains("环境") and joined.contains("术法"), "技能树列出分支")
		check(joined.contains("锁定") or joined.contains("可学") or joined.contains("已学"), "技能树区分锁定与可学")
	if app.panel.buttons.has("camp"):
		app.panel.buttons["camp"].pressed.emit()
		await process_frame
	if app.panel.buttons.has("radials"):
		app.panel.buttons["radials"].pressed.emit()
		await process_frame
		await process_frame
		check(app.screen == "radials", "技能装配页打开")
	app.queue_free()
	await process_frame

func _collect_text(node: Node, texts: PackedStringArray) -> void:
	if node is BaseButton or node is Label:
		texts.append(str(node.text))
	for child in node.get_children():
		_collect_text(child, texts)
