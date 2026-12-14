## UI 冒烟:实例化主场景,玩家移动+攻击+结束回合若干轮,检查不报错。
extends SceneTree

func _init() -> void:
	var m = load("res://view/main.tscn").instantiate()
	root.add_child(m)
	for i in 4:
		await process_frame
	m._tap(Vector2i(3, 4))
	while m.busy: await process_frame
	m.undo()
	m._tap(Vector2i(6, 1)); m.hud.enemy_skill_pressed.emit("strike")
	m._tap(Vector2i(3, 4))
	while m.busy: await process_frame
	m._on_skill("bolt")
	var ts: Array = m.Rules.targets(m.s, m.hero(), "bolt")
	if not ts.is_empty():
		m._tap(ts[0]); m._tap(ts[0])
		if m.hud.part_box.visible: m._act("leg")
	while m.busy: await process_frame
	for r in 3:
		m._on_end()
		while m.busy: await process_frame
	m.restart()
	print("SMOKE OK round=%d" % m.s.round)
	quit()
