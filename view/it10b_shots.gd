## ITERATION-10b 截图:地图选路与物品按钮、营地进入后未自动休息。
extends RefCounted

const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")

static func run(g: Node, dir: String) -> void:
	var tree := g.get_tree()
	DirAccess.make_dir_recursive_absolute(dir)
	g._on_choice("c:hero")
	g._on_choice("d:normal")
	g.new_run(7)
	await _frames(tree, 8)
	_save(g, dir + "/map_480.png")
	_save(g, dir + "/map_after.png")
	# 标出物品按钮与起点节点,方便对照遮挡
	var bag: Rect2 = Rect2(g.map_bag.position, g.map_bag.size)
	var hits: Array = []
	for n in g.run.map.nodes:
		if int(n.row) != 0:
			continue
		var p: Vector2 = g.map_view.pos_of(n)
		if bag.grow(25).has_point(p):
			hits.append(n.id)
	print("BAG_OVERLAP start_nodes=%s bag=%s" % [hits, bag])
	# 营地界面(不点选项)
	var camp_id := -1
	for n in g.run.map.nodes:
		if n.type == "camp":
			camp_id = n.id
			break
	if camp_id >= 0:
		g.run.at = -1
		g.run.visited = []
		g.run.phase = "map"
		Rw.enter(g.run, camp_id)
		g.show_phase()
		await _frames(tree, 8)
		_save(g, dir + "/camp_480.png")
		print("CAMP phase=%s" % g.run.phase)
	# 小屏
	DisplayServer.window_set_size(Vector2i(360, 640))
	g.map_view.queue_redraw()
	g.show_map()
	await _frames(tree, 8)
	_save(g, dir + "/map_360.png")
	if camp_id >= 0:
		g.run.phase = "camp"
		g.show_phase()
		await _frames(tree, 6)
		_save(g, dir + "/camp_360.png")
	# 只读地图浮层
	g.show_map()
	g.open_map()
	await _frames(tree, 6)
	_save(g, dir + "/overlay_map.png")
	g.overlay.close()
	tree.quit()

static func _frames(tree: SceneTree, n: int) -> void:
	for i in n:
		await tree.process_frame

static func _save(g: Node, path: String) -> void:
	g.get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
