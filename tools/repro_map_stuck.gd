extends SceneTree
func _init() -> void:
	preload("res://core/unlock.gd").path = "user://repro_map_stuck.json"
	var Run = preload("res://core/run.gd")
	var g = load("res://view/game.tscn").instantiate()
	root.add_child(g)
	for i in 5:
		await process_frame
	g._on_choice("c:hero")
	g._on_choice("d:normal")
	g.new_run(5)
	await process_frame
	g._on_node(int(Run.available(g.run)[0]))
	for i in 30:
		await process_frame
		if g.run.phase == "aim_tip":
			g._on_choice("tip_ok")
		if g.main != null and g.run.phase == "battle":
			break
	var m = g.main
	for u in m.s.units:
		if str(u.team) == "enemy":
			u.hp = 0
	m.s.over = "win"
	m.over_sent = false
	m._check_over()
	for i in 180:
		await process_frame
		if g.main == null:
			break
	print("post-win phase=%s panel=%s title=%s body=%s ignore=%s map_vis=%s" % [
		g.run.phase, g.panel.visible, g.panel.title.text if g.panel.title else "?",
		(g.panel.body.text.substr(0, 80) if g.panel.body else "?"),
		g.panel.ignore_until_up, g.map_view.visible])
	print("btns:")
	for c in g.panel.box.get_children():
		print("  ", c, " filter=", c.mouse_filter if c is Control else "-")
		if c is BaseButton:
			print("    text=", c.text)
		for n in c.find_children("*", "BaseButton", true, false):
			print("    nested ", n.text, " filter=", n.mouse_filter)
	# Simulate user tapping 继续
	g._on_choice("ok")
	await process_frame
	print("after ok phase=%s panel=%s map=%s avail=%s" % [
		g.run.phase, g.panel.visible, g.map_view.visible, Run.available(g.run)])
	# Now try unhandled_input path on map
	if g.map_view.visible:
		var id: int = int(Run.available(g.run)[0])
		var p: Vector2 = g.map_view.pos_of(g.run.map.nodes[id])
		var got: Array = []
		g.map_view.node_pressed.connect(func(n): got.append(n))
		var down := InputEventMouseButton.new()
		down.button_index = MOUSE_BUTTON_LEFT
		down.pressed = true
		down.position = p
		g.map_view._unhandled_input(down)
		var up := InputEventMouseButton.new()
		up.button_index = MOUSE_BUTTON_LEFT
		up.pressed = false
		up.position = p
		g.map_view._unhandled_input(up)
		print("map unhandled got=%s" % [got])
	print("REPRO DONE")
	quit(0)
