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

const HIDDEN := ["aggro", "hate", "threat", "hostility", "hatred", "threat_table", "menace"]

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1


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


func _fresh() -> Dictionary:
	var p: Dictionary = Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	Chapters.finish_opening_lesson(s)
	return {"p": p, "s": s}


func _ready_unit(s: Dictionary, u: Dictionary) -> void:
	u.acted = false
	u.moved = false
	u.spent_move = 0
	u.ready_at = Clock.time_of(s)


func _add_foe(s: Dictionary, pos: Vector2i) -> Dictionary:
	var u: Dictionary = Spawn.spawn(s, Db.get_data(), "slime_small", pos)
	_ready_unit(s, u)
	Session.engage(s, u.id)
	return u


func _add_ally(s: Dictionary, pos: Vector2i) -> Dictionary:
	var u: Dictionary = Spawn.spawn(s, Db.get_data(), "ally_mage", pos)
	_ready_unit(s, u)
	return u


func _no_hidden(s: Dictionary, label: String) -> void:
	for u in s.units:
		if not u is Dictionary:
			continue
		for k in HIDDEN:
			check(not u.has(k), "%s 没有隐藏仇恨字段 %s/%s" % [label, u.id, k])


func _init() -> void:
	call_deferred("run")


func run() -> void:
	_helper_gates()
	_end_turn_tells_when_diverted()
	_clock_tells_when_diverted()
	_silent_when_no_other()
	_silent_when_none_mending()
	_silent_on_open_wait()
	_pick_target_unchanged()
	_open_act_unchanged()
	_strip_courtesy_unchanged()
	_schema_stays()
	await _hud_shows_line()
	print("RPG MEND DIVERT " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)


func _helper_gates() -> void:
	var pack := _fresh()
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var ally: Dictionary = _add_ally(s, Vector2i(12, 9))
	var foe: Dictionary = _add_foe(s, Vector2i(10, 9))
	h.pos = Vector2i(10, 10)
	h.open_mend = true
	var pick = AI.pick_target(s, Db.get_data(), foe, [h, ally])
	check(pick != null and pick.id == ally.id, "有修整者和别人时选别人")
	check(AI.mend_divert_tell([h, ally], pick) == AI.MEND_DIVERT_TELL, "政策生效时短报有文案")
	check(AI.mend_divert_tell([h], h) == "", "只有修整者时短报为空")
	check(AI.mend_divert_tell([h, ally], h) == "", "仍打修整者时不出句")
	h.erase("open_mend")
	check(AI.mend_divert_tell([h, ally], h) == "", "没人在修整时不出句")
	check(AI.mend_divert_tell([], null) == "", "没有目标时不出句")


func _stage_divert() -> Dictionary:
	var pack := _fresh()
	var s: Dictionary = pack.s
	var p: Dictionary = pack.p
	var h: Dictionary = Rules.unit(s, "hero")
	var ally: Dictionary = _add_ally(s, Vector2i(12, 9))
	var foe: Dictionary = _add_foe(s, Vector2i(10, 9))
	h.pos = Vector2i(10, 10)
	ally.pos = Vector2i(12, 9)
	foe.pos = Vector2i(10, 9)
	h.open_mend = true
	_ready_unit(s, h)
	_ready_unit(s, ally)
	_ready_unit(s, foe)
	_no_hidden(s, "开战前")
	return {"p": p, "s": s, "h": h, "ally": ally, "foe": foe}


func _end_turn_tells_when_diverted() -> void:
	var pack := _stage_divert()
	var s: Dictionary = pack.s
	var p: Dictionary = pack.p
	var foe: Dictionary = pack.foe
	var ally: Dictionary = pack.ally
	var pick = AI.pick_target(s, Db.get_data(), foe, [pack.h, ally])
	check(pick != null and pick.id == ally.id, "结束回合前仍选另一人")
	var ev: Array = Session.end_turn(s, p)
	check(_has_text(ev, AI.MEND_DIVERT_TELL), "结束回合在改打别人时写出短报")
	_no_hidden(s, "结束回合后")


