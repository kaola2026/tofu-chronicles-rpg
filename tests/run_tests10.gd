## 第十批:高阶火火焰地板/引燃;预览技能不吞剩余移动。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")

const NAMES := ["t_leftover_after_partial_move", "t_preview_does_not_spend",
	"t_preview_then_move_ok", "t_skill_or_end_settles", "t_on_skill_keeps_route",
	"t_flame_no_floor_on_dirt", "t_fireball_floor_one_turn",
	"t_fireball_fuel_extra", "t_fireball_no_fire_on_water", "t_fireball_no_fire_on_melt",
	"t_high_fire_ignite", "t_wet_blocks_ignite", "t_inferno_floors", "t_burn_dot_and_douse",
	"t_map_nodes_clear_chrome", "t_map_small_screen", "t_map_select_on_release",
	"t_panel_guard_swallows_click", "t_enter_camp_no_auto_rest", "t_other_screens_guard"]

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

func fire_until(s: Dictionary, c: Vector2i) -> int:
	var tile: Dictionary = Board.tile(s, c)
	return int(tile.st.fire) if tile.st.has("fire") else 0

func mage_ready(s: Dictionary) -> Dictionary:
	var h = U(s, "hero")
	h.skills = ["flame", "fireball", "blaze", "inferno", "splash", "analyze"]
	h.focus = 9
	h.bonus = h.get("bonus", {})
	h.bonus.intellect = 2
	return h

func t_leftover_after_partial_move() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	var h = U(s, "hero")
	var cap: int = C.stat(db, h, "move")
	ok(cap >= 3, "默认移动至少3")
	ok(Rules.apply(s, {"type": "move", "id": "hero", "path": [Vector2i(1, 0)]}).ok, "走出1格")
	ok(h.pos == Vector2i(1, 0) and h.moved, "位置更新,moved 记已走")
	ok(int(h.spent_move) == 1 and Rules.move_left(s, h) == cap - 1, "剩余移动力还在")
	ok(not Rules.move_cells(s, h).is_empty(), "还能继续走")

func t_preview_does_not_spend() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(3, 0)]])
	var h = mage_ready(s)
	Rules.apply(s, {"type": "move", "id": "hero", "path": [Vector2i(1, 0)]})
	var left0: int = Rules.move_left(s, h)
	var pos0: Vector2i = h.pos
	var spent0: int = int(h.spent_move)
	var pv: Dictionary = Rules.preview(s, {"type": "skill", "id": "hero", "skill": "fireball", "target": Vector2i(3, 0)})
	ok(pv.ok, "预览技能成功")
	ok(h.pos == pos0 and int(h.spent_move) == spent0 and Rules.move_left(s, h) == left0, "预览不改真状态")
	ok(not h.acted, "预览不算出手")

func t_preview_then_move_ok() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	var h = U(s, "hero")
	Rules.apply(s, {"type": "move", "id": "hero", "path": [Vector2i(1, 0)]})
	Rules.preview(s, {"type": "skill", "id": "hero", "skill": "bolt", "target": Vector2i(7, 7)})
	ok(Rules.apply(s, {"type": "move", "id": "hero", "path": [Vector2i(2, 0)]}).ok, "预览后仍可走剩余")
	ok(h.pos == Vector2i(2, 0) and int(h.spent_move) == 2, "第二步扣在剩余上")

func t_skill_or_end_settles() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(3, 0)]])
	var h = U(s, "hero")
	Rules.apply(s, {"type": "move", "id": "hero", "path": [Vector2i(1, 0)]})
	ok(Rules.apply(s, {"type": "skill", "id": "hero", "skill": "bolt", "target": Vector2i(3, 0)}).ok, "出手")
	ok(h.acted and Rules.move_left(s, h) == 0, "确认施法后剩余作废")
	var s2 := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	var h2 = U(s2, "hero")
	Rules.apply(s2, {"type": "move", "id": "hero", "path": [Vector2i(1, 0)]})
	Rules.end_round(s2)
	ok(int(h2.spent_move) == 0 and not h2.moved and not h2.acted, "结束回合重置步数")

