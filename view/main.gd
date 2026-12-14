## 控制器:输入 -> 动作 -> Rules.apply -> 播放事件。回合队列用 await,不用计时器节点。
extends Node2D

const Rules = preload("res://core/rules.gd")
const AI = preload("res://core/ai.gd")
const Db = preload("res://core/db.gd")
const Fmt = preload("res://view/fmt.gd")
const BoardView = preload("res://view/board_view.gd")
const Hud = preload("res://view/hud.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Ranges = preload("res://core/ranges.gd")
const Insp = preload("res://view/inspect.gd")
const Anim = preload("res://view/anim.gd")
const Menu = preload("res://view/menu.gd")
const Aim = preload("res://core/aim.gd")
const AimView = preload("res://view/aim_view.gd")
const BodyView = preload("res://view/body_view.gd")
const Tags = preload("res://view/tags.gd")
const Desc = preload("res://view/desc.gd")
const Knock = preload("res://core/knock.gd")
const Fx = preload("res://core/skill_fx.gd")

var db: Dictionary
var s: Dictionary
var board: Node2D
var hud: CanvasLayer
var aim_view: Control
var body_view: Control
var skill := ""          # 当前选中技能,"" = 移动模式
var picked = null
var route: Array = []    # 手选移动路线(逐步点/拖),再点终点确认
var dragging := false
var drag_cell := Vector2i(-1, -1)
var busy := false
var detailed := false
var inspect_id := ""     # 正在查看的敌人
var inspect_skill := ""  # 查看其技能范围
var inspect_tile = null  # 查看的空地格
var character := ""      # 角色模板(units.json),"" = 默认
var level := ""          # 关卡(levels.json),"" = 默认
var gen := 0             # 重开时 +1,使旧协程自然退出
var sel_id := "hero"     # 当前选中的我方单位(多单位:点我方单位切换)
var input_blocked := false   # 地图浮层打开时屏蔽棋盘输入
signal map_requested
signal bag_requested
var run_mode := false    # 由 game.gd 嵌入(一局模式):战场由外部给,结束发 battle_over
signal battle_over

func _ready() -> void:
	db = Db.get_data()
	board = BoardView.new()
	add_child(board)
	hud = Hud.new()
	add_child(hud)
	hud.skill_pressed.connect(_on_skill)
	hud.end_pressed.connect(_on_end)
	hud.restart_pressed.connect(open_menu)
	hud.menu_pressed.connect(_on_menu)
	hud.detail_toggled.connect(func(): detailed = not detailed; _refresh())
	hud.undo_pressed.connect(undo)
	hud.enemy_skill_pressed.connect(func(id): inspect_skill = "" if inspect_skill == id else id; _refresh())
	hud.part_pressed.connect(func(p):
		if p == "_cancel":
			hud.show_parts([])
		else:
			_act(p))
	aim_view = AimView.new()
	aim_view.visible = false
	hud.add_child(aim_view)
	aim_view.fired.connect(_act_aim)
	aim_view.cancelled.connect(_refresh)
	body_view = BodyView.new()
	body_view.visible = false
	hud.add_child(body_view)
	body_view.closed.connect(_refresh)
	hud.equip_pressed.connect(open_equip)
	# 场景树还没就绪时(测试直接 new),子 HUD 的 _ready 会推迟,按钮仍是空的。
	if hud.restart_btn == null:
		hud._ready()
	if run_mode:
		hud.restart_btn.visible = false
		hud.map_btn.visible = true
		hud.bag_btn.visible = false
		hud.map_pressed.connect(func(): if not busy and not hud.part_box.visible and not aim_view.visible: map_requested.emit())
		hud.bag_pressed.connect(func(): if not busy and not hud.part_box.visible and not aim_view.visible: bag_requested.emit())
		_apply_pace_chrome()
		return
	if _arg("char") != "":
		character = _arg("char")
	if _arg("level") != "":
		level = _arg("level")
	restart()
	var shot := _arg("shot")
	if shot != "":
		preload("res://view/shots.gd").run(self, shot)
	var xshot := _arg("xshot")
	if xshot != "":
		preload("res://view/expose_shots.gd").run(self, xshot)
	var ashot := _arg("ashot")
	if ashot != "":
		preload("res://view/aim_shots.gd").run(self, ashot)
	var it10 := _arg("it10")
	if it10 != "":
		preload("res://view/it10_shots.gd").run(self, it10)
	var it12 := _arg("it12")
	if it12 != "":
		preload("res://view/it12_shots.gd").run(self, it12)
	var it13 := _arg("it13")
	if it13 != "":
		preload("res://view/it13_shots.gd").run(self, it13)
	var it13b := _arg("it13b")
	if it13b != "":
		preload("res://view/it13b_shots.gd").run(self, it13b)
	var it14 := _arg("it14")
	if it14 != "":
		preload("res://view/it14_shots.gd").run(self, it14)
	var ivshot := _arg("ivshot")
	if ivshot != "":
		preload("res://view/ice_volt_shots.gd").run(self, ivshot)

func _arg(k: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.split("=", true, 1)[1]
	return ""

## 当前选中的我方单位(已倒下则换成下一个存活的)。
func hero() -> Dictionary:
	var u = Rules.unit(s, sel_id)
	if u == null or u.hp <= 0:
		for v in s.units:
			if v.team == "player" and v.hp > 0:
				sel_id = v.id
				return v
	return u if u != null else s.units[0]

func _pace_run() -> Dictionary:
	var p := get_parent()
	if p != null:
		var r = p.get("run")
		if r is Dictionary:
			return r
	return {}

func _apply_pace_chrome() -> void:
	if not run_mode:
		return
	var Pace = preload("res://core/pace.gd")
	var r: Dictionary = _pace_run()
	hud.map_btn.visible = true
	hud.bag_btn.visible = Pace.open(r, "bag")
	hud.detail_btn.visible = Pace.open(r, "detail")

## 一局模式:载入外部战场。
func start_battle(state: Dictionary) -> void:
	gen += 1
	busy = false
	s = state
	_apply_pace_chrome()
	over_sent = false
	sel_id = s.units.filter(func(u): return u.team == "player")[0].id
	board.s = s
	board.db = db
	board.floats.clear()
	board.sync()
	skill = ""
	picked = null
	inspect_id = ""
	inspect_tile = null
	_refresh()

## 选中的单位行动完后自动切到下一个还没行动的队友。
func _next_unit() -> void:
	if not hero().acted:
		return
	for v in s.units:
		if v.team == "player" and v.hp > 0 and not v.acted:
			sel_id = v.id
			return

var over_sent := false

func _check_over() -> void:
	if run_mode and s.over != "" and not over_sent:
		over_sent = true
		await get_tree().create_timer(0.8).timeout
		battle_over.emit()

func restart() -> void:
	gen += 1
	busy = false
	var opts := {}
	if character != "":
		opts.character = character
	if level != "":
		opts.level = level
	s = Rules.new_game("", opts)
	sel_id = "hero"
	board.s = s
	board.db = db
	board.floats.clear()
	board.sync()
	skill = ""
	picked = null
	inspect_id = ""
	inspect_tile = null
	_refresh()

func open_menu() -> void:
	if not busy:
		Menu.open(self)

func _on_menu(key: String) -> void:
	Menu.pressed(self, key)

func undo() -> void:
	route = []
	if busy or not Rules.can_undo(s, sel_id):
		_refresh()
		return
	Rules.apply(s, {"type": "undo", "id": sel_id})
	board.sync()
	_refresh()

func _unhandled_input(e: InputEvent) -> void:
	if busy or input_blocked or s.over != "" or hud.part_box.visible or aim_view.visible or (body_view != null and body_view.visible):
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		var c: Vector2i = board.cell_at(board.to_local(e.position))
		if e.pressed:
			dragging = true
			drag_cell = c
			_tap(c, false)
		else:
			dragging = false
	elif dragging and e is InputEventMouseMotion:
		var c2: Vector2i = board.cell_at(board.to_local(e.position))
		if c2 != drag_cell:
			drag_cell = c2
			_tap(c2, true)

func _tap(c: Vector2i, from_drag := false) -> void:
	if c.x < 0:
		return
	var h := hero()
	if skill == "":
		var t = Board.unit_at(s, c)
		if t != null and t.team == "player" and t.id != sel_id:
			sel_id = t.id
			route = []
			inspect_id = ""
			inspect_tile = null
			_refresh()
			return
		if _route_tap(c, h, from_drag):
			return
		inspect_skill = ""
		inspect_id = t.id if t != null and t.team != "player" and inspect_id != t.id else ""
		if t == null and inspect_tile != c:
			inspect_tile = c
		else:
			inspect_tile = null
		_refresh()
		return
	if not c in skill_targets(h, skill):
		return
	if picked == c:   # 第二次点同一目标 = 确认
		var t = Board.unit_at(s, c)
		if Aim.should_aim(s, db, h, db.skills[skill], t):
			open_aim(t)
		elif t != null and not C.aim_parts(s, db, t).is_empty() and db.skills[skill].kind in ["melee", "ranged"] and not db.skills[skill].has("bind") and not db.skills[skill].get("vital_strike", false) and t.team != h.team:
			hud.show_parts(_part_options(c))
		else:
			_act("")
		return
	picked = c
	_refresh()

## 手选路线:相邻格追加;点路线中已有的格子回退;再点终点确认。拖动只追加/回退,不确认。
func _route_tap(c: Vector2i, h: Dictionary, from_drag: bool) -> bool:
	if h.acted or Rules.move_left(s, h) <= 0:
		return false
	if c == h.pos:
		route = []
		_refresh()
		return true
	var at: int = route.find(c)
	if at >= 0 and not (at == route.size() - 1 and not from_drag):
		route = route.slice(0, at + 1)
		_refresh()
		return true
	if not route.is_empty() and c == route.back() and not from_drag:
		var p: Array = route.duplicate()
		route = []
		_run([{"type": "move", "id": sel_id, "path": p}])
		return true
	if c in _next_steps(h):
		route.append(c)
		_refresh()
		return true
	if not route.is_empty():
		route = []
		_refresh()
	return false

func _route_cost(h: Dictionary) -> int:
	return Rules.route_cost(s, h, route)

## 当前路线终点的合法下一步(消耗还够、相邻、空)。捷径钉另给一格跳过危险。
func _next_steps(h: Dictionary) -> Array:
	if skill != "":
		return []
	return Rules.route_steps(s, h, route)

func _route_text(h: Dictionary) -> String:
	var bits: Array = []
	var prev: Vector2i = h.pos
	for c in route:
		var tile: Dictionary = Board.tile(s, c)
		var jump := Board.dist(prev, c) == 2
		var cost: int = Rules.step_cost(s, h, c, jump)
		var hz := ["消耗%d" % cost]
		if jump:
			hz.append("跳过危险,落地变泥")
		elif Rules.pays_danger(s, h, c):
			hz.append("危险多耗")
		var tags: Array = Board.tile_tags(s, db, c)
		if not jump and tile.st.has("fire"):
			hz.append("火焰%d伤" % int(db.config.fire.burn_damage))
		if not jump and ("wet" in tags or tile.st.has("wet")):
			hz.append("变湿")
		bits.append("%s(%s)" % [db.tiles[tile.type].name, " ".join(hz)])
		prev = c
	var pv: Dictionary = Rules.preview(s, {"type": "move", "id": h.id, "path": route})
	return "路线 %d/%d(剩余%d) 再点终点确认,点走过的格子回退\n%s\n%s" % [_route_cost(h), C.stat(db, h, "move", s), Rules.move_left(s, h),
		" → ".join(bits), Fmt.summary(s, db, pv.ev, detailed)]

func _action(part: String) -> Dictionary:
	return {"type": "skill", "id": sel_id, "skill": skill, "target": picked, "part": part}

func _part_options(_c: Vector2i) -> Array:
	var out := []
	var t = Board.unit_at(s, picked)
	var bare: Array = C.bare_parts(db, t)
	for p in C.aim_parts(s, db, t):
		var pv := Rules.preview(s, _action(p))
		var inner: bool = p in C.inner_parts(db, t)
		out.append({"part": p, "text": db.parts[p].name + Fmt.part_mark(p in bare, inner) + "\n" + Fmt.part_line(db, pv.ev, t.id, detailed)})
	out.append({"part": "_cancel", "text": "取消"})
	return out

## 瞄准浮层:标题写清用哪项属性、窗口/晃动/热区数值;图例 = 各落点区的伤害预览。
func open_aim(t: Dictionary) -> void:
	var h := hero()
	var sk: Dictionary = db.skills[skill]
	var key := Aim.stat_key(sk)
	var pr := Aim.params_for(db, h, sk, s)
	var fl := Aim.flags(s, db, t)
	var ex: Dictionary = Aim.execute_of(sk, h, db)
	var style := str(ex.style)
	var shape := str(ex.shape)
	var n: int = int(ex.hits)
	var gap: float = float(sk.get("parallel_gap", 0.14))
	var gap_txt: String = "能打甲缝" if ex.gaps else "难打甲缝"
	var title := "处决【%s】→%s  %s%d %s ×%.1f %s  窗口%.1fs 手感×%.2f 热区×%.2f 变焦%.2f" % [sk.name, t.name, STAT_NAMES[key], pr.points, Aim.STYLE_CN.get(shape, shape), float(ex.mult), gap_txt, pr.time, pr.ease, pr.hot, pr.zoom_max]
	var legend := []
	for z in aim_legend_zones(fl):
		legend.append([z, Fmt.part_line(db, Rules.preview(s, _aim_action(z)).ev, t.id, detailed)])
	aim_view.open(db, pr, fl, title, legend, hash([s.round, h.id, t.id, skill]), style, n, gap, shape, ex)

const STAT_NAMES := {"skill": "技巧", "control": "操控"}

static func aim_legend_zones(fl: Dictionary) -> Array:
	var out := []
	if fl.get("gaps", {}).get("eye", false):
		out.append("eye")
	if fl.vital_head:
		out.append("head")
	if fl.get("gaps", {}).get("seam", false):
		out.append("seam")
	for gid in ["arm_seam_l", "arm_seam_r", "leg_seam_l", "leg_seam_r"]:
		if fl.get("gaps", {}).get(gid, false):
			out.append(gid)
	if fl.vital_torso:
		out.append("core")
	if "torso" in fl.live:
		out.append("outer")
	for z in ["arm", "leg"]:
		if z in fl.live:
			out.append(z)
	if fl.has.keys().any(func(p): return fl.has[p] and not p in fl.live):
		out.append("glance")
	out.append("miss")
	return out

func _aim_action(zone: String) -> Dictionary:
	var a := _action("")
	a.aim = zone
	return a

func _act_aim(result) -> void:
	var a := _action("")
	if result is Array:
		a.aims = result
		a.aim = result[0] if not result.is_empty() else "miss"
	else:
		a.aim = result
	skill = ""
	picked = null
	route = []
	_run([a])

func _act(part: String) -> void:
	hud.show_parts([])
	var a := _action(part)
	skill = ""
	picked = null
	route = []
	_run([a])

func focus_unit():
	if inspect_id != "":
		var iu = Rules.unit(s, inspect_id)
		if iu != null and iu.hp > 0:
			return iu
	return hero()

func open_equip() -> void:
	if busy or aim_view.visible or hud.part_box.visible:
		return
	var u = focus_unit()
	if u == null:
		return
	body_view.open(db, s, u)

func _on_skill(id: String) -> void:
	if busy or hero().acted:
		return
	skill = "" if skill == id else id
	picked = null
	inspect_id = ""
	inspect_tile = null
	hud.show_parts([])
	_refresh()

## 执行一串动作并按顺序播放事件。busy 必须在所有出口清掉,否则输入永久锁死。
func _run(actions: Array) -> void:
	busy = true
	var my := gen
	for a in actions:
		if my != gen:
			break
		var r := Rules.apply(s, a)
		await _play(r.ev, my)
	if my != gen:
		busy = false
		return
	busy = false
	_next_unit()
	_refresh()
	_check_over()

func _on_end() -> void:
	if busy or s.over != "":
		return
	busy = true
	skill = ""
	inspect_id = ""
	inspect_tile = null
	picked = null
	route = []
	_refresh()
	var my := gen
	for id in Rules.enemy_queue(s):
		if my != gen:
			break
		for a in AI.plan(s, id):
			if my != gen:
				break
			await _play(Rules.apply(s, a).ev, my)
	if my == gen:
		await _play(Rules.end_round(s), my)
	busy = false
	if my != gen:
		return
	_refresh()
	_check_over()

func _play(ev: Array, my: int) -> void:
	await Anim.play(self, ev, my)

func _fit_board() -> void:
	if board == null or hud == null or s.is_empty():
		return
	if hud.has_method("layout_battle_chrome"):
		hud.layout_battle_chrome()
	var vs := Vector2(480, 800)
	if is_inside_tree() and get_viewport() != null:
		var sz: Vector2 = get_viewport().get_visible_rect().size
		if sz.x > 8.0 and sz.y > 8.0:
			vs = sz
	var top := 84.0
	var bot: float = hud.chrome_top_y() if hud.has_method("chrome_top_y") else 488.0
	if board.has_method("fit_in"):
		board.fit_in(Rect2(8.0, top, vs.x - 16.0, maxf(120.0, bot - top)))


func skill_targets(u: Dictionary, sk_id: String) -> Array:
	return Rules.targets(s, u, sk_id)

func _refresh() -> void:
	_fit_board()
	var h := hero()
	board.move_cells = [] if busy else _next_steps(h)
	board.path_cells = route
	board.target_cells = skill_targets(h, skill) if skill != "" and not h.acted else []
	board.threat_now = Ranges.skill_cells(s, h, skill, h.pos) if skill != "" and not h.acted else []
	board.threat_all = []
	board.green_cells = []
	var itxt := Insp.apply(self)
	hud.set_undo(Rules.can_undo(s, sel_id) and not busy)
	board.picked = picked
	board.sel_id = sel_id
	board.ghost = {}
	board.tile_ghost = []
	board.slide_cells = []
	board.volt_cells = []
	board.volt_ids = []
	board.burn_cells = []
	board.mud_cells = []
	board.wet_cells = []
	board.heat_cells = []
	board.damp_cells = []
	board.steam_cells = []
	hud.detail_btn.text = "详细" if detailed else "精简"
	var left: int = s.units.filter(func(v): return v.team == "player" and v.hp > 0 and not v.acted).size()
	var bnd: Array = preload("res://core/binds.gd").parts(s, db, h)
	var chips: Array = C.cripple_badges(s, h)
	var now: String = load("res://core/sign.gd").triad_text(db, h)
	hud.top.text = "第%d回合 %s%s %s\nHP%d/%d 专%d 温%+d%s%s%s%s" % [s.round, h.name, (" Lv%d" % h.level) if run_mode else "",
		"敌方行动…" if busy else ("待行动%d" % left if run_mode else "你的回合"), h.hp, h.max_hp, h.focus, h.temp, " 持蛋" if h.get("egg") != null else "",
		(" 失能:" + "".join(bnd.map(func(p): return Fmt.PART[p]))) if not bnd.is_empty() else "",
		(" " + "".join(chips)) if not chips.is_empty() else "",
		("\n" + now) if now != "" else ""]
	var tell := C.tell_line(db, h)
	if tell != "":
		hud.top.text += "\n" + tell
	var sks := []
	var Pace = preload("res://core/pace.gd")
	var pr: Dictionary = _pace_run()
	for id in preload("res://core/learn.gd").all_skills(db, h):
		if db.skills[id].kind == "passive":
			continue
		if run_mode and not id in h.skills and not Pace.skill_ok(pr, id, h):
			continue
		var bp: String = preload("res://core/binds.gd").blocked_by(s, db, h, db.skills[id])
		var label: String = db.skills[id].name + (("·" + Fmt.PART[bp] + "失能") if bp != "" else "")
		var ok: bool = Rules.ready(s, h, id) and not h.acted
		if not ok:
			if h.acted:
				label += "·已行动"
			elif int(s.round) < int(h.cd.get(id, 0)):
				label += "·冷却"
			else:
				label += "·无法使用"
		sks.append({"id": id, "name": label, "ok": ok})
	if skill != "" and not sks.any(func(x): return x.id == skill):
		skill = ""
	if picked == null and skill == "" and not route.is_empty():
		_set_ground(route)
	elif picked == null and skill == "" and inspect_tile != null:
		_set_ground([inspect_tile])
	hud.set_skills(sks, skill)
	hud.end_btn.disabled = busy
	hud.banner.text = {"win": "胜利!", "lose": "败北…"}.get(s.over, "")
	if picked != null:
		var pv := Rules.preview(s, _action(""))
		board.slide_cells = Knock.slide_cells_of(pv.ev)
		if db.skills.has(skill) and db.skills[skill].get("element", "") == "lightning":
			var vz: Dictionary = Fx.volt_marks(s, db, h, db.skills[skill], picked)
			board.volt_cells = vz.cells
			board.volt_ids = vz.ids
		var stepped: Array = Board.step_cells(pv.ev)
		if not picked in stepped:
			stepped.append(picked)
		_set_ground(stepped)
		for e in pv.ev:
			if e.t == "knock":
				board.ghost[e.id] = e.to
			elif e.t == "move":
				board.ghost[e.id] = e.path.back()
			elif e.t == "tile":
				board.tile_ghost.append(e.c)
		var t = Board.unit_at(s, picked)
		var aims: bool = not db.skills[skill].get("vital_strike", false) and not db.skills[skill].has("bind")
		var hint := "再点确认" + (",弹出瞄准:裸露/破绽部位进镜" if Aim.should_aim(s, db, h, db.skills[skill], t) else "" if not aims else (",破绽中可选部位" if t != null and C.has(s, t, "exposed") else (",可瞄准裸露部位" if t != null and not C.aim_parts(s, db, t).is_empty() else "")))
		var body: String = Fmt.summary(s, db, pv.ev, detailed)
		if Aim.should_aim(s, db, h, db.skills[skill], t):
			var want: String = Aim.goal(Aim.flags(s, db, t))
			var ex_pv := Rules.preview(s, _aim_action(want))
			body = "普通 %s\n处决(%s) %s" % [body, Aim.execute_label(db.skills[skill], db), Fmt.summary(s, db, ex_pv.ev, detailed)]
		if not board.slide_cells.is_empty():
			body += "\n冰青「滑」:击退会沿这些格多滑,末格是落点。"
		if not board.volt_cells.is_empty() or not board.volt_ids.is_empty():
			body += "\n黄字「电」:连通的水面、避雷针或铁甲会被这一下导电。"
		body += _ground_line()
		if t != null:
			var tw := C.tell_line(db, t)
			if tw != "":
				body = tw + "\n" + body
		hud.info.text = "%s\n预览%s\n%s" % [Desc.skill(skill), hint, body]
		hud.set_tags(Tags.skill_tags(skill))
		var it := Insp.intel(s, db, h, t, true)
		if it != "":
			hud.info.text += "\n" + it
	elif itxt != "":
		var iu = Rules.unit(s, inspect_id) if inspect_id != "" else null
		var looked := C.tell_line(db, iu) if iu != null else ""
		hud.info.text = ((looked + "\n") if looked != "" else "") + (itxt.split("\n")[0] if itxt != "" else itxt) + _ground_line()
		if iu != null:
			var info := preload("res://core/intel.gd").inspect(s, db, h, iu)
			hud.set_tags(Tags.intel_tags(db, iu, info) if not info.is_empty() else Tags.equip_tags(iu.equip[0], iu) if not iu.equip.is_empty() else [])
		else:
			hud.set_tags([])
	elif not busy and s.over == "":
		var head := (triads(h) + "\n") if (not run_mode or Pace.open(pr, "triads")) else ""
		var sig: String = load("res://core/sign.gd").line(db, str(h.get("tpl", "")))
		var cur: String = (now + "\n") if now != "" else ""
		hud.info.text = ((tell + "\n") if tell != "" else "") + (sig + "\n" if sig != "" else "") + cur + head + _help(h)
		if skill != "":
			hud.set_tags(Tags.skill_tags(skill))
		else:
			hud.set_tags([])
	else:
		hud.set_tags([])
	if not route.is_empty() and skill == "":
		hud.info.text = ((tell + "\n") if tell != "" else "") + _route_text(h) + _ground_line()
		hud.set_tags([])
	if hud.has_method("settle_info"):
		hud.settle_info()

func _set_ground(cells: Array) -> void:
	var g: Dictionary = Board.ground_marks(s, db, cells)
	board.burn_cells = g.burn
	board.mud_cells = g.mud
	board.wet_cells = g.wet

func _ground_line() -> String:
	var bits: Array = []
	if not board.burn_cells.is_empty():
		bits.append("橙字「火」:这格已有火焰地板")
	if not board.mud_cells.is_empty():
		bits.append("褐字「泥」:走进去更费步")
	if not board.wet_cells.is_empty():
		bits.append("蓝字「湿」:这格是积水或湿地")
	if bits.is_empty():
		return ""
	return "\n" + "。".join(bits) + "。"

## 物理三维 力量/速度(移动)/技巧,魔法三维 智力/精神/操控。技巧/操控决定瞄准窗口。
func triads(h: Dictionary) -> String:
	var st := func(k): return C.stat(db, h, k, s)
	return "物理 力%d 速%d 技%d | 魔法 智%d 精%d 控%d" % [st.call("power"), st.call("move"), st.call("skill"),
		st.call("intellect"), st.call("spirit"), st.call("control")]

func _mark_hint() -> String:
	if skill == "" or not db.skills.has(skill):
		return ""
	var sk: Dictionary = db.skills[skill]
	var bits: Array = []
	if sk.get("element", "") == "lightning":
		bits.append("「电」=连通水面或铁甲会导电")
	if sk.kind in ["melee", "quake"] or sk.has("push") or sk.has("push_fixed"):
		bits.append("「滑」=冰上击退会多滑")
	if bits.is_empty():
		return ""
	return " " + "；".join(bits) + "。"

func _help(h: Dictionary) -> String:
	if skill != "":
		return "点红框目标预览，再点同一格确认。%s%s\n%s" % ["须指定单位，不能打空地。" if str(db.skills[skill].get("status", "")) != "" else "", _mark_hint(), Desc.skill(skill)]
	if h.acted:
		return "已行动。点其他队友切换,或点「结束回合」。" if run_mode else "已行动。点「结束回合」。"
	var left: int = Rules.move_left(s, h)
	var cap: int = C.stat(db, h, "move", s)
	if left <= 0:
		return "移动已用完。预览技能不消耗剩余移动;确认出手或结束行动才结算。"
	if int(h.get("spent_move", 0)) > 0:
		return "已走%d,剩余%d/%d。可继续移动,或预览技能/攻击范围(预览不扣步);确认出手或结束行动才结算。%s" % [int(h.spent_move), left, cap, Rules.move_hint(s, h)]
	if run_mode and not preload("res://core/pace.gd").open(_pace_run(), "elements"):
		return "逐格点出路线,蓝格=下一步,再点终点确认。用普攻打旁边的敌人。你的装备会挡伤害。剩余移动%d/%d。%s" % [left, cap, Rules.move_hint(s, h)]
	return "逐格点(或拖)出路线,蓝格=下一步,再点终点确认;点走过的格子回退。会显示每格消耗与危险(火/湿/泥)。剩余移动%d/%d。%s" % [left, cap, Rules.move_hint(s, h)]
