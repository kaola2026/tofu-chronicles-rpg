## 一局模式截图(--gshot=<目录> [--seed=N]):从真实开局出发,战斗由贪心脚本(tools/autoplay.gd)代打,
## 走完第1层→第2层。途中对治疗/束缚/部位选择等真实局面做"演示操作"(经由 UI 输入)并截图。
extends RefCounted

const Auto = preload("res://tools/autoplay.gd")
const Run = preload("res://core/run.gd")
const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const B = preload("res://core/binds.gd")
const C = preload("res://core/combat.gd")
const Unlock = preload("res://core/unlock.gd")
const Rw = preload("res://core/rewards.gd")
const PREFER := ["event", "shop", "elite", "chest", "battle", "camp", "boss"]

static func bias_only(g: Node, dir: String) -> void:
	g.new_run(6)
	for u in g.run.party:
		u.tags = ["fire"]
		u.skills = ["flame", "fireball", "analyze"]
	g.show_map()
	await _frames(g.get_tree(), 4)
	var Bias = preload("res://core/relic_bias.gd")
	var w: Dictionary = Bias.weights(g.run)
	var lines: Array = ["遗物偏置(调试,玩家不可见)", "队伍 tags: fire"]
	var items: Array = w.keys()
	items.sort_custom(func(a, b): return int(w[a]) > int(w[b]))
	var db = preload("res://core/db.gd").get_data()
	for id in items.slice(0, 8):
		lines.append("%s  权重%d  %s" % [db.relics[id].name, w[id], str(db.relics[id].get("tags", []))])
	g.open_bag()
	g.bag.body.text = "\n".join(lines)
	await _frames(g.get_tree(), 6)
	_save(g, dir + "/b_relic_bias_debug.png")
	g.get_tree().quit()

static func bag_only(g: Node, dir: String) -> void:
	g.new_run(6)
	g.run.relics = ["nest", "anvil", "kettle", "noose", "leaf", "mudboots"]
	g.show_map()
	await _frames(g.get_tree(), 8)
	g.open_bag()
	await _frames(g.get_tree(), 6)
	_save(g, dir + "/b_bag_relics.png")
	g.get_tree().quit()

## 营地手工修理 vs 商店付费修理 + 宝石孔(--only=repair):走真实界面按钮。
static func repair_only(g: Node, dir: String) -> void:
	var tree := g.get_tree()
	DirAccess.make_dir_recursive_absolute(dir)
	g.new_run(6)
	var u: Dictionary = g.run.party[0]
	u.equip = ["leather", "helm", "plate"]
	u.broken = {"leather": true, "helm": true, "plate": true}
	u.hp = u.max_hp / 2
	g.run.pending = {"type": "camp"}
	g.run.phase = "camp"
	g.show_phase()
	await _frames(tree, 6)
	_save(g, dir + "/repair_01_camp.png")
	g._on_choice("repair")
	await _frames(tree, 6)
	_save(g, dir + "/repair_02_camp_manual_result.png")
	g.run.gems = ["rough"]
	g.run.gold = 120
	g.run.pending = {"type": "shop", "stock": Rw.shop_stock(g.run, "shots")}
	g.run.phase = "shop"
	g.show_phase()
	await _frames(tree, 6)
	_save(g, dir + "/repair_03_shop_paid_and_sockets.png")
	g._on_choice("si:%s:plate" % u.id)
	await _frames(tree, 6)
	_save(g, dir + "/repair_04_socket_upgrade_repair.png")
	tree.quit()

## 精英/Boss 战前教程(--only=tip)。
## 事件经验升级后必须进入与战后相同的学技能界面。
static func event_learn_only(g: Node, dir: String) -> void:
	var tree := g.get_tree()
	DirAccess.make_dir_recursive_absolute(dir)
	g.new_run(5)
	var u: Dictionary = g.run.party[0]
	u.xp = 0
	u.level = 1
	if g.run.party.size() > 1:
		g.run.party[1].hp = 2
	u.hp = u.max_hp
	g.run.gold = 50
	var Ev = preload("res://core/events.gd")
	g.run.pending = {"type": "event", "id": "knight", "plan": Ev.plan(g.run, "knight")}
	g.run.phase = "event"
	g.show_phase()
	await _frames(tree, 8)
	_save(g, dir + "/ev_knight_before.png")
	g._on_choice("e:1")
	await _frames(tree, 8)
	_save(g, dir + "/ev_knight_result.png")
	g._on_choice("ok")
	await _frames(tree, 8)
	_save(g, dir + "/ev_knight_learn.png")
	tree.quit()