func t_on_skill_keeps_route() -> void:
	var s := A([["hero", Vector2i(2, 2)], ["mage", Vector2i(7, 7)]])
	var h = U(s, "hero")
	var m := _bare_main(s)
	m.route = [Vector2i(3, 2)]
	m._on_skill("bolt")
	ok(m.skill == "bolt" and m.route == [Vector2i(3, 2)], "预览不抹未确认路线")
	ok(not h.moved and int(h.get("spent_move", 0)) == 0 and Rules.move_left(s, h) == C.stat(db, h, "move"), "未确认不算已走")
	m._on_skill("bolt")
	ok(m.skill == "" and m.route == [Vector2i(3, 2)], "关掉预览路线还在")
	ok(not m._next_steps(h).is_empty(), "关掉预览后蓝格还在")
	Rules.apply(s, {"type": "move", "id": "hero", "path": [Vector2i(3, 2)]})
	m.route = []
	var left0: int = Rules.move_left(s, h)
	m._on_skill("bolt")
	ok(Rules.move_left(s, h) == left0 and h.pos == Vector2i(3, 2), "走1格后再预览不扣剩余")
	ok(m._next_steps(h).is_empty(), "预览时蓝格让给技能范围")
	m._on_skill("bolt")
	ok(not m._next_steps(h).is_empty(), "预览后仍显示剩余走格")
	m.hud.free()
	m.board.free()
	m.free()

func _bare_main(s: Dictionary) -> Node:
	var m: Node = load("res://view/main.gd").new()
	m.run_mode = true
	m.db = db
	m.s = s
	m.sel_id = "hero"
	m.board = load("res://view/board_view.gd").new()
	m.board.s = s
	m.board.db = db
	m.hud = load("res://view/hud.gd").new()
	m.hud._ready()
	return m

func t_flame_no_floor_on_dirt() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	mage_ready(s)
	t.skill(s, "hero", "flame", Vector2i(2, 2))
	ok(not "fire" in Board.tile_tags(s, db, Vector2i(2, 2)), "保底火焰不在空地留火")
	U(s, "hero").acted = false
	Board.tile(s, Vector2i(2, 1)).type = "grass"
	t.skill(s, "hero", "flame", Vector2i(2, 1))
	ok("fire" in Board.tile_tags(s, db, Vector2i(2, 1)), "保底火焰仍能点着草")

func t_fireball_floor_one_turn() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	mage_ready(s)
	t.skill(s, "hero", "fireball", Vector2i(2, 2))
	ok("fire" in Board.tile_tags(s, db, Vector2i(2, 2)), "火球在空地留火焰地板")
	ok(fire_until(s, Vector2i(2, 2)) == s.round + 1, "空地火焰地板1回合")

func t_fireball_fuel_extra() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	mage_ready(s)
	Board.tile(s, Vector2i(2, 0)).type = "grass"
	t.skill(s, "hero", "fireball", Vector2i(2, 0))
	ok(fire_until(s, Vector2i(2, 0)) == s.round + 2, "草:1+燃料1=2回合")
	U(s, "hero").acted = false
	U(s, "hero").cd.erase("fireball")
	Board.tile(s, Vector2i(3, 0)).type = "wood"
	t.skill(s, "hero", "fireball", Vector2i(3, 0))
	ok(fire_until(s, Vector2i(3, 0)) == s.round + 3, "木:1+燃料2=3回合")

func t_fireball_no_fire_on_water() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	mage_ready(s)
	Board.tile(s, Vector2i(2, 2)).type = "puddle"
	t.skill(s, "hero", "fireball", Vector2i(2, 2))
	ok(Board.tile(s, Vector2i(2, 2)).type == "puddle", "水洼还是水")
	ok(not "fire" in Board.tile_tags(s, db, Vector2i(2, 2)), "水上不留火")

func t_fireball_no_fire_on_melt() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	mage_ready(s)
	Board.tile(s, Vector2i(2, 2)).type = "ice"
	t.skill(s, "hero", "fireball", Vector2i(2, 2))
	ok(Board.tile(s, Vector2i(2, 2)).type == "puddle", "冰融化成水")
	ok(not "fire" in Board.tile_tags(s, db, Vector2i(2, 2)), "融冰水不留火")
	U(s, "hero").acted = false
	U(s, "hero").cd.erase("fireball")
	Board.tile(s, Vector2i(3, 0)).type = "snow"
	t.skill(s, "hero", "fireball", Vector2i(3, 0))
	ok(Board.tile(s, Vector2i(3, 0)).type == "puddle" and not "fire" in Board.tile_tags(s, db, Vector2i(3, 0)), "融雪水不留火")

