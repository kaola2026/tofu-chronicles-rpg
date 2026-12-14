extends SceneTree

const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Store = preload("res://rpg/store.gd")
const Climate = preload("res://rpg/climate.gd")
const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const Combat = preload("res://core/combat.gd")
const Skills = preload("res://rpg/skills.gd")
const Clock = preload("res://rpg/clock.gd")
const Chapters = preload("res://rpg/chapters.gd")
const Zones = preload("res://rpg/zones.gd")
const Scene = preload("res://rpg/game.tscn")
const Db = preload("res://core/db.gd")

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1

func _hint_floater(ev: Array, line: String) -> bool:
	return ev.any(func(e): return e is Dictionary and str(e.get("t", "")) == "tile_text" and str(e.get("s", "")) == line)

func _plant_water(board: Dictionary, c: Vector2i) -> void:
	board.tiles[c.y][c.x].type = "puddle"
	board.tiles[c.y][c.x].st = {}
	board.tiles[c.y][c.x].erase("steam")
	Climate.ensure(board)

func _plant_dry(board: Dictionary, c: Vector2i) -> void:
	board.tiles[c.y][c.x].type = "floor"
	board.tiles[c.y][c.x].st = {}
	board.tiles[c.y][c.x].heat = 0
	board.tiles[c.y][c.x].damp = 0
	board.tiles[c.y][c.x].erase("steam")
	Climate.ensure(board)

func _init() -> void:
	call_deferred("run")

