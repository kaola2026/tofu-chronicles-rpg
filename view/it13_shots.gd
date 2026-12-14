## ITERATION-13 截图:五条防御招 + 开局一攻一防。
extends RefCounted

const X = preload("res://view/expose_shots.gd")
const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Board = preload("res://core/board.gd")

static func run(m: Node, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var tree := m.get_tree()
	await X._frames(tree, 8)
	m.detailed = true

	X._stage(m, [["hero", Vector2i(3, 5)], ["thug", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
	var h = Rules.unit(m.s, "hero")
	for sk in ["guard_stance", "ward_vitals", "cover_ally", "patch_gear", "dodge_step"]:
		if not sk in h.skills:
			h.skills.append(sk)
	m._refresh()
	await X._frames(tree, 4)
	X._save(m, dir + "/start_kits.png")
	print("IT13 skills=%s" % [h.skills])

	m._on_skill("guard_stance")
	m._refresh()
	await X._frames(tree, 4)
	X._save(m, dir + "/guard_desc.png")
	await X._cast(m, tree, "guard_stance", h.pos, "")
	var th = Rules.unit(m.s, "thug")
	th.acted = false
	m.sel_id = "thug"
	m._refresh()
	await X._cast(m, tree, "strike", h.pos, dir + "/guard_parry.png")
	print("IT13 guard exposed=%s" % C.has(m.s, th, "exposed"))

	X._stage(m, [["hero", Vector2i(3, 5)], ["archer", Vector2i(3, 4)], ["mage", Vector2i(7, 0)]], {})
	h = Rules.unit(m.s, "hero")
	if not "ward_vitals" in h.skills:
		h.skills.append("ward_vitals")
	var a = Rules.unit(m.s, "archer")
	C.break_gear(m.db, [], a, "leather")
	a.max_hp = 40
	a.hp = 16
	if not "ward_vitals" in a.skills:
		a.skills.append("ward_vitals")
	a.acted = false
	Rules.apply(m.s, {"type": "skill", "id": "archer", "skill": "ward_vitals", "target": a.pos})
	m.board.sync()
	m._refresh()
	await X._cast(m, tree, "strike", a.pos, dir + "/ward_vitals.png")
	print("IT13 ward hp=%d texts" % a.hp)

	X._stage(m, [["hero", Vector2i(3, 5)], ["ally_tree", Vector2i(2, 5)], ["thug", Vector2i(3, 4)]], {})
	var tree_u = Rules.unit(m.s, "ally_tree")
	if not "cover_ally" in tree_u.skills:
		tree_u.skills.append("cover_ally")
	m.sel_id = "ally_tree"
	m._refresh()
	await X._cast(m, tree, "cover_ally", Vector2i(3, 5), dir + "/cover_ally.png")
	print("IT13 cover=%s" % tree_u.get("cover_for", ""))

	X._stage(m, [["hero_dwarf", Vector2i(3, 5)], ["thug", Vector2i(7, 0)]], {})
	h = Rules.unit(m.s, "hero")
	if not "patch_gear" in h.skills:
		h.skills.append("patch_gear")
	C.break_gear(m.db, [], h, "oiled")
	m.board.sync()
	m._refresh()
	m._on_skill("patch_gear")
	await X._frames(tree, 4)
	X._save(m, dir + "/patch_gear.png")
	print("IT13 patch broken=%s" % [h.broken])

	X._stage(m, [["hero", Vector2i(3, 5)], ["thug", Vector2i(4, 4)]], {})
	h = Rules.unit(m.s, "hero")
	if not "dodge_step" in h.skills:
		h.skills.append("dodge_step")
	m._refresh()
	await X._cast(m, tree, "dodge_step", Vector2i(3, 4), dir + "/dodge_step.png")
	print("IT13 dodge pos=%s st=%s" % [str(h.pos), str(h.st)])

	tree.quit()

static func run_game(g: Node, dir: String) -> void:
	var tree := g.get_tree()
	DirAccess.make_dir_recursive_absolute(dir)
	g.show_start()
	await X._frames(tree, 6)
	X._save(g, dir + "/start_select.png")
	print("IT13 start opts=%d" % g.panel.box.get_child_count())
	tree.quit()
