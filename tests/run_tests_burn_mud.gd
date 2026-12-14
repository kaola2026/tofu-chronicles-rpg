## burn-mud-preview:选中会踩到或已有火焰地板的格标「火」,选中泥地标「泥」。干地不标。不改伤害和移速。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Knock = preload("res://core/knock.gd")
const Db = preload("res://core/db.gd")

const NAMES := ["t_burn_preview", "t_mud_preview"]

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

func badge(g: Dictionary, c: Vector2i) -> String:
	for b in g.burn:
		if b.c == c:
			return str(b.text)
	return ""

func light(s: Dictionary, c: Vector2i, extra: int = 1) -> void:
	Board.tile(s, c).st["fire"] = s.round + extra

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

func t_burn_preview() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	ok(int(db.config.fire.burn_damage) == 2, "火焰伤害仍是 2")
	var s := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	light(s, Vector2i(1, 0))
	light(s, Vector2i(1, 1))
	Board.tile(s, Vector2i(2, 0)).type = "grass"
	var route: Array = [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]
	var hp0: int = U(s, "hero").hp
	var g: Dictionary = Board.ground_marks(s, db, route)
	ok(burns(g) == [Vector2i(1, 0)], "路线上的火焰地板标火 %s" % str(burns(g)))
	ok(badge(g, Vector2i(1, 0)) == "火", "没有 turns 字段时只写火")
	ok(not Vector2i(1, 1) in burns(g) and not Vector2i(2, 0) in burns(g) and not Vector2i(3, 0) in burns(g), "旁边的火、草和干地不误标")
	ok(g.mud.is_empty(), "这条路线没有泥")
	ok(U(s, "hero").hp == hp0 and U(s, "hero").pos == Vector2i(0, 0), "算徽章不改人和位置")
	Board.tile(s, Vector2i(1, 0)).turns = 2
	ok(badge(Board.ground_marks(s, db, route), Vector2i(1, 0)) == "火2", "有 turns 就写剩余回合")
	Board.tile(s, Vector2i(1, 0)).erase("turns")
	ok(badge(Board.ground_marks(s, db, route), Vector2i(1, 0)) == "火", "去掉 turns 后又只写火")
	var stale := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	Board.tile(stale, Vector2i(1, 0)).st["fire"] = stale.round - 1
	ok(Board.ground_marks(stale, db, [Vector2i(1, 0)]).burn.is_empty(), "过期的火不标")
	var beside := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	light(beside, Vector2i(0, 1))
	var walked: Dictionary = Rules.preview(beside, {"type": "move", "id": "hero", "path": [Vector2i(1, 0)]})
	ok(walked.ok and Board.ground_marks(beside, db, [Vector2i(1, 0)]).burn.is_empty(), "走路经过旁边的火不标")
	ok(U(beside, "hero").pos == Vector2i(0, 0), "预览走路不改真位置")
	var hit := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	light(hit, Vector2i(1, 0))
	var stepped: Dictionary = Rules.apply(hit, {"type": "move", "id": "hero", "path": [Vector2i(1, 0)]})
	ok(stepped.ev.any(func(e): return e.t == "dmg" and e.id == "hero"), "踩上火焰地板仍会受伤")
	var aim := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	var dry_pv: Dictionary = Rules.preview(aim, {"type": "skill", "id": "hero", "skill": "flame", "target": Vector2i(2, 0)})
	ok(dry_pv.ok and Board.ground_marks(aim, db, [Vector2i(2, 0)]).burn.is_empty(), "瞄准还没着火的干地不标火")
	ok(not "fire" in Board.tile_tags(aim, db, Vector2i(2, 0)), "预览不把火写进真地块")
	U(aim, "hero").skills.append("fireball")
	U(aim, "hero").acted = false
	var ball: Dictionary = Rules.preview(aim, {"type": "skill", "id": "hero", "skill": "fireball", "target": Vector2i(2, 2)})
	ok(ball.ok and Board.ground_marks(aim, db, Board.step_cells(ball.ev) + [Vector2i(2, 2)]).burn.is_empty(), "火球会留下的地板,现在还不标")
	ok(not "fire" in Board.tile_tags(aim, db, Vector2i(2, 2)), "预览火球不改真地块")
	Rules.apply(aim, {"type": "skill", "id": "hero", "skill": "fireball", "target": Vector2i(2, 2)})
	var after: Dictionary = Board.ground_marks(aim, db, [Vector2i(2, 2)])
	ok(burns(after) == [Vector2i(2, 2)] and badge(after, Vector2i(2, 2)) == "火", "火球落地后选中该格才标火")
	var rush := A([["hero", Vector2i(0, 3)], ["mage", Vector2i(3, 3)]])
	light(rush, Vector2i(1, 3))
	light(rush, Vector2i(1, 4))
	Board.tile(rush, Vector2i(4, 3)).type = "ice"
	Board.tile(rush, Vector2i(5, 3)).st["fire"] = rush.round + 1
	var pv: Dictionary = Rules.preview(rush, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(3, 3)})
	var stepped_cells: Array = Board.step_cells(pv.ev)
	ok(stepped_cells == [Vector2i(1, 3), Vector2i(2, 3)], "助跑只算踩到的格 %s" % str(stepped_cells))
	var rg: Dictionary = Board.ground_marks(rush, db, stepped_cells + [Vector2i(3, 3)])
	ok(burns(rg) == [Vector2i(1, 3)] and badge(rg, Vector2i(1, 3)) == "火", "助跑踩到的火焰地板标火")
	ok(not Vector2i(1, 4) in burns(rg) and not Vector2i(5, 3) in burns(rg), "旁边的火和被击退滑到的火不标")
	ok(not Knock.slide_cells_of(pv.ev).is_empty(), "击退滑行还在,只是不拿来标火")
	ok(U(rush, "hero").pos == Vector2i(0, 3), "预览助跑不改真位置")
	var stand := A([["hero", Vector2i(2, 3)], ["mage", Vector2i(3, 3)]])
	light(stand, Vector2i(3, 3))
	var near: Dictionary = Rules.preview(stand, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(3, 3)})
	ok(Board.step_cells(near.ev).is_empty(), "贴身重击自己不挪步")
	var sg: Dictionary = Board.ground_marks(stand, db, Board.step_cells(near.ev) + [Vector2i(3, 3)])
	ok(burns(sg) == [Vector2i(3, 3)] and badge(sg, Vector2i(3, 3)) == "火", "点中已有火焰地板的格标火")
	var m := _view(s)
	m.route = route
	m._refresh()
	ok(burns({"burn": m.board.burn_cells}) == [Vector2i(1, 0)], "走路预告数组标火")
	ok(str(m.hud.info.text).contains("「火」"), "路线说明写火")
	U(s, "mage").pos = Vector2i(3, 1)
	m.skill = "bolt"
	m.picked = U(s, "mage").pos
	m._refresh()
	ok(m.board.burn_cells.is_empty() and m.board.mud_cells.is_empty(), "改去雷击干燥目标时,留下的路线不误标")
	m.skill = ""
	m.picked = null
	m.route = []
	m.inspect_tile = Vector2i(3, 0)
	m._refresh()
	ok(m.board.burn_cells.is_empty(), "点开干地不标")
	m.inspect_tile = Vector2i(1, 0)
	m._refresh()
	ok(burns({"burn": m.board.burn_cells}) == [Vector2i(1, 0)] and str(m.board.burn_cells[0].text) == "火", "点开已有火焰地板标火")
	_free(m)
	var step_s := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	light(step_s, Vector2i(1, 0))
	U(step_s, "hero").skills.append("dodge_step")
	var vm := _view(step_s)
	vm.skill = "dodge_step"
	vm.picked = Vector2i(1, 0)
	vm._refresh()
	ok(burns({"burn": vm.board.burn_cells}) == [Vector2i(1, 0)], "闪避步踩上火焰地板标火")
	ok(U(step_s, "hero").pos == Vector2i(0, 0), "预告不结算闪避步")
	vm.picked = Vector2i(0, 1)
	vm._refresh()
	ok(vm.board.burn_cells.is_empty() and vm.board.mud_cells.is_empty(), "闪到干地不标")
	_free(vm)