func run() -> void:
	_persist_and_defaults()
	_heat_water_and_duration()
	_lightning_and_marks()
	_wind_and_clock()
	_local_hints()
	await _ui_marks()
	print("RPG CLIMATE " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func _fresh_world() -> Dictionary:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Climate.ensure(s)
	return {"p": p, "s": s}

func _advance(s: Dictionary, p: Dictionary) -> void:
	var ev := []
	ev.append_array(Climate.tick(s))
	ev.append_array(Rules.end_round(s))
	preload("res://rpg/runtime.gd").round_start(s)
	Clock.sync_after_round(s)
	Session.detect(s)
	Session.settle(s, p)

func _persist_and_defaults() -> void:
	var pack: Dictionary = _fresh_world()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	check(int(p.schema) == 4, "schema 仍为 4")
	check(Skills.actions(p) == ["strike"], "新档开局只有重击")
	check(Growth.validate(p), "带气候的新档可通过校验")
	var missing := 0
	var puddle := Vector2i(3, 2)
	check(s.tiles[puddle.y][puddle.x].type == "puddle", "序章营地旁仍有水洼")
	for y in int(s.h):
		for x in int(s.w):
			var t: Dictionary = s.tiles[y][x]
			if not t.has("heat") or not t.has("damp"):
				missing += 1
	check(missing == 0, "新档每个格子都有气温和湿度")
	check(Climate.temp_of(s.tiles[puddle.y][puddle.x]) <= -1 and Climate.humid_of(s.tiles[puddle.y][puddle.x]) >= 2, "水洼开局偏凉偏潮")
	var neighbor: Dictionary = s.tiles[3][3]
	check(Climate.humid_of(neighbor) >= 1, "水洼邻格空地也能读到潮气")
	# 旧档缺气候键：校验仍过，ensure 从湿/火推导，技能与章节不被清空。
	p.insight = 4
	check(Growth.command(p, "study:magic_art") == "", "先学一门技能以便核对旧档保留")
	p.cleared = [0]
	var raw: Dictionary = Session.decode(p.continuum)
	for y in int(raw.h):
		for x in int(raw.w):
			raw.tiles[y][x].erase("heat")
			raw.tiles[y][x].erase("damp")
			raw.tiles[y][x].erase("steam")
			raw.tiles[y][x].erase("bake")
	raw.tiles[2][11] = {"type": "floor", "st": {"fire": int(raw.round) + 3}}
	p.continuum = Session.encode(raw)
	check(Growth.validate(p), "缺气候键的旧档仍可通过校验")
	check(p.marks == ["magic_art"] and p.cleared == [0], "读档不清技能与已通关")
	var loaded: Dictionary = Session.decode(p.continuum)
	check(not loaded.tiles[2][3].has("heat"), "ensure 前不改存档里的格子")
	Climate.ensure(loaded)
	check(Climate.temp_of(loaded.tiles[puddle.y][puddle.x]) <= -1 and Climate.humid_of(loaded.tiles[puddle.y][puddle.x]) >= 2, "旧水洼按湿标签得到凉潮基准")
	check(Climate.temp_of(loaded.tiles[2][11]) >= 2 and Climate.humid_of(loaded.tiles[2][11]) <= -1, "旧火格按火焰得到热干基准")
	check(Growth.validate(p) and int(p.schema) == 4, "补上气候后 schema 仍为 4")

func _heat_water_and_duration() -> void:
	var pack: Dictionary = _fresh_world()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var dry := Vector2i(11, 3)
	check(s.tiles[dry.y][dry.x].type == "floor", "对照格是空地")
	s.tiles[dry.y][dry.x].st["fire"] = int(s.round) + 4
	s.tiles[dry.y][dry.x].heat = 0
	s.tiles[dry.y][dry.x].damp = 0
	Climate.after_action(s, [{"t": "tile", "c": dry, "into": ""}], "", null)
	check(Climate.temp_of(s.tiles[dry.y][dry.x]) >= 2 and Climate.humid_of(s.tiles[dry.y][dry.x]) <= -1, "火会加热变干")
	var wetc := Vector2i(12, 3)
	s.tiles[wetc.y][wetc.x].type = "floor"
	s.tiles[wetc.y][wetc.x].st = {"wet": int(s.round) + 4}
	s.tiles[wetc.y][wetc.x].heat = 0
	s.tiles[wetc.y][wetc.x].damp = 0
	Climate.after_action(s, [{"t": "tile", "c": wetc, "into": ""}], "", null)
	check(Climate.humid_of(s.tiles[wetc.y][wetc.x]) >= 2 and Climate.temp_of(s.tiles[wetc.y][wetc.x]) <= 0, "水会降温变湿")
	# 同样到期的湿：潮处更久，热处更快蒸掉。
	var stay := Vector2i(11, 1)
	var scorch := Vector2i(12, 1)
	for c in [stay, scorch]:
		s.tiles[c.y][c.x].type = "floor"
		s.tiles[c.y][c.x].st = {"wet": int(s.round)}
	s.tiles[stay.y][stay.x].heat = -1
	s.tiles[stay.y][stay.x].damp = 2
	s.tiles[scorch.y][scorch.x].heat = 2
	s.tiles[scorch.y][scorch.x].damp = -1
	var ev: Array = Climate.tick(s)
	check(s.tiles[stay.y][stay.x].st.has("wet") and int(s.tiles[stay.y][stay.x].st.wet) > int(s.round), "高湿度让湿留得更久")
	check(not s.tiles[scorch.y][scorch.x].st.has("wet"), "热把湿状态蒸掉")
	check(ev.any(func(e): return e is Dictionary and str(e.get("s", "")) == "汽"), "火蒸湿会留汽")
	# 火在热干处多留一轮，在凉潮处按时或提前熄。
	var hotf := Vector2i(14, 1)
	var coldf := Vector2i(15, 1)
	for c in [hotf, coldf]:
		s.tiles[c.y][c.x].type = "floor"
		s.tiles[c.y][c.x].st = {"fire": int(s.round)}
	s.tiles[hotf.y][hotf.x].heat = 2
	s.tiles[hotf.y][hotf.x].damp = -1
	s.tiles[coldf.y][coldf.x].heat = -1
	s.tiles[coldf.y][coldf.x].damp = 2
	Climate.tick(s)
	Rules.end_round(s)
	check(Board.active(s.tiles[hotf.y][hotf.x].st, "fire", s.round), "热干地上的火留得更久")
	check(not Board.active(s.tiles[coldf.y][coldf.x].st, "fire", s.round), "凉潮地上的火不会被热干规则续上")
	# 热蒸发水洼；凉水洼还在。
	var boil := Vector2i(16, 1)
	var coolp := Vector2i(17, 1)
	s.tiles[boil.y][boil.x] = {"type": "puddle", "st": {}, "heat": 2, "damp": 2}
	s.tiles[coolp.y][coolp.x] = {"type": "puddle", "st": {}, "heat": -1, "damp": 2}
	Climate.tick(s)
	s.tiles[boil.y][boil.x].heat = 2
	Climate.tick(s)
	check(s.tiles[boil.y][boil.x].type == "floor", "持续强热会蒸干水洼")
	check(s.tiles[coolp.y][coolp.x].type == "puddle", "凉水洼不会自己蒸干")

func _lightning_and_marks() -> void:
	var pack: Dictionary = _fresh_world()
	var p: Dictionary = pack.p
	p.insight = 8
	check(Growth.command(p, "study:magic_art") == "" and Growth.command(p, "slot:magic_art") == "", "学会雷与水以便核对原反应")
	p.equipped = [1, 2, 3]
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	Chapters.open(s, 0)
	var h: Dictionary = Rules.unit(s, "hero")
	var foe = Rules.unit(s, "world_foe_prologue")
	if foe == null:
		foe = Rules.unit(s, Chapters.ID)
	h.pos = Vector2i(11, 3)
	h.facing = Vector2i.RIGHT
	foe.pos = Vector2i(13, 3)
	s.tiles[3][13].type = "floor"
	s.tiles[3][13].st = {"wet": int(s.round) + 4}
	s.tiles[3][13].heat = -1
	s.tiles[3][13].damp = 2
	Combat.set_status(s, Db.get_data(), [], foe, "wet")
	Session.detect(s)
	Session.settle(s, p)
	h.ready_at = Clock.time_of(s)
	h.acted = false
	var bolt: Dictionary = Session.apply(s, p, {"type": "skill", "id": "hero", "skill": "bolt", "target": foe.pos})
	check(bolt.ok, "潮地上仍可对湿身目标打出雷击")
	check(bolt.ev.any(func(e): return e is Dictionary and str(e.get("s", "")).contains("触电")), "湿加雷仍会触电")
	# 水洼被雷蒸发仍走原反应，不经气候另开一套。
	var puddle_c := Vector2i(11, 2)
	s.tiles[puddle_c.y][puddle_c.x].type = "puddle"
	s.tiles[puddle_c.y][puddle_c.x].st = {}
	Climate.ensure(s)
	var evap := []
	Combat.element_tile(s, Db.get_data(), evap, puddle_c, "lightning")
	check(s.tiles[puddle_c.y][puddle_c.x].type == "floor" and evap.any(func(e): return str(e.get("s", "")).contains("蒸发")), "雷打水洼仍会蒸发")
	var marks: Dictionary = Climate.marks(s)
	var home_puddle := Vector2i(3, 2)
	check(home_puddle in marks.wet, "水洼标「湿」")
	check(not home_puddle in marks.damp, "已是湿的格子不再叠「潮」")
	s.tiles[1][11].type = "floor"
	s.tiles[1][11].st = {}
	s.tiles[1][11].heat = 2
	s.tiles[1][11].damp = 0
	s.tiles[1][12].type = "floor"
	s.tiles[1][12].st = {}
	s.tiles[1][12].heat = 0
	s.tiles[1][12].damp = 2
	marks = Climate.marks(s)
	check(Vector2i(11, 1) in marks.heat, "强热且无火时标「热」")
	check(Vector2i(12, 1) in marks.damp, "强潮且非湿地标「潮」")
	check(not marks.has("volt") or marks.get("volt", []).is_empty(), "气候标记里没有电")
	check(not home_puddle in marks.heat, "单纯湿地不标热")

func _wind_and_clock() -> void:
	var p := Growth.fresh()
	p.insight = 8
	check(Growth.command(p, "study:wind_clear") == "" and Growth.command(p, "slot:wind_clear") == "", "学会清风")
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	var c := Vector2i(11, 3)
	s.tiles[c.y][c.x].type = "floor"
	s.tiles[c.y][c.x].st = {}
	s.tiles[c.y][c.x].heat = 0
	s.tiles[c.y][c.x].damp = 2
	s.tiles[c.y][c.x].steam = int(s.round) + 2
	var ev := []
	Climate.clear_breeze(s, c, ev)
	check(Climate.humid_of(s.tiles[c.y][c.x]) <= 1, "清风会吹淡湿度")
	check(not s.tiles[c.y][c.x].has("steam") and ev.any(func(e): return str(e.get("s", "")) == "风散"), "清风会吹散蒸汽")
	# 探索等待推进共用时钟；布置好的余热会先留住，不会一轮就散掉。
	var p3 := Growth.fresh()
	var s3: Dictionary = Session.decode(p3.continuum)
	Session.sync_build(s3, p3)
	var at := Vector2i(11, 3)
	s3.tiles[at.y][at.x].type = "floor"
	s3.tiles[at.y][at.x].st = {}
	s3.tiles[at.y][at.x].heat = 2
	s3.tiles[at.y][at.x].damp = 0
	var h: Dictionary = Rules.unit(s3, "hero")
	h.pos = Vector2i(10, 3)
	h.ready_at = Clock.time_of(s3)
	h.acted = false
	var waited: Dictionary = Session.apply(s3, p3, {"type": "wait", "id": "hero"})
	check(waited.ok and Climate.temp_of(s3.tiles[at.y][at.x]) == 2, "探索结算一轮后布置好的余热还在")

func _local_hints() -> void:
	var pack: Dictionary = _fresh_world()
	var s: Dictionary = pack.s
	var dry := Vector2i(11, 3)
	s.tiles[dry.y][dry.x].type = "floor"
	s.tiles[dry.y][dry.x].st = {}
	s.tiles[dry.y][dry.x].heat = 0
	s.tiles[dry.y][dry.x].damp = 0
	s.tiles[dry.y][dry.x].erase("steam")
	Climate.ensure(s)
	check(Climate.local_hint(s, dry) == "", "干空地没有当地提示")
	var puddle := Vector2i(3, 2)
	s.tiles[puddle.y][puddle.x].type = "puddle"
	s.tiles[puddle.y][puddle.x].st = {}
	s.tiles[puddle.y][puddle.x].erase("steam")
	Climate.ensure(s)
	var wet_hint := Climate.local_hint(s, puddle)
	check(wet_hint.contains("积水会传电"), "站在积水格会提示传电")
	check(not wet_hint.contains("火会蒸湿"), "只有积水时不提还没发生的火蒸湿")
	var dampc := Vector2i(12, 1)
	s.tiles[dampc.y][dampc.x].type = "floor"
	s.tiles[dampc.y][dampc.x].st = {}
	s.tiles[dampc.y][dampc.x].heat = 0
	s.tiles[dampc.y][dampc.x].damp = 2
	s.tiles[dampc.y][dampc.x].erase("steam")
	Climate.ensure(s)
	check(not Climate.local_hint(s, dampc).contains("积水会传电"), "强潮不是积水，不提示传电")
	var mudc := Vector2i(10, 4)
	s.tiles[mudc.y][mudc.x].type = "mud"
	s.tiles[mudc.y][mudc.x].st = {}
	s.tiles[mudc.y][mudc.x].heat = 0
	s.tiles[mudc.y][mudc.x].damp = 0
	s.tiles[mudc.y][mudc.x].erase("steam")
	Climate.ensure(s)
	check(not Climate.local_hint(s, mudc).contains("积水会传电"), "泥地本身不提示积水传电")
	var fire_only := Vector2i(14, 3)
	s.tiles[fire_only.y][fire_only.x].type = "floor"
	s.tiles[fire_only.y][fire_only.x].st = {"fire": int(s.round) + 4}
	s.tiles[fire_only.y][fire_only.x].heat = 2
	s.tiles[fire_only.y][fire_only.x].damp = -1
	s.tiles[fire_only.y][fire_only.x].erase("steam")
	Climate.ensure(s)
	check(not Climate.local_hint(s, fire_only).contains("火会蒸湿"), "只有火、没有湿时不提火蒸湿")
	var boil := Vector2i(8, 3)
	s.tiles[boil.y][boil.x].type = "puddle"
	s.tiles[boil.y][boil.x].st = {"fire": int(s.round) + 4}
	s.tiles[boil.y][boil.x].erase("steam")
	Climate.ensure(s)
	var steam_hint := Climate.local_hint(s, boil)
	check(steam_hint.contains("积水会传电") and steam_hint.contains("火会蒸湿"), "火叠在积水上会同时提示传电和蒸湿")
	var h: Dictionary = Rules.unit(s, "hero")
	h.pos = puddle
	var ev: Array = []
	Climate.after_step(s, h, ev)
	check(ev.any(func(e): return e is Dictionary and str(e.get("t", "")) == "tile_text" and e.get("c") == puddle and str(e.get("s", "")) == "积水会传电"), "踏进积水会用原有浮字说出传电")
	# 规则本身不变：湿格仍不自动标电，雷打水洼仍会蒸发。
	var marks: Dictionary = Climate.marks(s)
	check(puddle in marks.wet, "积水仍标「湿」")
	var again: Array = []
	Climate.after_step(s, h, again)
	check(not _hint_floater(again, "积水会传电"), "连续走同一句当地提示不再重复浮字")
	var puddle2 := Vector2i(4, 2)
	s.tiles[puddle2.y][puddle2.x].type = "puddle"
	s.tiles[puddle2.y][puddle2.x].st = {}
	s.tiles[puddle2.y][puddle2.x].erase("steam")
	Climate.ensure(s)
	h.pos = puddle2
	var ev_along: Array = []
	Climate.after_step(s, h, ev_along)
	check(not _hint_floater(ev_along, "积水会传电"), "沿积水连续走、事实没变时不再出浮字")
	h.pos = dry
	var ev_dry: Array = []
	Climate.after_step(s, h, ev_dry)
	check(not _hint_floater(ev_dry, "积水会传电") and not _hint_floater(ev_dry, "火会蒸湿"), "干空地不打当地提示浮字")
	h.pos = puddle
	var ev_back: Array = []
	Climate.after_step(s, h, ev_back)
	check(_hint_floater(ev_back, "积水会传电"), "离开再回来，第一句浮字要再出")
	h.pos = boil
	var ev_change: Array = []
	Climate.after_step(s, h, ev_change)
	check(_hint_floater(ev_change, "积水会传电") and _hint_floater(ev_change, "火会蒸湿"), "换了句不同的提示，浮字要再出")
	var ev_same_steam: Array = []
	Climate.after_step(s, h, ev_same_steam)
	check(not _hint_floater(ev_same_steam, "积水会传电") and not _hint_floater(ev_same_steam, "火会蒸湿"), "同一句火蒸湿连续走不再重复浮字")
	var p: Dictionary = pack.p
	p.continuum = Session.encode(s)
	check(Growth.validate(p) and int(p.schema) == 4, "当地提示去重不改 schema")
	var foe = null
	for u in s.units:
		if u is Dictionary and str(u.get("team", "")) == "enemy" and int(u.get("hp", 0)) > 0:
			foe = u
			break
	if foe != null:
		foe.pos = puddle
		var ev_foe: Array = []
		Climate.after_step(s, foe, ev_foe)
		check(not ev_foe.any(func(e): return e is Dictionary and str(e.get("s", "")) == "积水会传电"), "敌人踏进积水不额外打出玩家提示浮字")
	else:
		check(false, "找得到敌人以便核对踏格不打玩家浮字")
	# 落点浮字：先用真实旅行把积水留在裂隙落点，再带着上一句去重记录进区。
	# 第一句必须出现在 travel/rescue 自己的事件里，不能落地后再改格、再等 after_step。
	Chapters.open(s, 2)
	h.pos = Vector2i(4, 9)
	var seed: Dictionary = Session.apply(s, p, {"type": "travel"})
	check(seed.ok and Zones.current(s) == Zones.RIFT and h.pos == Vector2i(6, 4), "先真实进入裂隙以便布置落点")
	_plant_water(s, h.pos)
	h.pos = Vector2i(2, 6)
	var seeded: Dictionary = Session.apply(s, p, {"type": "travel"})
	check(seeded.ok and Zones.current(s) == Zones.OVERWORLD, "先返回地上，裂隙落点已是积水")
	h.pos = puddle
	var ev_prep_travel: Array = []
	Climate.after_step(s, h, ev_prep_travel)
	var ev_before_travel: Array = []
	Climate.after_step(s, h, ev_before_travel)
	check(not _hint_floater(ev_before_travel, "积水会传电"), "传送前若已连续同句，仍不再重复浮字")
	check(s.has("local_hint_last") and str(s.local_hint_last) != "", "传送前仍带着上一句去重记录")
	h.pos = Vector2i(4, 9)
	var trip: Dictionary = Session.apply(s, p, {"type": "travel"})
	check(trip.ok and Zones.current(s) == Zones.RIFT and h.pos == Vector2i(6, 4), "用真实旅行动作进入裂隙")
	check(_hint_floater(trip.ev, "积水会传电"), "传送后直接落在积水上，第一句浮字立刻出")
	check(Climate.local_hint(s, h.pos).contains("积水会传电"), "传送后信息条仍可按当前格前置同一句")
	var ev_land_again: Array = []
	Climate.after_step(s, h, ev_land_again)
	check(not _hint_floater(ev_land_again, "积水会传电"), "传送后连续走同一句仍不再重复浮字")
	# 返回地上：落点预先改成积水，事件里立刻出第一句。
	_plant_water(s.atlas[Zones.OVERWORLD], Vector2i(4, 10))
	h.pos = Vector2i(2, 6)
	var back: Dictionary = Session.apply(s, p, {"type": "travel"})
	check(back.ok and Zones.current(s) == Zones.OVERWORLD and h.pos == Vector2i(4, 10), "用真实旅行动作离开裂隙")
	check(_hint_floater(back.ev, "积水会传电"), "返回地上后直接落在积水上，第一句浮字立刻出")
	var ev_home_again: Array = []
	Climate.after_step(s, h, ev_home_again)
	check(not _hint_floater(ev_home_again, "积水会传电"), "返回后连续走同一句仍不再重复浮字")
	# 落在干空地仍不出浮字。
	_plant_dry(s.atlas[Zones.RIFT], Vector2i(6, 4))
	h.pos = puddle
	var ev_pre_dry: Array = []
	Climate.after_step(s, h, ev_pre_dry)
	h.pos = Vector2i(4, 9)
	var dry_trip: Dictionary = Session.apply(s, p, {"type": "travel"})
	check(dry_trip.ok and Zones.current(s) == Zones.RIFT and h.pos == Vector2i(6, 4), "再用真实旅行落入干空地")
	check(not _hint_floater(dry_trip.ev, "积水会传电") and not _hint_floater(dry_trip.ev, "火会蒸湿"), "传送后落在干空地仍不出浮字")
	check(Climate.local_hint(s, h.pos) == "", "干空地落点信息条也不写当地提示")
	# 救援：从裂隙回来会先落到空营地格，英雄占住后再选近处空地。
	# 把营地周围可走格都改成积水，这样最终落点就是提示格。
	var overworld: Dictionary = s.atlas[Zones.OVERWORLD]
	var first_camp: Vector2i = Zones.landing(overworld, Session.HOME)
	check(first_camp.x >= 0, "能在地上算出营地救援落点")
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var near := Session.HOME + Vector2i(dx, dy)
			if Board.inside(overworld, near) and not Board.solid(overworld, Db.get_data(), near):
				_plant_water(overworld, near)
	var rift_puddle := Vector2i(3, 2)
	_plant_water(s, rift_puddle)
	h.pos = rift_puddle
	var ev_pre_rescue: Array = []
	Climate.after_step(s, h, ev_pre_rescue)
	check(s.has("local_hint_last") and str(s.local_hint_last) != "", "救援前仍带着上一句去重记录")
	s.continuity.phase = "downed"
	var ev_rescue: Array = []
	var why := Session.rescue(s, p, ev_rescue)
	check(why == "" and Zones.current(s) == Zones.OVERWORLD, "倒下后可救援回地上营地附近")
	check(Climate.local_hint(s, h.pos).contains("积水会传电"), "救援落点本身就是该出提示的积水")
	check(_hint_floater(ev_rescue, "积水会传电"), "救援后直接落在积水上，第一句浮字立刻出")
	var ev_rescue_again: Array = []
	Climate.after_step(s, h, ev_rescue_again)
	check(not _hint_floater(ev_rescue_again, "积水会传电"), "救援后连续走同一句仍不再重复浮字")
	# 已在地上再救援一次：仍走正式 rescue，不经换区。
	var camp: Vector2i = h.pos
	h.pos = puddle
	var ev_pre_home_rescue: Array = []
	Climate.after_step(s, h, ev_pre_home_rescue)
	s.continuity.phase = "downed"
	var ev_home_rescue: Array = []
	var why_home := Session.rescue(s, p, ev_home_rescue)
	check(why_home == "" and Zones.current(s) == Zones.OVERWORLD, "地上倒下后仍救援回营地附近")
	check(h.pos != camp, "英雄已离开上次落点后，救援会落到营地空地")
	check(Climate.local_hint(s, h.pos).contains("积水会传电"), "不经换区的救援落点仍是积水")
	check(_hint_floater(ev_home_rescue, "积水会传电"), "不经换区的救援落在积水上，第一句浮字也立刻出")
	p.continuum = Session.encode(s)
	check(Growth.validate(p) and int(p.schema) == 4, "修落点浮字不改 schema")


func _ui_marks() -> void:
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
	var marks: Dictionary = Climate.marks(app.main.s)
	check(Vector2i(3, 2) in marks.wet and Vector2i(3, 2) in app.main.board.wet_cells, "开局水洼在棋盘上标「湿」")
	check(app.main.board.volt_cells.is_empty() or not Vector2i(3, 2) in app.main.board.volt_cells, "单纯湿地不标电")
	var hero = Rules.unit(app.main.s, "hero")
	check(hero != null, "新档有主角")
	if hero != null:
		var stood := Climate.local_hint(app.main.s, hero.pos)
		if stood.contains("积水会传电"):
			check(str(app.main.hud.info.text).contains("积水会传电"), "开局若已站在积水上，信息条会写出传电")
			var ev_again: Array = []
			Climate.after_step(app.main.s, hero, ev_again)
			app.main._refresh()
			check(str(app.main.hud.info.text).contains("积水会传电"), "连续走同一句后，信息条仍可前置该句")
		else:
			hero.pos = Vector2i(3, 2)
			var ev_stand: Array = []
			Climate.after_step(app.main.s, hero, ev_stand)
			app.main._refresh()
			check(str(app.main.hud.info.text).contains("积水会传电"), "站到开局水洼后，信息条会写出传电")
			check(_hint_floater(ev_stand, "积水会传电"), "站上该格的第一句浮字仍要出")
			check(app.main.board.volt_cells.is_empty() or not Vector2i(3, 2) in app.main.board.volt_cells, "提示传电后仍然不把湿地标成电")
			var ev_again: Array = []
			Climate.after_step(app.main.s, hero, ev_again)
			app.main._refresh()
			check(str(app.main.hud.info.text).contains("积水会传电"), "连续走同一句后，信息条仍可前置该句")
			check(not _hint_floater(ev_again, "积水会传电"), "信息条仍前置时，连续同句不再重复浮字")
	app.queue_free()
	await process_frame
