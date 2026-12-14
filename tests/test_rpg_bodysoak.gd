extends SceneTree

const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Climate = preload("res://rpg/climate.gd")
const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const Combat = preload("res://core/combat.gd")
const Skills = preload("res://rpg/skills.gd")
const Clock = preload("res://rpg/clock.gd")
const Runtime = preload("res://rpg/runtime.gd")
const Chapters = preload("res://rpg/chapters.gd")
const Db = preload("res://core/db.gd")

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1

func _init() -> void:
	call_deferred("run")

func run() -> void:
	_body_from_tiles()
	_wet_lightning_and_dry()
	_steam_step()
	_old_save_and_marks()
	print("RPG BODYSOAK " + ("OK" if failures == 0 else "FAIL"))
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

func _clear_tile(s: Dictionary, c: Vector2i) -> Dictionary:
	s.tiles[c.y][c.x] = {"type": "floor", "st": {}, "heat": 0, "damp": 0}
	return s.tiles[c.y][c.x]

func _body_from_tiles() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	check(int(p.schema) == 4, "schema 仍为 4")
	check(Skills.actions(p) == ["strike"], "新档开局只有重击")
	check(not "heat_conduct" in p.marks, "新档不赠送导热")
	var h: Dictionary = Rules.unit(s, "hero")
	h.equip = ["leather"]
	h.broken = {}
	h.dented = {}
	h.temp = 0
	h.st.erase("wet")
	h.erase("soak")
	h.erase("soak_at")
	h.erase("gear_wet")
	var hot := Vector2i(11, 3)
	h.pos = hot
	var tile: Dictionary = _clear_tile(s, hot)
	tile.heat = 2
	tile.damp = -1
	_tick(s, p)
	check(int(h.temp) == 0, "布甲在强热上第一轮还不会明显变热")
	_tick(s, p)
	check(int(h.temp) == 1, "布甲连站两轮强热后体温升高")
	# 金属导热更快。
	var metal_pack: Dictionary = _fresh()
	var mp: Dictionary = metal_pack.p
	var ms: Dictionary = metal_pack.s
	var mh: Dictionary = Rules.unit(ms, "hero")
	mh.equip = ["plate"]
	mh.broken = {}
	mh.dented = {}
	mh.temp = 0
	mh.erase("soak")
	mh.erase("soak_at")
	mh.pos = hot
	_clear_tile(ms, hot).heat = 2
	_clear_tile(ms, hot).damp = -1
	# _clear_tile replaced the tile; set again
	ms.tiles[hot.y][hot.x].heat = 2
	ms.tiles[hot.y][hot.x].damp = -1
	_tick(ms, mp)
	check(int(mh.temp) == 1, "铁甲站一轮强热就会升温")
	# 湿地/冷格降温，敌人同样受影响。
	var foe = _copper(s)
	check(foe != null, "能找到穿铜甲的敌人")
	if foe == null:
		return
	var chill := Vector2i(12, 3)
	foe.pos = chill
	foe.temp = 0
	foe.erase("soak")
	foe.erase("soak_at")
	_clear_tile(s, chill)
	s.tiles[chill.y][chill.x].type = "puddle"
	s.tiles[chill.y][chill.x].heat = -1
	s.tiles[chill.y][chill.x].damp = 2
	Climate.ensure(s)
	_tick(s, p)
	check(int(foe.temp) == -1, "铜甲敌人站在凉水洼一轮就会降温")
	# 只是潮而不是积水：布甲会慢慢吸湿，但单纯湿度 1 的空地不会。
	var mist := Vector2i(14, 3)
	h.pos = mist
	h.temp = 0
	h.st.erase("wet")
	h.erase("gear_wet")
	h.erase("soak")
	h.erase("soak_at")
	_clear_tile(s, mist)
	s.tiles[mist.y][mist.x].heat = 0
	s.tiles[mist.y][mist.x].damp = 1
	_tick(s, p)
	_tick(s, p)
	check(not Combat.has(s, h, "wet") and not h.get("gear_wet") is Dictionary, "单纯偏潮的空地不会把布甲打湿")
	var dampc := Vector2i(15, 3)
	h.pos = dampc
	h.erase("soak")
	h.erase("soak_at")
	_clear_tile(s, dampc)
	s.tiles[dampc.y][dampc.x].type = "mud"
	s.tiles[dampc.y][dampc.x].heat = 0
	s.tiles[dampc.y][dampc.x].damp = 2
	Climate.ensure(s)
	_tick(s, p)
	check(Combat.has(s, h, "wet") and h.get("gear_wet") is Dictionary and bool(h.gear_wet.get("leather", false)), "布甲站在强潮泥地上会吸湿")

