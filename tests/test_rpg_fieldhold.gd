extends SceneTree

const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Store = preload("res://rpg/store.gd")
const Climate = preload("res://rpg/climate.gd")
const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const Skills = preload("res://rpg/skills.gd")
const Clock = preload("res://rpg/clock.gd")
const Runtime = preload("res://rpg/runtime.gd")
const Chapters = preload("res://rpg/chapters.gd")
const Zones = preload("res://rpg/zones.gd")
const Scenery = preload("res://rpg/scenery.gd")
const Scene = preload("res://rpg/game.tscn")
const Db = preload("res://core/db.gd")

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1

func _init() -> void:
	call_deferred("run")

func run() -> void:
	_residual_hold()
	_sourced_lasts_longer()
	_steam_mark()
	_preview_marks()
	_old_save_defaults()
	_gate_coords()
	await _ui_preview_and_gate()
	print("RPG FIELDHOLD " + ("OK" if failures == 0 else "FAIL"))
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

func _clear_floor(s: Dictionary, c: Vector2i) -> void:
	s.tiles[c.y][c.x] = {"type": "floor", "st": {}, "heat": 0, "damp": 0}

func _residual_hold() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var hot := Vector2i(11, 3)
	var dampc := Vector2i(12, 3)
	_clear_floor(s, hot)
	_clear_floor(s, dampc)
	s.tiles[hot.y][hot.x].heat = 2
	s.tiles[dampc.y][dampc.x].damp = 2
	Climate.after_action(s, [{"t": "tile", "c": hot, "into": ""}, {"t": "tile", "c": dampc, "into": ""}], "", null)
	check(Climate.temp_of(s.tiles[hot.y][hot.x]) == 2, "布置后的余热先保持强热")
	check(Climate.humid_of(s.tiles[dampc.y][dampc.x]) == 2, "布置后的余潮先保持强潮")
	check(int(s.tiles[hot.y][hot.x].get("hold", 0)) >= int(s.round) + Climate.HOLD_ROUNDS, "余热记下维持轮次")
	for i in Climate.HOLD_ROUNDS:
		_tick(s, p)
		check(Climate.temp_of(s.tiles[hot.y][hot.x]) == 2, "无火源的余热在第%d轮仍足够开战" % (i + 1))
		check(Climate.humid_of(s.tiles[dampc.y][dampc.x]) == 2, "无积水的余潮在第%d轮仍在" % (i + 1))
		check(Vector2i(11, 3) in Climate.marks(s).heat, "维持期间仍标「热」")
		check(Vector2i(12, 3) in Climate.marks(s).damp, "维持期间仍标「潮」")
	_tick(s, p)
	check(Climate.temp_of(s.tiles[hot.y][hot.x]) == 1, "维持结束后余热开始回落")
	check(Climate.humid_of(s.tiles[dampc.y][dampc.x]) == 1, "维持结束后余潮开始回落")
	check(not Vector2i(11, 3) in Climate.marks(s).heat, "回落后不再标「热」")
	_tick(s, p)
	check(Climate.temp_of(s.tiles[hot.y][hot.x]) == 0, "余热会继续散尽，不会常驻")
	check(Climate.humid_of(s.tiles[dampc.y][dampc.x]) == 0, "余潮会继续散尽，不会常驻")

func _sourced_lasts_longer() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var firec := Vector2i(11, 3)
	var puddle := Vector2i(3, 2)
	# 邻格改成空地，避免草地被点燃后反过来续热。
	for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		_clear_floor(s, firec + d)
	s.tiles[firec.y][firec.x].st["fire"] = int(s.round) + Climate.HOLD_ROUNDS + 6
	s.tiles[firec.y][firec.x].heat = 2
	s.tiles[firec.y][firec.x].damp = -1
	check(s.tiles[puddle.y][puddle.x].type == "puddle", "序章营地旁仍有水洼")
	for i in Climate.HOLD_ROUNDS + 2:
		_tick(s, p)
		check(Climate.temp_of(s.tiles[firec.y][firec.x]) >= 2, "有火源的热在第%d轮仍维持" % (i + 1))
		check(Climate.humid_of(s.tiles[puddle.y][puddle.x]) >= 2, "积水在第%d轮仍保持潮湿" % (i + 1))
		check(s.tiles[puddle.y][puddle.x].type == "puddle", "凉水洼不会自己蒸干")
		check(puddle in Climate.marks(s).wet, "积水仍标「湿」")
	# 火熄后余热也会留几轮，再慢慢散。
	s.tiles[firec.y][firec.x].st.erase("fire")
	s.tiles[firec.y][firec.x].erase("hold")
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		s.tiles[(firec + d).y][(firec + d).x].st.erase("fire")
	var stayed := 0
	for i in Climate.HOLD_ROUNDS + 3:
		_tick(s, p)
		if Climate.temp_of(s.tiles[firec.y][firec.x]) >= 2:
			stayed += 1
	check(stayed >= Climate.HOLD_ROUNDS, "火熄后的余热仍能再留几轮")
	check(Climate.temp_of(s.tiles[firec.y][firec.x]) < 2, "火熄后的余热最终会散，不会常驻")