func _clock_tells_when_diverted() -> void:
	var pack := _stage_divert()
	var s: Dictionary = pack.s
	var p: Dictionary = pack.p
	var foe: Dictionary = pack.foe
	s.round = 3
	s.clock = 2.4
	_ready_unit(s, pack.h)
	_ready_unit(s, pack.ally)
	_ready_unit(s, foe)
	pack.h.open_mend = true
	var ev: Array = Clock.tick(s, p, 0.2)
	check(float(s.clock) < float(s.round), "这一窗没有跨回合清掉修整标记")
	check(_has_text(ev, AI.MEND_DIVERT_TELL), "时钟推进在改打别人时写出短报")
	check(bool(pack.h.get("open_mend", false)), "没跨回合时修整标记还在")
	_no_hidden(s, "时钟推进后")


func _silent_when_no_other() -> void:
	var pack := _fresh()
	var s: Dictionary = pack.s
	var p: Dictionary = pack.p
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _add_foe(s, Vector2i(10, 9))
	h.pos = Vector2i(10, 10)
	h.open_mend = true
	_ready_unit(s, h)
	_ready_unit(s, foe)
	var pick = AI.pick_target(s, Db.get_data(), foe, [h])
	check(pick != null and pick.id == h.id, "没有别人时仍打修整者")
	var ev: Array = Session.end_turn(s, p)
	check(not _has_text(ev, AI.MEND_DIVERT_TELL), "没有别人时不写假提示")
	s.round = 3
	s.clock = 2.4
	h.open_mend = true
	_ready_unit(s, h)
	_ready_unit(s, foe)
	var ev2: Array = Clock.tick(s, p, 0.2)
	check(not _has_text(ev2, AI.MEND_DIVERT_TELL), "只有修整者时时钟也不出句")


func _silent_when_none_mending() -> void:
	var pack := _fresh()
	var s: Dictionary = pack.s
	var p: Dictionary = pack.p
	var h: Dictionary = Rules.unit(s, "hero")
	var ally: Dictionary = _add_ally(s, Vector2i(12, 9))
	var foe: Dictionary = _add_foe(s, Vector2i(10, 9))
	h.pos = Vector2i(10, 10)
	h.erase("open_mend")
	ally.erase("open_mend")
	_ready_unit(s, h)
	_ready_unit(s, ally)
	_ready_unit(s, foe)
	var pick = AI.pick_target(s, Db.get_data(), foe, [h, ally])
	check(pick != null and pick.id == h.id, "没人修整时仍打近的人")
	var ev: Array = Session.end_turn(s, p)
	check(not _has_text(ev, AI.MEND_DIVERT_TELL), "没人在修整时不写假提示")


func _silent_on_open_wait() -> void:
	var pack := _fresh()
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var ally: Dictionary = _add_ally(s, Vector2i(12, 9))
	var foe: Dictionary = _add_foe(s, Vector2i(10, 9))
	h.pos = Vector2i(10, 10)
	h.open_mend = true
	_ready_unit(s, h)
	_ready_unit(s, ally)
	_ready_unit(s, foe)
	_expose_foe(s, foe)
	foe.open_react_at = Clock.time_of(s)
	var acts: Array = OpenAct.plan(s, foe.id)
	check(acts.size() == 1 and acts[0].get("type") == "wait", "打不掉时开口三选仍选修整")
	var line := AI.mend_divert_line(s, foe, acts, false)
	check(line == "", "开口后选修整时不写改打短报")


func _expose_foe(s: Dictionary, u: Dictionary) -> void:
	u.st["exposed"] = int(s.round) + 2


func _pick_target_unchanged() -> void:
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
	h.erase("open_mend")
	var near = AI.pick_target(s, Db.get_data(), a, [h, b])
	check(near != null and near.id == h.id, "没有修整标记时仍打最近的人")