func _copper(s: Dictionary):
	for u in s.units:
		if u is Dictionary and int(u.get("hp", 0)) > 0 and "copper_mail" in u.get("equip", []):
			return u
	return null

func _wet_lightning_and_dry() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	p.insight = 8
	check(Growth.command(p, "study:magic_art") == "" and Growth.command(p, "slot:magic_art") == "", "学会雷击以便核对湿导电甲")
	p.equipped = [1, 2, 3]
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	Chapters.open(s, 0)
	var h: Dictionary = Rules.unit(s, "hero")
	var foe = _copper(s)
	if foe == null:
		foe = Rules.unit(s, Chapters.ID)
		check(foe != null, "有可打的目标")
		if foe == null:
			return
		foe.equip = ["copper_mail"]
		foe.broken = {}
	var stand := Vector2i(13, 3)
	foe.pos = stand
	foe.temp = 0
	foe.st.erase("wet")
	foe.erase("soak")
	foe.erase("soak_at")
	foe.erase("gear_wet")
	_clear_tile(s, stand)
	s.tiles[stand.y][stand.x].type = "puddle"
	s.tiles[stand.y][stand.x].heat = -1
	s.tiles[stand.y][stand.x].damp = 2
	Climate.ensure(s)
	_tick(s, p)
	check(Combat.has(s, foe, "wet"), "铜甲站在水洼上会被打湿")
	check(foe.get("gear_wet") is Dictionary and bool(foe.gear_wet.get("copper_mail", false)), "水洼会把铜甲记成湿甲")
	h.pos = Vector2i(11, 3)
	h.facing = Vector2i.RIGHT
	foe.pos = Vector2i(13, 3)
	Session.detect(s)
	Session.settle(s, p)
	h.ready_at = Clock.time_of(s)
	h.acted = false
	var bolt: Dictionary = Session.apply(s, p, {"type": "skill", "id": "hero", "skill": "bolt", "target": foe.pos})
	check(bolt.ok, "湿铜甲仍可被雷击打到")
	check(bolt.ev.any(func(e): return e is Dictionary and str(e.get("s", "")).contains("触电")), "湿导电甲仍走原触电路径")
	# 热会烘干湿甲。
	var dry_pack: Dictionary = _fresh()
	var dp: Dictionary = dry_pack.p
	var ds: Dictionary = dry_pack.s
	var dh: Dictionary = Rules.unit(ds, "hero")
	dh.equip = ["plate"]
	dh.broken = {}
	dh.dented = {}
	dh.temp = 0
	dh.st.erase("wet")
	dh.erase("soak")
	dh.erase("soak_at")
	var at := Vector2i(11, 1)
	dh.pos = at
	_clear_tile(ds, at)
	ds.tiles[at.y][at.x].st = {"wet": int(ds.round) + 4}
	ds.tiles[at.y][at.x].heat = 0
	ds.tiles[at.y][at.x].damp = 2
	Climate.after_action(ds, [{"t": "tile", "c": at, "into": ""}], "", null)
	_tick(ds, dp)
	check(Combat.has(ds, dh, "wet") or (dh.get("gear_wet") is Dictionary and bool(dh.gear_wet.get("plate", false))), "铁甲先在湿格上沾湿")
	# 把脚下改成热干空地，再过一轮应烘干。
	ds.tiles[at.y][at.x].type = "floor"
	ds.tiles[at.y][at.x].st = {}
	ds.tiles[at.y][at.x].heat = 2
	ds.tiles[at.y][at.x].damp = -1
	dh.erase("soak")
	dh.erase("soak_at")
	var ev: Array = _tick(ds, dp)
	check(not Combat.has(ds, dh, "wet"), "热会把湿铁甲烘干")
	check(not dh.has("gear_wet") or (dh.gear_wet is Dictionary and dh.gear_wet.is_empty()), "烘干后不再记湿甲")
	check(ev.any(func(e): return e is Dictionary and str(e.get("s", "")) == "烘干"), "烘干有可见提示")
	# 布甲烘干更慢：一轮只缩短，两轮才干。
	dh.equip = ["leather"]
	dh.temp = 0
	Combat.set_status(ds, Db.get_data(), [], dh, "wet")
	dh.gear_wet = {"leather": true}
	dh.erase("soak")
	dh.erase("soak_at")
	ds.tiles[at.y][at.x].heat = 2
	ds.tiles[at.y][at.x].damp = -1
	_tick(ds, dp)
	check(Combat.has(ds, dh, "wet"), "布甲第一轮热还不会立刻烘干")
	_tick(ds, dp)
	check(not Combat.has(ds, dh, "wet"), "布甲连站两轮热后被烘干")