func _steam_mark() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var c := Vector2i(11, 1)
	_clear_floor(s, c)
	s.tiles[c.y][c.x].st = {"wet": int(s.round)}
	s.tiles[c.y][c.x].heat = 2
	s.tiles[c.y][c.x].damp = -1
	var ev: Array = Climate.tick(s)
	check(ev.any(func(e): return e is Dictionary and str(e.get("s", "")) == "汽"), "热把湿蒸掉时仍有汽的弹出字")
	check(c in Climate.marks(s).steam, "汽会留在格子上，不只是弹出字")
	Rules.end_round(s)
	Runtime.round_start(s)
	Clock.sync_after_round(s)
	check(c in Climate.marks(s).steam, "过一轮后格子上仍能看见「汽」")
	_tick(s, p)
	check(not c in Climate.marks(s).steam, "短汽随后不再标在格子上")
	Climate.tick(s)
	check(not s.tiles[c.y][c.x].has("steam"), "短汽标记随后清除")

func _preview_marks() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var puddle := Vector2i(3, 2)
	var mudc := Vector2i(11, 2)
	var humid := Vector2i(12, 2)
	_clear_floor(s, mudc)
	s.tiles[mudc.y][mudc.x].type = "mud"
	s.tiles[mudc.y][mudc.x].heat = 0
	s.tiles[mudc.y][mudc.x].damp = 2
	_clear_floor(s, humid)
	s.tiles[humid.y][humid.x].damp = 1
	var overlay: Dictionary = Climate.marks(s)
	var preview: Dictionary = Climate.preview_marks(s, Db.get_data(), [puddle, mudc, humid])
	check(puddle in overlay.wet and puddle in preview.wet, "水洼在叠标和预览里都标「湿」")
	check(not mudc in overlay.wet and not mudc in preview.wet, "泥地未积水时预览也不标「湿」")
	check(mudc in overlay.damp and mudc in preview.damp, "强潮泥地在叠标和预览里都标「潮」")
	check(not humid in overlay.wet and not humid in overlay.damp, "只是偏潮的地貌不标")
	check(not humid in preview.wet and not humid in preview.damp, "偏潮地貌的预览也不标「湿」或「潮」")
	check(mudc in preview.mud, "泥地仍保留「泥」标记")
	var raw: Dictionary = Board.ground_marks(s, Db.get_data(), [mudc])
	check(mudc in raw.wet, "原规则仍会把泥地记成湿，只在 RPG 预览里改掉")

func _old_save_defaults() -> void:
	var p := Growth.fresh()
	p.insight = 4
	check(Growth.command(p, "study:magic_art") == "", "先学一门技能以便核对旧档保留")
	p.cleared = [0]
	var raw: Dictionary = Session.decode(p.continuum)
	var at := Vector2i(11, 3)
	raw.tiles[at.y][at.x] = {"type": "floor", "st": {}, "heat": 2, "damp": 0}
	p.continuum = Session.encode(raw)
	check(Growth.validate(p) and int(p.schema) == 4, "缺 hold 的旧档仍可通过校验，schema 仍为 4")
	check(p.marks == ["magic_art"] and p.cleared == [0], "读档不清技能与已通关")
	var s: Dictionary = Session.decode(p.continuum)
	Climate.ensure(s)
	check(Climate.temp_of(s.tiles[at.y][at.x]) == 2 and not s.tiles[at.y][at.x].has("hold"), "ensure 不给旧余热强行写 hold")
	_tick(s, p)
	check(Climate.temp_of(s.tiles[at.y][at.x]) == 2, "旧档余热在第一轮不会立刻散掉")
	check(int(s.tiles[at.y][at.x].get("hold", 0)) > int(s.round) or Climate.temp_of(s.tiles[at.y][at.x]) == 2, "缺 hold 的旧余热会补上维持")
	check(Vector2i(3, 2) in Climate.marks(s).wet, "旧档水洼仍标「湿」")
	check(p.marks == ["magic_art"] and p.cleared == [0] and int(p.schema) == 4, "补上 hold 后技能与章节仍在")

