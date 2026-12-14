## relic-dual-env:四件双刃遗物,每件一条能看见的规则变化。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Mods = preload("res://core/mods.gd")
const Pace = preload("res://core/pace.gd")
const Run = preload("res://core/run.gd")

const NAMES := ["t_tide_boots", "t_scorch_urn", "t_rivet", "t_ice_rut"]

var t: Object
var db: Dictionary

func run(main: Object) -> void:
	t = main
	db = Db.get_data()
	for n in NAMES:
		var before: int = t.fails
		db.config.difficulty = "normal"
		call(n)
		print(("PASS " if t.fails == before else "FAIL ") + n)
	db.config.difficulty = "normal"

func ok(c: bool, m: String) -> void:
	t.check(c, m)

func U(s, id):
	return Rules.unit(s, id)

func A(spec: Array) -> Dictionary:
	return t.arena(spec)

func _mods(ids: Array) -> Dictionary:
	return {"player": Mods.merge(db, ids), "enemy": {}}

func t_tide_boots() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	var early := Run.new_run("hero", "normal", 2)
	ok(not Pace.relic_ok(early, "tide_boots") and not Pace.relic_ok(early, "scorch_urn") and not Pace.relic_ok(early, "rivet") and not Pace.relic_ok(early, "ice_rut"), "四件进第3层复杂池")
	early.floor = 3
	ok(Pace.relic_ok(early, "tide_boots"), "第3层可出潮行靴")
	var bare := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	for x in range(1, 6):
		Board.tile(bare, Vector2i(x, 0)).type = "puddle"
	var far: Dictionary = Rules.move_cells(bare, U(bare, "hero"))
	ok(far.has(Vector2i(3, 0)) and not far.has(Vector2i(5, 0)), "没靴时水洼按1点,走不到第5格")
	var wet := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	for x in range(1, 6):
		Board.tile(wet, Vector2i(x, 0)).type = "puddle"
	wet.team_mods = _mods(["tide_boots"])
	ok(Rules.move_cells(wet, U(wet, "hero")).has(Vector2i(5, 0)), "潮行靴:水洼消耗0,走到第5格")
	var mud := A([["hero", Vector2i(0, 1)], ["mage", Vector2i(7, 7)]])
	Board.tile(mud, Vector2i(1, 1)).type = "mud"
	mud.team_mods = _mods(["tide_boots"])
	var stepped: Dictionary = Rules.apply(mud, {"type": "move", "id": "hero", "path": [Vector2i(1, 1)]})
	ok(stepped.ok and int(U(mud, "hero").spent_move) == 1, "潮行靴:泥地消耗 2-1=1")
	var dry := A([["hero", Vector2i(0, 2)], ["mage", Vector2i(3, 2)]])
	var m = U(dry, "mage")
	m.skills.append("freeze")
	ok(Rules.apply(dry, {"type": "skill", "id": "mage", "skill": "freeze", "target": U(dry, "hero").pos}).ok, "干燥冰冻可放")
	ok(not C.has(dry, U(dry, "hero"), "frozen") and int(U(dry, "hero").temp) == -1, "没靴:干燥一发冰只降温")
	var chill := A([["hero", Vector2i(0, 2)], ["mage", Vector2i(3, 2)]])
	chill.team_mods = _mods(["tide_boots"])
	U(chill, "mage").skills.append("freeze")
	var fr: Dictionary = Rules.apply(chill, {"type": "skill", "id": "mage", "skill": "freeze", "target": U(chill, "hero").pos})
	ok(C.has(chill, U(chill, "hero"), "frozen") and fr.ev.any(func(e): return e.t == "text" and str(e.s) == "潮冷!"), "潮行靴:干燥一发冰就冻结")
	var shock := A([["hero", Vector2i(0, 4)], ["mage", Vector2i(3, 4)]])
	shock.team_mods = _mods(["tide_boots"])
	U(shock, "mage").skills.append("bolt")
	var bt: Dictionary = Rules.apply(shock, {"type": "skill", "id": "mage", "skill": "bolt", "target": U(shock, "hero").pos})
	ok(C.has(shock, U(shock, "hero"), "shocked") and C.has(shock, U(shock, "hero"), "exposed") and bt.ev.any(func(e): return e.t == "text" and str(e.s) == "易触电!"), "潮行靴:干燥雷击也触电破绽")

