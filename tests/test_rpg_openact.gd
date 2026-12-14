extends SceneTree

const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const Combat = preload("res://core/combat.gd")
const Clock = preload("res://rpg/clock.gd")
const Chapters = preload("res://rpg/chapters.gd")
const Spawn = preload("res://core/spawn.gd")
const Db = preload("res://core/db.gd")
const AI = preload("res://core/ai.gd")
const OpenAct = preload("res://rpg/open_act.gd")
const Store = preload("res://rpg/store.gd")
const Scene = preload("res://rpg/game.tscn")

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1


func _init() -> void:
	call_deferred("run")


func run() -> void:
	_wait_clears_open()
	_wait_without_open_is_silent()
	_opening_dummy_cannot_mend()
	_counter_and_flee_tells()
	_ai_three_ways()
	_react_delay()
	_mend_diverts_target()
	_strip_courtesy_unchanged()
	_schema_stays()
	await _hud_shows_stacked_tells()
	print("RPG OPENACT " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)


func _fresh() -> Dictionary:
	var p: Dictionary = Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	Chapters.finish_opening_lesson(s)
	return {"p": p, "s": s}


func _tick(s: Dictionary, p: Dictionary) -> void:
	for _i in 8:
		if Clock.is_ready(s, Rules.unit(s, "hero")):
			break
		Clock.tick(s, p, 0.2)


func _ready_unit(s: Dictionary, u: Dictionary) -> void:
	u.acted = false
	u.moved = false
	u.spent_move = 0
	u.ready_at = Clock.time_of(s)


func _expose(s: Dictionary, u: Dictionary) -> void:
	u.st["exposed"] = int(s.round) + 2


func _has_text(ev: Array, needle: String) -> bool:
	for e in ev:
		if e is Dictionary and str(e.get("t", "")) == "text" and str(e.get("s", "")) == needle:
			return true
	return false


func _line_count(text: String, needle: String) -> int:
	var n := 0
	for line in text.split("\n"):
		if line == needle:
			n += 1
	return n


func _add_foe(s: Dictionary, pos: Vector2i) -> Dictionary:
	var u: Dictionary = Spawn.spawn(s, Db.get_data(), "slime_small", pos)
	_ready_unit(s, u)
	Session.engage(s, u.id)
	return u


func _wait_clears_open() -> void:
	var pack := _fresh()
	var s: Dictionary = pack.s
	var p: Dictionary = pack.p
	var h: Dictionary = Rules.unit(s, "hero")
	_tick(s, p)
	_ready_unit(s, h)
	_expose(s, h)
	check(Combat.has(s, h, "exposed"), "修整前身上有破绽")
	var r: Dictionary = Session.apply(s, p, {"type": "wait", "id": "hero"})
	check(r.ok, "有破绽时可以原地修整")
	check(not Combat.has(s, h, "exposed"), "修整后破绽消除")
	check(_has_text(r.ev, OpenAct.RECOVER_TELL), "修整写出破绽消除了")
	check(bool(h.get("open_mend", false)), "修整后这一窗不能被当成唯一目标优先打")


func _wait_without_open_is_silent() -> void:
	var pack := _fresh()
	var s: Dictionary = pack.s
	var p: Dictionary = pack.p
	var h: Dictionary = Rules.unit(s, "hero")
	_tick(s, p)
	_ready_unit(s, h)
	h.st.erase("exposed")
	var r: Dictionary = Session.apply(s, p, {"type": "wait", "id": "hero"})
	check(r.ok, "没有破绽也可以等待")
	check(not _has_text(r.ev, OpenAct.RECOVER_TELL), "没有破绽时等待不写消除")
	check(not bool(h.get("open_mend", false)), "没有破绽的等待不记修整")


func _opening_dummy_cannot_mend() -> void:
	var p: Dictionary = Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	check(Chapters.is_opening(pro), "序章训练体仍在开口教学")
	check(Combat.has(s, pro, "exposed"), "教学开口还在")
	_tick(s, p)
	_ready_unit(s, pro)
	var r: Dictionary = Session.apply(s, p, {"type": "wait", "id": Chapters.ID})
	check(r.ok, "教学体可以等待")
	check(Combat.has(s, pro, "exposed"), "教学开口不能靠等待抹掉")
	check(not _has_text(r.ev, OpenAct.RECOVER_TELL), "教学等待不写消除")


