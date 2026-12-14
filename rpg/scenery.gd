extends RefCounted
const Db = preload("res://core/db.gd")
const Board = preload("res://core/board.gd")
const Climate = preload("res://rpg/climate.gd")
const ID := "settlement-wetland-v1"
const ROWS := [
	"\"\"\"\"XXXX\"\"\"\"\"\"\"\"\"\"XX",
	"\"\"\"\"XTTX\"..........X",
	"...~XX.X..........X.",
	"....................",
	".........~.\"\"~\"#T\"\"\"",
	"\"..\"\"\"\"TT#::~~:\":::\"",
	"##.#\"\"\"TT#\",~~:::::\"",
	"XT.X\"\"~\"\"\":,~~,::::\"",
	"XT.X###\"\"\"::,~~,:#:\"",
	"##.#:::::::::~~:T:::",
	"\"..:::::::::,~~:\":::",
	"\"..\"###\"\"\"::~~,::\":\"",
	"\"..\"X~X\"\"\":,~~,:::=#",
	"\"..\"\".\"\"\"\"::~~:\":::\"",
	"\"..\"\"\"\"\"\"\"\"\"~~\"\"\"\"\"\"",
	"\"\"\"\"\"\"\"\"\"\"\"\"\"\"\"\"\"\"\"\"",
]
const LANDMARKS := {Vector2i(0, 1): "回风聚落", Vector2i(0, 5): "驿舍穿堂", Vector2i(3, 4): "浅井营地", Vector2i(7, 5): "风棚集", Vector2i(11, 1): "北岸干道", Vector2i(12, 5): "芦湾湿地", Vector2i(4, 10): "旧水房", Vector2i(10, 10): "浅滩捷径"}
const COPPER_AT := Vector2i(9, 3)
const SHELL_AT := Vector2i(14, 4)
const COPPER_WET := Vector2i(9, 4)
const COPPER_WALL := Vector2i(9, 5)
const SHELL_WET := Vector2i(13, 4)
const SHELL_WALL := Vector2i(15, 4)
const HEARTH := Vector2i(16, 4)
const TREE_AT := Vector2i(16, 8)
const TREE_HEARTH := Vector2i(16, 9)
const TREE_WALL := Vector2i(17, 8)
const DWARF_AT := Vector2i(17, 12)
const DWARF_ICE := Vector2i(18, 12)
const DWARF_WALL := Vector2i(19, 12)
const BLADE_AT := Vector2i(5, 7)
const BLADE_WET := Vector2i(6, 7)
const BLADE_WALL := Vector2i(5, 8)
const ARTS_AT := Vector2i(5, 12)
const ARTS_WET := Vector2i(5, 12)
const ARTS_WALL := Vector2i(6, 12)
const COOP_AT := Vector2i(13, 12)
const COOP_WET := Vector2i(13, 12)
const FIRE_HOLD := 12
const DRILL_SIDE := Vector2i(1, 6)

static func tiles() -> Array:
	var by_char := {}
	for id in Db.get_data().tiles:
		if not str(id).begins_with("_"):
			by_char[Db.get_data().tiles[id].ch] = id
	var result := []
	for row in ROWS:
		var line := []
		for ch in row:
			line.append({"type": by_char[ch], "st": {}})
		result.append(line)
	return result

static func area(at: Vector2i) -> String:
	return "回风聚落" if at.x < 10 else "芦湾湿地"


## 只给开放聚落湿地补第一、二章和三课布置格：水洼、撞墙点、埋着的余火、树精旁的木火和墙、矮人旁的冰面和墙、刃之课旁缺的水洼，以及训练体西侧绕路。术之课和协作课已经站在水上，只复用原有石壁或水，不另栽会改路线的墙或火。已有活着的敌人不重刷；已改过的格子不覆盖。
static func ensure_field(s: Dictionary) -> void:
	if s.is_empty():
		return
	_ensure_board(s)
	if not s.get("atlas") is Dictionary:
		return
	for parked in s.atlas.values():
		if parked is Dictionary:
			_ensure_board(parked)


static func _ensure_board(board: Dictionary) -> void:
	if str(board.get("scenery", "")) != ID or not board.get("tiles") is Array:
		return
	if not board.has("w") or not board.has("h"):
		return
	_patch(board, COPPER_WET, ["floor"], "puddle", false)
	_patch(board, SHELL_WET, ["grass", "floor"], "puddle", false)
	_patch(board, SHELL_WALL, ["grass", "floor"], "wall", true)
	_patch(board, HEARTH, ["grass", "floor", "wood"], "wood", false)
	_kindle(board, HEARTH)
	_patch(board, TREE_HEARTH, ["dirt", "grass", "floor", "wood"], "wood", false)
	_kindle(board, TREE_HEARTH)
	_patch(board, TREE_WALL, ["dirt", "grass", "floor"], "wall", true)
	_patch(board, DWARF_ICE, ["dirt", "grass", "floor"], "ice", false)
	_patch(board, DWARF_WALL, ["dirt", "grass", "floor"], "wall", true)
	_patch(board, BLADE_WET, ["grass", "floor"], "puddle", false)
	# 拆掉训练体北巷西侧那堵土墙，人就能绕到西边，独自两回合把训练体撞上身旁的石墙。
	_patch(board, DRILL_SIDE, ["wall"], "floor", false)
	Climate.ensure(board)


static func _view(board: Dictionary) -> Dictionary:
	var view := {"w": int(board.w), "h": int(board.h), "tiles": board.tiles, "units": board.get("units", []), "round": int(board.get("round", 1))}
	return view


static func _patch(board: Dictionary, c: Vector2i, from_types: Array, typ: String, solid: bool) -> void:
	var view := _view(board)
	if not Board.inside(view, c):
		return
	var t: Dictionary = Board.tile(view, c)
	var now := str(t.get("type", ""))
	if now == typ:
		return
	if not now in from_types:
		return
	if solid:
		var standing = Board.unit_at(view, c)
		if standing != null:
			return
	if not t.get("st") is Dictionary:
		t.st = {}
	t.type = typ
	if typ == "puddle":
		t.st.erase("fire")
		t.heat = -1
		t.damp = 2
	elif typ == "wall":
		t.st = {}
		t.heat = 0
		t.damp = 0
	elif typ == "wood":
		t.heat = int(t.get("heat", 0))
		t.damp = int(t.get("damp", 0))
	elif typ == "ice":
		t.st.erase("fire")
		t.heat = 0
		t.damp = 0


static func _kindle(board: Dictionary, c: Vector2i) -> void:
	var view := _view(board)
	if not Board.inside(view, c):
		return
	var t: Dictionary = Board.tile(view, c)
	if str(t.get("type", "")) != "wood":
		return
	if "wet" in Board.tile_tags(view, Db.get_data(), c):
		return
	if not t.get("st") is Dictionary:
		t.st = {}
	var rnd := int(board.get("round", 1))
	var until := rnd + FIRE_HOLD
	if t.st.has("fire"):
		until = maxi(int(t.st.fire), until)
	t.st.fire = until
	t.heat = 2
	t.damp = -1
