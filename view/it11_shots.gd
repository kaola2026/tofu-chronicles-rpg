## ITERATION-11 截图:开局起步套、前几场简化界面、首个带甲精英、二层元素地形。无教程弹窗。
extends RefCounted

const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const RB = preload("res://core/run_battle.gd")

static func run(g: Node, dir: String) -> void:
	var tree := g.get_tree()
	DirAccess.make_dir_recursive_absolute(dir)
	g.show_start()
	await _frames(tree, 6)
	_save(g, dir + "/start_simple.png")
	print("IT11 start opts=%d" % g.panel.box.get_child_count())
	g._on_choice("c:hero")
	g._on_choice("d:normal")
	g.new_run(7)
	await _frames(tree, 8)
	_save(g, dir + "/map_start.png")
	print("IT11 map_bag=%s" % g.map_bag.visible)
	var first: int = Run.available(g.run)[0]
	Rw.enter(g.run, first)
	g.show_phase()
	await _frames(tree, 10)
	_save(g, dir + "/battle1_simple.png")
	if g.main != null:
		var foe0 = g.main.s.units.filter(func(u): return u.team == "enemy")[0]
		var hero0 = g.main.hero()
		var can_aim: bool = preload("res://core/aim.gd").should_aim(g.main.s, g.main.db, hero0, g.main.db.skills.strike, foe0)
		print("IT11 b1 skills=%d bag=%s detail=%s foes=%d tpl=%s broken=%s aim=%s" % [
			g.main.hud.skill_box.get_child_count(),
			g.main.hud.bag_btn.visible,
			g.main.hud.detail_btn.visible,
			g.main.s.units.filter(func(u): return u.team == "enemy").size(),
			foe0.tpl, foe0.broken, can_aim])
		if can_aim:
			var step := Vector2i(foe0.pos.x, foe0.pos.y + 1)
			if step.y < g.main.s.h:
				hero0.pos = step
			g.main._on_skill("strike")
			g.main._tap(foe0.pos)
			g.main._tap(foe0.pos)
			await _frames(tree, 8)
			_save(g, dir + "/battle1_aim.png")
			print("IT11 b1 aim_open=%s" % (g.main.aim_view != null and g.main.aim_view.visible))
	if g.main != null:
		g.main.queue_free()
		g.main = null
	g.run.erase("battle")
	g.run.battles_done = 1
	g.run.phase = "map"
	RB.build(g.run, {"id": 90, "type": "battle", "row": 1})
	g.show_phase()
	await _frames(tree, 8)
	_save(g, dir + "/battle2_simple.png")
	if g.main != null:
		g.main.queue_free()
		g.main = null
	g.run.erase("battle")
	var eid := -1
	for n in g.run.map.nodes:
		if n.type == "elite":
			eid = n.id
			break
	if eid >= 0:
		g.run.at = -1
		g.run.visited = []
		g.run.phase = "map"
		g.run.seen_elite = false
		Rw.enter(g.run, eid)
		g.show_phase()
		await _frames(tree, 10)
		_save(g, dir + "/elite_first.png")
		print("IT11 elite phase=%s foes=%s" % [g.run.phase,
			g.main.s.units.filter(func(u): return u.team == "enemy").map(func(u): return u.tpl) if g.main != null else []])
	if g.main != null:
		g.main.queue_free()
		g.main = null
	Run.next_floor(g.run)
	Rw.enter(g.run, Run.available(g.run)[0])
	g.show_phase()
	await _frames(tree, 10)
	_save(g, dir + "/floor2_ruins.png")
	print("IT11 f2 theme=%s" % g.run.theme)
	if g.main != null:
		g.main.queue_free()
		g.main = null
	g.run.erase("battle")
	Run.next_floor(g.run, "tundra")
	Rw.enter(g.run, Run.available(g.run)[0])
	g.show_phase()
	await _frames(tree, 10)
	_save(g, dir + "/floor3_elements.png")
	if g.main != null:
		var kinds := {}
		for row in g.main.s.tiles:
			for cell in row:
				kinds[cell.type] = true
		print("IT11 f3 skills=%d hero=%s pace=%s tiles=%s" % [
			g.main.hud.skill_box.get_child_count(),
			g.run.party[0].skills,
			g.main.s.get("pace", ""),
			kinds.keys()])
	tree.quit()

static func _frames(tree: SceneTree, n: int) -> void:
	for i in n:
		await tree.process_frame

static func _save(g: Node, path: String) -> void:
	g.get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
