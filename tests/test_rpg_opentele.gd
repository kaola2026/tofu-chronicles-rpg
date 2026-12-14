extends SceneTree

const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Climate = preload("res://rpg/climate.gd")
const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const Combat = preload("res://core/combat.gd")
const Aim = preload("res://core/aim.gd")
const Clock = preload("res://rpg/clock.gd")
const Runtime = preload("res://rpg/runtime.gd")
const Chapters = preload("res://rpg/chapters.gd")
const Controls = preload("res://rpg/controls.gd")
const Skills = preload("res://rpg/skills.gd")
const Db = preload("res://core/db.gd")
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
	_tells_show_and_clear()
	_dry_tempered_quiet()
	_climate_opening_enters_aim()
	_wall_and_lightning_still_open()
	_prologue_puddle()
	_old_save_and_start()
	await _ui_chase()
	print("RPG OPENTELE " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func _fresh() -> Dictionary:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	Climate.ensure(s)
	return {"p": p, "s": s}

func _tick(s: Dictionary, p: Dictionary) -> Array:
	var ev: Array = []
	ev.append_array(Climate.tick(s))
	ev.append_array(Rules.end_round(s))
	Runtime.round_start(s)
	ev.append_array(Climate.soak(s))
	Clock.sync_after_round(s)
	Session.detect(s)
	Session.settle(s, p)
	return ev

func _clear_floor(s: Dictionary, c: Vector2i) -> Dictionary:
	s.tiles[c.y][c.x] = {"type": "floor", "st": {}, "heat": 0, "damp": 0}
	return s.tiles[c.y][c.x]

func _foe(s: Dictionary) -> Dictionary:
	for u in s.units:
		if u is Dictionary and u.get("team") == "enemy" and int(u.get("hp", 0)) > 0:
			if str(u.get("id", "")) != Chapters.ID:
				return u
	var pro = Rules.unit(s, Chapters.ID)
	return pro if pro != null else {}

func _arm(u: Dictionary, piece: String) -> void:
	u.equip = [piece]
	u.broken = {}
	u.dented = {}
	u.temp = 0
	u.st.erase("wet")
	u.st.erase("exposed")
	u.st.erase("shocked")
	u.st.erase("burning")
	u.erase("soak")
	u.erase("soak_at")
	u.erase("gear_wet")
	u.erase("seam_wide")

func _place_duel(s: Dictionary, p: Dictionary, h: Dictionary, foe: Dictionary) -> void:
	var hero_at := Vector2i(11, 3)
	var foe_at := Vector2i(12, 3)
	for c in [hero_at, foe_at, Vector2i(13, 3), Vector2i(14, 3)]:
		_clear_floor(s, c)
	var park := Vector2i(16, 1)
	for u in s.units:
		if u is Dictionary and u != h and u != foe and int(u.get("hp", 0)) > 0:
			while Board.inside(s, park) and (Board.solid(s, Db.get_data(), park) or Board.unit_at(s, park) != null):
				park += Vector2i.LEFT
			if Board.inside(s, park) and not Board.solid(s, Db.get_data(), park):
				u.pos = park
				park += Vector2i.LEFT
	h.pos = hero_at
	h.facing = Vector2i.RIGHT
	foe.pos = foe_at
	foe.facing = Vector2i.LEFT
	h.ready_at = Clock.time_of(s)
	h.acted = false
	Session.detect(s)
	Session.settle(s, p)

func _strike(s: Dictionary, p: Dictionary, at: Vector2i, part: String = "") -> Dictionary:
	var h: Dictionary = Rules.unit(s, "hero")
	h.ready_at = Clock.time_of(s)
	h.acted = false
	var a := {"type": "skill", "id": "hero", "skill": "strike", "target": at}
	if part != "":
		a.part = part
	return Session.apply(s, p, a)

func _tells_of(s: Dictionary, u: Dictionary) -> Array:
	return Climate.unit_tells(s, u)

func _has_tell(s: Dictionary, u: Dictionary, word: String) -> bool:
	for mark in _tells_of(s, u):
		var m := str(mark)
		if m == word or (word in ["手残", "脚残", "头残"] and m.begins_with(word)):
			return true
	return false

func _tells_show_and_clear() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _foe(s)
	check(not foe.is_empty(), "有可标的敌人")
	if foe.is_empty():
		return
	_arm(foe, "copper_mail")
	_place_duel(s, p, h, foe)
	check(_tells_of(s, foe).is_empty() and _tells_of(s, h).is_empty(), "干温完好时敌我都没有湿热松破标")
	Combat.set_status(s, Db.get_data(), [], foe, "wet")
	foe.gear_wet = {"copper_mail": true}
	check(_has_tell(s, foe, "湿"), "湿甲在场上标「湿」")
	check(not _has_tell(s, foe, "电"), "单纯潮湿不标「电」")
	foe.st.erase("wet")
	foe.erase("gear_wet")
	check(not _has_tell(s, foe, "湿"), "干燥后「湿」标消失")
	foe.temp = 1
	check(_has_tell(s, foe, "热"), "过热在场上标「热」")
	foe.temp = 0
	check(not _has_tell(s, foe, "热"), "体温回落后「热」标消失")
	foe.dented = {"copper_mail": true}
	check(_has_tell(s, foe, "松"), "松动的甲在场上标「松」")
	foe.dented = {}
	check(not _has_tell(s, foe, "松"), "甲不再松时「松」标消失")
	Combat.set_status(s, Db.get_data(), [], foe, "exposed")
	check(_has_tell(s, foe, "破"), "破绽在场上标「破」")
	foe.st.erase("exposed")
	check(not _has_tell(s, foe, "破"), "破绽结束后「破」标消失")
	# 英雄同样会被标。
	_arm(h, "leather")
	Combat.set_status(s, Db.get_data(), [], h, "wet")
	h.gear_wet = {"leather": true}
	h.temp = 1
	h.dented = {"leather": true}
	Combat.set_status(s, Db.get_data(), [], h, "exposed")
	var hero_marks: Array = _tells_of(s, h)
	check("湿" in hero_marks and "热" in hero_marks and "松" in hero_marks and "破" in hero_marks, "英雄湿、热、松、破都会标")
	check(not "电" in hero_marks, "英雄单纯潮湿也不标「电」")
	h.st.erase("wet")
	h.st.erase("exposed")
	h.temp = 0
	h.dented = {}
	h.erase("gear_wet")
	check(_tells_of(s, h).is_empty(), "英雄状态清除后标也消失")
	var mapped: Dictionary = Climate.unit_mark_map(s)
	check(not mapped.has(str(foe.id)) and not mapped.has("hero"), "干温单位不进场上标表")

func _dry_tempered_quiet() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _foe(s)
	_arm(foe, "plate")
	_place_duel(s, p, h, foe)
	check(_tells_of(s, foe).is_empty(), "挨打前干温铁甲没有湿热松破标")
	var ev: Dictionary = _strike(s, p, foe.pos)
	check(ev.ok, "干温铁甲可以被重击打到")
	check(not _has_tell(s, foe, "湿") and not _has_tell(s, foe, "热") and not _has_tell(s, foe, "破"), "打在干温铁甲上不会凭空标湿、热或破")
	if foe.get("dented", {}).has("plate"):
		check(_has_tell(s, foe, "松"), "这一击若把甲打松，场上能看见「松」")
	else:
		check(not _has_tell(s, foe, "松"), "甲还没松时不标「松」")
	check(not Combat.has(s, foe, "exposed"), "打在干温铁甲上不会得到气候破绽")
	check(Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "没有破绽时不会走进瞄准")
	check(foe.broken.is_empty(), "空重击不会剥掉干温甲")

func _climate_opening_enters_aim() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _foe(s)
	_arm(foe, "copper_mail")
	_place_duel(s, p, h, foe)
	Combat.set_status(s, Db.get_data(), [], foe, "wet")
	foe.gear_wet = {"copper_mail": true}
	check(Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "打出破绽前空重击不会进瞄准")
	var first: Dictionary = _strike(s, p, foe.pos)
	check(first.ok and Combat.has(s, foe, "exposed"), "打在湿导电甲上会露出破绽")
	check(_has_tell(s, foe, "湿") and _has_tell(s, foe, "破"), "破绽后场上能看见「湿」和「破」")
	check(foe.broken.is_empty(), "这一击只是露出破绽，空重击不会当场剥甲")
	check(Aim.should_aim(s, Db.get_data(), h, Db.get_data().skills.strike, foe), "气候破绽后重击可进原处决瞄准")
	check(Combat.aim_parts(s, Db.get_data(), foe).has("torso"), "可以瞄准被护住的躯干")
	var chase: Dictionary = Controls.followup_aim(s, h, "strike", foe.pos)
	check(not chase.is_empty() and str(chase.get("id", "")) == str(foe.id), "气候破绽后下一次合法进攻走进原瞄准入口")
	# 再打一记不带瞄准的空重击，仍然不能自动剥甲。
	h.pos = foe.pos + Vector2i.LEFT
	if Board.unit_at(s, h.pos) != null or Board.solid(s, Db.get_data(), h.pos):
		h.pos = foe.pos + Vector2i.RIGHT
	h.facing = Board.toward(h.pos, foe.pos)
	var blank: Dictionary = _strike(s, p, foe.pos)
	check(blank.ok, "破绽窗口里空重击仍可打到")
	check(not foe.get("broken", {}).has("copper_mail"), "空重击仍然不会自动剥甲")
	# 过热铁甲：松和破都要能看见，并走进同一瞄准入口。
	var heat: Dictionary = _fresh()
	var hp: Dictionary = heat.p
	var hs: Dictionary = heat.s
	var hh: Dictionary = Rules.unit(hs, "hero")
	var hfoe: Dictionary = _foe(hs)
	_arm(hfoe, "plate")
	_place_duel(hs, hp, hh, hfoe)
	_clear_floor(hs, hfoe.pos)
	hs.tiles[hfoe.pos.y][hfoe.pos.x].heat = 2
	hs.tiles[hfoe.pos.y][hfoe.pos.x].damp = -1
	hfoe.temp = 1
	check(_has_tell(hs, hfoe, "热"), "过热铁甲在挨打前就能看见「热」")
	var hv: Dictionary = _strike(hs, hp, hfoe.pos)
	check(hv.ok and hfoe.get("dented", {}).has("plate") and Combat.has(hs, hfoe, "exposed"), "过热铁甲被打中后会松动并露出破绽")
	check(_has_tell(hs, hfoe, "热") and _has_tell(hs, hfoe, "松") and _has_tell(hs, hfoe, "破"), "热甲松动后场上能看见「热」「松」「破」")
	check(hfoe.broken.is_empty(), "过热甲只是松动，不会当场整件剥掉")
	check(not Controls.followup_aim(hs, hh, "strike", hfoe.pos).is_empty(), "热甲破绽同样走进原瞄准入口")
	# 湿皮。
	var cloth: Dictionary = _fresh()
	var cp: Dictionary = cloth.p
	var cs: Dictionary = cloth.s
	var ch: Dictionary = Rules.unit(cs, "hero")
	var cfoe: Dictionary = _foe(cs)
	_arm(cfoe, "leather")
	_place_duel(cs, cp, ch, cfoe)
	Combat.set_status(cs, Db.get_data(), [], cfoe, "wet")
	cfoe.gear_wet = {"leather": true}
	var cev: Dictionary = _strike(cs, cp, cfoe.pos)
	check(cev.ok and Combat.has(cs, cfoe, "exposed"), "打在湿皮上会露出破绽")
	check(_has_tell(cs, cfoe, "湿") and _has_tell(cs, cfoe, "破"), "湿皮破绽在场上能看见")
	check(not Controls.followup_aim(cs, ch, "strike", cfoe.pos).is_empty(), "湿衣破绽同样走进原瞄准入口")

func _wall_and_lightning_still_open() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	check(Growth.command(p, "equip:3") == "" and 3 in p.equipped, "穿上铜匕首")
	var s: Dictionary = Session.decode(p.continuum)
	Chapters.open(s, 2)
	Session.sync_build(s, p)
	Climate.ensure(s)
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = Rules.unit(s, "world_foe_0")
	h.pos = Vector2i(8, 3)
	foe.pos = Vector2i(9, 3)
	Board.tile(s, foe.pos).type = "puddle"
	Combat.enter_cell(s, Db.get_data(), [], foe)
	check(Combat.has(s, foe, "wet"), "站上水洼会湿")
	var ev := Session.apply(s, p, {"type": "skill", "id": "hero", "skill": "strike", "target": foe.pos})
	check(ev.ok, "铜刃重击湿地目标可以打出")
	check(Combat.has(s, foe, "exposed"), "湿加导电兵器仍会打出破绽")
	check(Aim.should_aim(s, Db.get_data(), h, Db.get_data().skills.strike, foe), "雷反应破绽后仍可进处决瞄准")
	check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "雷反应破绽走进同一瞄准入口")
	check(_has_tell(s, foe, "破"), "雷反应破绽在场上标「破」")

	var phys := Growth.fresh()
	var board: Dictionary = Session.decode(phys.continuum)
	Chapters.open(board, 2)
	Session.sync_build(board, phys)
	Climate.ensure(board)
	var hero: Dictionary = Rules.unit(board, "hero")
	var mage: Dictionary = Rules.unit(board, "world_foe_0")
	hero.pos = Vector2i(6, 3)
	mage.pos = Vector2i(9, 3)
	Board.tile(board, Vector2i(12, 3)).type = "wall"
	var hit := Session.apply(board, phys, {"type": "skill", "id": "hero", "skill": "strike", "target": mage.pos})
	check(hit.ok, "重击可以推敌")
	if not Combat.has(board, mage, "exposed"):
		hero.acted = false
		hero.ready_at = Clock.time_of(board)
		mage.pos = Vector2i(10, 3)
		hit = Session.apply(board, phys, {"type": "skill", "id": "hero", "skill": "strike", "target": mage.pos})
	check(Combat.has(board, mage, "exposed"), "重击撞墙后出现物理破绽")
	check(Aim.should_aim(board, Db.get_data(), hero, Db.get_data().skills.strike, mage), "撞墙破绽后仍可进处决")
	check(not Controls.followup_aim(board, hero, "strike", mage.pos).is_empty(), "撞墙破绽走进同一瞄准入口")
	check(_has_tell(board, mage, "破"), "撞墙破绽在场上标「破」")

