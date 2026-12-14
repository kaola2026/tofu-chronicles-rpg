## ITERATION-13b 截图:法师/远程开局是本职业标志招,不是重击。
extends RefCounted

const X = preload("res://view/expose_shots.gd")
const Rules = preload("res://core/rules.gd")

static func run(m: Node, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var tree := m.get_tree()
	await X._frames(tree, 8)
	m.detailed = true
	for spec in [
		["ally_spark", "spark_kit.png", ["bolt", "dodge_step"]],
		["ally_mage", "mage_kit.png", ["flame", "ward_vitals"]],
		["ally_healer", "healer_kit.png", ["light_bolt", "cover_ally", "heal"]],
		["hero_dragon", "dragon_kit.png", ["flame", "ward_vitals"]],
		["hero", "hero_kit.png", ["strike", "guard_stance"]]
	]:
		X._stage(m, [[spec[0], Vector2i(3, 5)], ["thug", Vector2i(3, 2)]], {})
		var h = Rules.unit(m.s, "hero")
		h.skills = spec[2].duplicate()
		m.sel_id = h.id
		m.skill = ""
		m._refresh()
		await X._frames(tree, 5)
		X._save(m, dir + "/" + spec[1])
		print("IT13b %s skills=%s" % [spec[0], h.skills])
	X._stage(m, [["ally_healer", Vector2i(3, 5)], ["thug", Vector2i(3, 2)]], {})
	var hh = Rules.unit(m.s, "hero")
	hh.skills = ["heal", "cover_ally"]
	m._refresh()
	m._on_skill("heal")
	m._tap(Vector2i(3, 2))
	await X._frames(tree, 6)
	X._save(m, dir + "/healer_harm.png")
	print("IT13b healer harm targets")
	tree.quit()

static func run_game(g: Node, dir: String) -> void:
	var tree := g.get_tree()
	DirAccess.make_dir_recursive_absolute(dir)
	g.show_start()
	await X._frames(tree, 6)
	X._save(g, dir + "/start_select.png")
	print("IT13b start opts=%d" % g.panel.box.get_child_count())
	tree.quit()