func _steam_step() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	h.equip = ["plate"]
	h.broken = {}
	h.dented = {}
	h.temp = 1
	h.st.erase("wet")
	h.erase("gear_wet")
	var puddle := Vector2i(3, 2)
	check(s.tiles[puddle.y][puddle.x].type == "puddle", "序章营地旁仍有水洼")
	var start := Vector2i(3, 3)
	if Board.solid(s, Db.get_data(), start) or Board.unit_at(s, start) != null:
		start = Vector2i(4, 2)
	h.pos = start
	h.facing = puddle - start
	h.ready_at = Clock.time_of(s)
	h.acted = false
	s.tiles[puddle.y][puddle.x].erase("steam")
	var moved: Dictionary = Session.apply(s, p, {"type": "move", "id": "hero", "path": [puddle]})
	check(moved.ok and h.pos == puddle, "热铁甲能踏进营地旁水洼")
	check(moved.ev.any(func(e): return e is Dictionary and e.get("t") == "tile_text" and str(e.get("s", "")) == "汽"), "热金属踏进水会起汽")
	check(int(s.tiles[puddle.y][puddle.x].get("steam", -1)) >= int(s.round), "汽会留在格子上")
	check(Vector2i(3, 2) in Climate.marks(s).steam or Vector2i(3, 2) in Climate.marks(s).wet, "水洼仍可看见，汽是短标记")

func _old_save_and_marks() -> void:
	var p := Growth.fresh()
	p.insight = 4
	check(Growth.command(p, "study:magic_art") == "", "旧档先学一门技能以便核对保留")
	p.cleared = [0]
	var raw: Dictionary = Session.decode(p.continuum)
	for u in raw.units:
		u.erase("soak")
		u.erase("soak_at")
		u.erase("gear_wet")
	p.continuum = Session.encode(raw)
	check(Growth.validate(p), "缺体温浸润键的旧档仍可通过校验")
	check(p.marks == ["magic_art"] and p.cleared == [0], "读档不清技能与已通关")
	var loaded: Dictionary = Session.decode(p.continuum)
	check(not loaded.units[0].has("soak") and not loaded.units[0].has("gear_wet"), "ensure 前不改存档里的单位键")
	var ev: Array = Climate.soak(loaded)
	check(Growth.validate(p) and int(p.schema) == 4, "补上浸润后 schema 仍为 4")
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var home := Vector2i(3, 2)
	var marks: Dictionary = Climate.marks(s)
	check(home in marks.wet, "序章营地旁水洼仍标「湿」")
	check(not home in marks.damp, "已是积水的格子不再叠「潮」")
	var mudc := Vector2i(11, 2)
	_clear_tile(s, mudc)
	s.tiles[mudc.y][mudc.x].type = "mud"
	s.tiles[mudc.y][mudc.x].heat = 0
	s.tiles[mudc.y][mudc.x].damp = 2
	Climate.ensure(s)
	marks = Climate.marks(s)
	check(not mudc in marks.wet, "泥地不按积水去标「湿」")
	check(mudc in marks.damp, "强潮泥地标「潮」")
	var humid := Vector2i(16, 3)
	_clear_tile(s, humid)
	s.tiles[humid.y][humid.x].heat = 0
	s.tiles[humid.y][humid.x].damp = 1
	marks = Climate.marks(s)
	check(not humid in marks.wet and not humid in marks.damp, "只是偏潮的地貌不标「湿」或「潮」")
	var tempw := Vector2i(17, 3)
	_clear_tile(s, tempw)
	s.tiles[tempw.y][tempw.x].st = {"wet": int(s.round) + 3}
	s.tiles[tempw.y][tempw.x].heat = -1
	s.tiles[tempw.y][tempw.x].damp = 2
	marks = Climate.marks(s)
	check(tempw in marks.wet, "临时湿仍标「湿」")
	check(not marks.has("volt") or marks.get("volt", []).is_empty(), "气候标记里没有电")
	check(not home in marks.heat, "单纯水洼不标热")
	# 导热仍需研习，且不打破三种打法互斥。
	var tree: Dictionary = Growth.fresh()
	check(Skills.node_state(tree, "heat_conduct") == "locked", "未学前置时导热锁定")
	tree.insight = 4
	check(Growth.command(tree, "study:spring_trail") == "" and Growth.command(tree, "study:residual_favor") == "", "先学环境前置")
	check(Growth.command(tree, "study:heat_conduct") == "" and "heat_conduct" in tree.marks, "向导师花研习点可学导热")
	check(Skills.actions(tree) == ["strike"], "学会导热后开局动作仍只有重击")
	check(tree.get("playstyle", "") == "", "不改打法互斥")
	print("soak events %d" % ev.size())