func _prologue_puddle() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var puddle := Vector2i(3, 2)
	var train = Rules.unit(s, Chapters.ID)
	check(s.tiles[puddle.y][puddle.x].type == "puddle", "序章营地旁仍有水洼")
	check(train != null and train.pos == Chapters.POS, "训练体仍在(2,7)")
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _foe(s)
	_arm(foe, "copper_mail")
	_clear_floor(s, Vector2i(3, 3))
	h.pos = Vector2i(3, 3)
	h.facing = Vector2i.UP
	foe.pos = puddle
	foe.facing = Vector2i.DOWN
	Climate.ensure(s)
	_tick(s, p)
	check(Combat.has(s, foe, "wet") or (foe.get("gear_wet") is Dictionary and bool(foe.gear_wet.get("copper_mail", false))), "铜甲站在序章水洼上会被打湿")
	check(_has_tell(s, foe, "湿"), "序章水洼上的湿甲在场上能看见「湿」")
	var ev: Dictionary = _strike(s, p, foe.pos)
	check(ev.ok, "序章水洼上仍可用重击开打")
	check(Combat.has(s, foe, "exposed"), "打湿序章水洼上的导电甲会露出破绽")
	check(_has_tell(s, foe, "破"), "序章水洼上打出的破绽能看见「破」")
	check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "序章水洼破绽走进原瞄准入口")
	check(s.tiles[puddle.y][puddle.x].type == "puddle", "这一击不会把序章水洼打没")
	var pack2: Dictionary = _fresh()
	var p2: Dictionary = pack2.p
	var s2: Dictionary = pack2.s
	var h2: Dictionary = Rules.unit(s2, "hero")
	var pro: Dictionary = Rules.unit(s2, Chapters.ID)
	h2.pos = Vector2i(2, 6)
	h2.facing = Vector2i.DOWN
	Session.detect(s2)
	Session.settle(s2, p2)
	var hit: Dictionary = _strike(s2, p2, pro.pos)
	check(hit.ok, "序章训练体仍可被重击打到")
	check(Controls.followup_aim(s2, h2, "strike", pro.pos).is_empty() or Combat.has(s2, pro, "exposed"), "没有破绽时打训练体不会误进瞄准")

