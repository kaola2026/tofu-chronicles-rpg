## 一局模式根节点:开局选角 -> 节点图 -> 各节点界面/战斗 -> Boss 掉落 -> 招募 -> 通关。
## 规则全在 core/run*.gd / rewards.gd;这里只做界面切换。
extends Node

const Run = preload("res://core/run.gd")
const RB = preload("res://core/run_battle.gd")
const Rw = preload("res://core/rewards.gd")
const Db = preload("res://core/db.gd")
const Sc = preload("res://view/screens.gd")
const PanelUI = preload("res://view/panel.gd")
const MapView = preload("res://view/map_view.gd")
const Overlay = preload("res://view/map_overlay.gd")
const Bag = preload("res://view/bag_overlay.gd")
const Pace = preload("res://core/pace.gd")
const MAP_PHASES := ["battle", "event", "shop", "camp", "chest", "drop", "recruit", "map", "learn", "aim_tip"]

var run := {}
var panel: CanvasLayer
var map_view: Node2D
var map_info: Label
var main: Node = null
var sel_char := "hero"
var diff := "normal"
var want := {}     # 需要选队员的操作 {kind: "buy"/"drop", i}
var last_result := {}
var msg := ""
var forget_pick := ""
var overlay: CanvasLayer
var bag: CanvasLayer
var map_bag: Button  # 兼容旧引用=map_equip
var map_char: Button
var map_equip: Button
var map_relic: Button
var map_bar: CanvasLayer

func _ready() -> void:
	map_view = MapView.new()
	add_child(map_view)
	map_view.node_pressed.connect(_on_node)
	map_info = Label.new()
	map_info.position = Vector2(14, 8)
	map_info.size = Vector2(360, 40)
	map_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	map_info.add_theme_font_size_override("font_size", 15)
	map_view.add_child(map_info)
	panel = PanelUI.new()
	add_child(panel)
	panel.chosen.connect(_on_choice)
	overlay = Overlay.new()
	add_child(overlay)
	overlay.closed.connect(_on_map_closed)
	bag = Bag.new()
	add_child(bag)
	bag.closed.connect(_on_bag_closed)
	var bar := CanvasLayer.new()
	bar.layer = 5
	add_child(bar)
	map_bar = bar
	map_char = _map_top_btn(bar, "角色", open_char)
	map_equip = _map_top_btn(bar, "装备", open_equip_view)
	map_relic = _map_top_btn(bar, "遗物", open_relics)
	map_bag = map_equip  # 兼容 it10b / 旧引用
	_layout_map_chrome()

	show_start()
	var shot := _arg("gshot")
	if shot != "":
		preload("res://view/game_shots.gd").run(self, shot)
	var it10b := _arg("it10b")
	if it10b != "":
		preload("res://view/it10b_shots.gd").run(self, it10b)
	var it11 := _arg("it11")
	if it11 != "":
		preload("res://view/it11_shots.gd").run(self, it11)
	var it13 := _arg("it13")
	if it13 != "":
		preload("res://view/it13_shots.gd").run_game(self, it13)
	var it13b := _arg("it13b")
	if it13b != "":
		preload("res://view/it13b_shots.gd").run_game(self, it13b)
	var it14 := _arg("it14")
	if it14 != "":
		preload("res://view/it14_shots.gd").run_game(self, it14)

