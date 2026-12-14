## ITERATION-12 截图:普通/处决两种状态的说明,以及突刺小点 vs 横斩宽浅斜线 vs 魔法对照。
extends RefCounted

const X = preload("res://view/expose_shots.gd")
const Rules = preload("res://core/rules.gd")
const Aim = preload("res://core/aim.gd")
const C = preload("res://core/combat.gd")
const AShot = preload("res://view/aim_shots.gd")

static func run(m: Node, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var tree := m.get_tree()
	await X._frames(tree, 8)
	m.detailed = true

	_prep(m, ["lunge", "cleave", "bolt", "inferno"])
	m._on_skill("lunge")
	m._refresh()
	await X._frames(tree, 6)
	X._save(m, dir + "/lunge_desc.png")
	print("IT12 lunge desc=%s" % m.hud.info.text.replace("\n", " | "))

	m._on_skill("cleave")
	m._refresh()
	await X._frames(tree, 4)
	X._save(m, dir + "/cleave_desc.png")
	print("IT12 cleave desc=%s" % m.hud.info.text.replace("\n", " | "))

	_prep(m, ["lunge", "cleave", "bolt", "inferno"], true)
	await AShot._aim_ghost(m, tree, "lunge", Vector2i(3, 4), "eye", "", dir + "/lunge_execute.png")
	print("IT12 lunge aim shape=%s r=%s" % [m.aim_view.shape, m.aim_view.exec.get("size", "")])

	_prep(m, ["lunge", "cleave", "bolt", "inferno"], true)
	await AShot._aim_ghost(m, tree, "cleave", Vector2i(3, 4), "core", "", dir + "/cleave_execute.png")
	print("IT12 cleave aim shape=%s size=%s" % [m.aim_view.shape, m.aim_view.exec.get("size", "")])

	_prep(m, ["lunge", "cleave", "bolt", "inferno"], false)
	var a = Rules.unit(m.s, "archer")
	C.break_gear(m.db, [], a, "leather")
	m.board.sync()
	m._refresh()
	await AShot._aim_ghost(m, tree, "bolt", Vector2i(3, 4), "core", "", dir + "/bolt_execute.png")

	_prep(m, ["lunge", "cleave", "bolt", "inferno"], false)
	a = Rules.unit(m.s, "archer")
	C.break_gear(m.db, [], a, "leather")
	C.set_status(m.s, m.db, [], a, "exposed")
	m.board.sync()
	m._refresh()
	await AShot._aim_ghost(m, tree, "inferno", Vector2i(3, 4), "core", "", dir + "/inferno_execute.png")
	print("IT12 inferno aim shape=%s" % m.aim_view.shape)

	tree.quit()

static func _prep(m: Node, skills: Array, helm := false) -> void:
	X._stage(m, [["hero", Vector2i(3, 5)], ["archer", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
	var h = Rules.unit(m.s, "hero")
	for sk in skills:
		if not sk in h.skills:
			h.skills.append(sk)
	var a = Rules.unit(m.s, "archer")
	if helm:
		a.equip = ["helm", "leather"]
	m.skill = ""
	m.picked = null
	m.board.sync()
	m._refresh()