func _counter_and_flee_tells() -> void:
	var pack := _fresh()
	var s: Dictionary = pack.s
	var p: Dictionary = pack.p
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _add_foe(s, Vector2i(6, 8))
	_tick(s, p)
	h.pos = Vector2i(6, 9)
	h.facing = Vector2i.UP
	_ready_unit(s, h)
	_expose(s, h)
	var hit: Dictionary = Session.apply(s, p, {"type": "skill", "id": "hero", "skill": "strike", "target": foe.pos})
	check(hit.ok, "带破绽也能反击")
	check(_has_text(hit.ev, OpenAct.COUNTER_TELL), "反击写出带破绽反击")
	check(Combat.has(s, h, "exposed"), "反击本身不抹掉破绽")

	pack = _fresh()
	s = pack.s
	p = pack.p
	h = Rules.unit(s, "hero")
	foe = _add_foe(s, Vector2i(6, 8))
	_tick(s, p)
	h.pos = Vector2i(6, 9)
	_ready_unit(s, h)
	_expose(s, h)
	var cells: Dictionary = Rules.move_cells(s, h)
	var dest = null
	for c in cells:
		if Board.dist(c, foe.pos) > Board.dist(h.pos, foe.pos):
			dest = c
			break
	check(dest != null, "能找到远离的一格")
	var flee: Dictionary = Session.apply(s, p, {"type": "move", "id": "hero", "to": dest})
	check(flee.ok, "带破绽可以撤离")
	check(_has_text(flee.ev, OpenAct.FLEE_TELL), "撤离写出带破绽撤离")
	check(Combat.has(s, h, "exposed"), "撤离本身不抹掉破绽")

	pack = _fresh()
	s = pack.s
	p = pack.p
	h = Rules.unit(s, "hero")
	foe = _add_foe(s, Vector2i(6, 8))
	_tick(s, p)
	h.pos = Vector2i(6, 10)
	_ready_unit(s, h)
	_expose(s, h)
	var close: Dictionary = Session.apply(s, p, {"type": "move", "id": "hero", "to": Vector2i(6, 9)})
	check(close.ok, "靠近一步合法")
	check(not _has_text(close.ev, OpenAct.FLEE_TELL), "靠近不是撤离")


func _ai_three_ways() -> void:
	var pack := _fresh()
	var s: Dictionary = pack.s
	var p: Dictionary = pack.p
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _add_foe(s, Vector2i(6, 8))
	h.pos = Vector2i(6, 9)
	_ready_unit(s, h)
	_ready_unit(s, foe)
	_expose(s, foe)

	h.hp = 2
	var acts: Array = OpenAct.plan(s, foe.id)
	check(not acts.is_empty() and acts[acts.size() - 1].get("type") == "skill", "打得掉时选择反击")
	check(acts[acts.size() - 1].get("skill", "") != "", "反击带技能")

	h.hp = int(h.max_hp)
	h.st["rooted"] = int(s.round) + 2
	acts = OpenAct.plan(s, foe.id)
	check(not acts.is_empty() and acts[0].get("type") == "move", "敌人被限制行动时选择撤离")
	if acts[0].get("type") == "move":
		check(Board.dist(acts[0].to, h.pos) > Board.dist(foe.pos, h.pos), "撤离是往远处走")

	h.st.erase("rooted")
	var ally: Dictionary = _add_foe(s, Vector2i(7, 9))
	_ready_unit(s, ally)
	acts = OpenAct.plan(s, foe.id)
	check(acts.size() == 1 and acts[0].get("type") == "wait", "有队友靠近威胁时选择修整")

	# 默认：贴身但打不掉、也没有限制或掩护，仍选修整
	s.units.erase(ally)
	acts = OpenAct.plan(s, foe.id)
	check(acts.size() == 1 and acts[0].get("type") == "wait", "打不掉时默认修整")



func _react_delay() -> void:
	var pack := _fresh()
	var s: Dictionary = pack.s
	var p: Dictionary = pack.p
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _add_foe(s, Vector2i(6, 8))
	h.pos = Vector2i(6, 9)
	_ready_unit(s, h)
	_ready_unit(s, foe)
	var ev: Array = []
	Combat.set_status(s, Db.get_data(), ev, foe, "exposed")
	OpenAct.arm(s, ev)
	check(Combat.has(s, foe, "exposed"), "刚开口时破绽还在")
	check(OpenAct.plan(s, foe.id).is_empty(), "刚开口时先留给追击，不立刻修整")
	s.clock = float(s.get("clock", 0.0)) + OpenAct.REACT_DELAY
	var acts: Array = OpenAct.plan(s, foe.id)
	check(acts.size() == 1 and acts[0].get("type") == "wait", "追击窗口过后才能原地修整")

