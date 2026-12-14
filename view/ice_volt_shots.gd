extends RefCounted

const Board = preload("res://core/board.gd")

static func run(m: Node, dir: String) -> void:
	var tree := m.get_tree()
	for i in 8:
		await tree.process_frame
	DirAccess.make_dir_recursive_absolute(dir)
	var s: Dictionary = m.s
	for row in s.tiles:
		for t in row:
			t.type = "floor"
			t.st = {}
	s.units = s.units.filter(func(u): return u.id == "hero")
	var hero = m.Rules.unit(s, "hero")
	hero.pos = Vector2i(0, 3)
	hero.acted = false
	hero.moved = false
	var Spawn = preload("res://core/spawn.gd")
	Spawn.spawn(s, m.db, "mage", Vector2i(1, 3))
	Board.tile(s, Vector2i(2, 3)).type = "ice"
	m.board.sync()
	m.skill = ""
	m.picked = null
	m._on_skill("strike")
	m._tap(Vector2i(1, 3))
	for i in 8:
		await tree.process_frame
	m.get_viewport().get_texture().get_image().save_png(dir + "/slide.png")
	print("slide cells ", m.board.slide_cells)
	m.restart()
	for i in 4:
		await tree.process_frame
	s = m.s
	for row in s.tiles:
		for t in row:
			t.type = "floor"
			t.st = {}
	s.units = s.units.filter(func(u): return u.id == "hero")
	hero = m.Rules.unit(s, "hero")
	hero.pos = Vector2i(0, 0)
	hero.acted = false
	Spawn.spawn(s, m.db, "dwarf", Vector2i(2, 1))
	Spawn.spawn(s, m.db, "mage", Vector2i(2, 2))
	Board.tile(s, Vector2i(2, 0)).type = "puddle"
	Board.tile(s, Vector2i(3, 0)).type = "puddle"
	m.board.sync()
	m.skill = ""
	m.picked = null
	m._on_skill("bolt")
	m._tap(Vector2i(2, 1))
	for i in 8:
		await tree.process_frame
	m.get_viewport().get_texture().get_image().save_png(dir + "/volt.png")
	print("volt cells ", m.board.volt_cells, " ids ", m.board.volt_ids)
	tree.quit()