func _gate_coords() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	check(Skills.actions(p) == ["strike"], "新档开局只有重击")
	check(Zones.gate_at(s, Vector2i(4, 9)) != null, "地上入口仍在(4,9)")
	check(Zones.gate_at(s, Vector2i(4, 10)) == null, "名牌格(4,10)不是门")
	check(Vector2i(4, 9) in Zones.gate_cells(s), "入口格列入裂隙标记")
	check(not Vector2i(4, 10) in Zones.gate_cells(s), "名牌格不列入裂隙标记")
	check(Scenery.LANDMARKS[Vector2i(4, 10)] == "旧水房", "旧水房名牌仍在(4,10)")
	check(not Scenery.LANDMARKS.has(Vector2i(4, 9)), "入口格没有用地标名牌冒充门")
	Chapters.open(s, 2)
	Rules.unit(s, "hero").pos = Vector2i(4, 10)
	var entered: Dictionary = Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(4, 9)]})
	check(entered.ok and Zones.current(s) == Zones.RIFT, "从(4,9)进入裂隙")
	check(s.w == 12 and s.h == 10, "裂隙尺寸未改")
	check(Rules.unit(s, "hero").pos == Vector2i(6, 4), "进入仍落到(6,4)")
	check(Vector2i(2, 6) in Zones.gate_cells(s), "裂隙内出口也标在门格上")
	var left: Dictionary = Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(5, 4), Vector2i(4, 4), Vector2i(3, 4), Vector2i(2, 4), Vector2i(2, 5), Vector2i(2, 6)]})
	check(left.ok and Zones.current(s) == Zones.OVERWORLD, "从(2,6)离开裂隙")
	check(Rules.unit(s, "hero").pos == Vector2i(4, 10), "离开仍落到(4,10)")
	check(Vector2i(4, 9) in Zones.gate_cells(s) and not Vector2i(4, 10) in Zones.gate_cells(s), "回到地上后仍只标入口")

func _ui_preview_and_gate() -> void:
	if FileAccess.file_exists(Store.PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Store.PATH))
	var app = Scene.instantiate()
	root.add_child(app)
	await process_frame
	await process_frame
	if not app.panel.buttons.has("new"):
		check(false, "标题有新档入口")
		app.queue_free()
		return
	app.panel.buttons["new"].pressed.emit()
	for _i in 12:
		if app.main != null and app.screen == "world":
			break
		await process_frame
	check(app.screen == "world" and app.main != null, "新档进入世界")
	if app.main == null:
		app.queue_free()
		return
	for _i in 8:
		await process_frame
	check(Vector2i(3, 2) in app.main.board.wet_cells, "开局水洼在棋盘上标「湿」")
	var mudc := Vector2i(11, 2)
	var s: Dictionary = app.main.s
	s.tiles[mudc.y][mudc.x] = {"type": "mud", "st": {}, "heat": 0, "damp": 2}
	Climate.ensure(s)
	app.main.inspect_tile = mudc
	app.main.skill = ""
	app.main.picked = null
	app.main.route.clear()
	app.main._refresh()
	await process_frame
	check(not mudc in app.main.board.wet_cells, "查看泥地时叠标仍不标「湿」")
	check(mudc in app.main.board.damp_cells or mudc in app.main.board.mud_cells, "查看泥地时可见「潮」或「泥」")
	check(not app.main.hud.info.text.contains("蓝字「湿」"), "泥地预览文案不把泥说成积水湿")
	app.main.inspect_tile = Vector2i(3, 2)
	app.main._refresh()
	await process_frame
	check(Vector2i(3, 2) in app.main.board.wet_cells, "查看水洼时仍标「湿」")
	var gate_mark: Node = app.main.board.get_node_or_null("GateMark")
	check(gate_mark != null, "裂隙入口标注画在棋盘上")
	if gate_mark != null:
		check(Vector2i(4, 9) in gate_mark.cells() and not Vector2i(4, 10) in gate_mark.cells(), "标注节点只标(4,9)入口，不标(4,10)名牌")
	Chapters.open(app.main.s, 2)
	app.main.inspect_tile = Vector2i(4, 10)
	app.main._refresh()
	Rules.unit(app.main.s, "hero").pos = Vector2i(4, 10)
	Rules.unit(app.main.s, "hero").spent_move = 0
	Rules.unit(app.main.s, "hero").moved = false
	Rules.unit(app.main.s, "hero").acted = false
	await app.main._run([{"type": "move", "id": "hero", "path": [Vector2i(4, 9)]}])
	for _i in 30:
		if app.main == null or not app.main.busy:
			break
		await process_frame
	check(Zones.current(app.main.s) == Zones.RIFT and Rules.unit(app.main.s, "hero").pos == Vector2i(6, 4), "正式UI从入口进入裂隙仍落到(6,4)")
	check(app.main.inspect_tile == null, "换图后丢弃地上查看格，避免裂隙越界")
	check(app.main.s.w == 12 and app.main.s.h == 10, "裂隙尺寸与目录一致")
	if gate_mark != null:
		check(Vector2i(2, 6) in gate_mark.cells() and not Vector2i(4, 10) in gate_mark.cells(), "裂隙内标注出口门格")
	app.queue_free()
	await process_frame
