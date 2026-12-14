extends SceneTree
const Session = preload("res://rpg/session.gd")
const Rules = preload("res://core/rules.gd")
const Zones = preload("res://rpg/zones.gd")
const Chapters = preload("res://rpg/chapters.gd")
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
func idle() -> void:
	await frames()
	for i in 600:
		if app.main == null or not app.main.busy:
			await frames()
			return
		await process_frame
	check(false, "动画不能锁死")
func choice(key: String):
	check(app.panel.buttons.has(key), "正式界面入口 " + key)
	if app.panel.buttons.has(key):
		app.panel.buttons[key].pressed.emit()
	await frames()
func run():
	check(DisplayServer.get_name() == "headless", "仅headless接线测试，不代替桌面试玩")
	root.size = Vector2i(360, 640)
	app = load("res://rpg/game.tscn").instantiate()
	root.add_child(app)
	await frames()
	await choice("new")
	await idle()
	var rest_mark: Node = app.main.board.get_node_or_null("RestMark")
	check(rest_mark != null, "休整标注画在棋盘上")
	var opening: Array = Session.rest_cells(app.main.s)
	check(Vector2i(2, 3) in opening and Vector2i(1, 3) in opening and Vector2i(2, 2) in opening, "开局可休整格有加粗边框")
	check(not Vector2i(3, 4) in opening and not Vector2i(3, 3) in opening and not Vector2i(2, 4) in opening, "开局名牌格与东/南邻不标休整")
	check(rest_mark.cells() == opening, "标注节点与规则可休整格一致")
	Chapters.open(app.main.s, 2)
	var path := [Vector2i(2, 4), Vector2i(2, 5), Vector2i(2, 6), Vector2i(2, 7), Vector2i(2, 8), Vector2i(2, 9), Vector2i(2, 10), Vector2i(3, 10), Vector2i(4, 10), Vector2i(4, 9)]
	app.main.inspect_tile = Vector2i(4, 10)
	app.main._refresh()
	await frames()
	await app.main._run([{"type": "move", "id": "hero", "path": path}])
	await idle()
	check(Zones.current(app.main.s) == Zones.RIFT and Rules.unit(app.main.s, "hero").pos == Vector2i(6, 4), "正式UI走上旧水房门进入裂隙")
	check(app.main.inspect_tile == null, "换图后丢弃地上查看格，避免裂隙越界")
	check(not app.main.busy and app.main.hud.visible, "进门后输入未锁死，界面仍可见")
	check(Session.rest_cells(app.main.s).is_empty() and rest_mark.cells().is_empty(), "裂隙内不标地上休整格")
	check(app.main.hud.top.text.contains("旧水房裂隙"), "界面显示异空间名称")
	check(app.main.hud.info.text.contains("进入异空间：旧水房裂隙"), "界面留下进入日志")
	check(app.main.s.w == 12 and app.main.s.h == 10, "裂隙尺寸与目录一致")
	# camera_ready is set true again in _fit_board after follow; just check follow happened by not crashing
	await app.main._run([{"type": "move", "id": "hero", "path": [Vector2i(7, 4)]}])
	await idle()
	await app.main._run([{"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(7, 5)}])
	await idle()
	check(app.main.s.tiles[5][7].type != "wall", "裂隙内可在正式界面拆墙")
	var broken: String = app.main.s.tiles[5][7].type
	var exit_path := [Vector2i(6, 4), Vector2i(5, 4), Vector2i(4, 4), Vector2i(3, 4), Vector2i(2, 4), Vector2i(2, 5), Vector2i(2, 6)]
	Rules.unit(app.main.s, "hero").spent_move = 0
	Rules.unit(app.main.s, "hero").moved = false
	Rules.unit(app.main.s, "hero").acted = false
	await app.main._run([{"type": "move", "id": "hero", "path": exit_path}])
	await idle()
	check(Zones.current(app.main.s) == "overworld" and Rules.unit(app.main.s, "hero").pos == Vector2i(4, 10), "离开落到接近格")
	check(Vector2i(2, 3) in Session.rest_cells(app.main.s) and Vector2i(2, 3) in rest_mark.cells(), "回到地上后休整标注恢复")
	check(app.main.s.atlas[Zones.RIFT].tiles[5][7].type == broken, "拆墙结果随裂隙停放")
	print("RPG ZONES UI " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
