extends SceneTree

const Growth = preload("res://rpg/growth.gd")
const Skills = preload("res://rpg/skills.gd")
const Session = preload("res://rpg/session.gd")
const Runtime = preload("res://rpg/runtime.gd")
const Store = preload("res://rpg/store.gd")
const Rules = preload("res://core/rules.gd")
const Combat = preload("res://core/combat.gd")
const Board = preload("res://core/board.gd")
const Db = preload("res://core/db.gd")
const Clock = preload("res://rpg/clock.gd")
const Fixture = preload("res://tests/rpg_fixture.gd")

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1

func _init() -> void:
	call_deferred("run")

func run() -> void:
	_start_and_tree()
	_passive_and_sustain()
	_schema()
	print("RPG TREE " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func _start_and_tree() -> void:
	var p := Growth.fresh()
	check(Growth.validate(p), "新档仍有效")
	check(Skills.actions(p) == ["strike"], "新档开局只有重击")
	check(not "wall_sense" in p.marks and not "spring_trail" in p.marks and not "heat_conduct" in p.marks, "新档不赠送新技能")
	check(Skills.node_state(p, "sword_art") == "open", "剑术可学")
	check(Skills.node_state(p, "wall_sense") == "open", "撞墙识破可学")
	check(Skills.node_state(p, "guard_flow") == "locked", "守势在未学前置时锁定")
	check(Skills.node_state(p, "focus_chant") == "locked", "凝神在未学专注光环时锁定")
	check(Skills.node_state(p, "residual_favor") == "locked", "余烬亲地在未学涌泉时锁定")
	check(Skills.node_state(p, "heat_conduct") == "locked", "导热在未学余烬亲地时锁定")
	check(Growth.command(p, "study:guard_flow") != "", "前置不足不能学守势")
	p.insight = 8
	check(Growth.command(p, "study:wall_sense") == "", "先学撞墙识破")
	check(Skills.node_state(p, "guard_flow") == "open" and Growth.command(p, "study:guard_flow") == "", "学完前置后可学守势")
	check(Growth.command(p, "study:spring_trail") == "" and Growth.command(p, "study:residual_favor") == "", "环境分支按前置解锁")
	check(Skills.node_state(p, "heat_conduct") == "open" and Growth.command(p, "study:heat_conduct") == "", "学完余烬亲地后可学导热")
	check(Growth.command(p, "study:focus_aura") == "" and Growth.command(p, "study:focus_chant") == "", "术法分支按前置解锁")
	check(Skills.TREE.size() == 3, "技能树有三条分支")
	var names := []
	for branch in Skills.TREE:
		names.append(branch.name)
		for id in branch.nodes:
			check(Skills.catalog().has(id), "树节点在目录中 " + str(id))
	check("体术" in names and "环境" in names and "术法" in names, "分支名为体术/环境/术法")
	check(Skills.used(p) == 0, "学习仍不自动装配")
	check(Growth.command(p, "slot:wall_sense") == "" and Growth.command(p, "slot:spring_trail") == "", "被动和持续都可装配")
	check(Growth.command(p, "radial:up:spring_trail") == "" and Growth.radial_of(p).up == "spring_trail", "持续技能可装进四向槽")
	check("spring_trail" in Skills.radial_ids(p), "四向候选包含已装配的持续技能")

func _passive_and_sustain() -> void:
	var p := Growth.fresh()
	p.insight = 10
	Growth.command(p, "study:wall_sense")
	Growth.command(p, "study:spring_trail")
	Growth.command(p, "study:residual_favor")
	Growth.command(p, "study:wall_sense")
	Growth.command(p, "slot:wall_sense")
	Growth.command(p, "slot:spring_trail")
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	check(Runtime.has(s, "wall_sense") and Runtime.has(s, "spring_trail"), "装配后运行时生效")
	Runtime.sync_mods(s)
	check(int(s.team_mods.player.get("expose_rounds", 0)) >= 1, "撞墙识破延长破绽")
	var ev := []
	var h: Dictionary = Rules.unit(s, "hero")
	var dest: Vector2i = _wall_neighbor(s)
	check(dest.x >= 0, "地图上找得到可贴墙的格子")
	if dest.x < 0:
		return
	# spawn a stand-in by moving an existing foe if needed
	var foe = _any_foe(s)
	if foe == null:
		check(false, "世界里有敌人可做撞墙样本")
		return
	foe.pos = dest
	foe.hp = maxi(int(foe.hp), 8)
	s.actor = "hero"
	var before_exp = int(foe.st.get("exposed", 0))
	Combat.knock(s, Db.get_data(), ev, foe, _into_wall(s, dest), 99)
	check(Combat.has(s, foe, "exposed"), "撞墙会造成破绽")
	check(int(foe.st.get("exposed", 0)) >= int(s.round) + 1, "装配撞墙识破后破绽至少多留一轮")

	# 涌泉
	check(not Runtime.is_on(s, "spring_trail"), "默认不开启持续技能")
	var on: Dictionary = Session.apply(s, p, {"type": "skill", "id": "hero", "skill": "spring_trail", "target": h.pos})
	check(on.ok and Runtime.is_on(s, "spring_trail"), "四向开关可开启涌泉")
	check("wet" in Board.tile_tags(s, Db.get_data(), h.pos), "开启涌泉后脚下覆湿")
	var until := int(Board.tile(s, h.pos).st.wet)
	p.insight += 2
	Growth.command(p, "slot:residual_favor")
	Session.sync_build(s, p)
	var richer := Growth.fresh()
	richer.insight = 6
	Growth.command(richer, "study:spring_trail")
	Growth.command(richer, "study:residual_favor")
	Growth.command(richer, "slot:residual_favor")
	var wet_plain := int(s.round) + 3
	var cell: Vector2i = h.pos + Vector2i.RIGHT
	if Board.inside(s, cell) and not Board.solid(s, Db.get_data(), cell):
		var blank: Dictionary = Session.decode(Growth.fresh().continuum)
		Runtime.leave_wet(blank, cell)
		var base_until := int(Board.tile(blank, cell).st.get("wet", 0))
		blank.rpg = {"slots": richer.slots.duplicate(), "levels": richer.levels.duplicate(), "extra_round": blank.round, "extra_used": 0, "summoned": false, "pulse_round": 0, "echoes": {}, "sustains": {}}
		Runtime.sync_mods(blank)
		Runtime.leave_wet(blank, cell)
		check(int(Board.tile(blank, cell).st.wet) > base_until, "余烬亲地让湿地残留更久")
	# toggle off
	var off: Dictionary = Session.apply(s, p, {"type": "skill", "id": "hero", "skill": "spring_trail", "target": h.pos})
	check(off.ok and not Runtime.is_on(s, "spring_trail"), "再开一次会关闭涌泉")
	# 条件失败：守势专注耗尽
	Growth.command(p, "study:guard_flow")
	Growth.command(p, "slot:guard_flow")
	Session.sync_build(s, p)
	h.focus = 2
	var guard: Dictionary = Session.apply(s, p, {"type": "skill", "id": "hero", "skill": "guard_flow", "target": h.pos})
	check(guard.ok and Runtime.is_on(s, "guard_flow") and Combat.has(s, h, "guard_stance"), "守势开启后维持格挡架势")
	h.focus = 0
	s.round = int(s.round) + 1
	s.rpg.pulse_round = int(s.round) - 1
	Runtime.round_start(s)
	check(not Runtime.is_on(s, "guard_flow"), "专注不足时守势中断")
	# 凝神
	Growth.command(p, "study:focus_aura")
	Growth.command(p, "study:focus_chant")
	# may fail budget; raise
	p.skill_budget = 20
	Growth.command(p, "slot:focus_chant")
	Session.sync_build(s, p)
	h.focus = 1
	h.hp = h.max_hp
	var chant: Dictionary = Session.apply(s, p, {"type": "skill", "id": "hero", "skill": "focus_chant", "target": h.pos})
	check(chant.ok and Runtime.is_on(s, "focus_chant"), "凝神可开启")
	h.focus = 0
	var ready := float(h.get("ready_at", 0.0))
	var focus0 := int(h.focus)
	s.round = int(s.round) + 1
	s.rpg.pulse_round = int(s.round) - 1
	Runtime.round_start(s)
	check(int(h.focus) > focus0, "凝神每轮慢回专注")
	check(float(h.get("ready_at", 0.0)) > ready, "凝神会推迟就绪")
	# persist
	p.continuum = Session.encode(s)
	check(Session.valid(s) and Growth.validate(p), "带持续状态的档可通过校验")
	check(Store.save_profile(p) == OK, "持续状态可保存")
	var loaded := Store.load_profile()
	check(loaded.ok and Growth.validate(loaded.profile), "读档仍有效")
	var world: Dictionary = Session.decode(loaded.profile.continuum)
	check(Session.valid(world) and Runtime.is_on(world, "focus_chant"), "读档后凝神仍开启")
	# 卸下后中断
	Growth.command(loaded.profile, "slot:focus_chant")
	Session.sync_build(world, loaded.profile)
	check(not Runtime.is_on(world, "focus_chant"), "卸下持续技能后关闭")

func _schema() -> void:
	var raw := FileAccess.get_file_as_string("res://tests/fixtures/v4_exact_profile.json")
	var data = JSON.parse_string(raw)
	check(data is Dictionary, "有 schema4 样本")
	if data is Dictionary:
		var p: Dictionary = Growth.migrate(data)
		check(Growth.validate(p) or Growth.validate(data), "schema4 样本在新字段默认下仍可校验或迁移")

func _any_foe(s: Dictionary):
	for u in s.units:
		if u.team == "enemy" and int(u.hp) > 0:
			return u
	return null

func _wall_neighbor(s: Dictionary) -> Vector2i:
	for y in s.h:
		for x in s.w:
			var c := Vector2i(x, y)
			if Board.unit_at(s, c) != null:
				continue
			if Board.solid(s, Db.get_data(), c):
				continue
			for d in Board.DIRS:
				if Board.solid(s, Db.get_data(), c + d):
					return c
	return Vector2i(-1, -1)

func _into_wall(s: Dictionary, c: Vector2i) -> Vector2i:
	for d in Board.DIRS:
		if Board.solid(s, Db.get_data(), c + d):
			return d
	return Vector2i.RIGHT