static func tip_only(g: Node, dir: String) -> void:
	var tree := g.get_tree()
	DirAccess.make_dir_recursive_absolute(dir)
	g.new_run(7)
	var eid := -1
	for n in g.run.map.nodes:
		if n.type == "elite":
			eid = n.id
			break
	if eid < 0:
		eid = g.run.map.nodes.filter(func(n): return n.type == "boss")[0].id
	g._on_node(eid)
	await _frames(tree, 8)
	_save(g, dir + "/aim_tip_enemy.png")
	g.get_tree().quit()

static func run(g: Node, dir: String) -> void:
	if g._arg("only") == "repair":
		repair_only(g, dir)
		return
	if g._arg("only") == "bag":
		bag_only(g, dir)
		return
	if g._arg("only") == "bias":
		bias_only(g, dir)
		return
	if g._arg("only") == "tip":
		tip_only(g, dir)
		return
	if g._arg("only") == "eventlearn":
		event_learn_only(g, dir)
		return

	var tree := g.get_tree()
	Unlock.path = "user://shots_progress.json"
	if FileAccess.file_exists(Unlock.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Unlock.path))
	g.show_start()
	await _frames(tree, 10)
	_save(g, dir + "/r1_start.png")
	g._on_choice("go")
	var rng_seed := int(g._arg("seed")) if g._arg("seed") != "" else 11
	g.new_run(rng_seed)
	await _frames(tree, 10)
	_save(g, dir + "/f1_map.png")
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var seen := {}
	var guard := 0
	while not g.run.phase in ["victory", "lost"] and guard < 120:
		guard += 1
		var f := "f%d_" % g.run.floor
		match g.run.phase:
			"map":
				var av: Array = Run.available(g.run)
				av.sort_custom(func(a, b): return PREFER.find(Run.node(g.run, a).type) < PREFER.find(Run.node(g.run, b).type))
				g._on_node(av[0])
				await _frames(tree, 8)
				if g.run.phase == "aim_tip":
					_once(g, dir, seen, "aim_tip", "aim_tip_enemy.png")
					g._on_choice("tip_ok")
					await _frames(tree, 6)
				if g.run.phase == "battle":
					await _battle(g, tree, dir, seen, rng)
					await _frames(tree, 8)
					if g.run.phase != "lost":
						_once(g, dir, seen, "result", "r5_battle_result.png")
						g._on_choice("ok")
						await _frames(tree, 4)
						while g.run.phase == "learn":
							if not seen.has("learn"):
								seen.learn = true
								_save(g, dir + "/b_learn_skills.png")
							var item: Dictionary = g.run.pending.learn[0]
							var Learn = preload("res://core/learn.gd")
							var dbx = preload("res://core/db.gd").get_data()
							var u = null
							for m in g.run.party:
								if m.id == item.id:
									u = m
							if str(item.get("mode", "")) == "tree":
								preload("res://core/tree.gd").autopilot(g.run)
							else:
								if u.skills.size() >= Learn.cap(dbx):
									var fgt: Array = Learn.forgettable(dbx, u)
									if not fgt.is_empty():
										g._on_choice("forget:" + fgt[0])
										await _frames(tree, 2)
								g._on_choice("learn:" + item.choices[0])
							await _frames(tree, 4)
			"shop":
				await _frames(tree, 4)
				_once(g, dir, seen, f + "shop", f + "shop.png")
				if not seen.has("map_shop"):
					seen.map_shop = true
					g._on_choice("map")
					await _frames(tree, 6)
					_save(g, dir + "/m_map_overlay_shop.png")
					g.overlay.close()
				if not seen.has("bag_shop"):
					seen.bag_shop = true
					g._on_choice("bag")
					await _frames(tree, 4)
					_save(g, dir + "/b_bag_shop.png")
					g.bag.close()
				if g.run.relics.size() > 0 and not seen.has("bag_relic"):
					seen.bag_relic = true
					g._on_choice("bag")
					await _frames(tree, 4)
					_save(g, dir + "/b_bag_relics.png")
					g.bag.close()
				var st: Array = g.run.pending.stock
				for i in st.size():
					if st[i].kind == "relic" and g.run.gold >= int(st[i].price):
						g._on_choice("b:%d" % i)
						await _frames(tree, 4)
						_once(g, dir, seen, "bought", f + "shop_bought.png")
				g._on_choice("leave")
			"event":
				await _frames(tree, 4)
				var en: String = g.run.pending.id
				_once(g, dir, seen, "ev_" + en, "ev_%s.png" % en)
				var k := 0
				while not Rw.can_choose(g.run, k):
					k += 1
				g._on_choice("e:%d" % k)
				await _frames(tree, 4)
				_once(g, dir, seen, "evr_" + en, "ev_%s_result.png" % en)
				g._on_choice("ok")
				await _frames(tree, 4)
				while g.run.phase == "learn":
					if not seen.has("ev_learn"):
						seen.ev_learn = true
						_save(g, dir + "/ev_levelup_learn.png")
					var item: Dictionary = g.run.pending.learn[0]
					var Learn = preload("res://core/learn.gd")
					var dbx = preload("res://core/db.gd").get_data()
					var uu = null
					for m in g.run.party:
						if m.id == item.id:
							uu = m
					if str(item.get("mode", "")) == "tree":
						preload("res://core/tree.gd").autopilot(g.run)
					else:
						if uu != null and uu.skills.size() >= Learn.cap(dbx):
							var fgt: Array = Learn.forgettable(dbx, uu)
							if not fgt.is_empty():
								g._on_choice("forget:" + fgt[0])
								await _frames(tree, 2)
						g._on_choice("learn:" + item.choices[0])
					await _frames(tree, 4)
			"chest":
				g._on_choice("ok")
			"camp":
				await _frames(tree, 4)
				_once(g, dir, seen, "camp", "camp.png")
				g._on_choice("rest")
				await _frames(tree, 4)
				_once(g, dir, seen, "campr", "camp_result.png")
				g._on_choice("ok")
			"drop":
				await _frames(tree, 6)
				_save(g, dir + "/" + f + "boss_drop.png")
				g._on_choice("x:%d" % mini(2, g.run.pending.drops.size() - 1))
				await _frames(tree, 4)
				if g.run.phase == "drop":
					g._on_choice("u:" + g.run.party[0].id)
			"recruit":
				await _frames(tree, 4)
				_save(g, dir + "/" + f + "recruit.png")
				var rc: Array = g.run.pending.recruits
				g._on_choice("r:" + (rc[rc.find("ally_healer")] if "ally_healer" in rc else rc[0]))
			"cleared":
				await _frames(tree, 6)
				_save(g, dir + "/f1_cleared.png")
				g._on_choice("next")
				await _frames(tree, 10)
				_save(g, dir + "/f2_map.png")
		await _frames(tree, 4)
	await _frames(tree, 6)
	_save(g, dir + "/end_" + g.run.phase + ".png")
	print("GSHOT done floor=%d phase=%s relics=%s party=%s" % [g.run.floor, g.run.phase, g.run.relics, g.run.party.map(func(u): return u.tpl)])
	tree.quit()