func t_high_fire_ignite() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(3, 0)]])
	mage_ready(s)
	var m = U(s, "mage")
	var r: Dictionary = t.skill(s, "hero", "fireball", m.pos)
	ok(C.has(s, m, "burning"), "火球引燃未湿身敌人")
	ok(r.ev.any(func(e): return e.get("s", "") == "引燃!"), "有引燃提示")
	ok("fire" in Board.tile_tags(s, db, m.pos), "脚下同时留火焰地板")

func t_wet_blocks_ignite() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(3, 0)]])
	mage_ready(s)
	var m = U(s, "mage")
	C.set_status(s, db, [], m, "wet")
	t.skill(s, "hero", "fireball", m.pos)
	ok(not C.has(s, m, "wet"), "湿身被蒸发")
	ok(not C.has(s, m, "burning"), "湿身本击不引燃")

func t_inferno_floors() -> void:
	var s := A([["hero", Vector2i(2, 2)], ["mage", Vector2i(7, 7)]])
	var h = mage_ready(s)
	h.acted = false
	Board.tile(s, Vector2i(3, 2)).type = "puddle"
	Board.tile(s, Vector2i(2, 3)).type = "grass"
	t.skill(s, "hero", "inferno", Vector2i(3, 3))
	ok("fire" in Board.tile_tags(s, db, Vector2i(3, 3)), "业火空地留火")
	ok(not "fire" in Board.tile_tags(s, db, Vector2i(3, 2)), "业火不在水洼留火")
	ok(fire_until(s, Vector2i(2, 3)) >= s.round + 2, "业火点着草加时")

func t_burn_dot_and_douse() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(3, 0)]])
	mage_ready(s)
	var m = U(s, "mage")
	t.skill(s, "hero", "fireball", m.pos)
	ok(C.has(s, m, "burning"), "已引燃")
	var hp0: int = m.hp
	Rules.end_round(s)
	ok(m.hp < hp0, "回合结束燃烧掉血")
	ok(C.has(s, m, "burning"), "燃烧持续到下回合")
	U(s, "hero").acted = false
	t.skill(s, "hero", "splash", m.pos)
	ok(not C.has(s, m, "burning") and C.has(s, m, "wet"), "水解除燃烧")