func t_scorch_urn() -> void:
	var plain := A([["hero", Vector2i(0, 2)], ["hero_dwarf", Vector2i(2, 3)], ["mage", Vector2i(7, 7)]])
	var h = U(plain, "hero")
	h.skills.append("fireball")
	h.focus = 5
	ok(Rules.apply(plain, {"type": "skill", "id": "hero", "skill": "fireball", "target": Vector2i(2, 2)}).ok, "火球可放")
	ok(int(Board.tile(plain, Vector2i(2, 2)).st.fire) == plain.round + 1, "没坛:空地火焰地板1回合")
	ok(not C.has(plain, U(plain, "hero_dwarf"), "burning"), "没坛:邻格友军不引燃")
	var hot := A([["hero", Vector2i(0, 2)], ["hero_dwarf", Vector2i(2, 3)], ["mage", Vector2i(7, 7)]])
	hot.team_mods = _mods(["scorch_urn"])
	var hh = U(hot, "hero")
	hh.skills.append("fireball")
	hh.focus = 5
	var r: Dictionary = Rules.apply(hot, {"type": "skill", "id": "hero", "skill": "fireball", "target": Vector2i(2, 2)})
	ok(int(Board.tile(hot, Vector2i(2, 2)).st.fire) == hot.round + 2, "燎原坛:火焰地板多1回合")
	ok(C.has(hot, U(hot, "hero_dwarf"), "burning") and r.ev.any(func(e): return e.t == "text" and e.id == "hero_dwarf" and str(e.s) == "友军吃烫!"), "燎原坛:邻格友军引燃")
	ok(not C.has(hot, hh, "burning"), "施法者没挨着火,自己不引燃")

func t_rivet() -> void:
	var plain := A([["hero", Vector2i(0, 3)], ["giant", Vector2i(1, 3)]])
	ok(Rules.apply(plain, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(1, 3)}).ok, "重击可放")
	ok(not U(plain, "giant").broken.has("plate"), "没裂铆:未破绽打不掉板甲")
	var cut := A([["hero", Vector2i(0, 3)], ["giant", Vector2i(1, 3)]])
	cut.team_mods = _mods(["rivet"])
	var hit: Dictionary = Rules.apply(cut, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(1, 3)})
	ok(U(cut, "giant").broken.has("plate") and not U(cut, "giant").broken.has("helm") and hit.ev.any(func(e): return e.t == "text" and str(e.s) == "裂甲!"), "裂铆:一击拆掉躯干外层甲")
	var soft := A([["hero", Vector2i(0, 5)], ["giant", Vector2i(1, 5)]])
	ok(Rules.apply(soft, {"type": "skill", "id": "giant", "skill": "strike", "target": Vector2i(0, 5)}).ok, "巨人能打回来")
	ok(not U(soft, "hero").broken.has("leather"), "没裂铆:挨打皮甲还在")
	var brit := A([["hero", Vector2i(0, 5)], ["giant", Vector2i(1, 5)]])
	brit.team_mods = _mods(["rivet"])
	var back: Dictionary = Rules.apply(brit, {"type": "skill", "id": "giant", "skill": "strike", "target": Vector2i(0, 5)})
	ok(U(brit, "hero").broken.has("leather") and back.ev.any(func(e): return e.t == "text" and e.id == "hero" and str(e.s) == "裂甲!"), "裂铆:自己挨打外层甲裂开")

func t_ice_rut() -> void:
	var plain := A([["hero", Vector2i(0, 3)], ["mage", Vector2i(1, 3)]])
	Board.tile(plain, Vector2i(2, 3)).type = "ice"
	ok(Rules.apply(plain, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(1, 3)}).ok, "冰上重击可放")
	var x0: int = U(plain, "mage").pos.x
	var far := A([["hero", Vector2i(0, 3)], ["mage", Vector2i(1, 3)]])
	Board.tile(far, Vector2i(2, 3)).type = "ice"
	far.team_mods = _mods(["ice_rut"])
	Rules.apply(far, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(1, 3)})
	ok(U(far, "mage").pos.x == x0 + 1, "冰辙:冰面击退再多滑1格 %d -> %d" % [x0, U(far, "mage").pos.x])
	var stay := A([["hero", Vector2i(0, 4)], ["mage", Vector2i(7, 6)]])
	Board.tile(stay, Vector2i(1, 4)).type = "ice"
	ok(Rules.apply(stay, {"type": "move", "id": "hero", "path": [Vector2i(1, 4)]}).ok and U(stay, "hero").pos == Vector2i(1, 4), "没冰辙:走上冰停在冰上")
	var slip := A([["hero", Vector2i(0, 4)], ["mage", Vector2i(7, 6)]])
	Board.tile(slip, Vector2i(1, 4)).type = "ice"
	slip.team_mods = _mods(["ice_rut"])
	var extra: int = int(db.config.physics.ice_slide) + int(db.relics.ice_rut.hooks.ice_slide_bonus)
	var mv: Dictionary = Rules.apply(slip, {"type": "move", "id": "hero", "path": [Vector2i(1, 4)]})
	ok(U(slip, "hero").pos == Vector2i(1 + extra, 4) and int(U(slip, "hero").spent_move) == 1 and mv.ev.any(func(e): return e.t == "text" and str(e.s) == "自己也滑!"), "冰辙:走上冰沿迈步方向再滑%d格,不另扣移动" % extra)