func _old_save_and_start() -> void:
	var p := Growth.fresh()
	check(Skills.actions(p) == ["strike"], "新档开局只有重击")
	check(not "tide_open" in p.marks and not "heat_conduct" in p.marks, "新档不赠送潮热开甲或导热")
	p.insight = 4
	check(Growth.command(p, "study:magic_art") == "", "旧档先学一门技能以便核对保留")
	p.cleared = [0]
	var raw: Dictionary = Session.decode(p.continuum)
	var at := Vector2i(11, 3)
	raw.tiles[at.y][at.x] = {"type": "floor", "st": {}, "heat": 2, "damp": 0, "hold": int(raw.round) + 4}
	for u in raw.units:
		u.erase("soak")
		u.erase("soak_at")
		u.erase("gear_wet")
	p.continuum = Session.encode(raw)
	check(Growth.validate(p) and int(p.schema) == 4, "缺新键的旧档仍可通过校验，schema 仍为 4")
	check(p.marks == ["magic_art"] and p.cleared == [0], "读档不清技能与已通关")
	var s: Dictionary = Session.decode(p.continuum)
	Climate.ensure(s)
	Climate.soak(s)
	check(Growth.validate(p) and int(p.schema) == 4, "补上气候与浸润后 schema 仍为 4")
	check(p.marks == ["magic_art"] and p.cleared == [0], "补浸润后技能与章节仍在")
	for u in s.units:
		if u is Dictionary:
			check(Climate.unit_keys_ok(u), "旧单位键仍合法")
			if not Combat.has(s, u, "wet") and int(u.get("temp", 0)) == 0 and u.get("dented", {}).is_empty() and not Combat.has(s, u, "exposed"):
				check(Climate.unit_tells(s, u).is_empty(), "旧档干温单位没有新标")

