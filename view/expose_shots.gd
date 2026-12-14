## 核心循环截图(--xshot=<目录>):装备受损 → 被撬落/碎裂 → 部位裸露 → 要害/处决;破绽追击;环境反应。
## 每个场景只摆位置/设血量,之后全部走真实 UI 操作(选技能 → 点目标预览 → 再点确认 / 选部位)。
extends RefCounted

const Spawn = preload("res://core/spawn.gd")
const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const Aim = preload("res://core/aim.gd")

static func run(m: Node, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var tree := m.get_tree()
	await _frames(tree, 10)
	m.detailed = true

	# ---- 1) 装备受损 → 撬落 → 躯干裸露 → 要害处决(远处放一个敌人,避免击倒后直接结算胜利)
	_stage(m, [["hero", Vector2i(3, 5)], ["archer", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
	var h = m.hero()
	h.skills += ["pry_armor"]
	var a = Rules.unit(m.s, "archer")
	a.equip = ["helm", "leather"]
	await _cast(m, tree, "strike", Vector2i(3, 4), dir + "/expose_00_hit_preview.png")
	_reset(m, h, a, Vector2i(3, 4))
	m._tap(Vector2i(3, 4))
	await _frames(tree, 8)
	_save(m, dir + "/expose_01_damaged.png")
	m._tap(Vector2i(3, 4))
	await _cast(m, tree, "pry_armor", Vector2i(3, 4), dir + "/expose_02_gear_off_preview.png")
	_reset(m, h, a, Vector2i(3, 4))
	m._tap(Vector2i(3, 4))
	await _frames(tree, 8)
	_save(m, dir + "/expose_02_gear_off.png")
	m._tap(Vector2i(3, 4))
	a.hp = 4
	m._refresh()
	await _part_shot(m, tree, "strike", Vector2i(3, 4), "torso", dir + "/expose_03_vital.png", dir + "/expose_04_execute.png")

	# ---- 2) 头盔碎裂 → 裸露的头 = 要害(不需要破绽也能瞄准)
	_stage(m, [["hero", Vector2i(3, 5)], ["archer", Vector2i(3, 4)]], {})
	a = Rules.unit(m.s, "archer")
	a.equip = ["helm", "leather"]
	preload("res://core/combat.gd").break_gear(m.db, [], a, "helm")
	m.board.sync()
	m._refresh()
	await _part_shot(m, tree, "strike", Vector2i(3, 4), "head", dir + "/expose_05_bare_head_vital.png", "")

	# ---- 3) 破绽追击:撞墙破绽 → 队友踩踏追击必中要害
	_stage(m, [["hero", Vector2i(3, 5)], ["mage", Vector2i(3, 4)], ["ally_monk", Vector2i(2, 4)], ["archer", Vector2i(7, 0)]], {Vector2i(3, 3): "wall"})
	Rules.unit(m.s, "ally_monk").skills += ["stomp"]
	await _cast(m, tree, "strike", Vector2i(3, 4), "")
	await _frames(tree, 4)
	_save(m, dir + "/opening_00_wall_slam.png")
	m.sel_id = "ally_monk"
	m._refresh()
	var mg = Rules.unit(m.s, "mage")
	await _cast(m, tree, "stomp", mg.pos, dir + "/opening_followup.png")
	_save(m, dir + "/opening_followup_hit.png")

	# ---- 4) 环境反应:湿身 + 雷沿水洼传导
	var wet := {Vector2i(3, 2): "puddle", Vector2i(4, 2): "puddle", Vector2i(5, 2): "puddle"}
	_stage(m, [["hero", Vector2i(3, 6)], ["mage", Vector2i(3, 2)], ["archer", Vector2i(5, 2)]], wet)
	for id in ["mage", "archer"]:
		var v = Rules.unit(m.s, id)
		preload("res://core/combat.gd").enter_cell(m.s, m.db, [], v)
	m.board.sync()
	m._refresh()
	await _cast(m, tree, "bolt", Vector2i(3, 2), dir + "/env_reaction_preview.png")
	_save(m, dir + "/env_reaction.png")

	# ---- 5) 环境反应:盾撞把敌人推进火里(木甲同时着火)
	_stage(m, [["ally_warden", Vector2i(2, 4)], ["tree", Vector2i(3, 4)]], {})
	m.s.tiles[4][4].st["fire"] = m.s.round + 3
	m.hero().skills += ["shield_bash"]
	m._refresh()
	await _cast(m, tree, "shield_bash", Vector2i(3, 4), dir + "/env_push_fire_preview.png")
	await _frames(tree, 10)
	_save(m, dir + "/env_push_fire.png")
	await tree.create_timer(1.3).timeout
	_save(m, dir + "/env_push_fire_settled.png")
	tree.quit()

## 清空成平地,只放指定单位与地块。第一个玩家单位 id 为 hero。
static func _stage(m: Node, units: Array, tiles: Dictionary) -> void:
	m.level = "plain"
	m.restart()
	for row in m.s.tiles:
		for t in row:
			t.type = "floor"
			t.st.clear()
	for c in tiles:
		m.s.tiles[c.y][c.x].type = tiles[c]
	m.s.units = []
	for spec in units:
		Spawn.spawn(m.s, m.db, spec[0], spec[1])
	m.sel_id = "hero"
	m.board.sync()
	m._refresh()

## 下一步演示前:恢复行动、摆回位置(只改位置/行动标记)。
static func _reset(m: Node, h: Dictionary, a: Dictionary, c: Vector2i) -> void:
	h.acted = false
	h.moved = false
	h.cd.clear()
	h.pos = Vector2i(c.x, c.y + 1)
	h.facing = Vector2i(0, -1)
	a.pos = c
	m.sel_id = h.id
	m.board.sync()
	m._refresh()

static func _cast(m: Node, tree: SceneTree, sk: String, c: Vector2i, shot: String) -> void:
	m.skill = ""
	m._on_skill(sk)
	m._tap(c)
	await _frames(tree, 8)
	if shot != "":
		_save(m, shot)
	m._tap(c)
	if m.aim_view.visible:
		m.aim_view.fire()
	elif m.hud.part_box.visible:
		m._act("")
	await _wait(m, tree)

## 选技能 → 点两次目标弹出部位菜单(或瞄准浮层:准星压到该部位的热区)→ 截图 → 选部位 / 出手 → 截结果。
static func _part_shot(m: Node, tree: SceneTree, sk: String, c: Vector2i, part: String, menu_shot: String, after_shot: String) -> void:
	m.skill = ""
	m._on_skill(sk)
	m._tap(c)
	await _frames(tree, 6)
	m._tap(c)
	await _frames(tree, 8)
	if m.aim_view.visible:
		var v = m.aim_view
		v.paused = true
		v.t = 0.5
		v.point = Aim.rect(m.db, {"torso": "core", "arm": "arm_l", "leg": "leg_l"}.get(part, part), v.pr).get_center() - Aim.sway(m.db, v.t, v.pr, v.phase)
		v.queue_redraw()
		await _frames(tree, 6)
		_save(m, menu_shot)
		v.fire()
	else:
		_save(m, menu_shot)
		m._act(part)
	await _wait(m, tree)
	if after_shot != "":
		_save(m, after_shot)

static func _wait(m: Node, tree: SceneTree) -> void:
	await _frames(tree, 2)
	while m.busy:
		await tree.process_frame
	await _frames(tree, 4)

static func _frames(tree: SceneTree, n: int) -> void:
	for i in n:
		await tree.process_frame

static func _save(m: Node, path: String) -> void:
	m.get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
