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
	_aim_strip_exposes()
	_armored_not_marked()
	_followup_on_bare()
	_blank_and_cancel_do_not_strip()
	_climate_acts_on_body()
	_openings_and_tells_remain()
	_old_save_and_start()
	await _ui_strip_chase()
	print("RPG EXPOSE " + ("OK" if failures == 0 else "FAIL"))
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
	u.disabled = {}
	u.wounds = {}

func _tough(u: Dictionary, n: int = 40) -> void:
	u.max_hp = maxi(int(u.get("max_hp", 1)), n)
	u.hp = u.max_hp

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

func _strike(s: Dictionary, p: Dictionary, at: Vector2i, part: String = "", aim: String = "") -> Dictionary:
	var h: Dictionary = Rules.unit(s, "hero")
	h.ready_at = Clock.time_of(s)
	h.acted = false
	var a := {"type": "skill", "id": "hero", "skill": "strike", "target": at}
	if part != "":
		a.part = part
	if aim != "":
		a.aim = aim
	return Session.apply(s, p, a)

func _tells_of(s: Dictionary, u: Dictionary) -> Array:
	return Climate.unit_tells(s, u)

func _has_tell(s: Dictionary, u: Dictionary, word: String) -> bool:
	for mark in _tells_of(s, u):
		var m := str(mark)
		if m == word or (word in ["手残", "脚残", "头残"] and m.begins_with(word)):
			return true
	return false

func _has_text(ev: Array, uid: String, needle: String) -> bool:
	for e in ev:
		if e is Dictionary and e.get("t") == "text" and str(e.get("id", "")) == uid:
			if needle in str(e.get("s", "")):
				return true
	return false

func _open_then_strip(s: Dictionary, p: Dictionary, h: Dictionary, foe: Dictionary, piece: String) -> Dictionary:
	_arm(foe, piece)
	_tough(foe)
	_place_duel(s, p, h, foe)
	Combat.set_status(s, Db.get_data(), [], foe, "wet")
	foe.gear_wet = {piece: true}
	var first: Dictionary = _strike(s, p, foe.pos)
	var opened: bool = first.ok and Combat.has(s, foe, "exposed")
	var blank_broke: bool = foe.get("broken", {}).has(piece)
	var second: Dictionary = {"ok": false, "ev": []}
	if opened and not blank_broke:
		second = _strike(s, p, foe.pos, "torso", "outer")
	return {"first": first, "second": second, "opened": opened, "blank_broke": blank_broke}

func _aim_strip_exposes() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _foe(s)
	check(not foe.is_empty(), "有可剥甲的敌人")
	if foe.is_empty():
		return
	var evs: Dictionary = _open_then_strip(s, p, h, foe, "copper_mail")
	check(bool(evs.opened), "先打出破绽")
	check(not bool(evs.blank_broke), "第一记空重击不会自动剥甲")
	check(evs.second.ok and foe.get("broken", {}).has("copper_mail"), "瞄准追击可以把铜甲剥掉")
	check("torso" in Combat.bare_parts(Db.get_data(), foe), "躯干在甲落后裸露")
	check(Combat.armor(Db.get_data(), foe, "torso") == 0, "裸露躯干失去这件甲的防护")
	check(not "conductive" in Combat.tags(s, Db.get_data(), foe), "铜甲脱落后不再导电")
	check(_has_tell(s, foe, "裸"), "甲落后场上能看见「裸」")
	check(_has_text(evs.second.ev, str(foe.id), "甲脱落了"), "甲脱落时场上有短报「甲脱落了」")
	check(int(foe.hp) > 0, "剥甲本身不会直接处决")
	# 英雄同样会在甲落后露出「裸」，并失去这件的防护和材质。
	_arm(h, "leather")
	_tough(h)
	h.broken = {"leather": true}
	check("torso" in Combat.bare_parts(Db.get_data(), h), "英雄皮甲脱落后躯干也裸露")
	check(Combat.armor(Db.get_data(), h, "torso") == 0, "英雄裸露躯干失去皮甲防护")
	check(_has_tell(s, h, "裸"), "英雄甲落后场上也能看见「裸」")
	h.broken = {}
	check(not _has_tell(s, h, "裸") and Combat.armor(Db.get_data(), h, "torso") > 0, "甲修好或还在时「裸」标消失")