func _mb(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	return e

func t_map_nodes_clear_chrome() -> void:
	var Run = preload("res://core/run.gd")
	var MapView = preload("res://view/map_view.gd")
	var mv: Node2D = MapView.new()
	mv.size_override = Vector2(480, 800)
	mv.run = Run.new_run("hero", "normal", 7)
	var bag_old := Rect2(388, 730, 80, 52)
	var bag_top := Rect2(480 - 92, 14, 80, 52)
	for n in mv.run.map.nodes:
		ok(not mv.overlaps_rect(n, bag_old), "节点不挡旧右下物品钮 #%d" % n.id)
		ok(not mv.overlaps_rect(n, bag_top), "节点不挡顶栏物品钮 #%d" % n.id)
		var p: Vector2 = mv.pos_of(n)
		var rad: float = mv.node_radius(n)
		ok(p.y + rad < 800 - 8, "底部留白 #%d" % n.id)
		ok(p.y - rad > 8, "顶部留白 #%d" % n.id)
	mv.free()

func t_map_small_screen() -> void:
	var Run = preload("res://core/run.gd")
	var MapView = preload("res://view/map_view.gd")
	var mv: Node2D = MapView.new()
	mv.size_override = Vector2(360, 640)
	mv.run = Run.new_run("hero", "normal", 7)
	var bag := Rect2(360 - 92, 14, 80, 52)
	var old := Rect2(360 - 92, 640 - 70, 80, 52)
	for n in mv.run.map.nodes:
		ok(not mv.overlaps_rect(n, bag), "360屏顶栏不挡 #%d" % n.id)
		ok(not mv.overlaps_rect(n, old), "360屏右下不挡 #%d" % n.id)
		var p: Vector2 = mv.pos_of(n)
		ok(p.y + mv.node_radius(n) < 640 - 8 and p.x < 360 - 4, "360屏节点在画面内 #%d" % n.id)
	mv.free()

func t_map_select_on_release() -> void:
	var Run = preload("res://core/run.gd")
	var MapView = preload("res://view/map_view.gd")
	var mv: Node2D = MapView.new()
	mv.size_override = Vector2(480, 800)
	mv.run = Run.new_run("hero", "normal", 7)
	mv.avail = Run.available(mv.run)
	ok(not mv.avail.is_empty(), "开局有可去节点")
	var id: int = mv.avail[0]
	var p: Vector2 = mv.pos_of(mv.run.map.nodes[id])
	var got: Array = []
	mv.node_pressed.connect(func(n): got.append(n))
	mv._unhandled_input(_mb(p, true))
	ok(got.is_empty(), "按下不进入节点")
	mv._unhandled_input(_mb(p, false))
	ok(got == [id], "松开才进入节点")
	got.clear()
	mv._unhandled_input(_mb(p, true))
	mv._unhandled_input(_mb(p + Vector2(200, 200), false))
	ok(got.is_empty(), "拖离再松不进入")
	mv.free()

func t_panel_guard_swallows_click() -> void:
	var PanelUI = preload("res://view/panel.gd")
	var p: CanvasLayer = PanelUI.new()
	t.root.add_child(p)
	if p.box == null:
		p._ready()
	var got: Array = []
	p.chosen.connect(func(k): got.append(k))
	p.show_screen("营地", "三选一。", [{"key": "rest", "text": "休息"}, {"key": "mend", "text": "疗伤"}])
	ok(not p.ignore_until_up, "无按住时不守卫")
	p.ignore_until_up = true
	p.apply_guard()
	ok(p.box.get_child(0).mouse_filter == Control.MOUSE_FILTER_IGNORE, "守卫时选项不接点击")
	p._input(_mb(Vector2(240, 340), false))
	ok(got.is_empty() and not p.ignore_until_up, "残留松手不发出选择")
	ok(p.box.get_child(0).mouse_filter == Control.MOUSE_FILTER_STOP, "松手后选项恢复")
	p.free()

func t_enter_camp_no_auto_rest() -> void:
	var Run = preload("res://core/run.gd")
	var Rw = preload("res://core/rewards.gd")
	var Sc = preload("res://view/screens.gd")
	var PanelUI = preload("res://view/panel.gd")
	var run: Dictionary = Run.new_run("hero", "normal", 7)
	var camp_id := -1
	for n in run.map.nodes:
		if n.type == "camp":
			camp_id = n.id
			break
	ok(camp_id >= 0, "图上有营地")
	run.party[0].hp = maxi(int(run.party[0].hp) - 8, 1)
	var hp0: int = run.party[0].hp
	Rw.enter(run, camp_id)
	ok(run.phase == "camp", "进入营地阶段")
	var p: CanvasLayer = PanelUI.new()
	t.root.add_child(p)
	if p.box == null:
		p._ready()
	var got: Array = []
	p.chosen.connect(func(k): got.append(k))
	var scr: Array = Sc.camp(run)
	p.show_screen(scr[0], scr[1], scr[2])
	ok(p.title.text == "营地" and p.box.get_child(0).text.begins_with("休息"), "画出营地三选")
	p.ignore_until_up = true
	p.apply_guard()
	p._input(_mb(Vector2(240, 340), false))
	ok(got.is_empty() and run.phase == "camp" and run.party[0].hp == hp0, "漏点不自动休息、不回血")
	p.ignore_until_up = false
	p.apply_guard()
	p.chosen.emit("rest")
	ok(got == ["rest"], "松手后才能选休息")
	p.free()

func t_other_screens_guard() -> void:
	var Run = preload("res://core/run.gd")
	var Rw = preload("res://core/rewards.gd")
	var Sc = preload("res://view/screens.gd")
	var PanelUI = preload("res://view/panel.gd")
	var run: Dictionary = Run.new_run("hero", "normal", 7)
	run.gold = 99
	run.pending = {"stock": Rw.shop_stock(run, "guard"), "gold": 5, "relic": "",
		"id": "junk", "plan": preload("res://core/events.gd").plan(run, "junk"),
		"learn": [{"id": "hero", "choices": ["heal"], "locked": []}]}
	var screens: Array = [["商店", Sc.shop(run)], ["事件", Sc.event(run)], ["宝箱", Sc.chest(run)],
		["升级", Sc.learn(run)], ["营地", Sc.camp(run)]]
	var p: CanvasLayer = PanelUI.new()
	t.root.add_child(p)
	if p.box == null:
		p._ready()
	for pair in screens:
		var got: Array = []
		var cb := func(k): got.append(k)
		p.chosen.connect(cb)
		p.show_screen(pair[1][0], pair[1][1], pair[1][2], pair[1][3] if pair[1].size() > 3 else 300.0)
		p.ignore_until_up = true
		p.apply_guard()
		p._input(_mb(Vector2(240, 340), false))
		ok(got.is_empty() and p.title.text == pair[1][0], "%s 漏点不自动选" % pair[0])
		p.chosen.disconnect(cb)
	p.free()