func _open_act_unchanged() -> void:
	var pack := _fresh()
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _add_foe(s, Vector2i(6, 8))
	h.pos = Vector2i(6, 9)
	_ready_unit(s, h)
	_ready_unit(s, foe)
	_expose_foe(s, foe)
	h.hp = 2
	var acts: Array = OpenAct.plan(s, foe.id)
	check(not acts.is_empty() and acts[acts.size() - 1].get("type") == "skill", "打得掉时选择反击")
	h.hp = int(h.max_hp)
	h.st["rooted"] = int(s.round) + 2
	acts = OpenAct.plan(s, foe.id)
	check(not acts.is_empty() and acts[0].get("type") == "move", "敌人被限制行动时选择撤离")
	h.st.erase("rooted")
	var ally: Dictionary = _add_foe(s, Vector2i(7, 9))
	_ready_unit(s, ally)
	acts = OpenAct.plan(s, foe.id)
	check(acts.size() == 1 and acts[0].get("type") == "wait", "有队友靠近威胁时选择修整")
	s.units.erase(ally)
	acts = OpenAct.plan(s, foe.id)
	check(acts.size() == 1 and acts[0].get("type") == "wait", "打不掉时默认修整")


func _strip_courtesy_unchanged() -> void:
	var pack: Dictionary = _fresh()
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
	var pack := _stage_divert()
	var s: Dictionary = pack.s
	var p: Dictionary = pack.p
	var ev: Array = Session.end_turn(s, p)
	check(_has_text(ev, AI.MEND_DIVERT_TELL), "改打别人后仍可编码")
	p.continuum = Session.encode(s)
	p.schema = 4
	check(int(p.schema) == 4 and Growth.validate(p) and Session.valid(s), "改打短报后存档仍是 schema 4")
	var back: Dictionary = Session.decode(p.continuum)
	check(Session.valid(back), "改打短报后的存档能通过校验")


func _idle(app, frames := 120) -> void:
	for _i in frames:
		if app.main != null and not app.main.busy:
			break
		await process_frame


func _hud_shows_line() -> void:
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
	var ev: Array = [{"t": "text", "id": "slime_small", "s": AI.MEND_DIVERT_TELL}]
	app.main._show_open_act(ev)
	check(str(app.main.hud.info.text).contains(AI.MEND_DIVERT_TELL), "信息栏写出改打短报")
	app.main._show_open_act(ev)
	check(_line_count(str(app.main.hud.info.text), AI.MEND_DIVERT_TELL) == 2, "旧句还在时后一次仍会再写")
	var rest := "营地提示"
	app.main.hud.info.text = rest
	var batch: Array = [
		{"t": "text", "id": "slime_small", "s": AI.MEND_DIVERT_TELL},
		{"t": "text", "id": "slime_small", "s": AI.MEND_DIVERT_TELL},
	]
	app.main._show_open_act(batch)
	var stacked := str(app.main.hud.info.text)
	check(_line_count(stacked, AI.MEND_DIVERT_TELL) == 2, "同一批两次转火信息条能看出两次")
	check(stacked.begins_with(AI.MEND_DIVERT_TELL + "\n" + AI.MEND_DIVERT_TELL + "\n"), "同一批两次都顶在信息条上")
	app.main.hud.info.text = rest
	app.main._show_open_act([{"t": "text", "id": "slime_small", "s": "别的一句"}])
	check(not str(app.main.hud.info.text).contains(AI.MEND_DIVERT_TELL), "没有转火短报时信息条仍不出这句")
	app.main.hud.info.text = AI.MEND_DIVERT_TELL + "\n" + rest
	app.main._show_open_act([])
	app.main._show_open_act([{"t": "hit", "id": "slime_small"}, {"t": "text", "id": "slime_small", "s": "别的一句"}])
	check(_line_count(str(app.main.hud.info.text), AI.MEND_DIVERT_TELL) == 1, "没有新的转火短报时不另写一行")
	app.queue_free()
	if FileAccess.file_exists(Store.PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Store.PATH))