static func _battle(g: Node, tree: SceneTree, dir: String, seen: Dictionary, rng: RandomNumberGenerator) -> void:
	var m: Node = g.main
	var s: Dictionary = m.s
	var boss: bool = s.node == "boss"
	var f := "f%d_" % g.run.floor
	await _frames(tree, 8)
	_once(g, dir, seen, "battle" + f, f + "battle.png")
	if boss:
		_save(g, dir + "/" + f + "boss.png")
	var turn := 0
	while s.over == "" and turn < 60:
		turn += 1
		await _demos(g, m, s, tree, dir, seen)
		if turn == 1 and not seen.has("path") and m.route.is_empty():
			var st: Array = m._next_steps(m.hero())
			if not st.is_empty():
				seen.path = true
				m._tap(st[0], false)
				await _frames(tree, 4)
				_save(g, dir + "/b_path_preview.png")
				m.route = []
				m._refresh()
		if turn == 1 and not seen.has("bag_battle"):
			seen.bag_battle = true
			m.hud.bag_btn.pressed.emit()
			await _frames(tree, 4)
			_save(g, dir + "/b_bag_battle.png")
			g.bag.close()
		if turn == 2 and not seen.has("map_battle"):
			seen.map_battle = true
			m.hud.map_btn.pressed.emit()
			await _frames(tree, 6)
			_save(g, dir + "/m_map_overlay_battle.png")
			g.overlay.close()
			await _frames(tree, 2)
			_save(g, dir + "/m_after_close_battle.png")
		if s.over == "":
			Auto.team_turn(s, rng)
		m.board.sync()
		m._refresh()
		if boss and turn == 3:
			await _frames(tree, 6)
			_save(g, dir + "/" + f + "boss_turn3.png")
		if s.over != "":
			break
		m._on_end()
		while m.busy:
			await tree.process_frame
	if s.over == "":
		print("GSHOT battle timeout")
		g.get_tree().quit()
		return
	m._check_over()
	while g.main != null:
		await tree.process_frame