func _armored_not_marked() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _foe(s)
	_arm(foe, "plate")
	_tough(foe)
	_place_duel(s, p, h, foe)
	check(Combat.bare_parts(Db.get_data(), foe).is_empty(), "完好铁甲没有裸露部位")
	check(not _has_tell(s, foe, "裸") and not _has_tell(s, h, "裸"), "还穿着完好甲的单位不标「裸」")
	# 只松动、还没脱落时也不标「裸」。
	foe.dented = {"plate": true}
	Combat.set_status(s, Db.get_data(), [], foe, "exposed")
	check(_has_tell(s, foe, "松") and _has_tell(s, foe, "破"), "松动破绽仍标「松」和「破」")
	check(not _has_tell(s, foe, "裸") and foe.broken.is_empty(), "甲还在时即使有破绽也不标「裸」")
	# 外层掉了但里层还在挡，也不算裸。铜甲和皮都只盖躯干，避免手因外层独盖而裸。
	foe.equip = ["leather", "copper_mail"]
	foe.broken = {"copper_mail": true}
	foe.dented = {}
	foe.st.erase("exposed")
	check(Combat.armor(Db.get_data(), foe, "torso") > 0, "外层脱落后里层还在挡")
	check(Combat.bare_parts(Db.get_data(), foe).is_empty(), "里层还在时没有裸露部位")
	check(not _has_tell(s, foe, "裸"), "里层还在挡时不标「裸」")

func _followup_on_bare() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _foe(s)
	_open_then_strip(s, p, h, foe, "copper_mail")
	check(foe.get("broken", {}).has("copper_mail"), "追击后铜甲已脱落")
	# 破绽结束后，裸露部位仍是可追的开口。
	foe.st.erase("exposed")
	check(not Combat.has(s, foe, "exposed"), "临时破绽已经结束")
	check(_has_tell(s, foe, "裸") and not _has_tell(s, foe, "破"), "破绽结束后仍能看见「裸」")
	check("torso" in Combat.aim_parts(s, Db.get_data(), foe), "裸露躯干仍可进入原瞄准部位")
	check(Aim.should_aim(s, Db.get_data(), h, Db.get_data().skills.strike, foe), "裸露部位可进原处决瞄准")
	var chase: Dictionary = Controls.followup_aim(s, h, "strike", foe.pos)
	check(not chase.is_empty() and str(chase.get("id", "")) == str(foe.id), "甲落后下一次合法进攻走进原瞄准入口")
	# 打在已裸露的手上，可以按现有规则暂时致残，而不是直接处决。
	var limb: Dictionary = _fresh()
	var lp: Dictionary = limb.p
	var ls: Dictionary = limb.s
	var lh: Dictionary = Rules.unit(ls, "hero")
	var lfoe: Dictionary = _foe(ls)
	_arm(lfoe, "plate")
	_tough(lfoe)
	_place_duel(ls, lp, lh, lfoe)
	Combat.set_status(ls, Db.get_data(), [], lfoe, "wet")
	lfoe.gear_wet = {"plate": true}
	lfoe.temp = 1
	_strike(ls, lp, lfoe.pos)
	_strike(ls, lp, lfoe.pos, "arm", "arm")
	check(lfoe.get("broken", {}).has("plate"), "瞄准手臂可以把盖住手的铁甲剥掉")
	check("arm" in Combat.bare_parts(Db.get_data(), lfoe), "手在甲落后裸露")
	lfoe.st.erase("exposed")
	_tough(lfoe)
	var stabbed: Dictionary = _strike(ls, lp, lfoe.pos, "arm", "arm")
	check(stabbed.ok and int(lfoe.hp) > 0 and int(lfoe.hp) < lfoe.max_hp, "追打裸手会受伤，但不会自动处决")
	check(Combat.crippled(ls, lfoe, "arm") or lfoe.get("disabled", {}).has("arm"), "打在已裸露的手上可按现有规则暂时致残")

func _blank_and_cancel_do_not_strip() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _foe(s)
	_arm(foe, "copper_mail")
	_tough(foe)
	_place_duel(s, p, h, foe)
	Combat.set_status(s, Db.get_data(), [], foe, "wet")
	foe.gear_wet = {"copper_mail": true}
	check(Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "打出破绽前空重击不会进瞄准")
	var first: Dictionary = _strike(s, p, foe.pos)
	check(first.ok and Combat.has(s, foe, "exposed"), "打在湿导电甲上会露出破绽")
	check(foe.broken.is_empty(), "空重击不会自动剥甲")
	check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "破绽后走进原瞄准入口")
	# 再打一记不带瞄准的空重击，仍然不能自动剥甲。
	var blank: Dictionary = _strike(s, p, foe.pos)
	check(blank.ok, "破绽窗口里空重击仍可打到")
	check(not foe.get("broken", {}).has("copper_mail"), "空重击仍然不会自动剥甲")
	check(Combat.bare_parts(Db.get_data(), foe).is_empty() and not _has_tell(s, foe, "裸"), "没剥掉时不标「裸」")