func t_mud_preview() -> void:
	ok(int(db.tiles.mud.move_cost) == 2, "泥地消耗仍是 2")
	var s := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	Board.tile(s, Vector2i(1, 0)).type = "mud"
	Board.tile(s, Vector2i(1, 1)).type = "mud"
	Board.tile(s, Vector2i(2, 0)).type = "snow"
	Board.tile(s, Vector2i(3, 0)).type = "puddle"
	var route: Array = [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)]
	var g: Dictionary = Board.ground_marks(s, db, route)
	ok(g.mud == [Vector2i(1, 0)], "路线上的泥标泥 %s" % str(g.mud))
	ok(g.burn.is_empty(), "泥地本身不标火")
	ok(not Vector2i(1, 1) in g.mud and not Vector2i(2, 0) in g.mud and not Vector2i(3, 0) in g.mud and not Vector2i(4, 0) in g.mud, "旁边的泥、雪、水和干地不标泥")
	ok(Board.cost(s, db, Vector2i(1, 0)) == 2 and Board.cost(s, db, Vector2i(2, 0)) == 2 and Board.cost(s, db, Vector2i(4, 0)) == 1, "徽章不改泥/雪/干地消耗")
	var passed := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	Board.tile(passed, Vector2i(0, 1)).type = "mud"
	var walked: Dictionary = Rules.preview(passed, {"type": "move", "id": "hero", "path": [Vector2i(1, 0)]})
	ok(walked.ok and Board.ground_marks(passed, db, [Vector2i(1, 0)]).mud.is_empty(), "走路经过旁边的泥不标")
	var pay := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	Board.tile(pay, Vector2i(1, 0)).type = "mud"
	var moved: Dictionary = Rules.apply(pay, {"type": "move", "id": "hero", "path": [Vector2i(1, 0)]})
	ok(moved.ok and int(U(pay, "hero").spent_move) == 2 and U(pay, "hero").pos == Vector2i(1, 0), "走进泥地仍花 2 点移动")
	var boots := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	Board.tile(boots, Vector2i(1, 0)).type = "mud"
	boots.team_mods = {"player": {"ignore_cost": ["mud"]}}
	ok(Board.ground_marks(boots, db, [Vector2i(1, 0)]).mud == [Vector2i(1, 0)], "泥沼靴不取消泥徽章")
	var boot_move: Dictionary = Rules.apply(boots, {"type": "move", "id": "hero", "path": [Vector2i(1, 0)]})
	ok(boot_move.ok and int(U(boots, "hero").spent_move) == 1, "泥沼靴仍把泥地消耗当成 1")
	ok(Board.cost(boots, db, Vector2i(1, 0)) == 2, "地块自己的 move_cost 仍是 2")
	var rush := A([["hero", Vector2i(0, 3)], ["mage", Vector2i(3, 3)]])
	Board.tile(rush, Vector2i(2, 3)).type = "mud"
	Board.tile(rush, Vector2i(2, 4)).type = "mud"
	var pv: Dictionary = Rules.preview(rush, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(3, 3)})
	var cells: Array = Board.step_cells(pv.ev) + [Vector2i(3, 3)]
	var rg: Dictionary = Board.ground_marks(rush, db, cells)
	ok(rg.mud == [Vector2i(2, 3)], "助跑踩到的泥标泥 %s" % str(rg.mud))
	ok(not Vector2i(2, 4) in rg.mud and not Vector2i(3, 3) in rg.mud, "旁边的泥和目标脚下的干地不标")
	var both := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	Board.tile(both, Vector2i(1, 0)).type = "mud"
	light(both, Vector2i(1, 0))
	var bg: Dictionary = Board.ground_marks(both, db, [Vector2i(1, 0), Vector2i(2, 0)])
	ok(bg.mud == [Vector2i(1, 0)] and burns(bg) == [Vector2i(1, 0)] and badge(bg, Vector2i(1, 0)) == "火", "又泥又火:两枚都在,火不编回合")
	var m := _view(s)
	m.route = route
	m._refresh()
	ok(m.board.mud_cells == [Vector2i(1, 0)] and m.board.burn_cells.is_empty(), "走路预告数组标泥")
	ok(str(m.hud.info.text).contains("「泥」") and not str(m.hud.info.text).contains("「火」"), "路线说明只写泥")
	m.route = [Vector2i(4, 0)]
	m._refresh()
	ok(m.board.mud_cells.is_empty() and m.board.burn_cells.is_empty(), "只走干地不标")
	ok(not str(m.hud.info.text).contains("「泥」") and not str(m.hud.info.text).contains("「火」"), "干地说明不提徽章")
	U(s, "mage").pos = Vector2i(0, 2)
	m.skill = "bolt"
	m.route = [Vector2i(1, 0)]
	m.picked = U(s, "mage").pos
	m._refresh()
	ok(m.board.mud_cells.is_empty() and m.board.burn_cells.is_empty(), "雷击干燥目标时,路线上的泥不误标")
	m.skill = ""
	m.picked = null
	m.route = []
	m.inspect_tile = Vector2i(1, 0)
	m._refresh()
	ok(m.board.mud_cells == [Vector2i(1, 0)], "点开泥地标泥")
	m.inspect_tile = Vector2i(2, 0)
	m._refresh()
	ok(m.board.mud_cells.is_empty(), "点开雪地不标泥")
	_free(m)
