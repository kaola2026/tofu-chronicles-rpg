extends SceneTree

const Scene = preload("res://rpg/game.tscn")
const Rules = preload("res://core/rules.gd")
const Clock = preload("res://rpg/clock.gd")

var failures := 0
var app

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1

func _init() -> void:
	call_deferred("run")

func frames(n := 3) -> void:
	for i in n:
		await process_frame

func run() -> void:
	root.size = Vector2i(360, 640)
	root.content_scale_size = Vector2i(360, 640)
	app = Scene.instantiate()
	root.add_child(app)
	await frames()
	check(app.panel.buttons.has("new"), "标题可新建")
	if app.panel.buttons.has("new"):
		app.panel.buttons["new"].pressed.emit()
		await frames(6)
	check(app.screen == "world" and app.main != null, "新档进入世界")
	if app.main != null:
		await frames(6)
		check(app.main.attack_btn == null or not app.main.attack_btn.visible, "360x640 下没有攻击按钮")
		check(not app.main.hud.end_btn.visible and not app.main.hud.skill_box.visible, "360x640 下底栏等待键和技能栏已隐藏")
		var compact_h: float = app.main.map_clip.size.y
		app.main.hud.play_compact = false
		app.main.hud.layout_battle_chrome()
		app.main._fit_board()
		var roomy_h: float = app.main.map_clip.size.y
		app.main.hud.play_compact = true
		app.main.hud.layout_battle_chrome()
		app.main._fit_board()
		check(app.main.map_clip.size.y > roomy_h + 40.0 and compact_h > roomy_h, "360x640 格子板因清底栏而变高")
		var r: Rect2 = app.main.map_clip.get_global_rect()
		check(r.position.x >= 0 and r.end.x <= 360 + 1 and r.end.y <= 640 + 1, "地图裁剪落在 360x640 内")
		var start: Vector2i = Rules.unit(app.main.s, "hero").pos
		var origin: Vector2 = app.main.map_clip.size * 0.5
		app.main._pointer_begin(origin)
		app.main._pointer_move(origin + Vector2(70, 0))
		check(app.main.stick_on, "在棋盘空处拉动即成为摇杆")
		app.main._try_stick_step()
		for i in 90:
			if not app.main.busy:
				break
			await process_frame
		check(Rules.unit(app.main.s, "hero").pos != start, "摇杆能驱动移动")
		app.main._pointer_end(origin + Vector2(70, 0))
		check(not app.main.stick_on and app.main.last_gesture == "stick", "松开停止移动且不触发重击")
		check(app.main.stick_vis and app.main.stick_snap > 0.0, "360宽下松手开始回正动画")
		await frames()
		app.main.last_gesture = ""
		app.main.hold_time = 0.0
		app.main._pointer_begin(origin)
		app.main._pointer_end(origin + Vector2(1, 0))
		check(app.main.last_gesture == "strike", "360宽下轻点屏幕出重击")
		await frames()
		app.main.hud.map_btn.pressed.emit()
		await frames(4)
		check(app.screen == "camp" and app.panel.buttons.has("radials") and app.panel.buttons.has("tree"), "营地有四向技能槽和技能树入口")
		if app.panel.buttons.has("tree"):
			app.panel.buttons["tree"].pressed.emit()
			await frames(4)
			check(app.screen == "tree", "技能树页可打开")
			app.panel.buttons["camp"].pressed.emit()
			await frames(4)
		if app.panel.buttons.has("radials"):
			app.panel.buttons["radials"].pressed.emit()
			await frames(4)
			check(app.screen == "radials", "四向技能槽页可打开")
	print("RPG CONTROLS UI " + ("OK" if failures == 0 else "FAIL"))
	if app != null:
		app.queue_free()
	await frames()
	quit(0 if failures == 0 else 1)