func _idle(app, frames := 90) -> void:
	for _i in frames:
		if app.main != null and not app.main.busy:
			break
		await process_frame

func _ready_hero(app) -> void:
	while app.main != null and (app.main.busy or not Clock.is_ready(app.main.s, Rules.unit(app.main.s, "hero"))):
		await process_frame
	var h: Dictionary = Rules.unit(app.main.s, "hero")
	h.ready_at = Clock.time_of(app.main.s)
	h.acted = false

func _ui_chase() -> void:
	if FileAccess.file_exists(Store.PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Store.PATH))
	var app = Scene.instantiate()
	root.add_child(app)
	await process_frame
	await process_frame
	check(app.panel.buttons.has("new"), "标题有新档入口")
	if not app.panel.buttons.has("new"):
		app.queue_free()
		return
	app.panel.buttons["new"].pressed.emit()
	await process_frame
	await process_frame
	for _i in 10:
		if app.main != null and app.screen == "world":
			break
		await process_frame
	check(app.screen == "world" and app.main != null, "新档进入世界")
	if app.main == null:
		app.queue_free()
		return
	var s: Dictionary = app.main.s
	var p: Dictionary = app.profile
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _foe(s)
	check(not foe.is_empty(), "世界里有可打的敌人")
	if foe.is_empty():
		app.queue_free()
		return
	_arm(foe, "copper_mail")
	_place_duel(s, p, h, foe)
	Combat.set_status(s, Db.get_data(), [], foe, "wet")
	foe.gear_wet = {"copper_mail": true}
	app.main._refresh()
	await process_frame
	var board_marks = app.main.board.unit_tells.get(str(foe.id), [])
	check("湿" in board_marks, "正式棋盘把湿甲标成「湿」")
	check(not "电" in board_marks, "正式棋盘不会把单纯潮湿标成「电」")
	await _ready_hero(app)
	var hp0 := int(foe.hp)
	app.main.press_attack()
	await _idle(app)
	check(not app.main.aim_view.visible, "第一记空重击先打出破绽，不直接开瞄准")
	check(Combat.has(s, foe, "exposed"), "第一记打在湿导电甲上会露出破绽")
	check(foe.broken.is_empty(), "第一记空重击不会自动剥甲")
	check(int(foe.hp) < hp0, "第一记空重击确实打中了")
	app.main._refresh()
	await process_frame
	var after_marks = app.main.board.unit_tells.get(str(foe.id), [])
	check("湿" in after_marks and "破" in after_marks, "破绽出现后正式棋盘能看见「湿」和「破」")
	# 贴回去再追。
	h.pos = foe.pos + Vector2i.LEFT
	if Board.unit_at(s, h.pos) != null or Board.solid(s, Db.get_data(), h.pos):
		h.pos = foe.pos + Vector2i.RIGHT
	h.facing = Board.toward(h.pos, foe.pos)
	Session.detect(s)
	Session.settle(s, p)
	await _ready_hero(app)
	var hp1 := int(foe.hp)
	var broken1: bool = foe.get("broken", {}).has("copper_mail")
	app.main.press_attack()
	await process_frame
	check(app.main.aim_view.visible, "气候破绽后下一次重击打开原瞄准窗口")
	check(app.main.skill == "strike", "瞄准窗口用的是原重击处决")
	if app.main.aim_view.visible:
		var fl: Dictionary = app.main.aim_view.fl
		check("torso" in fl.get("live", []), "瞄准窗口可以对准被护住的躯干")
		app.main.aim_view.cancel()
		await process_frame
	check(not app.main.aim_view.visible, "取消瞄准后窗口关上")
	check(app.main.skill == "", "取消瞄准后不会留在技能模式")
	check(int(foe.hp) == hp1 and foe.get("broken", {}).has("copper_mail") == broken1, "取消瞄准不会自动打出或剥甲")
	# 撞墙破绽也走同一入口。
	if app.main.aim_view.visible:
		app.main.aim_view.cancel()
		await process_frame
	var wall_foe: Dictionary = _foe(s)
	_arm(wall_foe, "copper_mail")
	_place_duel(s, p, h, wall_foe)
	_clear_floor(s, Vector2i(13, 3))
	s.tiles[3][13] = {"type": "wall", "st": {}}
	h.pos = Vector2i(11, 3)
	h.facing = Vector2i.RIGHT
	wall_foe.pos = Vector2i(12, 3)
	Session.detect(s)
	Session.settle(s, p)
	await _ready_hero(app)
	app.main.press_attack()
	await _idle(app)
	if not Combat.has(s, wall_foe, "exposed"):
		# 若这一推没有撞上，贴墙再打一次。
		h.pos = wall_foe.pos + Vector2i.LEFT
		h.facing = Vector2i.RIGHT
		await _ready_hero(app)
		app.main.press_attack()
		await _idle(app)
	check(Combat.has(s, wall_foe, "exposed"), "正式入口里重击撞墙仍会破绽")
	if Board.dist(h.pos, wall_foe.pos) != 1:
		h.pos = wall_foe.pos + Vector2i.LEFT
		if Board.unit_at(s, h.pos) != null or Board.solid(s, Db.get_data(), h.pos):
			h.pos = wall_foe.pos + Vector2i.RIGHT
		h.facing = Board.toward(h.pos, wall_foe.pos)
	await _ready_hero(app)
	app.main.press_attack()
	await process_frame
	check(app.main.aim_view.visible, "撞墙破绽后下一次重击同样打开原瞄准窗口")
	if app.main.aim_view.visible:
		app.main.aim_view.cancel()
		await process_frame
	app.queue_free()
	await process_frame
