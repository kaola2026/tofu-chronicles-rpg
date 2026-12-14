## wet-puddle-preview:选中积水/湿地标「湿」。纯湿不标「电」。铁甲和连通水面仍标「电」。不改伤害和移速。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Knock = preload("res://core/knock.gd")
const Fx = preload("res://core/skill_fx.gd")
const Db = preload("res://core/db.gd")

const NAMES := ["t_wet_preview"]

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

func burns(g: Dictionary) -> Array:
	var out: Array = []
	for b in g.burn:
		out.append(b.c)
	return out

func _view(s: Dictionary) -> Node:
	var m: Node = load("res://view/main.gd").new()
	m.db = db
	m.s = s
	m.sel_id = "hero"
	m.board = load("res://view/board_view.gd").new()
	m.board.s = s
	m.board.db = db
	m.hud = load("res://view/hud.gd").new()
	m.hud._ready()
	return m

func _free(m: Node) -> void:
	m.hud.free()
	m.board.free()
	m.free()

func t_wet_preview() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	ok(int(db.config.fire.burn_damage) == 2, "火焰伤害仍是 2")
	ok(int(db.tiles.mud.move_cost) == 2, "泥地消耗仍是 2")
	ok(int(db.tiles.puddle.get("move_cost", 1)) == 1, "水洼消耗仍是 1")
	var s := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	Board.tile(s, Vector2i(1, 0)).type = "puddle"
	Board.tile(s, Vector2i(1, 1)).type = "puddle"
	Board.tile(s, Vector2i(2, 0)).st["wet"] = s.round + 2
	Board.tile(s, Vector2i(3, 0)).type = "snow"
	Board.tile(s, Vector2i(4, 0)).type = "mud"
	var route: Array = [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0)]
	var hp0: int = U(s, "hero").hp
	var g: Dictionary = Board.ground_marks(s, db, route)
	ok(g.wet == [Vector2i(1, 0), Vector2i(2, 0), Vector2i(4, 0)], "水洼、湿状态和泥标湿 %s" % str(g.wet))
	ok(not Vector2i(1, 1) in g.wet and not Vector2i(3, 0) in g.wet and not Vector2i(5, 0) in g.wet, "旁边的水、雪和干地不标湿")
	ok(g.mud == [Vector2i(4, 0)] and g.burn.is_empty(), "泥仍标泥,这条路线没有火")
	ok(U(s, "hero").hp == hp0 and U(s, "hero").pos == Vector2i(0, 0), "算徽章不改人和位置")
	var stale := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	Board.tile(stale, Vector2i(1, 0)).st["wet"] = stale.round - 1
	ok(Board.ground_marks(stale, db, [Vector2i(1, 0)]).wet.is_empty(), "过期的湿状态不标")
	var beside := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	Board.tile(beside, Vector2i(0, 1)).type = "puddle"
	Board.tile(beside, Vector2i(0, 1)).st["wet"] = beside.round + 2
	var walked: Dictionary = Rules.preview(beside, {"type": "move", "id": "hero", "path": [Vector2i(1, 0)]})
	ok(walked.ok and Board.ground_marks(beside, db, [Vector2i(1, 0)]).wet.is_empty(), "走路经过旁边的积水不标湿")
	ok(U(beside, "hero").pos == Vector2i(0, 0), "预览走路不改真位置")
	var pay := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	Board.tile(pay, Vector2i(1, 0)).type = "puddle"
	var stepped: Dictionary = Rules.apply(pay, {"type": "move", "id": "hero", "path": [Vector2i(1, 0)]})
	ok(stepped.ok and int(U(pay, "hero").spent_move) == 1 and C.has(pay, U(pay, "hero"), "wet"), "走进水洼仍花 1 点并变湿")
	var both := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	Board.tile(both, Vector2i(1, 0)).st["fire"] = both.round + 1
	Board.tile(both, Vector2i(1, 0)).st["wet"] = both.round + 2
	var bg: Dictionary = Board.ground_marks(both, db, [Vector2i(1, 0), Vector2i(2, 0)])
	ok(Vector2i(1, 0) in bg.wet and burns(bg) == [Vector2i(1, 0)] and not Vector2i(2, 0) in bg.wet, "又湿又火:两枚都在,干地不跟着标")
	var slide := A([["hero", Vector2i(0, 3)], ["mage", Vector2i(1, 3)]])
	Board.tile(slide, Vector2i(2, 3)).type = "ice"
	Board.tile(slide, Vector2i(2, 3)).st["wet"] = slide.round + 2
	var pv: Dictionary = Rules.preview(slide, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(1, 3)})
	var slid: Array = Knock.slide_cells_of(pv.ev)
	ok(Vector2i(2, 3) in slid, "冰上仍标滑")
	ok(Vector2i(2, 3) in Board.ground_marks(slide, db, slid).wet, "同一格的湿状态还在,和滑并存")
	var m := _view(s)
	m.route = [Vector2i(1, 0)]
	m._refresh()
	ok(m.board.wet_cells == [Vector2i(1, 0)] and m.board.volt_cells.is_empty() and m.board.volt_ids.is_empty(), "点选水洼标湿,不标电")
	ok(str(m.hud.info.text).contains("「湿」") and not str(m.hud.info.text).contains("「电」"), "路线说明写湿,不写电")
	m.route = [Vector2i(5, 0)]
	m._refresh()
	ok(m.board.wet_cells.is_empty() and m.board.mud_cells.is_empty() and m.board.burn_cells.is_empty(), "只走干地不标湿")
	ok(not str(m.hud.info.text).contains("「湿」"), "干地说明不写湿")
	m.route = []
	m.inspect_tile = Vector2i(5, 0)
	m._refresh()
	ok(m.board.wet_cells.is_empty(), "点开干地不标湿")
	m.inspect_tile = Vector2i(2, 0)
	m._refresh()
	ok(m.board.wet_cells == [Vector2i(2, 0)] and m.board.volt_cells.is_empty(), "点开湿地标湿,不标电")
	m.inspect_tile = null
	Board.tile(s, Vector2i(0, 2)).st["wet"] = s.round + 2
	U(s, "mage").pos = Vector2i(0, 2)
	m.skill = "bolt"
	m.picked = Vector2i(0, 2)
	m._refresh()
	ok(m.board.wet_cells == [Vector2i(0, 2)] and m.board.volt_cells.is_empty() and not "mage" in m.board.volt_ids, "雷击纯湿格见湿,不见电")
	ok(str(m.hud.info.text).contains("「湿」") and not str(m.hud.info.text).contains("「电」"), "纯湿预告不写电 %s" % str(m.hud.info.text))
	var wet_before: int = int(Board.tile(s, Vector2i(0, 2)).st.wet)
	var dried: Dictionary = Rules.apply(s, {"type": "skill", "id": "hero", "skill": "bolt", "target": Vector2i(0, 2)})
	ok(dried.ok and not "wet" in Board.tile_tags(s, db, Vector2i(0, 2)) and wet_before > s.round, "雷仍电干湿地,只是不预告电")
	_free(m)
	var iron := A([["hero", Vector2i(0, 0)], ["dwarf", Vector2i(2, 1)], ["mage", Vector2i(4, 4)]])
	Board.tile(iron, Vector2i(2, 0)).type = "puddle"
	Board.tile(iron, Vector2i(3, 0)).type = "puddle"
	Board.tile(iron, Vector2i(0, 2)).st["wet"] = iron.round + 2
	var vm := _view(iron)
	vm.skill = "bolt"
	vm.picked = Vector2i(2, 0)
	vm._refresh()
	ok(vm.board.volt_cells == [Vector2i(2, 0), Vector2i(3, 0)], "连通水面仍标电 %s" % str(vm.board.volt_cells))
	ok("dwarf" in vm.board.volt_ids and not "mage" in vm.board.volt_ids, "挨着水的铁甲仍标电")
	ok(Vector2i(2, 0) in vm.board.wet_cells and not Vector2i(0, 2) in vm.board.volt_cells, "水洼另记湿;旁边的纯湿不进电")
	vm.picked = U(iron, "dwarf").pos
	vm._refresh()
	ok("dwarf" in vm.board.volt_ids and not U(iron, "dwarf").pos in vm.board.wet_cells, "点铁甲标电,干燥脚下不标湿")
	vm.picked = Vector2i(0, 2)
	vm._refresh()
	ok(vm.board.wet_cells == [Vector2i(0, 2)] and vm.board.volt_cells.is_empty() and vm.board.volt_ids.is_empty(), "纯湿格不叠湿和电")
	_free(vm)