func _climate_acts_on_body() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _foe(s)
	_open_then_strip(s, p, h, foe, "copper_mail")
	check(foe.get("broken", {}).has("copper_mail"), "铜甲已脱落")
	check(not "conductive" in Combat.tags(s, Db.get_data(), foe), "脱落的铜甲不再给人体导电")
	foe.st.erase("wet")
	foe.st.erase("exposed")
	foe.erase("gear_wet")
	foe.temp = 0
	# 把人引进序章水洼：湿气作用在身体上，而不是已经没有的铜甲。
	var puddle := Vector2i(3, 2)
	_clear_floor(s, Vector2i(3, 3))
	h.pos = Vector2i(3, 3)
	foe.pos = puddle
	Climate.ensure(s)
	_tick(s, p)
	_tick(s, p)
	check(Combat.has(s, foe, "wet") or _has_tell(s, foe, "湿"), "甲落后站在水洼上，身体仍会被打湿")
	check(not "conductive" in Combat.tags(s, Db.get_data(), foe), "裸露身体不会因为已经脱落的铜甲而导电")
	# 热也作用在身体上。
	var heat_at := Vector2i(14, 3)
	_clear_floor(s, heat_at).heat = 2
	_clear_floor(s, Vector2i(13, 3))
	foe.pos = heat_at
	foe.temp = 0
	foe.erase("soak")
	foe.erase("soak_at")
	_tick(s, p)
	_tick(s, p)
	check(int(foe.temp) >= 1 or _has_tell(s, foe, "热"), "甲落后站在热格上，身体仍会升温")

func _openings_and_tells_remain() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _foe(s)
	_arm(foe, "copper_mail")
	_tough(foe)
	_place_duel(s, p, h, foe)
	Combat.set_status(s, Db.get_data(), [], foe, "wet")
	foe.gear_wet = {"copper_mail": true}
	check(_has_tell(s, foe, "湿") and not _has_tell(s, foe, "电"), "湿甲仍标「湿」，单纯潮湿不标「电」")
	var ev: Dictionary = _strike(s, p, foe.pos)
	check(ev.ok and Combat.has(s, foe, "exposed"), "气候破绽仍在")
	check(_has_tell(s, foe, "湿") and _has_tell(s, foe, "破"), "气候破绽后仍能看见「湿」和「破」")
	check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "气候破绽仍走进原瞄准入口")
	# 撞墙破绽。
	var wall: Dictionary = _fresh()
	var wp: Dictionary = wall.p
	var ws: Dictionary = wall.s
	var wh: Dictionary = Rules.unit(ws, "hero")
	var wfoe: Dictionary = _foe(ws)
	_arm(wfoe, "copper_mail")
	_tough(wfoe)
	_place_duel(ws, wp, wh, wfoe)
	_clear_floor(ws, Vector2i(13, 3))
	ws.tiles[3][13] = {"type": "wall", "st": {}}
	wh.pos = Vector2i(11, 3)
	wh.facing = Vector2i.RIGHT
	wfoe.pos = Vector2i(12, 3)
	Session.detect(ws)
	Session.settle(ws, wp)
	var push: Dictionary = _strike(ws, wp, wfoe.pos)
	if not Combat.has(ws, wfoe, "exposed"):
		wh.pos = wfoe.pos + Vector2i.LEFT
		wh.facing = Vector2i.RIGHT
		push = _strike(ws, wp, wfoe.pos)
	check(push.ok and Combat.has(ws, wfoe, "exposed"), "撞墙仍会破绽")
	check(_has_tell(ws, wfoe, "破") and not Controls.followup_aim(ws, wh, "strike", wfoe.pos).is_empty(), "撞墙破绽仍能看见并走进瞄准")
	# 湿铜触电仍走原路线。
	var bolt: Dictionary = _fresh()
	var bp: Dictionary = bolt.p
	var bs: Dictionary = bolt.s
	var bh: Dictionary = Rules.unit(bs, "hero")
	var bfoe: Dictionary = _foe(bs)
	_arm(bfoe, "copper_mail")
	_tough(bfoe)
	_place_duel(bs, bp, bh, bfoe)
	Combat.set_status(bs, Db.get_data(), [], bfoe, "wet")
	bfoe.gear_wet = {"copper_mail": true}
	check("conductive" in Combat.tags(bs, Db.get_data(), bfoe), "完好湿铜甲仍然导电")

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
			if not Combat.has(s, u, "wet") and int(u.get("temp", 0)) == 0 and u.get("dented", {}).is_empty() and not Combat.has(s, u, "exposed") and u.get("broken", {}).is_empty():
				check(Climate.unit_tells(s, u).is_empty(), "旧档干温完好单位没有新标")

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

