extends SceneTree
const Session = preload("res://rpg/session.gd")
var app: Node
var failures := 0
func _init():
	call_deferred("run")
func frames():
	for i in 4: await process_frame
func check(ok: bool, text: String):
	if not ok:
		printerr("FAIL " + text)
		failures += 1
func choice(key: String):
	check(app.panel.buttons.has(key), "正式界面入口 " + key)
	if app.panel.buttons.has(key): app.panel.buttons[key].pressed.emit()
	await frames()
func run():
	check(DisplayServer.get_name() == "headless", "仅headless接线测试，不代替桌面试玩")
	root.size = Vector2i(360, 640)
	app = load("res://rpg/game.tscn").instantiate()
	root.add_child(app)
	await frames()
	await choice("new")
	app.main.hud.map_btn.pressed.emit()
	await frames()
	await choice("mentor")
	await choice("study:environment_mimic")
	await choice("study:water_reflux")
	await choice("marks")
	await choice("slot:environment_mimic")
	await choice("slot:water_reflux")
	await choice("camp")
	await choice("world")
	await app.main._run([{"type": "move", "id": "hero", "path": [Vector2i(3, 3)]}])
	await frames()
	var found := false
	for button in app.main.prompt_box.get_children():
		if button is Button and button.text.begins_with("汲取水"):
			check(not button.disabled, "浅井汲取按钮可按")
			button.pressed.emit()
			found = true
			break
	check(found, "邻格出现汲取提示，而不是底栏按钮")
	while app.main.busy: await create_timer(0.05).timeout
	await frames()
	found = false
	for button in app.main.prompt_box.get_children():
		if button is Button and button.text.begins_with("释放"):
			button.pressed.emit()
			found = true
			break
	check(found and app.main.skill == "splash", "拟态释放提示接入原技选格与瞄准流程")
	app.main._tap(Vector2i(5, 3))
	app.main._tap(Vector2i(5, 3))
	while app.main.busy: await create_timer(0.05).timeout
	await frames()
	check(app.main.s.rpg.get("mimic", "missing") == "" and app.main.s.tiles[2][3].type == "floor", "正式UI释放后储能与水源均消耗")
	check(load("res://core/combat.gd").has(app.main.s, app.main.hero(), "wet"), "正式按钮链触发水相回流")
	check(load("res://rpg/store.gd").load_profile().ok, "完整UI链已实际持久化")
	print("RPG MIMIC UI " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
