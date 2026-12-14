extends SceneTree

const Session = preload("res://rpg/session.gd")
const Fixture = preload("res://tests/rpg_fixture.gd")
const Growth = preload("res://rpg/growth.gd")
const Runtime = preload("res://rpg/runtime.gd")
const Battle = preload("res://rpg/battle.gd")
const Rules = preload("res://core/rules.gd")
const Chapters = preload("res://rpg/chapters.gd")
var failures := 0

func check(value: bool, message: String) -> void:
	if not value:
		printerr("FAIL " + message)
		failures += 1

func build(ids: Array) -> Dictionary:
	var p := Growth.fresh()
	p.base_actions = ["strike", "guard_stance", "analyze"]
	for id in ids:
		check(Growth.command(p, "study:" + id) == "", "学习 " + id)
		check(Growth.command(p, "slot:" + id) == "", "装备 " + id)
	return p

func make_battle(p: Dictionary):
	var m = Battle.new()
	m.run_mode = true
	root.add_child(m)
	m.start_battle(Fixture.build(p, 4))
	return m

func _init() -> void:
	call_deferred("run_test")

func run_test() -> void:
	var p := build(["magic_art", "parallel_thought"])
	var m = make_battle(p)
	var h: Dictionary = m.hero()
	var foe: Dictionary = m.s.units[1]
	await m._run([{"type": "move", "id": "hero", "path": [Vector2i(3, 5)]}])
	var spent := int(h.spent_move)
	await m._run([{"type": "skill", "id": "hero", "skill": "guard_stance", "target": h.pos}])
	check(not h.acted and int(m.s.rpg.extra_used) == 1 and int(h.spent_move) == spent, "并列恢复一次行动且不刷新移动预算")
	await m._run([{"type": "skill", "id": "hero", "skill": "bolt", "target": foe.pos}])
	check(h.acted and not Rules.apply(m.s, {"type": "wait", "id": "hero"}).ok, "第二次行动后用尽预算，不可第三次")
	Rules.end_round(m.s)
	Runtime.round_start(m.s)
	await m._run([{"type": "wait", "id": "hero"}])
	check(not h.acted and int(m.s.rpg.extra_round) == int(m.s.round) and int(m.s.rpg.extra_used) == 1, "新轮次并列预算重新可用一次")
	m.queue_free()
	await process_frame
	p = build(["magic_art"])
	m = make_battle(p)
	h = m.hero()
	await m._run([{"type": "skill", "id": "hero", "skill": "guard_stance", "target": h.pos}])
	check(h.acted and not Rules.apply(m.s, {"type": "skill", "id": "hero", "skill": "bolt", "target": m.s.units[1].pos}).ok, "未装并列只允许原来一次行动")
	m.queue_free()
	await process_frame
	p = build(["mirror_self", "focus_aura"])
	var s := Fixture.build(p, 4)
	check(Runtime.summon(s) == "" and s.units.size() == 3, "分身实际增加己方单位")
	var echo: Dictionary = Rules.unit(s, "rpg_echo")
	check(echo.team == "player" and echo.hp > 0 and Runtime.aim_seconds(s, echo.id) == 0, "分身按原己方规则，不继承思考被动")
	check(Rules.apply(s, {"type": "skill", "id": echo.id, "skill": "guard_stance", "target": echo.pos}).ok, "分身可独立使用技能行动")
	check(Runtime.summon(s) != "", "不能一场反复召唤")
	echo.focus = 0
	Rules.end_round(s)
	Runtime.round_start(s)
	check(echo.focus == 2, "邻近光环在原本回1外再回1")
	var focus := int(echo.focus)
	Runtime.round_start(s)
	check(echo.focus == focus, "同一轮不能重复光环回复")
	Rules.end_round(s)
	Runtime.round_start(s)
	check(Rules.unit(s, "rpg_echo") == null and s.rpg.echoes.is_empty(), "两轮到期分身消失")
	check(not Fixture.build(p, 4).rpg.summoned, "新战斗不继承临时分身")
	p = build(["mirror_self"])
	s = Fixture.build(p, 4)
	Runtime.summon(s)
	echo = Rules.unit(s, "rpg_echo")
	echo.focus = 0
	Rules.end_round(s)
	Runtime.round_start(s)
	check(echo.focus == 1, "未装光环只回原本1专注")
	p = build(["mirror_self", "focus_aura"])
	s = Fixture.build(p, 4)
	Runtime.summon(s)
	echo = Rules.unit(s, "rpg_echo")
	echo.pos = Vector2i(0, 0)
	echo.focus = 0
	Rules.end_round(s)
	Runtime.round_start(s)
	check(echo.focus == 1, "光环范围外不生效")
	p = build(["mirror_self", "focus_aura"])
	var training: Dictionary = Session.decode(p.continuum)
	Chapters.open(training, 2)
	Rules.unit(training, "world_foe_4").hp = 0
	Session.settle(training, p)
	check(Growth.command(p, "trainmax:mirror_self") == "", "分身等级真实训练")
	s = Fixture.build(p, 4)
	Runtime.summon(s)
	check(int(s.rpg.echoes.rpg_echo) == 5, "Lv10分身存在四轮")
	echo = Rules.unit(s, "rpg_echo")
	echo.focus = 0
	s.units[0].hp = 0
	Rules.end_round(s)
	Runtime.round_start(s)
	check(echo.focus == 1, "来源倒下光环停止")
	while int(s.round) < 5:
		Rules.end_round(s)
		Runtime.round_start(s)
	check(s.over == "lose" and Rules.unit(s, "rpg_echo") == null, "本体倒下且分身到期正常败北")
	await thought_clock()
	print("RPG RUNTIME " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func thought_clock() -> void:
	var p := build(["magic_art", "rapid_thought"])
	for i in 4:
		check(Growth.command(p, "train:rapid_thought") == "", "真实研习点训练思考至5")
	var fast = make_battle(p)
	var plain := p.duplicate(true)
	plain.slots.erase("rapid_thought")
	var slow = make_battle(plain)
	for m in [fast, slow]:
		m.skill = "bolt"
		m.picked = m.s.units[1].pos
		m.open_aim(m.s.units[1])
	var fast_time: float = fast.aim_view.pr.time
	var slow_time: float = slow.aim_view.pr.time
	check(is_equal_approx(fast_time - slow_time, 1.0), "装备Lv5思考真实窗口加1秒")
	for key in ["hot", "ease", "points", "zoom_max"]:
		check(fast.aim_view.pr[key] == slow.aim_view.pr[key], "不改变瞄准参数 " + key)
	var start := Time.get_ticks_msec()
	await create_timer(slow_time + 0.2).timeout
	check(slow.aim_view.done and not fast.aim_view.done, "真实计时下普通窗口已失效而高速窗口仍可用")
	await create_timer(1.0).timeout
	check(fast.aim_view.done, "高速窗口也在增加后的时限到期")
	print("RPG THOUGHT CLOCK base=%.2fs boosted=%.2fs observed=%dms" % [slow_time, fast_time, Time.get_ticks_msec() - start])
	while fast.busy or slow.busy:
		await process_frame
	fast.queue_free()
	slow.queue_free()
	await process_frame