func _ui_strip_chase() -> void:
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
	_tough(foe)
	_place_duel(s, p, h, foe)
	Combat.set_status(s, Db.get_data(), [], foe, "wet")
	foe.gear_wet = {"copper_mail": true}
	app.main._refresh()
	await process_frame
	var board_marks = app.main.board.unit_tells.get(str(foe.id), [])
	check("湿" in board_marks and not "裸" in board_marks, "正式棋盘在甲还在时标「湿」而不标「裸」")
	await _ready_hero(app)
	app.main.press_attack()
	await _idle(app)
	check(not app.main.aim_view.visible, "第一记空重击先打出破绽，不直接开瞄准")
	check(Combat.has(s, foe, "exposed") and foe.broken.is_empty(), "第一记露出破绽，不会自动剥甲")
	h.pos = foe.pos + Vector2i.LEFT
	if Board.unit_at(s, h.pos) != null or Board.solid(s, Db.get_data(), h.pos):
		h.pos = foe.pos + Vector2i.RIGHT
	h.facing = Board.toward(h.pos, foe.pos)
	Session.detect(s)
	Session.settle(s, p)
	await _ready_hero(app)
	var hp1 := int(foe.hp)
	app.main.press_attack()
	await process_frame
	check(app.main.aim_view.visible, "破绽后下一次重击打开原瞄准窗口")
	if app.main.aim_view.visible:
		check("torso" in app.main.aim_view.fl.get("live", []), "瞄准窗口可以对准被护住的躯干")
		app.main.aim_view.fire("outer")
		await _idle(app)
	check(not app.main.aim_view.visible, "瞄准打出后窗口关上")
	check(foe.get("broken", {}).has("copper_mail"), "瞄准打中后铜甲脱落")
	check("torso" in Combat.bare_parts(Db.get_data(), foe), "甲落后躯干裸露")
	check(int(foe.hp) > 0 and int(foe.hp) <= hp1, "瞄准剥甲会打到，但不会自动处决")
	app.main._refresh()
	await process_frame
	var after_marks = app.main.board.unit_tells.get(str(foe.id), [])
	check("裸" in after_marks, "正式棋盘在甲落后标「裸」")
	# 临时破绽结束后，裸露部位仍能再进瞄准。取消不会消耗这一击。
	foe.st.erase("exposed")
	_tough(foe)
	if Board.dist(h.pos, foe.pos) != 1:
		h.pos = foe.pos + Vector2i.LEFT
		if Board.unit_at(s, h.pos) != null or Board.solid(s, Db.get_data(), h.pos):
			h.pos = foe.pos + Vector2i.RIGHT
		h.facing = Board.toward(h.pos, foe.pos)
	Session.detect(s)
	Session.settle(s, p)
	await _ready_hero(app)
	var hp2 := int(foe.hp)
	var broken2: bool = foe.get("broken", {}).has("copper_mail")
	app.main.press_attack()
	await process_frame
	check(app.main.aim_view.visible, "甲脱落后下一次重击仍打开原瞄准窗口")
	if app.main.aim_view.visible:
		check("torso" in app.main.aim_view.fl.get("live", []), "瞄准窗口可以对准已裸露的躯干")
		app.main.aim_view.cancel()
		await process_frame
	check(not app.main.aim_view.visible, "取消瞄准后窗口关上")
	check(app.main.skill == "", "取消瞄准后不会留在技能模式")
	check(int(foe.hp) == hp2 and foe.get("broken", {}).has("copper_mail") == broken2, "取消瞄准不会自动打出或改甲")
	app.queue_free()
	await process_frame
