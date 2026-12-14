## ITERATION-14 截图:修前墙字 / 修后人体视图+胶囊+卡片。
extends RefCounted

const X = preload("res://view/expose_shots.gd")
const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Learn = preload("res://core/learn.gd")
const Db = preload("res://core/db.gd")

static func run(m: Node, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	DirAccess.make_dir_recursive_absolute(dir + "/before")
	DirAccess.make_dir_recursive_absolute(dir + "/after")
	var tree := m.get_tree()
	await X._frames(tree, 8)
	m.detailed = true
	if dir.ends_with("/before") or dir.contains("/before"):
		await _paint_before_battle(m, tree, dir)
	else:
		await _paint_before_battle(m, tree, dir + "/before")
		await _after_battle(m, tree, dir + "/after")
	tree.quit()

static func run_game(g: Node, dir: String) -> void:
	var tree := g.get_tree()
	DirAccess.make_dir_recursive_absolute(dir)
	DirAccess.make_dir_recursive_absolute(dir + "/before")
	DirAccess.make_dir_recursive_absolute(dir + "/after")
	if dir.ends_with("/before") or dir.contains("/before"):
		await _paint_before_game(g, tree, dir)
	else:
		await _paint_before_game(g, tree, dir + "/before")
		await _after_game(g, tree, dir + "/after")
	tree.quit()

static func _paint_before_battle(m: Node, tree: SceneTree, dir: String) -> void:
	X._stage(m, [["hero", Vector2i(3, 5)], ["thug", Vector2i(3, 2)]], {})
	var h = Rules.unit(m.s, "hero")
	h.equip = ["helm", "plate"]
	m.hud.tag_box.visible = false
	if m.hud.info_scroll != null:
		m.hud.info_scroll.size = Vector2(456, 120)
		m.hud.info_scroll.position = Vector2(12, 500)
	m._on_skill("strike")
	m.hud.info.text = preload("res://view/desc.gd").skill("strike")
	if m.hud.has_method("settle_info"):
		m.hud.settle_info()
	await X._frames(tree, 6)
	X._save(m, dir + "/hud_skill_wall.png")
	print("IT14 before hud skill")
	m.skill = ""
	m.inspect_id = "thug"
	m._refresh()
	m.hud.tag_box.visible = false
	if m.hud.info_scroll != null:
		m.hud.info_scroll.size = Vector2(456, 120)
	var wall: String = preload("res://view/inspect.gd").intel(m.s, m.db, h, Rules.unit(m.s, "thug"))
	m.hud.info.text = wall if wall != "" else preload("res://view/fmt.gd").intel(m.db, Rules.unit(m.s, "thug"), preload("res://core/intel.gd").inspect(m.s, m.db, h, Rules.unit(m.s, "thug")))
	if m.hud.has_method("settle_info"):
		m.hud.settle_info()
	await X._frames(tree, 5)
	X._save(m, dir + "/intel_wall.png")
	print("IT14 before intel")
	m.hud.tag_box.visible = true
	if m.hud.has_method("layout_battle_chrome"):
		m.hud.layout_battle_chrome()

static func _after_battle(m: Node, tree: SceneTree, dir: String) -> void:
	X._stage(m, [["hero", Vector2i(3, 5)], ["thug", Vector2i(3, 2)]], {})
	var h = Rules.unit(m.s, "hero")
	h.equip = ["helm", "plate", "gauntlets", "greaves"]
	m.sel_id = h.id
	m.skill = ""
	m._refresh()
	if m.has_method("open_equip"):
		m.open_equip()
	elif m.has_method("_on_equip"):
		m._on_equip()
	await X._frames(tree, 8)
	X._save(m, dir + "/body_ally.png")
	print("IT14 after body ally")
	if m.body_view != null and m.body_view.visible:
		m.body_view.pick("helm")
		await X._frames(tree, 5)
		X._save(m, dir + "/body_helm_detail.png")
		print("IT14 after helm detail")
		m.body_view.pick("plate")
		await X._frames(tree, 5)
		X._save(m, dir + "/body_plate_seam.png")
		print("IT14 after plate seam")
		m.body_view.close()
	C.break_gear(m.db, [], h, "plate")
	m._refresh()
	m.open_equip()
	await X._frames(tree, 6)
	if m.body_view != null:
		m.body_view.pick("plate")
	await X._frames(tree, 5)
	X._save(m, dir + "/body_broken.png")
	print("IT14 after broken")
	if m.body_view != null:
		m.body_view.close()
	var th = Rules.unit(m.s, "thug")
	th.equip = ["helm", "leather"]
	C.break_gear(m.db, [], th, "leather")
	m.inspect_id = "thug"
	m._refresh()
	m.open_equip()
	await X._frames(tree, 6)
	X._save(m, dir + "/body_enemy.png")
	print("IT14 after enemy body")
	if m.body_view != null:
		m.body_view.close()
	m.inspect_id = ""
	m._on_skill("fireball" if "fireball" in h.skills else "strike")
	if not "fireball" in h.skills:
		h.skills.append("fireball")
		m._on_skill("fireball")
	m._refresh()
	await X._frames(tree, 6)
	X._save(m, dir + "/hud_capsules.png")
	print("IT14 after hud capsules")
	if m.hud.has_method("tap_tag"):
		m.hud.tap_tag("elem")
		await X._frames(tree, 4)
		X._save(m, dir + "/capsule_hint.png")
		print("IT14 after capsule hint")

static func _paint_before_game(g: Node, tree: SceneTree, dir: String) -> void:
	g.new_run(7)
	var h: Dictionary = g.run.party[0]
	h.level = 2
	var pool: Array = Learn.pool(Db.get_data(), h, g.run)
	if pool.is_empty():
		pool = ["lunge", "cleave", "bolt", "guard_stance"]
	var D = preload("res://view/desc.gd")
	var opts := []
	for sk in pool.slice(0, mini(4, pool.size())):
		opts.append({"key": "learn:%s" % sk, "h": 72, "text": "学会 " + D.skill(sk)})
	opts.append({"key": "learn_skip", "text": "放弃本次学习"})
	g.panel.show_screen("升级·学技能", "%s Lv%d 从可学池自选 1 个。装备附带技不占容量。" % [h.name, h.level], opts, 160.0)
	await X._frames(tree, 8)
	X._save(g, dir + "/learn_wall.png")
	print("IT14 before learn")
	g.panel.show_screen("装备与遗物", D.inventory(g.run), [{"key": "ok", "text": "关闭"}], 300.0, false, false)
	await X._frames(tree, 6)
	X._save(g, dir + "/bag_wall.png")
	print("IT14 before bag")

static func _after_game(g: Node, tree: SceneTree, dir: String) -> void:
	g.new_run(7)
	var h: Dictionary = g.run.party[0]
	h.level = 2
	var pool: Array = Learn.pool(Db.get_data(), h, g.run)
	if pool.is_empty():
		pool = ["lunge", "cleave", "bolt", "guard_stance"]
	g.run.pending = {"learn": [{"id": h.id, "choices": pool.slice(0, mini(4, pool.size())), "locked": []}], "after_learn": "map", "after_payload": {}}
	g.run.phase = "learn"
	g.show_phase()
	await X._frames(tree, 8)
	X._save(g, dir + "/learn_cards.png")
	print("IT14 after learn cards")
	g.bag.open(g.run)
	await X._frames(tree, 6)
	X._save(g, dir + "/bag_cards.png")
	print("IT14 after bag cards")
	if g.bag.has_method("open_body"):
		g.bag.open_body(h.id)
		await X._frames(tree, 6)
		X._save(g, dir + "/bag_body.png")
		print("IT14 after bag body")
	g.bag.close()
