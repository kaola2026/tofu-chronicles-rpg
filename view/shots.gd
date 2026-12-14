## 截图脚本(仅 --shot=<目录> 时启用):每张都从真实开局出发,只挪位置/设血量后用真实操作。
extends RefCounted

static func run(m: Node, dir: String) -> void:
	var tree := m.get_tree()
	await _frames(tree, 20)
	_save(m, dir + "/1_start.png")
	m.open_menu()
	await _frames(tree, 6)
	_save(m, dir + "/2_menu.png")
	m._on_menu("_cancel")
	m._tap(Vector2i(1, 2))
	await _frames(tree, 6)
	_save(m, dir + "/3_dwarf_intel_move.png")
	m.hud.enemy_skill_pressed.emit("strike")
	await _frames(tree, 6)
	_save(m, dir + "/4_dwarf_threat.png")
	m._tap(Vector2i(1, 2))
	# 盾:从正面(下方)助跑攻击 -> 被挡
	_place(m, Vector2i(1, 5))
	await _cast(m, tree, "strike", Vector2i(1, 2), dir + "/5_shield_front_preview.png")
	# 侧面助跑 -> 绕过盾
	m.restart()
	_place(m, Vector2i(4, 2))
	await _cast(m, tree, "strike", Vector2i(1, 2), dir + "/6_runup_flank_preview.png")
	_save(m, dir + "/7_runup_flank_hit.png")
	# 史莱姆分裂
	m.restart()
	m.Rules.unit(m.s, "slime").hp = 9
	_place(m, Vector2i(5, 4))
	await _cast(m, tree, "bolt", Vector2i(5, 1), "")
	_save(m, dir + "/8_slime_split.png")
	# 矮人角色:土墙
	m.character = "hero_dwarf"
	m.restart()
	await _frames(tree, 6)
	_save(m, dir + "/9_dwarf_start.png")
	await _cast(m, tree, "earthwall", Vector2i(4, 5), dir + "/10_earthwall_preview.png")
	m._tap(Vector2i(4, 5))
	await _frames(tree, 6)
	_save(m, dir + "/11_earthwall_tile_info.png")
	# 龙人角色:冰冻水洼 -> 冰
	m.character = "hero_dragon"
	m.restart()
	await _cast(m, tree, "freeze", Vector2i(2, 6), dir + "/12_freeze_preview.png")
	_save(m, dir + "/13_ice.png")
	tree.quit()

static func _place(m: Node, c: Vector2i) -> void:
	m.hero().pos = c
	m.board.sync()
	m._refresh()

## 选技能+目标 -> 截预览(shot 非空) -> 确认并等动画播完。
static func _cast(m: Node, tree: SceneTree, sk: String, c: Vector2i, shot: String) -> void:
	m.skill = ""
	m._on_skill(sk)
	m._tap(c)
	await _frames(tree, 8)
	if shot != "":
		_save(m, shot)
	m._tap(c)
	if m.hud.part_box.visible:
		m._act("")
	await _frames(tree, 2)
	while m.busy:
		await tree.process_frame
	await _frames(tree, 6)

static func _frames(tree: SceneTree, n: int) -> void:
	for i in n:
		await tree.process_frame

static func _save(m: Node, path: String) -> void:
	m.get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
