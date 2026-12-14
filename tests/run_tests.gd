## headless 规则测试:godot --headless --path . -s tests/run_tests.gd
extends SceneTree

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const AI = preload("res://core/ai.gd")
const Db = preload("res://core/db.gd")
const Spawn = preload("res://core/spawn.gd")
const Ranges = preload("res://core/ranges.gd")

var fails := 0

func _init() -> void:
	for t in ["t_wet_shock", "t_wall_expose", "t_giant_heavy", "t_treant_resist", "t_parts", "t_disable", "t_fire_spread", "t_easy", "t_enemy_turn", "t_quake", "t_root", "t_anchor", "t_regen", "t_bark", "t_wet_caster", "t_retreat", "t_move_floor", "t_analyze", "t_friendly_fire", "t_ai_quake", "t_ai_anchor", "t_undo", "t_undo_replay", "t_move_range", "t_threat", "t_splash_ground", "t_bolt_wall", "t_slam_wall", "t_dash_wall", "t_mud", "t_mud_cost", "t_flame", "t_fire_dries"]:
		var before := fails
		call(t)
		print(("PASS " if fails == before else "FAIL ") + t)
	for f in ["res://tests/run_tests2.gd", "res://tests/run_tests3.gd", "res://tests/run_tests4.gd", "res://tests/run_tests5.gd", "res://tests/run_tests6.gd", "res://tests/run_tests7.gd", "res://tests/run_tests8.gd", "res://tests/run_tests9.gd", "res://tests/run_tests10.gd", "res://tests/run_tests11.gd", "res://tests/run_tests12.gd", "res://tests/run_tests13.gd", "res://tests/run_tests14.gd", "res://tests/run_tests14b.gd", "res://tests/run_tests_st0.gd", "res://tests/run_tests_radar.gd", "res://tests/run_tests_relic_cost.gd", "res://tests/run_tests_shop_mend.gd", "res://tests/run_tests17_5.gd", "res://tests/run_tests19e.gd", "res://tests/run_tests_triad_hud.gd", "res://tests/run_tests_shield.gd", "res://tests/run_tests_helm.gd", "res://tests/run_tests_ice_volt.gd", "res://tests/run_tests_material.gd", "res://tests/run_tests_extra_mats.gd", "res://tests/run_tests_burn_mud.gd", "res://tests/run_tests_wet.gd", "res://tests/run_tests_relic_dual.gd", "res://tests/run_tests_relic_party.gd", "res://tests/run_tests_event_tradeoff.gd", "res://tests/run_tests_relic_phys.gd", "res://tests/run_tests_tradeoff2.gd", "res://tests/run_tests_relic_aim.gd", "res://tests/run_tests_tradeoff3.gd", "res://tests/run_tests_tradeoff4.gd", "res://tests/run_tests_relic_elem.gd", "res://tests/run_tests_relic_armor.gd", "res://tests/run_tests_event_tradeoff5.gd", "res://tests/run_tests_relic_wound.gd", "res://tests/run_tests_event_tradeoff6.gd", "res://tests/run_tests_relic_camp.gd", "res://tests/run_tests_event_tradeoff7.gd", "res://tests/run_tests_relic_pet.gd", "res://tests/run_tests_relic_map.gd", "res://tests/run_tests_event_tradeoff8.gd", "res://tests/run_tests_part_cripple.gd", "res://tests/run_tests_event_tradeoff9.gd", "res://tests/run_tests_event_tradeoff10.gd", "res://tests/run_tests_event_tradeoff11.gd", "res://tests/run_tests_event_tradeoff12.gd", "res://tests/run_tests_event_tradeoff13.gd", "res://tests/run_tests_event_tradeoff14.gd", "res://tests/run_tests_event_tradeoff15.gd", "res://tests/run_tests_event_tradeoff16.gd", "res://tests/run_tests_event_tradeoff17.gd", "res://tests/run_tests_event_tradeoff18.gd", "res://tests/run_tests_event_tradeoff19.gd", "res://tests/run_tests_relic_scout.gd", "res://tests/run_tests_relic_guard.gd", "res://tests/run_tests_relic_tempo.gd", "res://tests/run_tests_relic_shop.gd", "res://tests/run_tests_dent_tell.gd", "res://tests/run_tests_event_lasting.gd", "res://tests/run_tests_camp_swap.gd", "res://tests/run_tests_skill_relic_filter.gd"]:
		var sc = load(f)
		if sc == null or not sc.can_instantiate():
			check(false, "无法加载 " + f)
			continue
		sc.new().run(self)
	await load("res://tests/run_tests_start_fit.gd").new().measure(self)
	await load("res://tests/run_tests_shop_title.gd").new().measure(self)
	await load("res://tests/run_tests_inspect_chrome.gd").new().measure(self)
	await load("res://tests/run_tests_learn_peek.gd").new().measure(self)
	print("RESULT: %s (%d fails)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails else 0)

func check(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("  x " + msg)

## 空白场地,只放指定单位(spec[0]=units.json 模板名,玩家模板 id 为 hero)。
func arena(units: Array) -> Dictionary:
	var s := Rules.new_game("normal", {"level": "plain"})
	for row in s.tiles:
		for t in row:
			t.type = "floor"
	s.units = []
	for spec in units:
		Spawn.spawn(s, Db.get_data(), spec[0], spec[1])
	return s

func skill(s, id, sk, c, part := "") -> Dictionary:
	return Rules.apply(s, {"type": "skill", "id": id, "skill": sk, "target": c, "part": part})

func t_wet_shock():
	var s := arena([["hero", Vector2i(0, 0)], ["mage", Vector2i(3, 0)]])
	var m = Rules.unit(s, "mage")
	var dry := Rules.preview(s, {"type": "skill", "id": "hero", "skill": "bolt", "target": m.pos})
	var dry_hp: int = Rules.unit(s, "mage").hp - _hp_after(s, dry, "mage")
	Board.tile(s, Vector2i(3, 0)).type = "puddle"
	C.enter_cell(s, Db.get_data(), [], m)
	check(C.has(s, m, "wet"), "站水洼变湿")
	var hp0: int = m.hp
	skill(s, "hero", "bolt", m.pos)
	check(C.has(s, m, "shocked") and C.has(s, m, "exposed"), "湿+雷 -> 触电+破绽")
	check(hp0 - m.hp == dry_hp * 2, "伤害翻倍 %d vs %d" % [hp0 - m.hp, dry_hp])

func _hp_after(_s, res, id) -> int:
	var hp := Rules.unit(_s, id).hp as int
	for e in res.ev:
		if e.t == "dmg" and e.id == id:
			hp -= e.n
	return hp

func t_wall_expose():
	var s := arena([["hero", Vector2i(1, 3)], ["mage", Vector2i(4, 3)]])
	Board.tile(s, Vector2i(7, 3)).type = "wall"
	var r := skill(s, "hero", "strike", Vector2i(4, 3))
	var m = Rules.unit(s, "mage")
	check(m.pos == Vector2i(6, 3), "撞墙停在墙前 %s" % m.pos)
	check(C.has(s, m, "exposed"), "撞墙破绽")
	check(r.ev.any(func(e): return e.t == "knock" and e.wall), "有撞墙事件")
	# 破绽持续到玩家下一回合,再下一回合消失
	Rules.end_round(s)
	check(C.has(s, m, "exposed"), "下一回合仍破绽")
	Rules.end_round(s)
	check(not C.has(s, m, "exposed"), "之后破绽消失")

func t_giant_heavy():
	var s := arena([["hero", Vector2i(0, 3)], ["giant", Vector2i(4, 3)], ["mage", Vector2i(0, 5)]])
	skill(s, "hero", "strike", Vector2i(4, 3))
	check(Rules.unit(s, "giant").pos == Vector2i(5, 3), "巨人被冲刺 3 格只退 1 格")
	var s2 := arena([["hero", Vector2i(0, 3)], ["mage", Vector2i(4, 3)]])
	skill(s2, "hero", "strike", Vector2i(4, 3))
	check(Rules.unit(s2, "mage").pos.x == 7, "人类同样冲量退 3+ 格(到边)")
	var s3 := arena([["hero", Vector2i(3, 3)], ["giant", Vector2i(4, 3)]])
	skill(s3, "hero", "strike", Vector2i(4, 3))
	check(Rules.unit(s3, "giant").pos == Vector2i(4, 3), "站立撞击推不动巨人")

func t_treant_resist():
	var s := arena([["hero", Vector2i(0, 0)], ["tree", Vector2i(2, 0)], ["mage", Vector2i(0, 2)]])
	var t = Rules.unit(s, "tree")
	var m = Rules.unit(s, "mage")
	var h0: int = t.hp
	var m0: int = m.hp
	skill(s, "hero", "bolt", t.pos)
	Rules.unit(s, "hero").acted = false
	skill(s, "hero", "bolt", m.pos)
	check(h0 - t.hp < m0 - m.hp, "树精灵抗电 %d < %d" % [h0 - t.hp, m0 - m.hp])
	var f0: int = t.hp
	C.element_unit(s, Db.get_data(), [], t, "fire", 3)
	check(f0 - t.hp >= 4, "树精灵怕火 %d" % (f0 - t.hp))

func t_parts():
	var s := arena([["hero", Vector2i(0, 0)], ["giant", Vector2i(1, 0)]])
	var g = Rules.unit(s, "giant")
	var h = Rules.unit(s, "hero")
	var db := Db.get_data()
	# 非破绽:指定部位无效,不会重伤
	var ev := []
	C.hit(s, db, ev, g, 6)
	check(not ev.any(func(e): return e.t == "wound"), "非破绽不重伤")
	C.expose(s, db, [], g)
	ev = []
	C.hit(s, db, ev, g, 6, "torso")  # 板甲5 -> 破绽减半2, 6>2 穿透
	check(ev.any(func(e): return e.t == "wound"), "破绽中穿透躯干板甲 -> 重伤")
	check(g.max_hp == g.base_hp - 3, "重伤扣上限")
	ev = []
	C.hit(s, db, ev, g, 2, "head")  # 3 vs 铁盔4*0.5=2 -> 3>2 穿透
	var d_head: int = ev[0].n
	ev = []
	C.hit(s, db, ev, g, 4, "leg")  # 无护甲
	check(ev[0].armor == 0 and ev[0].severe, "腿无护甲 -> 重伤")
	check(d_head == 1, "头部护甲减伤 %d" % d_head)
	check(h.wounds.is_empty(), "玩家未受影响")

func t_disable():
	var s := arena([["hero", Vector2i(0, 0)], ["mage", Vector2i(1, 0)]])
	var m = Rules.unit(s, "mage")
	var db := Db.get_data()
	var mv := C.stat(db, m, "move")
	C.expose(s, db, [], m)
	C.hit(s, db, [], m, 3, "leg")
	C.hit(s, db, [], m, 3, "leg")
	check(m.disabled.has("leg") and C.stat(db, m, "move") == mv - 1, "腿残疾移动-1")
	C.hit(s, db, [], m, 3, "arm")
	C.hit(s, db, [], m, 3, "arm")
	check(C.stat(db, m, "power") == -1, "臂残疾伤害-1")

func t_fire_spread():
	var s := arena([["hero", Vector2i(0, 7)], ["mage", Vector2i(0, 0)]])
	for x in 4:
		Board.tile(s, Vector2i(x, 4)).type = "grass"
	var db := Db.get_data()
	C.element_tile(s, db, [], Vector2i(0, 4), "fire")
	C.element_tile(s, db, [], Vector2i(2, 4), "water")
	Rules.end_round(s)
	check("fire" in Board.tile_tags(s, db, Vector2i(1, 4)), "火沿草蔓延")
	check(not "fire" in Board.tile_tags(s, db, Vector2i(2, 4)), "湿草不燃")
	C.element_tile(s, db, [], Vector2i(1, 4), "water")
	check(not "fire" in Board.tile_tags(s, db, Vector2i(1, 4)), "水灭火")

func t_easy():
	var s := Rules.new_game("easy", {"level": "plain"})
	var h = Rules.unit(s, "hero")
	var g = Rules.unit(s, "giant")
	var db := Db.get_data()
	C.expose(s, db, [], h)
	C.hit(s, db, [], h, 5, "leg")
	C.expose(s, db, [], g)
	C.hit(s, db, [], g, 5, "leg")
	check(h.max_hp == h.base_hp and g.max_hp < g.base_hp, "easy: 永久损失仅对敌方")
	db.config.difficulty = "normal"

func t_enemy_turn():
	var s := Rules.new_game("normal", {"level": "plain"})
	for i in 6:
		for id in Rules.enemy_queue(s):
			for a in AI.plan(s, id):
				Rules.apply(s, a)
		Rules.end_round(s)
	check(s.round == 7, "6 轮敌方行动无错误")

func t_quake():
	var s := arena([["giant", Vector2i(3, 3)], ["hero", Vector2i(3, 4)], ["mage", Vector2i(2, 3)]])
	var r := skill(s, "giant", "quake", Vector2i(3, 3))
	check(r.ok, "震地可用")
	check(Rules.unit(s, "hero").pos == Vector2i(3, 5) and Rules.unit(s, "mage").pos == Vector2i(1, 3), "相邻全体推开1格(含友军)")
	check(Rules.unit(s, "hero").hp < Rules.unit(s, "hero").max_hp, "震地造成伤害")
	Rules.end_round(s)
	check(not skill(s, "giant", "quake", Vector2i(3, 3)).ok, "冷却中不可再用")
	Rules.end_round(s)
	check(skill(s, "giant", "quake", Vector2i(3, 3)).ok, "冷却 2 回合后可用")

func t_root():
	var s := arena([["tree", Vector2i(0, 0)], ["hero", Vector2i(2, 0)]])
	check(skill(s, "tree", "entangle", Vector2i(2, 0)).ok, "缠绕射程2")
	var h = Rules.unit(s, "hero")
	Rules.end_round(s)
	check(Rules.move_cells(s, h).is_empty(), "被缠绕下回合不能移动")
	check(not Rules.targets(s, h, "bolt").is_empty(), "仍可施法")
	Rules.end_round(s)
	check(not Rules.move_cells(s, h).is_empty(), "再下回合恢复")

func t_anchor():
	var s := arena([["hero", Vector2i(0, 3)], ["tree", Vector2i(3, 3)]])
	skill(s, "tree", "anchor", Vector2i(3, 3))
	var t = Rules.unit(s, "tree")
	check(Rules.move_cells(s, t).is_empty(), "扎根后不能移动")
	Rules.end_round(s)
	skill(s, "hero", "strike", Vector2i(3, 3))
	check(t.pos == Vector2i(3, 3), "扎根免疫击退 %s" % t.pos)
	var s2 := arena([["hero", Vector2i(0, 3)], ["tree", Vector2i(3, 3)]])
	skill(s2, "hero", "strike", Vector2i(3, 3))
	check(Rules.unit(s2, "tree").pos.x > 3, "未扎根轻质量被远推")

func t_regen():
	var s := arena([["hero", Vector2i(0, 0)], ["tree", Vector2i(4, 4)], ["mage", Vector2i(6, 6)]])
	Board.tile(s, Vector2i(4, 4)).type = "grass"
	var t = Rules.unit(s, "tree")
	var m = Rules.unit(s, "mage")
	t.hp -= 5
	m.hp -= 5
	Board.tile(s, Vector2i(6, 6)).type = "grass"
	Rules.end_round(s)
	check(t.hp == t.max_hp - 3, "树精站草回复2")
	check(m.hp == m.max_hp - 5, "非树精不回复")

func t_bark():
	var s := arena([["hero", Vector2i(0, 0)], ["tree", Vector2i(3, 3)]])
	var t = Rules.unit(s, "tree")
	var db := Db.get_data()
	check(C.armor(db, t, "head") == 2, "树皮护头")
	C.expose(s, db, [], t)
	var ev := []
	C.hit(s, db, ev, t, 4, "head")
	check(ev.any(func(e): return e.t == "shatter"), "破绽穿透 -> 树皮碎裂")
	check(C.armor(db, t, "torso") == 0 and C.armor(db, t, "head") == 0, "碎后护甲归零")
	check(db.equipment.bark.drops == false, "树皮不掉落")

func t_wet_caster():
	var s := arena([["mage", Vector2i(0, 0)], ["hero", Vector2i(3, 0)]])
	var dry := Rules.preview(s, {"type": "skill", "id": "mage", "skill": "fireball", "target": Vector2i(3, 0)})
	var m = Rules.unit(s, "mage")
	C.set_status(s, Db.get_data(), [], m, "wet")
	var wet := Rules.preview(s, {"type": "skill", "id": "mage", "skill": "fireball", "target": Vector2i(3, 0)})
	var md := func(r): return r.ev.filter(func(e): return e.t == "dmg" and e.id == "hero")[0].mult
	check(md.call(wet) == md.call(dry) * 0.5, "湿身火术士火焰减半 %s vs %s" % [md.call(wet), md.call(dry)])
	Board.tile(s, Vector2i(5, 5)).type = "grass"
	m.st.erase("wet")
	m.acted = false
	m.pos = Vector2i(2, 5)
	skill(s, "mage", "fireball", Vector2i(5, 5))
	check("fire" in Board.tile_tags(s, Db.get_data(), Vector2i(5, 5)), "火球点燃草地")

func t_retreat():
	var s := arena([["hero", Vector2i(3, 3)], ["mage", Vector2i(4, 3)]])
	var acts := AI.plan(s, "mage")
	check(acts[0].type == "move" and Board.dist(acts[0].to, Vector2i(3, 3)) == 2 and Board.dist(acts[0].to, Vector2i(4, 3)) == 1, "被贴身后撤1格 %s" % [acts])
	check(acts.size() == 2 and acts[1].skill == "fireball", "后撤后施法")

func t_move_floor():
	var s := arena([["hero", Vector2i(0, 0)], ["giant", Vector2i(4, 4)]])
	var g = Rules.unit(s, "giant")
	var db := Db.get_data()
	g.disabled["leg"] = true
	check(C.stat(db, g, "move") == 1, "巨人腿残疾移动1")
	db.races.giant.move = 1
	check(C.stat(db, g, "move") == 1, "移动下限1")
	db.races.giant.move = 2

func t_analyze():
	var s := arena([["hero", Vector2i(0, 0)], ["giant", Vector2i(4, 4)], ["tree", Vector2i(6, 6)]])
	var db := Db.get_data()
	var I = load("res://core/intel.gd")
	var info: Dictionary = I.inspect(s, db, Rules.unit(s, "hero"), Rules.unit(s, "giant"))
	check(info.armor.torso == 4 and info.armor.head == 4 and info.armor.leg == 0, "解析显示各部位护甲 %s" % info.get("armor"))
	check("resist_lightning" in I.inspect(s, db, Rules.unit(s, "hero"), Rules.unit(s, "tree")).tags, "解析显示抗性")
	check(I.inspect(s, db, Rules.unit(s, "giant"), Rules.unit(s, "hero")).is_empty(), "无被动看不到")
	check(Rules.targets(s, Rules.unit(s, "hero"), "analyze").is_empty(), "被动不可主动使用")

func t_friendly_fire():
	var s := arena([["hero", Vector2i(0, 0)], ["giant", Vector2i(3, 3)], ["tree", Vector2i(4, 3)]])
	var t = Rules.unit(s, "tree")
	var h0: int = t.hp
	skill(s, "giant", "strike", Vector2i(4, 3))
	check(t.hp < h0 and t.pos.x > 4, "重击可误伤并击退友军")
	var s2 := arena([["hero", Vector2i(0, 0)], ["mage", Vector2i(3, 3)], ["tree", Vector2i(5, 3)]])
	skill(s2, "mage", "fireball", Vector2i(5, 3))
	check(C.has(s2, Rules.unit(s2, "tree"), "burning"), "火球可误伤友军")

func t_ai_quake():
	var s := arena([["hero", Vector2i(3, 4)], ["giant", Vector2i(3, 3)], ["tree", Vector2i(2, 3)]])
	var acts := AI.plan(s, "giant")
	check(acts.back().skill == "quake", "相邻2+单位时巨人用震地 %s" % [acts])

func t_ai_anchor():
	var s := arena([["hero", Vector2i(0, 3)], ["tree", Vector2i(4, 3)]])
	var acts := AI.plan(s, "tree")
	check(acts.size() == 1 and acts[0].skill == "anchor", "在冲刺线上时树精扎根 %s" % [acts])
	var s2 := arena([["hero", Vector2i(0, 0)], ["tree", Vector2i(4, 4)]])
	check(not AI.plan(s2, "tree").any(func(a): return a.get("skill", "") == "anchor"), "不受威胁不扎根")

func mv(s, id, c) -> Dictionary:
	return Rules.apply(s, {"type": "move", "id": id, "to": c})

func t_undo():
	var s := arena([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	var h = Rules.unit(s, "hero")
	check(not Rules.can_undo(s, "hero"), "未移动不可撤回")
	Board.tile(s, Vector2i(2, 0)).type = "puddle"
	mv(s, "hero", Vector2i(2, 0))
	check(C.has(s, Rules.unit(s, "hero"), "wet") and Rules.can_undo(s, "hero"), "移动后可撤回")
	check(Rules.apply(s, {"type": "undo", "id": "hero"}).ok, "撤回成功")
	h = Rules.unit(s, "hero")
	check(h.pos == Vector2i(0, 0) and not h.moved and not C.has(s, h, "wet"), "恢复移动前位置与状态")
	for i in 3:
		mv(s, "hero", Vector2i(1, 1))
		Rules.apply(s, {"type": "undo", "id": "hero"})
	check(Rules.unit(s, "hero").pos == Vector2i(0, 0), "可反复撤回")
	mv(s, "hero", Vector2i(0, 2))
	skill(s, "hero", "splash", Vector2i(0, 3))
	check(not Rules.apply(s, {"type": "undo", "id": "hero"}).ok, "用过技能不可撤回")
	var s2 := arena([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	mv(s2, "hero", Vector2i(1, 0))
	Rules.end_round(s2)
	check(not Rules.can_undo(s2, "hero"), "结束回合后不可撤回")

func t_undo_replay():
	var acts := [{"type": "move", "id": "hero", "to": Vector2i(3, 5)}, {"type": "undo", "id": "hero"},
		{"type": "move", "id": "hero", "to": Vector2i(4, 6)}, {"type": "skill", "id": "hero", "skill": "bolt", "target": Vector2i(6, 1), "part": ""}]
	var a := Rules.new_game("normal", {"level": "plain"})
	var b := Rules.new_game("normal", {"level": "plain"})
	for x in acts:
		Rules.apply(a, x)
	for x in acts:
		Rules.apply(b, x.duplicate(true))
	check(JSON.stringify(a) == JSON.stringify(b), "撤回动作重放一致")
	check(Rules.unit(a, "hero").pos == Vector2i(4, 6), "撤回后再移动")

func t_move_range():
	var s := arena([["hero", Vector2i(0, 0)], ["giant", Vector2i(4, 4)], ["mage", Vector2i(5, 4)]])
	var g = Rules.unit(s, "giant")
	Board.tile(s, Vector2i(3, 4)).type = "wall"
	var r := Ranges.move_range(s, g)
	check(not Vector2i(3, 4) in r and not Vector2i(5, 4) in r, "墙/单位阻挡")
	check(r.all(func(c): return Board.dist(c, g.pos) <= 2) and Vector2i(4, 6) in r, "巨人移动2")
	g.moved = true
	check(Ranges.move_range(s, g).size() == r.size(), "不受本回合已移动标记影响")
	g.disabled["leg"] = true
	check(Ranges.move_range(s, g).all(func(c): return Board.dist(c, g.pos) == 1), "腿残疾移动1")
	C.set_status(s, Db.get_data(), [], g, "rooted")
	check(Ranges.move_range(s, g).is_empty(), "缠绕无移动范围")

func t_threat():
	var s := arena([["hero", Vector2i(0, 0)], ["giant", Vector2i(4, 4)], ["mage", Vector2i(7, 0)]])
	var g = Rules.unit(s, "giant")
	var th := Ranges.threat(s, g, "strike")
	check(Vector2i(4, 5) in th.now and Vector2i(4, 7) in th.now and not Vector2i(5, 5) in th.now, "重击原地射程=相邻+直线助跑(移动2)")
	check(Vector2i(4, 7) in th.all and not Vector2i(4, 8) in th.all and not Vector2i(0, 4) in th.all, "威胁区=移动2+射程1")
	check(th.all.all(func(c): return Board.dist(c, g.pos) <= 3), "威胁区不超范围")
	var m = Rules.unit(s, "mage")
	check(Ranges.skill_cells(s, m, "fireball", m.pos).size() > 0 and Ranges.skill_cells(s, m, "fireball", m.pos).all(func(c): return Board.dist(c, m.pos) <= 4), "火球射程4")
	var q := Ranges.threat(s, g, "quake")
	check(q.now.size() == 4, "震地=自身相邻")
	var h = Rules.unit(s, "hero")
	check(Vector2i(4, 0) in Ranges.skill_cells(s, h, "strike", h.pos) and not Vector2i(1, 1) in Ranges.skill_cells(s, h, "strike", h.pos), "冲刺仅直线")
	C.set_status(s, Db.get_data(), [], g, "anchored")
	check(Ranges.threat(s, g, "strike").all.size() == 4, "扎根时威胁区=原地射程")

func tt(s, c) -> String:
	return Board.tile(s, c).type

func t_splash_ground():
	var s := arena([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	check(Vector2i(2, 1) in Rules.targets(s, Rules.unit(s, "hero"), "splash"), "水泼可指定空地")
	var pv := Rules.preview(s, {"type": "skill", "id": "hero", "skill": "splash", "target": Vector2i(2, 1), "part": ""})
	check(pv.ev.filter(func(e): return e.t == "tile").size() == 9, "预览含 9 个受影响地块")

func t_bolt_wall():
	var s := arena([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	Board.tile(s, Vector2i(3, 0)).type = "wall"
	Board.tile(s, Vector2i(0, 3)).type = "stone"
	var h = Rules.unit(s, "hero")
	check(Vector2i(3, 0) in Rules.targets(s, h, "bolt") and not Vector2i(0, 3) in Rules.targets(s, h, "bolt"), "雷可指定土墙,不可石墙")
	skill(s, "hero", "bolt", Vector2i(3, 0))
	check(tt(s, Vector2i(3, 0)) == "dirt", "雷击土墙 -> 土")

func t_slam_wall():
	var s := arena([["hero", Vector2i(1, 3)], ["mage", Vector2i(4, 3)]])
	Board.tile(s, Vector2i(7, 3)).type = "wall"
	skill(s, "hero", "strike", Vector2i(4, 3))
	check(tt(s, Vector2i(7, 3)) == "dirt" and Rules.unit(s, "mage").pos == Vector2i(6, 3), "被撞进土墙 -> 墙碎(人停在墙前)")
	var s2 := arena([["hero", Vector2i(1, 3)], ["mage", Vector2i(4, 3)]])
	Board.tile(s2, Vector2i(7, 3)).type = "stone"
	skill(s2, "hero", "strike", Vector2i(4, 3))
	check(tt(s2, Vector2i(7, 3)) == "stone", "石墙不碎")

func t_dash_wall():
	var s := arena([["hero", Vector2i(0, 2)], ["mage", Vector2i(7, 7)]])
	Board.tile(s, Vector2i(3, 2)).type = "wall"
	check(skill(s, "hero", "strike", Vector2i(3, 2)).ok, "可冲向土墙")
	check(tt(s, Vector2i(3, 2)) == "dirt" and Rules.unit(s, "hero").pos == Vector2i(2, 2), "冲刺撞碎土墙")

func t_mud():
	var s := arena([["hero", Vector2i(0, 0)], ["mage", Vector2i(3, 2)]])
	Board.tile(s, Vector2i(3, 2)).type = "dirt"
	check(skill(s, "hero", "splash", Vector2i(2, 1)).ok, "水泼")
	check(tt(s, Vector2i(3, 2)) == "mud", "水+土 -> 泥")
	var m = Rules.unit(s, "mage")
	m.st.erase("wet")
	check(conducted_hit(s, Vector2i(3, 2)), "泥地导电")
	Rules.end_round(s)
	Rules.end_round(s)
	m.st.erase("wet")
	m.st.erase("exposed")
	C.enter_cell(s, Db.get_data(), [], m)
	Rules.unit(s, "hero").pos = Vector2i(1, 1)
	skill(s, "hero", "bolt", m.pos)
	check(C.has(s, m, "shocked"), "走进泥里变湿,被雷击 -> 触电")

func conducted_hit(s, c) -> bool:
	var Fx = load("res://core/skill_fx.gd")
	return "wet" in Board.tile_tags(s, Db.get_data(), c) and Fx.conducted(s, Db.get_data(), c).size() > 0

func t_mud_cost():
	var s := arena([["hero", Vector2i(0, 0)], ["giant", Vector2i(4, 4)]])
	Board.tile(s, Vector2i(1, 0)).type = "mud"
	var cells := Rules.move_cells(s, Rules.unit(s, "hero"))
	check(cells.has(Vector2i(1, 0)) and not cells.has(Vector2i(3, 0)) and cells.has(Vector2i(2, 1)), "泥地耗 2 移动")
	for x in 8:
		Board.tile(s, Vector2i(x, 5)).type = "mud"
	var g = Rules.unit(s, "giant")
	check(not Ranges.move_range(s, g).has(Vector2i(4, 6)), "巨人(移动2)过不了泥路")
	var acts := AI.plan(s, "giant")
	check(acts.all(func(a): return a.type != "move" or Rules.move_cells(s, g).has(a.to)), "AI 移动合法")

func t_flame():
	var s := arena([["hero", Vector2i(0, 0)], ["tree", Vector2i(3, 0)]])
	var h = Rules.unit(s, "hero")
	Board.tile(s, Vector2i(1, 2)).type = "grass"
	check(Vector2i(1, 2) in Rules.targets(s, h, "flame"), "火焰可指定空地")
	skill(s, "hero", "flame", Vector2i(1, 2))
	check("fire" in Board.tile_tags(s, Db.get_data(), Vector2i(1, 2)), "火焰点燃草")
	h.acted = false
	var t = Rules.unit(s, "tree")
	var hp0: int = t.hp
	skill(s, "hero", "flame", t.pos)
	check(C.has(s, t, "burning") and hp0 - t.hp >= 2, "火焰灼烧单位(怕火x2,树皮减2) %d" % (hp0 - t.hp))

func t_fire_dries():
	var s := arena([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	var db := Db.get_data()
	Board.tile(s, Vector2i(2, 0)).type = "mud"
	C.element_tile(s, db, [], Vector2i(2, 2), "water")
	skill(s, "hero", "flame", Vector2i(2, 0))
	check(tt(s, Vector2i(2, 0)) == "dirt", "火烤干泥 -> 土")
	C.element_tile(s, db, [], Vector2i(2, 2), "fire")
	check(not "wet" in Board.tile_tags(s, db, Vector2i(2, 2)), "火蒸发湿地")
