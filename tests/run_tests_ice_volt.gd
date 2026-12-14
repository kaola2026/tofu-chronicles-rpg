## ice-volt-preview:选中行动时,冰滑路径/落点与雷击导电格的短字预告。不改伤害。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Knock = preload("res://core/knock.gd")
const Fx = preload("res://core/skill_fx.gd")
const Db = preload("res://core/db.gd")

const NAMES := ["t_slide_preview", "t_volt_preview"]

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

func t_slide_preview() -> void:
	var s := A([["hero", Vector2i(0, 3)], ["mage", Vector2i(1, 3)]])
	Board.tile(s, Vector2i(2, 3)).type = "ice"
	Board.tile(s, Vector2i(2, 4)).type = "ice"
	var pv: Dictionary = Rules.preview(s, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(1, 3)})
	var cells: Array = Knock.slide_cells_of(pv.ev)
	ok(cells == [Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3)], "冰面与多滑落点都标滑 %s" % str(cells))
	ok(not Vector2i(1, 3) in cells and not Vector2i(2, 4) in cells, "起点和旁边的冰不误标")
	ok(pv.ev.any(func(e): return e.t == "text" and e.s == "滑!"), "出手飘字滑还在")
	var knock: Dictionary = pv.ev.filter(func(e): return e.t == "knock")[0]
	ok(bool(knock.slide) and knock.to == Vector2i(4, 3) and int(knock.cells) == 3, "滑行格数仍是 1+冰滑2")
	t.skill(s, "hero", "strike", Vector2i(1, 3))
	ok(U(s, "mage").pos == Vector2i(4, 3), "结算落点跟预告最后一格相同")
	var short := A([["hero", Vector2i(0, 3)], ["mage", Vector2i(1, 3)]])
	Board.tile(short, Vector2i(3, 3)).type = "ice"
	var far: Dictionary = Rules.preview(short, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(1, 3)})
	ok(Knock.slide_cells_of(far.ev).is_empty(), "一步够不着的冰不标滑")
	ok(not far.ev.any(func(e): return e.t == "text" and e.s == "滑!"), "够不着也不飘滑")
	Board.tile(short, Vector2i(0, 4)).type = "ice"
	var walked: Dictionary = Rules.preview(short, {"type": "move", "id": "hero", "path": [Vector2i(0, 4)]})
	ok(walked.ok and Knock.slide_cells_of(walked.ev).is_empty(), "走路踩冰不标滑")
	var blocked := A([["hero", Vector2i(0, 3)], ["mage", Vector2i(1, 3)]])
	Board.tile(blocked, Vector2i(2, 3)).type = "ice"
	Board.tile(blocked, Vector2i(3, 3)).type = "wall"
	var wall: Dictionary = Rules.preview(blocked, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(1, 3)})
	ok(Knock.slide_cells_of(wall.ev) == [Vector2i(2, 3)], "撞墙只标踩到的冰,不标墙后")

func t_volt_preview() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["dwarf", Vector2i(2, 1)], ["mage", Vector2i(2, 2)]])
	Board.tile(s, Vector2i(2, 0)).type = "puddle"
	Board.tile(s, Vector2i(3, 0)).type = "puddle"
	var bolt: Dictionary = db.skills.bolt
	var hero = U(s, "hero")
	var water: Dictionary = Fx.volt_marks(s, db, hero, bolt, Vector2i(2, 0))
	ok(water.cells == [Vector2i(2, 0), Vector2i(3, 0)], "连通水洼标电 %s" % str(water.cells))
	ok(water.ids == ["dwarf"], "挨着水的铁甲标电,干燥地面不标 %s" % str(water.ids))
	var net: Array = []
	var hit: Array = Fx.conducted(s, db, Vector2i(2, 0), net)
	ok(hit.any(func(v): return v.id == "mage"), "干燥法师仍会被邻格溅到")
	ok(not "mage" in water.ids and not Vector2i(2, 2) in water.cells, "干燥非铁不标电")
	var dry: Dictionary = Fx.volt_marks(s, db, hero, bolt, U(s, "mage").pos)
	ok(dry.cells.is_empty() and dry.ids.is_empty(), "直接雷击干燥法师不标")
	var aimed: Dictionary = Fx.volt_marks(s, db, hero, bolt, U(s, "dwarf").pos)
	ok("dwarf" in aimed.ids and Vector2i(2, 0) in aimed.cells and not "mage" in aimed.ids, "点铁甲时水面和铁甲标电,溅到的干燥法师不标")
	var pv: Dictionary = Rules.preview(s, {"type": "skill", "id": "hero", "skill": "bolt", "target": U(s, "dwarf").pos})
	ok(pv.ev.any(func(e): return e.t == "status" and e.s == "shocked" and e.id == "dwarf"), "铁甲触电结算未改")
	C.set_status(s, db, [], U(s, "mage"), "wet")
	var soaked: Dictionary = Fx.volt_marks(s, db, hero, bolt, U(s, "mage").pos)
	ok(not "mage" in soaked.ids, "纯湿身不标电 %s" % str(soaked.ids))
	ok("dwarf" in soaked.ids and Vector2i(2, 0) in soaked.cells, "湿身连到的铁甲和水面仍标电")
	var wet_hit: Dictionary = Rules.preview(s, {"type": "skill", "id": "hero", "skill": "bolt", "target": U(s, "mage").pos})
	ok(wet_hit.ev.any(func(e): return e.t == "status" and e.s == "shocked" and e.id == "mage"), "湿身挨雷仍触电,只是不预告电")
	var damp := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(6, 6)]])
	Board.tile(damp, Vector2i(2, 0)).st["wet"] = damp.round + 2
	Board.tile(damp, Vector2i(3, 0)).st["wet"] = damp.round + 2
	var damp_v: Dictionary = Fx.volt_marks(damp, db, U(damp, "hero"), bolt, Vector2i(2, 0))
	ok(damp_v.cells.is_empty() and damp_v.ids.is_empty(), "连成片的湿状态不是水面,不标电")
	Board.tile(damp, Vector2i(2, 0)).type = "mud"
	Board.tile(damp, Vector2i(2, 0)).st.erase("wet")
	ok(Fx.volt_marks(damp, db, U(damp, "hero"), bolt, Vector2i(2, 0)).cells.is_empty(), "泥地只是湿,不标电")
	var Track = preload("res://core/track.gd")
	Track.drop_item(damp, [], Vector2i(4, 0), "copper_dagger", "hero")
	ok(Vector2i(4, 0) in Fx.volt_marks(damp, db, U(damp, "hero"), bolt, Vector2i(4, 0)).cells, "避雷针仍标电")
	ok(Fx.volt_marks(s, db, hero, db.skills.fireball, Vector2i(2, 0)).cells.is_empty(), "火技不标电")
	var area := A([["hero", Vector2i(0, 0)], ["dwarf", Vector2i(3, 4)], ["mage", Vector2i(4, 3)]])
	Board.tile(area, Vector2i(3, 3)).type = "puddle"
	Board.tile(area, Vector2i(3, 6)).type = "puddle"
	var spark: Dictionary = Fx.volt_marks(area, db, U(area, "hero"), db.skills.spark_field, Vector2i(3, 3))
	ok(Vector2i(3, 3) in spark.cells and "dwarf" in spark.ids, "范围雷标形状里的水和铁甲")
	ok(not "mage" in spark.ids and not Vector2i(3, 6) in spark.cells, "形状里的干燥非铁、形状外的水都不标")