func _map_top_btn(bar: CanvasLayer, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.size = Vector2(68, 52)
	b.add_theme_font_size_override("font_size", 15)
	b.pressed.connect(cb)
	b.visible = false
	bar.add_child(b)
	return b

func _arg(k: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.split("=", true, 1)[1]
	return ""

func _screen(a: Array) -> void:
	map_view.visible = false
	_set_map_tops(false)
	var map_on: bool = not run.is_empty() and run.phase in MAP_PHASES
	panel.show_screen(a[0], a[1], a[2], a[3] if a.size() > 3 else 300.0, map_on, true)

func _show_learn() -> void:
	_screen(Sc.learn(run, forget_pick, msg == "请先选择要遗忘的技能"))
	panel.scroll.scroll_vertical = 0

## 只读地图浮层:不改 run / 战场,关闭后回到原界面。
func open_map() -> void:
	if run.is_empty() or overlay.visible or bag.visible:
		return
	if main != null:
		main.input_blocked = true
	overlay.open(run)

func _on_map_closed() -> void:
	if main != null and not bag.visible:
		main.input_blocked = false

func open_bag() -> void:
	open_inspect("equip")

func open_char() -> void:
	open_inspect("char")

func open_equip_view() -> void:
	open_inspect("equip")

func open_relics() -> void:
	open_inspect("relic")

## 升级/加点候选:打开技能详情(说明+相关遗物),对齐角色栏。
func open_skill_peek(skill_id: String) -> void:
	if run.is_empty() or bag.visible or overlay.visible:
		return
	if main != null:
		main.input_blocked = true
	bag.open_peek(run, skill_id)

## 非战斗/地图只读查看。不跟 Pace.bag 藏入口——装备栏要随时能看。
func open_inspect(mode: String) -> void:
	if run.is_empty() or bag.visible or overlay.visible:
		return
	if main != null:
		main.input_blocked = true
	bag.open(run, mode)

func _on_bag_closed() -> void:
	if main != null and not overlay.visible:
		main.input_blocked = false

func show_start() -> void:
	_screen(Sc.start(sel_char, diff))

func new_run(rng_seed: int = -1, kit: String = "") -> void:
	if rng_seed < 0 and _arg("seed") != "":
		rng_seed = int(_arg("seed"))
	run = Run.new_run(sel_char, diff, rng_seed if rng_seed >= 0 else randi() % 100000)
	msg = "点黄圈前往。"
	if kit != "":
		Run.apply_relic_kit(run, kit)
		var hint := str(Db.get_data().run.get("debug", {}).get("relic_sandbox_hint", ""))
		if hint != "":
			msg = hint
	show_map()

func show_map() -> void:
	if main != null:
		main.queue_free()
		main = null
	panel.visible = false
	map_view.run = run
	map_view.avail = Run.available(run)
	map_view.visible = true
	_set_map_tops(true)
	_layout_map_chrome()
	# 遗物/队员细节走右上「角色·装备·遗物」,左上只留层数金币与临时提示
	map_info.text = _map_brief()

## 选路顶栏简讯:不再刷遗物名单与队员长行。
func _map_brief() -> String:
	var line := "第%d层 · 金币 %d" % [int(run.get("floor", 1)), int(run.get("gold", 0))]
	if str(msg) != "":
		return line + "\n" + str(msg)
	return line

func _set_map_tops(on: bool) -> void:
	for b in [map_char, map_equip, map_relic]:
		if b != null:
			b.visible = on

func _layout_map_chrome() -> void:
	var vs: Vector2 = map_view.view_size() if map_view != null else Vector2(480, 800)
	# 地图屏无「地图」按钮:右上 角色 装备 遗物
	var tops := [map_relic, map_equip, map_char]
	var x := vs.x - 14.0
	for b in tops:
		if b == null:
			continue
		b.size = Vector2(68, 52)
		x -= b.size.x
		b.position = Vector2(x, 14)
		x -= 4.0
	if map_info != null:
		map_info.size = Vector2(maxf(160.0, x - 14.0), 52)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_SIZE_CHANGED:
		_layout_map_chrome()
		if panel != null and panel.has_method("layout_chrome"):
			panel.layout_chrome()

func _on_node(id: int) -> void:
	msg = ""
	Rw.enter(run, id)
	show_phase()

func show_phase() -> void:
	match run.phase:
		"map":
			show_map()
		"battle":
			_battle()
		"chest":
			_screen(Sc.chest(run))
		"camp":
			_screen(Sc.camp(run))
		"shop":
			_screen(Sc.shop(run))
		"event":
			_screen(Sc.event(run))
		"drop":
			_screen(Sc.drop(run))
		"recruit":
			_screen(Sc.recruit(run))
		"learn":
			_show_learn()
		"aim_tip":
			_screen(Sc.aim_tip())
		"cleared", "victory":
			_screen(Sc.cleared(run))
		"lost":
			_screen(Sc.lost(run))

func _battle() -> void:
	map_view.visible = false
	_set_map_tops(false)
	panel.visible = false
	main = load("res://view/main.tscn").instantiate()
	main.run_mode = true
	add_child(main)
	main.start_battle(run.battle)
	main.battle_over.connect(_on_battle_over)
	main.map_requested.connect(open_map)
	main.bag_requested.connect(open_bag)

func _on_battle_over() -> void:
	if not run.has("battle"):
		return
	var s: Dictionary = run.battle
	last_result = RB.finish(run, s)
	main.queue_free()
	main = null
	if s.over == "win":
		_screen(Sc.result(run, last_result))
	else:
		show_phase()

func _on_choice(key: String) -> void:
	var k := key.split(":", true, 1)
	if key == "map":
		open_map()
		return
	if key == "bag" or key == "equip":
		open_equip_view()
		return
	if key == "char":
		open_char()
		return
	if key == "relic":
		open_relics()
		return
	if k[0] == "peek":
		open_skill_peek(k[1])
		return
	if key == "tip_ok":
		run.seen_aim_tip = true
		run.phase = "battle"
		show_phase()
		return
	if key == "learn_skip":
		preload("res://core/learn.gd").skip(run)
		forget_pick = ""
		show_phase()
		return
	if k[0] == "forget":
		forget_pick = k[1]
		msg = ""
		_show_learn()
		return
	if k[0] == "attr" or k[0] == "node":
		var SkTree = preload("res://core/tree.gd")
		var Learn = preload("res://core/learn.gd")
		var db := Db.get_data()
		var item: Dictionary = run.pending.learn[0]
		var u = null
		for m in run.party:
			if m.id == item.id:
				u = m
		if u != null and k[0] == "attr":
			SkTree.spend(db, u, k[1])
		elif u != null:
			var sk := SkTree.skill_of(db, u.tpl, k[1])
			var need: bool = sk != "" and not sk in u.skills and u.skills.size() >= Learn.cap(db)
			if need and forget_pick == "":
				msg = "请先选择要遗忘的技能"
			elif SkTree.light(db, u, k[1], forget_pick if need else ""):
				forget_pick = ""
				msg = ""
		_show_learn()
		return
	if k[0] == "learn":
		var Learn = preload("res://core/learn.gd")
		var item: Dictionary = run.pending.learn[0]
		var u = null
		for m in run.party:
			if m.id == item.id: u = m
		var need: bool = u.skills.size() >= Learn.cap(Db.get_data())
		if need and forget_pick == "":
			msg = "请先选择要遗忘的技能"
			_show_learn()
			return
		if Learn.apply(run, k[1], forget_pick if need else ""):
			forget_pick = ""
			show_phase()
		return
	match k[0]:
		"c":
			sel_char = k[1]
			show_start()
		"d":
			diff = k[1]
			show_start()
		"x":
			_pick_drop(int(k[1]))
		"go":
			new_run()
		"sandbox":
			get_tree().change_scene_to_file("res://view/main.tscn")
		"relic_sandbox":
			new_run(-1, "relic_sandbox_kit")
		"mend_sandbox":
			_mend_sandbox()
		"ok":
			if run.phase == "chest":
				Rw.leave(run)
			show_phase()
		"rest", "mend", "repair", "pawn", "swap":
			_screen(Sc.outcome(run, "营地·" + {"rest": "休息", "mend": "疗伤", "repair": "手工修理", "pawn": "典当", "swap": "换遗物"}[key], Rw.camp(run, key)))
		"next":
			if run.phase == "victory":
				run = {}
				show_start()
				return
			if run.phase != "cleared":
				show_phase()
				return
			var fh: Dictionary = Rw.continue_run(run)
			msg = "第%d层:%s。全队休整回复HP(%d人)。选择路线。" % [run.floor, Db.get_data().themes[run.theme].name, fh.get("hp", {}).size()]
			show_map()
		"b":
			var it: Dictionary = run.pending.stock[int(k[1])]
			if it.kind in ["equip", "scroll"]:
				want = {"kind": "buy", "i": int(k[1])}
				_screen(Sc.recipient(run, Sc.item_name(it.kind, it.id)))
			else:
				_screen(Sc.shop(run, _buy_msg(int(k[1]), "")))
		"si", "sr":
			var ue: PackedStringArray = k[1].split(":", true, 1)
			var r: Dictionary = Rw.socket_insert(run, ue[0], ue[1]) if k[0] == "si" else Rw.socket_remove(run, ue[0], ue[1])
			var what: String = Db.get_data().equipment[ue[1]].name
			_screen(Sc.shop(run, (("已镶嵌到%s,花费%d金%s" % [what, r.cost, ",顺带修好" if r.get("repaired", false) else ""]) if k[0] == "si" else "已从%s取下宝石" % what) if r.ok else "无法操作:" + r.why))
		"leave":
			Rw.leave(run)
			show_map()
		"e":
			var ename: String = Db.get_data().events[run.pending.id].name
			var o: Dictionary = Rw.choose_event(run, int(k[1]))
			if not o.is_empty():
				_screen(Sc.outcome(run, ename + "·结果", o))
		"u":
			_give(k[1])
		"back":
			want = {}
			show_phase()
		"r":
			Rw.recruit(run, k[1])
			show_phase()
		"new":
			run = {}
			show_start()

func _pick_drop(i: int) -> void:
	var d: Dictionary = run.pending.drops[i]
	if d.kind == "relic":
		Rw.choose_drop(run, i)
		show_phase()
	else:
		want = {"kind": "drop", "i": i}
		_screen(Sc.recipient(run, Sc.item_name(d.kind, d.id)))

func _give(uid: String) -> void:
	if want.kind == "buy":
		var m := _buy_msg(want.i, uid)
		want = {}
		_screen(Sc.shop(run, m))
		return
	Rw.choose_drop(run, want.i, uid)
	want = {}
	show_phase()

## 购买并返回结果说明(买了什么、给谁、金币变化)。
func _buy_msg(i: int, uid: String) -> String:
	var it: Dictionary = run.pending.stock[i]
	var g0: int = run.gold
	if not Rw.buy(run, i, uid):
		return "无法购买(金币不足或已会该技能)"
	var who := ""
	for u in run.party:
		if u.id == uid:
			who = "→ " + u.name
	if it.kind == "repair":
		return Sc.mend_result(run, it, g0)
	var nm: String = Db.get_data().get({"relic": "relics", "equip": "equipment", "skill": "skills"}.get(it.kind, ""), {}).get(it.id, {}).get("name", {"gem": "宝石·" + Db.get_data().run.gems.get(it.id, {}).get("name", "")}.get(it.kind, "治疗"))
	return "已购买【%s】%s,金币 %d→%d" % [nm, who, g0, run.gold]

## 开局一键:带遗物代价套,破损甲直接进商店。
func _mend_sandbox() -> void:
	run = Run.new_run(sel_char, diff, 7)
	Run.apply_relic_kit(run, "relic_sandbox_kit")
	Rw.open_mend_shop(run)
	msg = "皮甲和铁盔是破的。按件修只去掉破损,凹痕还在。价签已吃遗物店价。"
	_screen(Sc.shop(run, msg))