func _mend_diverts_target() -> void:
	var pack := _fresh()
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var a: Dictionary = _add_foe(s, Vector2i(5, 8))
	var b: Dictionary = _add_foe(s, Vector2i(8, 8))
	h.pos = Vector2i(5, 9)
	h.open_mend = true
	var pick = AI.pick_target(s, Db.get_data(), a, [h, b])
	check(pick != null and pick.id == b.id, "有其他目标时不打正在修整的人")
	var only = AI.pick_target(s, Db.get_data(), a, [h])
	check(only != null and only.id == h.id, "只有修整中的人时仍可打")
	OpenAct.clear_mend(s)
	check(not bool(h.get("open_mend", false)), "回合推进后清掉修整标记")


func _strip_courtesy_unchanged() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	pro.broken = {}
	pro.dented = {Chapters.PIECE: true}
	pro.hp = 0
	var ev: Array = [{"t": "shatter", "id": Chapters.ID, "bare": ["torso"]}, {"t": "death", "id": Chapters.ID}]
	s.over = "win"
	s.kills = [{"id": Chapters.ID}]
	Chapters.hold_first_strip(s, ev)
	check(int(pro.hp) == 1, "第一次剥甲的手下留情仍会留下一口气")
	check(not ev.any(func(e): return e is Dictionary and str(e.get("t", "")) == "death" and str(e.get("id", "")) == Chapters.ID), "第一次剥甲仍不会写下死亡")
	check(str(s.get("over", "")) != "win", "第一次剥甲仍会清掉这一次击倒")


func _schema_stays() -> void:
	var pack := _fresh()
	var s: Dictionary = pack.s
	var p: Dictionary = pack.p
	var h: Dictionary = Rules.unit(s, "hero")
	_tick(s, p)
	_ready_unit(s, h)
	_expose(s, h)
	var r: Dictionary = Session.apply(s, p, {"type": "wait", "id": "hero"})
	check(r.ok, "修整后仍可编码")
	p.continuum = Session.encode(s)
	p.schema = 4
	check(int(p.schema) == 4 and Growth.validate(p) and Session.valid(s), "修整后存档仍是 schema 4")
	var back: Dictionary = Session.decode(p.continuum)
	check(Session.valid(back), "修整后的存档能通过校验")


func _hud_shows_stacked_tells() -> void:
	if FileAccess.file_exists(Store.PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Store.PATH))
	var p: Dictionary = Growth.fresh()
	p.schema = 4
	check(Store.save_profile(p) == OK, "写入隔离测试档")
	var app = Scene.instantiate()
	root.add_child(app)
	await process_frame
	await process_frame
	if not app.panel.buttons.has("continue"):
		check(false, "标题有继续入口")
		app.queue_free()
		return
	app.panel.buttons["continue"].pressed.emit()
	await process_frame
	await process_frame
	for _i in 12:
		if app.main != null and app.screen == "world":
			break
		await process_frame
	check(app.screen == "world" and app.main != null, "继续进入世界")
	if app.main == null:
		app.queue_free()
		return
	var tells := [
		["修整", OpenAct.RECOVER_TELL],
		["反击", OpenAct.COUNTER_TELL],
		["撤离", OpenAct.FLEE_TELL],
	]
	var rest := "营地提示"
	for item in tells:
		var label: String = item[0]
		var tell: String = item[1]
		var ev: Array = [{"t": "text", "id": "hero", "s": tell}]
		app.main.hud.info.text = rest
		app.main._show_open_act(ev)
		check(str(app.main.hud.info.text).contains(tell), "信息栏写出%s短报" % label)
		app.main._show_open_act(ev)
		check(_line_count(str(app.main.hud.info.text), tell) == 2, "旧句还在时后一次%s仍会再写" % label)
		app.main.hud.info.text = rest
		var batch: Array = [
			{"t": "text", "id": "hero", "s": tell},
			{"t": "text", "id": "hero", "s": tell},
		]
		app.main._show_open_act(batch)
		var stacked := str(app.main.hud.info.text)
		check(_line_count(stacked, tell) == 2, "同一批两次%s信息条能看出两次" % label)
		check(stacked.begins_with(tell + "\n" + tell + "\n"), "同一批两次%s都顶在信息条上" % label)
		app.main.hud.info.text = rest
		app.main._show_open_act([{"t": "text", "id": "hero", "s": "别的一句"}])
		check(not str(app.main.hud.info.text).contains(tell), "没有%s短报时信息条仍不出这句" % label)
		app.main.hud.info.text = tell + "\n" + rest
		app.main._show_open_act([])
		app.main._show_open_act([{"t": "hit", "id": "hero"}, {"t": "text", "id": "hero", "s": "别的一句"}])
		check(_line_count(str(app.main.hud.info.text), tell) == 1, "没有新的%s短报时不另写一行" % label)
	app.queue_free()
	if FileAccess.file_exists(Store.PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Store.PATH))
