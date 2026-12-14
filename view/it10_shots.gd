## ITERATION-10 截图:火焰地板/引燃,以及预览技能后仍能走剩余移动。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Spawn = preload("res://core/spawn.gd")

static func run(m: Node, dir: String) -> void:
	var tree := m.get_tree()
	DirAccess.make_dir_recursive_absolute(dir)
	await _frames(tree, 8)
	_close_aim(m)
	_flat_arena(m)
	_prep_caster(m)
	# 火球打空地 → 1 回合火焰地板
	_cast_now(m, "fireball", Vector2i(3, 4))
	await _frames(tree, 8)
	_save(m, dir + "/it10_fire_floor.png")
	# 火球打草上的树精 → 燃料加时 + 引燃
	m.hero().acted = false
	m.hero().cd.erase("fireball")
	m.hero().focus = 9
	Board.tile(m.s, Vector2i(4, 4)).type = "grass"
	var tree_u = Rules.unit(m.s, "tree")
	if tree_u == null:
		tree_u = Spawn.spawn(m.s, m.db, "tree", Vector2i(4, 4))
	tree_u.pos = Vector2i(4, 4)
	tree_u.st.clear()
	tree_u.hp = tree_u.max_hp
	_cast_now(m, "fireball", Vector2i(4, 4))
	await _frames(tree, 10)
	_save(m, dir + "/it10_ignite.png")
	# 融冰水不留火
	m.hero().acted = false
	m.hero().cd.erase("fireball")
	m.hero().focus = 9
	Board.tile(m.s, Vector2i(2, 5)).type = "ice"
	_cast_now(m, "fireball", Vector2i(2, 5))
	await _frames(tree, 8)
	_save(m, dir + "/it10_melt_no_fire.png")
	# 预览不吞剩余移动
	_flat_arena(m)
	_prep_caster(m)
	_close_aim(m)
	var h = m.hero()
	h.acted = false
	h.moved = false
	h.spent_move = 0
	var cells: Array = Rules.move_cells(m.s, h).keys()
	var step: Vector2i = cells[0] if not cells.is_empty() else h.pos + Vector2i(0, -1)
	Rules.apply(m.s, {"type": "move", "id": h.id, "path": [step]})
	m.route = []
	m.skill = ""
	m.picked = null
	m.board.sync()
	m._refresh()
	await _frames(tree, 6)
	_save(m, dir + "/it10_moved_one.png")
	m._on_skill("bolt")
	await _frames(tree, 6)
	_save(m, dir + "/it10_preview_range.png")
	m._on_skill("bolt")
	m._refresh()
	await _frames(tree, 6)
	_save(m, dir + "/it10_leftover_after_preview.png")
	var nxt: Array = m._next_steps(m.hero())
	if not nxt.is_empty():
		m.route = [nxt[0]]
		m._refresh()
		await _frames(tree, 4)
		_save(m, dir + "/it10_still_can_move.png")
	tree.quit()

static func _close_aim(m: Node) -> void:
	if m.aim_view != null:
		m.aim_view.visible = false

static func _prep_caster(m: Node) -> void:
	var h = m.hero()
	h.skills = ["flame", "fireball", "blaze", "inferno", "bolt", "splash", "analyze"]
	h.focus = 9
	if not h.has("bonus"):
		h.bonus = {}
	h.bonus.intellect = 2
	h.acted = false
	m._refresh()

static func _flat_arena(m: Node) -> void:
	_close_aim(m)
	m.s = Rules.new_game("normal", {"level": "plain"})
	for row in m.s.tiles:
		for t in row:
			if t.type in ["wall", "stone"]:
				continue
			t.type = "floor"
			t.st.clear()
	m.sel_id = "hero"
	m.skill = ""
	m.picked = null
	m.route = []
	m.inspect_id = ""
	m.board.s = m.s
	m.board.db = m.db
	m.board.floats.clear()
	m.board.sync()
	m._refresh()

static func _cast_now(m: Node, sk: String, c: Vector2i) -> void:
	_close_aim(m)
	var h = m.hero()
	h.acted = false
	Rules.apply(m.s, {"type": "skill", "id": h.id, "skill": sk, "target": c, "part": ""})
	m.skill = ""
	m.picked = null
	m.board.sync()
	m._refresh()

static func _frames(tree: SceneTree, n: int) -> void:
	for i in n:
		await tree.process_frame

static func _save(m: Node, path: String) -> void:
	m.get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
