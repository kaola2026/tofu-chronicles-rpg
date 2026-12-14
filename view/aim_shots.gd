## 瞄准小游戏截图(--ashot=<目录>):走真实 UI(选技能 → 点目标 → 再点确认 → 弹出瞄准浮层)。
## 截图时冻结计时并把指向点放到某区中心,再按"出手"结算。
extends RefCounted

const X = preload("res://view/expose_shots.gd")
const Rules = preload("res://core/rules.gd")
const Aim = preload("res://core/aim.gd")
const C = preload("res://core/combat.gd")

static func run(m: Node, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var tree := m.get_tree()
	await X._frames(tree, 10)
	m.detailed = true

	# 1) 皮甲碎了 → 躯干裸露 = 要害:弹出瞄准,心口热区(技巧2)
	X._stage(m, [["hero", Vector2i(3, 5)], ["archer", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
	var a = Rules.unit(m.s, "archer")
	C.break_gear(m.db, [], a, "leather")
	a.hp = 9
	m.board.sync()
	m._refresh()
	await _aim(m, tree, "strike", Vector2i(3, 4), "core", 0.6, dir + "/aim_01_overlay_core.png")
	await X._wait(m, tree)
	X._save(m, dir + "/aim_02_core_hit.png")

	# 2) 技巧 0 vs 技巧 4:同一个裸头目标,窗口/晃动/热区不同
	for spec in [["ally_mage", "aim_03_skill0.png"], ["ally_blade", "aim_04_skill4.png"]]:
		X._stage(m, [[spec[0], Vector2i(3, 5)], ["archer", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
		a = Rules.unit(m.s, "archer")
		a.equip = ["helm", "leather"]
		C.break_gear(m.db, [], a, "helm")
		m.board.sync()
		m._refresh()
		await _aim(m, tree, "strike", Vector2i(3, 4), "head", 0.5, dir + "/" + spec[1])
		await X._wait(m, tree)
	X._save(m, dir + "/aim_05_head_hit.png")

	# 3) 魔法同一套瞄准,用操控:雷打裸露躯干(元素照旧走材质反应)
	X._stage(m, [["ally_spark", Vector2i(3, 6)], ["archer", Vector2i(3, 3)], ["mage", Vector2i(7, 0)]], {})
	a = Rules.unit(m.s, "archer")
	C.break_gear(m.db, [], a, "leather")
	m.board.sync()
	m._refresh()
	await _aim(m, tree, "bolt", Vector2i(3, 3), "core", 0.4, dir + "/aim_06_magic_control.png")
	await X._wait(m, tree)

	# 4) 破绽 + 裸躯:四肢也能瞄(打脚 = 脚失能)
	X._stage(m, [["ally_monk", Vector2i(3, 5)], ["archer", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
	a = Rules.unit(m.s, "archer")
	C.break_gear(m.db, [], a, "leather")
	C.set_status(m.s, m.db, [], a, "exposed")
	m.board.sync()
	m._refresh()
	await _aim(m, tree, "strike", Vector2i(3, 4), "leg_l", 0.7, dir + "/aim_07_exposed_limbs.png")
	await X._wait(m, tree)
	X._save(m, dir + "/aim_08_leg_hit.png")

	# 5) 斩 / 刺 / 砸:同一裸躯,分区形状不同
	for row in [["twin_slash", "slash", "core", "aim_09_style_slash.png"],
			["lunge", "thrust", "core", "aim_10_style_thrust.png"],
			["strike", "smash", "core", "aim_11_style_smash.png"]]:
		X._stage(m, [["hero", Vector2i(3, 5)], ["archer", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
		var h = Rules.unit(m.s, "hero")
		if not row[0] in h.skills:
			h.skills.append(row[0])
		a = Rules.unit(m.s, "archer")
		C.break_gear(m.db, [], a, "leather")
		m.board.sync()
		m._refresh()
		await _aim(m, tree, row[0], Vector2i(3, 4), row[2], 0.5, dir + "/" + row[3])
		await X._wait(m, tree)

	# 6) 超时=打空:准星还在心口,时间耗尽
	X._stage(m, [["hero", Vector2i(3, 5)], ["archer", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
	a = Rules.unit(m.s, "archer")
	C.break_gear(m.db, [], a, "leather")
	m.board.sync()
	m._refresh()
	await _aim_timeout(m, tree, "strike", Vector2i(3, 4), dir + "/aim_12_timeout_miss.png")
	await X._wait(m, tree)
	X._save(m, dir + "/aim_13_timeout_empty.png")

	# 7) 精英/Boss 预告"瞄":玩家裸躯
	X._stage(m, [["hero", Vector2i(3, 5)], ["golem", Vector2i(3, 4)]], {})
	m.s.node = "boss"
	C.break_gear(m.db, [], Rules.unit(m.s, "hero"), "leather")
	m.board.sync()
	m._refresh()
	await X._frames(tree, 6)
	X._save(m, dir + "/aim_14_enemy_telegraph.png")

	# 8) 全屏虚拟摇杆:按下原点 + 拖动
	X._stage(m, [["hero", Vector2i(3, 5)], ["archer", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
	a = Rules.unit(m.s, "archer")
	C.break_gear(m.db, [], a, "leather")
	m.board.sync()
	m._refresh()
	await _aim_stick(m, tree, "strike", Vector2i(3, 4), dir + "/aim_15_joystick.png")

	# 9) 只有手臂裸露:四肢追击也进镜
	X._stage(m, [["hero", Vector2i(3, 5)], ["archer", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
	a = Rules.unit(m.s, "archer")
	a.equip = ["leather", "plate"]
	C.break_gear(m.db, [], a, "plate")
	m.board.sync()
	m._refresh()
	await _aim(m, tree, "strike", Vector2i(3, 4), "arm_l", 0.55, dir + "/aim_16_limb_pursuit.png")
	await X._wait(m, tree)

	# 10) 打空:0 伤,出手者没有敞门
	X._stage(m, [["hero", Vector2i(3, 5)], ["archer", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
	a = Rules.unit(m.s, "archer")
	C.break_gear(m.db, [], a, "leather")
	m.board.sync()
	m._refresh()
	await _aim_timeout(m, tree, "strike", Vector2i(3, 4), dir + "/aim_17_miss_no_opened.png")
	await X._wait(m, tree)
	X._save(m, dir + "/aim_17b_miss_board.png")

	# 11) 双镰:两条平行斩带
	X._stage(m, [["hero", Vector2i(3, 5)], ["archer", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
	var blade = Rules.unit(m.s, "hero")
	if not "twin_slash" in blade.skills:
		blade.skills.append("twin_slash")
	a = Rules.unit(m.s, "archer")
	C.break_gear(m.db, [], a, "leather")
	m.board.sync()
	m._refresh()
	await _aim(m, tree, "twin_slash", Vector2i(3, 4), "core", 0.5, dir + "/aim_18_twin_parallel.png")
	await X._wait(m, tree)

	# 12) 打开后浮层停住:确认点击/轻点不关
	X._stage(m, [["hero", Vector2i(3, 5)], ["archer", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
	a = Rules.unit(m.s, "archer")
	C.break_gear(m.db, [], a, "leather")
	m.board.sync()
	m._refresh()
	await _aim_open_only(m, tree, "strike", Vector2i(3, 4), dir + "/aim_19_stay_after_open.png")
	var v = m.aim_view
	var tap_down := InputEventMouseButton.new()
	tap_down.button_index = MOUSE_BUTTON_LEFT
	tap_down.pressed = true
	tap_down.position = Vector2(200, 400)
	v._gui_input(tap_down)
	var tap_up := InputEventMouseButton.new()
	tap_up.button_index = MOUSE_BUTTON_LEFT
	tap_up.pressed = false
	tap_up.position = Vector2(200, 400)
	v._gui_input(tap_up)
	assert(v.visible and not v.done, "轻点后浮层应还在")
	v.paused = true
	v.queue_redraw()
	await X._frames(tree, 6)
	X._save(m, dir + "/aim_20_tap_no_dismiss.png")
	v.cancel()

	# 13) 各形状虚影
	for row in [["lash", "slash", "core", "aim_21_ghost_slash.png"],
			["penta_thrust", "thrust_5", "core", "aim_22_ghost_thrust5.png"],
			["twin_slash", "twin_slash", "core", "aim_23_ghost_twin.png"],
			["strike", "smash", "core", "aim_24_ghost_smash.png"]]:
		X._stage(m, [["hero", Vector2i(3, 5)], ["archer", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
		var hh = Rules.unit(m.s, "hero")
		if not row[0] in hh.skills:
			hh.skills.append(row[0])
		a = Rules.unit(m.s, "archer")
		C.break_gear(m.db, [], a, "leather")
		m.board.sync()
		m._refresh()
		await _aim_ghost(m, tree, row[0], Vector2i(3, 4), row[2], row[1], dir + "/" + row[3])

	X._stage(m, [["hero", Vector2i(3, 5)], ["archer", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
	var hm = Rules.unit(m.s, "hero")
	if not "bolt" in hm.skills:
		hm.skills.append("bolt")
	a = Rules.unit(m.s, "archer")
	C.break_gear(m.db, [], a, "leather")
	m.board.sync()
	m._refresh()
	await _aim_ghost(m, tree, "bolt", Vector2i(3, 4), "core", "cross", dir + "/aim_25_ghost_magic.png")

	# 14) 眼孔
	X._stage(m, [["hero", Vector2i(3, 5)], ["archer", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
	var he = Rules.unit(m.s, "hero")
	if not "lunge" in he.skills:
		he.skills.append("lunge")
	he.stats.skill = 5
	a = Rules.unit(m.s, "archer")
	a.equip = ["helm", "leather"]
	m.board.sync()
	m._refresh()
	await _aim_ghost(m, tree, "lunge", Vector2i(3, 4), "eye", "thrust", dir + "/aim_27_eye_gap.png")
	X._stage(m, [["hero", Vector2i(3, 5)], ["archer", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
	he = Rules.unit(m.s, "hero")
	if not "lunge" in he.skills:
		he.skills.append("lunge")
	a = Rules.unit(m.s, "archer")
	a.equip = ["helm", "leather"]
	m.board.sync()
	m._refresh()
	await _aim(m, tree, "lunge", Vector2i(3, 4), "eye", 0.5, dir + "/aim_28_eye_hit.png")
	await X._wait(m, tree)
	X._save(m, dir + "/aim_28b_eye_board.png")

	# 15) 甲缝
	X._stage(m, [["hero", Vector2i(3, 5)], ["archer", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
	var hs = Rules.unit(m.s, "hero")
	if not "lunge" in hs.skills:
		hs.skills.append("lunge")
	hs.stats.skill = 5
	a = Rules.unit(m.s, "archer")
	a.equip = ["plate"]
	m.board.sync()
	m._refresh()
	await _aim_ghost(m, tree, "lunge", Vector2i(3, 4), "seam", "thrust", dir + "/aim_29_seam_gap.png")
	X._stage(m, [["hero", Vector2i(3, 5)], ["archer", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
	hs = Rules.unit(m.s, "hero")
	if not "lunge" in hs.skills:
		hs.skills.append("lunge")
	a = Rules.unit(m.s, "archer")
	a.equip = ["plate"]
	m.board.sync()
	m._refresh()
	await _aim(m, tree, "lunge", Vector2i(3, 4), "seam", 0.5, dir + "/aim_30_seam_hit.png")
	await X._wait(m, tree)
	X._save(m, dir + "/aim_30b_seam_board.png")

	tree.quit()

## 打开浮层,摆好虚影,截图,不结算(留给下一镜)。
static func _aim_ghost(m: Node, tree: SceneTree, sk: String, c: Vector2i, zone: String, shape: String, shot: String) -> void:
	m.skill = ""
	m._on_skill(sk)
	m._tap(c)
	await X._frames(tree, 4)
	m._tap(c)
	await X._frames(tree, 2)
	var v = m.aim_view
	assert(v.visible, "瞄准浮层没弹出")
	v.paused = true
	v.t = 0.45
	if shape != "":
		v.shape = shape
	v.point = Aim.rect(m.db, zone, v.pr, v.style).get_center()
	v.stick_on = true
	v.stick_origin = Vector2(200, 540)
	v.finger = Vector2(268, 430)
	v.queue_redraw()
	await X._frames(tree, 6)
	X._save(m, shot)
	v.stick_on = false
	v.cancel()


## 选技能 → 点两次目标 → 浮层;冻结在 at 秒,指向 zone 中心,截图,出手。
static func _aim(m: Node, tree: SceneTree, sk: String, c: Vector2i, zone: String, at: float, shot: String) -> void:
	m.skill = ""
	m._on_skill(sk)
	m._tap(c)
	await X._frames(tree, 4)
	m._tap(c)
	await X._frames(tree, 2)
	var v = m.aim_view
	assert(v.visible, "瞄准浮层没弹出")
	v.paused = true
	v.t = at
	v.point = Aim.rect(m.db, zone, v.pr, v.style).get_center()
	v.queue_redraw()
	await X._frames(tree, 6)
	X._save(m, shot)
	v.fire()

## 冻结在窗口末尾,准星压在心口,仍按超时打空(截图后 fire("miss"))。
static func _aim_timeout(m: Node, tree: SceneTree, sk: String, c: Vector2i, shot: String) -> void:
	m.skill = ""
	m._on_skill(sk)
	m._tap(c)
	await X._frames(tree, 4)
	m._tap(c)
	await X._frames(tree, 2)
	var v = m.aim_view
	assert(v.visible, "瞄准浮层没弹出")
	v.paused = true
	v.t = float(v.pr.time) - 0.05
	v.point = Aim.rect(m.db, "core", v.pr, v.style).get_center()
	v.queue_redraw()
	await X._frames(tree, 6)
	X._save(m, shot)
	v.fire("miss")

## 打开瞄准后画出摇杆(原点+拖动),不跟手指抬准星。
static func _aim_stick(m: Node, tree: SceneTree, sk: String, c: Vector2i, shot: String) -> void:
	m.skill = ""
	m._on_skill(sk)
	m._tap(c)
	await X._frames(tree, 4)
	m._tap(c)
	await X._frames(tree, 2)
	var v = m.aim_view
	assert(v.visible, "瞄准浮层没弹出")
	v.paused = true
	v.t = 0.45
	v.point = Aim.rect(m.db, "core", v.pr, v.style).get_center()
	v.stick_on = true
	v.stick_origin = Vector2(210, 520)
	v.finger = Vector2(290, 430)
	v.stick_base = v.point
	v.queue_redraw()
	await X._frames(tree, 6)
	X._save(m, shot)
	v.stick_on = false
	v.fire()

## 只打开浮层并截图,不下手。确认再点后浮层必须还在。
static func _aim_open_only(m: Node, tree: SceneTree, sk: String, c: Vector2i, shot: String) -> void:
	m.skill = ""
	m._on_skill(sk)
	m._tap(c)
	await X._frames(tree, 4)
	m._tap(c)
	await X._frames(tree, 8)
	var v = m.aim_view
	assert(v.visible and not v.done, "瞄准浮层打开后立刻关了")
	v.paused = true
	v.t = 0.35
	v.queue_redraw()
	await X._frames(tree, 6)
	X._save(m, shot)