## 通过 UI 对真实局面做一次演示操作并截图(每种只做一次)。
static func _demos(g: Node, m: Node, s: Dictionary, tree: SceneTree, dir: String, seen: Dictionary) -> void:
	var db: Dictionary = m.db
	var mine: Array = s.units.filter(func(u): return u.team == "player" and u.hp > 0 and not u.acted)
	# 1) 被束缚的我方单位:技能变灰
	for u in mine:
		if not seen.has("bound") and u.skills.any(func(k): return B.blocked_by(s, db, u, db.skills[k]) != ""):
			seen.bound = true
			m.sel_id = u.id
			m._refresh()
			await _frames(tree, 4)
			_save(g, dir + "/b_bound_skills.png")
	# 2) 治疗
	for u in mine:
		if seen.has("heal") or not "heal" in u.skills or not Rules.ready(s, u, "heal"):
			continue
		var tg: Array = Rules.targets(s, u, "heal").filter(func(c): var t = Board.unit_at(s, c); return t != null and t.hp < t.max_hp - 3)
		if tg.is_empty():
			continue
		seen.heal = true
		await _use(g, m, tree, dir, u.id, "heal", tg[0], "b_heal")
		return
	# 3) 束缚技
	for u in mine:
		for sk in ["leg_sweep", "head_bash", "arm_lock"]:
			if seen.has("bindsk") or not sk in u.skills or not Rules.ready(s, u, sk):
				continue
			var tg: Array = Rules.targets(s, u, sk).filter(func(c): var t = Board.unit_at(s, c); return t != null and t.team == "enemy" and B.why_not(db, t, db.skills[sk].bind) == "")
			if tg.is_empty():
				continue
			seen.bindsk = true
			await _use(g, m, tree, dir, u.id, sk, tg[0], "b_bind")
			return
	# 4) 破绽目标的部位选择
	for u in mine:
		for sk in u.skills:
			if seen.has("parts") or db.skills[sk].kind != "melee" or db.skills[sk].has("bind") or not Rules.ready(s, u, sk):
				continue
			for c in Rules.targets(s, u, sk):
				var t = Board.unit_at(s, c)
				if t != null and t.team == "enemy" and not C.aim_parts(s, db, t).is_empty():
					seen.parts = true
					m.sel_id = u.id
					m._on_skill(sk)
					m._tap(c)
					m._tap(c)
					await _frames(tree, 6)
					_save(g, dir + "/b_part_chooser.png")
					m._act("arm" if B.has_part(db, t, "arm") else "leg")
					while m.busy:
						await tree.process_frame
					await _frames(tree, 4)
					_save(g, dir + "/b_part_after.png")
					return
	# 6) 正面打持盾敌人:预览显示"会被盾挡"(只预览,不确认)
	for u in mine:
		if seen.has("shield") or not "strike" in u.skills or not Rules.ready(s, u, "strike"):
			continue
		for c in Rules.targets(s, u, "strike"):
			var t = Board.unit_at(s, c)
			if t == null or t.team != "enemy" or not C.has_shield(db, t):
				continue
			var pv: Dictionary = Rules.preview(s, {"type": "skill", "id": u.id, "skill": "strike", "target": c, "part": ""})
			if pv.ev.any(func(e): return e.get("blocked", false)):
				seen.shield = true
				m.sel_id = u.id
				m._on_skill("strike")
				m._tap(c)
				await _frames(tree, 6)
				_save(g, dir + "/b_shield_preview.png")
				m._on_skill("strike")
				break
	# 5) 被束缚的敌人情报
	for t in s.units:
		if not seen.has("enemy_bound") and t.team == "enemy" and t.hp > 0 and not B.parts(s, db, t).is_empty():
			seen.enemy_bound = true
			m._tap(t.pos)
			await _frames(tree, 4)
			_save(g, dir + "/b_enemy_bound_intel.png")
			m._tap(t.pos)

static func _use(g: Node, m: Node, tree: SceneTree, dir: String, id: String, sk: String, c: Vector2i, name: String) -> void:
	m.sel_id = id
	m._on_skill(sk)
	m._tap(c)
	await _frames(tree, 6)
	_save(g, dir + "/" + name + "_preview.png")
	m._tap(c)
	if m.hud.has_method("show_parts") and m.busy == false and m.skill != "":
		m._act("")
	while m.busy:
		await tree.process_frame
	await _frames(tree, 4)
	_save(g, dir + "/" + name + "_done.png")

static func _once(g: Node, dir: String, seen: Dictionary, k: String, f: String) -> void:
	if seen.has(k):
		return
	seen[k] = true
	_save(g, dir + "/" + f)

static func _frames(tree: SceneTree, n: int) -> void:
	for i in n:
		await tree.process_frame

static func _save(g: Node, path: String) -> void:
	g.get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
