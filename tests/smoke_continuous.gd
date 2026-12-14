extends SceneTree
const Scene = preload("res://rpg/game.tscn")
const Combat = preload("res://core/combat.gd")
const Board = preload("res://core/board.gd")
const Aim = preload("res://core/aim.gd")
const Session = preload("res://rpg/session.gd")
const Rules = preload("res://core/rules.gd")
var app
var failures := 0
var touch_mode := false
func check(ok: bool, text: String) -> void:
	if not ok:
		printerr("FAIL " + text)
		failures += 1
func _init() -> void:
	call_deferred("run")
func frames(n := 3) -> void:
	for i in n:
		await process_frame
func click_at(pos: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = pos
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		Input.parse_input_event(e)
		await frames(2)
func click(button: Button) -> void:
	await click_at(button.get_global_rect().get_center())
func choice(key: String) -> void:
	check(app.panel.buttons.has(key), "可见正式入口 " + key)
	if not app.panel.buttons.has(key):
		return
	var button: Button = app.panel.buttons[key]
	app.panel.scroll.ensure_control_visible(button)
	await frames()
	await click(button)
	await frames()
func idle() -> void:
	await frames()
	for i in 600:
		if not app.main.busy:
			await frames()
			return
		await process_frame
	check(false, "动画不能锁死")
func skill(name: String) -> void:
	for button in app.main.hud.skill_box.get_children():
		if button is Button and button.text.begins_with(name):
			app.main.skill_scroll.ensure_control_visible(button)
			await frames()
			await click(button)
			return
	check(false, "技能按钮 " + name)
func tap_cell(c: Vector2i) -> void:
	var pos: Vector2 = app.main.board.to_global(Vector2(c) * 56 + Vector2(28, 28))
	check(app.main.map_clip.get_global_rect().has_point(pos), "选中目标在可视地图")
	if touch_mode:
		for down in [true, false]:
			var event := InputEventScreenTouch.new()
			event.index = 0
			event.position = pos
			event.pressed = down
			Input.parse_input_event(event)
			await frames(2)
	else:
		await click_at(pos)
func arrow(code: int) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	await idle()
func drag(start: Vector2, finish: Vector2, touch: bool) -> void:
	if touch:
		var down := InputEventScreenTouch.new()
		down.index = 0
		down.position = start
		down.pressed = true
		Input.parse_input_event(down)
		await frames()
		for i in range(1, 7):
			var motion := InputEventScreenDrag.new()
			motion.index = 0
			motion.position = start.lerp(finish, float(i) / 6)
			motion.relative = (finish - start) / 6
			Input.parse_input_event(motion)
			await frames(2)
		var up := InputEventScreenTouch.new()
		up.index = 0
		up.position = finish
		up.pressed = false
		Input.parse_input_event(up)
	else:
		var down := InputEventMouseButton.new()
		down.position = start
		down.button_index = MOUSE_BUTTON_LEFT
		down.pressed = true
		Input.parse_input_event(down)
		await frames()
		for i in range(1, 7):
			var motion := InputEventMouseMotion.new()
			motion.position = start.lerp(finish, float(i) / 6)
			motion.relative = (finish - start) / 6
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			Input.parse_input_event(motion)
			await frames(2)
		var up := InputEventMouseButton.new()
		up.position = finish
		up.button_index = MOUSE_BUTTON_LEFT
		up.pressed = false
		Input.parse_input_event(up)
	await frames()
func screenshot(name: String) -> void:
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var folder := OS.get_environment("RPG_EVIDENCE_DIR")
		if folder != "":
			DirAccess.make_dir_recursive_absolute(folder)
			root.get_texture().get_image().save_png(folder.path_join(name + ".png"))
func run() -> void:
	root.size = Vector2i(360, 640)
	root.content_scale_size = Vector2i(360, 640)
	app = Scene.instantiate()
	root.add_child(app)
	await frames()
	var phase := "initial"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--phase="):
			phase = arg.trim_prefix("--phase=")
	touch_mode = phase == "touch_layout"
	if phase == "initial":
		await choice("new")
		check(app.screen == "world" and app.main.s.w == 20, "新建正式进入原规则世界")
		check(not app.main.hud.bag_btn.visible and not app.main.hud.restart_btn.visible, "无遗留无功能按钮覆盖营地")
		await click(app.main.hud.map_btn)
		await choice("mentor")
		await choice("study:magic_art")
		await choice("study:rapid_thought")
		await choice("marks")
		for i in 4:
			await choice("train:magic_art")
		await choice("slot:magic_art")
		await choice("slot:rapid_thought")
		await choice("camp")
		await choice("world")
		await skill("水泼")
		await tap_cell(Vector2i(4, 3))
		await tap_cell(Vector2i(4, 3))
		await idle()
		check(app.main.s.tiles[3][4].st.has("wet"), "正式UI探索水泼改变真实世界")
		var board = app.main.s.tiles
		var hero = Rules.unit(app.main.s, "hero")
		for i in 4:
			await arrow(KEY_RIGHT)
		check(hero.pos == Vector2i(6, 3) and app.main.s.continuity.phase == "combat", "键盘真实移动发现原地开战")
		check(is_same(board, app.main.s.tiles), "UI未换Board")
		await click(app.main.hud.map_btn)
		check(not app.panel.buttons.has("marks"), "实战菜单无可改build入口")
		await choice("world")
		await skill("雷击")
		await tap_cell(Vector2i(9, 3))
		await tap_cell(Vector2i(9, 3))
		# First ordinary bolt creates the original exposure; wait the actual enemy turn.
		await idle()
		check(app.main.s.continuity.phase == "combat", "原生首击造破绽后仍原地交战")
		await click(app.main.hud.end_btn)
		await idle()
		await skill("雷击")
		var actual_target: Vector2i = Rules.unit(app.main.s, "world_foe_0").pos
		await tap_cell(actual_target)
		await tap_cell(actual_target)
		await screenshot("pre-aim-360x640")
		check(app.main.aim_view.visible, "360宽真实目标点开原瞄准镜")
		if app.main.aim_view.visible:
			var plain: Dictionary = Aim.params_for(app.main.db, hero, app.main.db.skills.bolt, app.main.s)
			check(app.main.aim_view.pr.time > plain.time, "装配思考延长真实计时窗口")
			await screenshot("aim-360x640")
			# Actual stick gesture aims off the silhouette, preserving a live encounter for restart.
			var transform: Transform2D = app.main.aim_view.get_global_transform()
			await drag(transform * Vector2(220, 430), transform * Vector2(20, 160), true)
			await idle()
			check(hero.acted and app.main.s.continuity.phase == "combat", "真实瞄准拖动释放消耗一次行动，不重置世界")
		check(app._persist(), "实战后世界精确保存")
		var expected := FileAccess.open("user://ui_expected_world.bin", FileAccess.WRITE)
		expected.store_var(app.main.s)
		expected.close()
	elif phase == "victory":
		await choice("continue")
		var board = app.main.s.tiles
		var old_inventory: int = app.profile.inventory.size()
		for turn in 6:
			if app.main.s.continuity.phase != "combat":
				break
			await click(app.main.hud.end_btn)
			await idle()
			var foe: Dictionary = Rules.unit(app.main.s, "world_foe_0")
			for step in 3:
				var delta: Vector2i = foe.pos - app.main.hero().pos
				if Board.dist(foe.pos, app.main.hero().pos) <= 1:
					break
				var code: int = (KEY_RIGHT if delta.x > 0 else KEY_LEFT) if absi(delta.x) >= absi(delta.y) else (KEY_DOWN if delta.y > 0 else KEY_UP)
				await arrow(code)
			await skill("重击")
			await tap_cell(foe.pos)
			await tap_cell(foe.pos)
			if app.main.aim_view.visible:
				await click_at(app.main.aim_view.get_global_transform() * Vector2(294, 118))
			await idle()
			print("CONTINUOUS UI victory turn=%d phase=%s hero=%d foe=%d pos=%s" % [turn, app.main.s.continuity.phase, app.main.hero().hp, foe.hp, app.main.hero().pos])
		check(app.main.s.continuity.phase == "explore" and Rules.unit(app.main.s, "world_foe_0").hp <= 0, "真实UI瞄准攻击胜利后原地回探索")
		check(is_same(board, app.main.s.tiles) and app.profile.cleared == [0] and app.profile.inventory.size() == old_inventory + 1, "未换Board且固定首胜即时唯一入库")
		var last: Vector2i = Rules.unit(app.main.s, "hero").pos
		await click(app.main.hud.end_btn)
		await idle()
		await arrow(KEY_LEFT)
		check(Rules.unit(app.main.s, "hero").pos == last + Vector2i.LEFT, "胜后原地继续实际移动")
		check(app.profile.inventory.size() == old_inventory + 1, "等待与继续探索不重复奖励")
		await click(app.main.hud.map_btn)
		check(app.panel.buttons.has("marks"), "胜后真实解锁配装")
		await choice("world")
		var expected := FileAccess.open("user://ui_expected_world.bin", FileAccess.WRITE)
		expected.store_var(app.main.s)
		expected.close()
	elif phase == "afterwin":
		await choice("continue")
		var expected := FileAccess.open("user://ui_expected_world.bin", FileAccess.READ)
		check(app.main.s == expected.get_var() and app.main.s.continuity.phase == "explore" and Rules.unit(app.main.s, "world_foe_0").hp == 0, "进程重启保留胜后实际站位、敌人死亡与原地世界")
		expected.close()
	elif phase in ["mouse_layout", "touch_layout"]:
		await choice("new")
		check(not app.main.hud.bag_btn.visible, "窄屏右上营地不被旧物品按钮遮挡")
		var before: Vector2 = app.main.camera
		var position: Vector2i = Rules.unit(app.main.s, "hero").pos
		var center: Vector2 = app.main.map_clip.get_global_rect().get_center()
		await drag(center + Vector2(60, 40), center - Vector2(60, 40), phase == "touch_layout")
		check(app.main.camera.distance_to(before) > 50 and Rules.unit(app.main.s, "hero").pos == position, "真实拖动平移地图，不误移动/开战")
		await screenshot(phase + "-map-360x640")
		for pass_index in 8:
			await drag(center + Vector2(60, 40), center - Vector2(60, 40), phase == "touch_layout")
		var edge := Vector2(app.main.s.w * 44 - app.main.map_clip.size.x, app.main.s.h * 44 - app.main.map_clip.size.y)
		check(app.main.camera.distance_to(edge) < 1, "可浏览到20×16世界右下边界，不困在局部棋盘")
		await tap_cell(Vector2i(17, 12))
		check(app.main.inspect_id == "world_foe_3" and app.main.s.continuity.phase == "explore" and Rules.unit(app.main.s, "hero").pos == position, "远处真实敌实体可点选查看，查看/拖图不误接战")
		await screenshot(phase + "-far-map-360x640")
		await arrow(KEY_C)
		await tap_cell(Vector2i(3, 3))
		await tap_cell(Vector2i(3, 3))
		await idle()
		check(Rules.unit(app.main.s, "hero").pos == Vector2i(3, 3), "平移归中后可触选移动")
		await click(app.main.hud.map_btn)
		await choice("mentor")
		for id in ["sword_art", "magic_art", "rapid_thought", "parallel_thought", "mirror_self", "focus_aura"]:
			await choice("study:" + id)
		await choice("marks")
		app.panel.scroll.scroll_vertical = 0
		await frames()
		var area: Rect2 = app.panel.scroll.get_global_rect()
		var initial: int = app.panel.scroll.scroll_vertical
		await drag(area.position + Vector2(area.size.x * 0.5, area.size.y - 20), area.position + Vector2(area.size.x * 0.5, 20), phase == "touch_layout")
		check(app.panel.scroll.scroll_vertical > initial + 30 and app.screen == "marks", "技能长页鼠标/仿真触摸可拖且不误按")
		await screenshot(phase + "-skills-360x640")
		await choice("camp")
		await choice("equipment")
		app.panel.scroll.scroll_vertical = 0
		await frames()
		area = app.panel.scroll.get_global_rect()
		var equipment_profile: Dictionary = app.profile.duplicate(true)
		await drag(area.position + Vector2(area.size.x * 0.5, area.size.y - 20), area.position + Vector2(area.size.x * 0.5, 20), phase == "touch_layout")
		check(app.panel.scroll.scroll_vertical > 30 and app.profile == equipment_profile, "装备长页鼠标/仿真触摸可拖，不误析构")
		await screenshot(phase + "-equipment-360x640")
	else:
		await choice("continue")
		var expected := FileAccess.open("user://ui_expected_world.bin", FileAccess.READ)
		var original = expected.get_var()
		expected.close()
		check(app.main.s.continuity.phase == "combat" and app.main.s == original, "进程重启保持实际生命/位置/甲损/环境/回合完整快照")
		await click(app.main.hud.map_btn)
		check(not app.panel.buttons.has("marks"), "重启仍锁build")
	print("CONTINUOUS UI " + phase + (" OK" if failures == 0 else " FAIL"))
	if app.main != null:
		await idle()
	app.queue_free()
	await frames()
	quit(0 if failures == 0 else 1)
