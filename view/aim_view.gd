## 瞄准浮层 Scheme A:正面剪影 + 护甲轮廓/缝隙 + 攻击虚影 + 靠近要害自动变焦。
## 全屏虚拟摇杆:按下为原点,移动控准星。打开当帧吞确认点击。拖够再松手开火;超时=打空。
extends Control

const Aim = preload("res://core/aim.gd")
const Sil = preload("res://view/silhouette.gd")

signal fired(result)
signal cancelled

const BOX := Rect2(90, 150, 300, 420)
const NAMES := {"core": "心口", "head": "头", "eye": "眼孔", "seam": "甲缝", "outer": "躯干外圈",
	"arm_seam_l": "甲缝", "arm_seam_r": "甲缝", "leg_seam_l": "甲缝", "leg_seam_r": "甲缝",
	"arm": "手", "leg": "脚", "glance": "擦过(没露出来)", "miss": "打空"}
const BTN_FIRE := Rect2(240, 96, 108, 44)
const BTN_CANCEL := Rect2(360, 96, 108, 44)
const STEER_PX := 16.0
const STEER_HOLD := 0.08
const GHOST_FILL := Color(1.0, 0.88, 0.22, 0.36)
const GHOST_LINE := Color(1.0, 0.95, 0.42, 0.95)

var db: Dictionary
var pr: Dictionary
var fl: Dictionary
var style := "thrust"
var shape := "thrust"
var phase := 0.0
var t := 0.0
var point := Vector2(0.5, 0.36)
var title := ""
var legend: Array = []
var done := false
var paused := false
var parallel := 1
var gap := 0.14
var shot_seed := 1
var exec := {}
var stick_on := false
var stick_origin := Vector2.ZERO
var stick_base := Vector2.ZERO
var finger := Vector2.ZERO
var stick_moved := false
var stick_press_t := 0.0
var ignore_until_up := false
var skip_hitch := false
var note := ""

func open(p_db: Dictionary, p_pr: Dictionary, p_fl: Dictionary, p_title: String, p_legend: Array, rng_seed: int, p_style: String = "", p_parallel: int = 1, p_gap: float = 0.14, p_shape: String = "", p_exec: Dictionary = {}) -> void:
	db = p_db
	pr = p_pr
	fl = p_fl
	style = p_style
	parallel = maxi(p_parallel, 1)
	gap = p_gap
	exec = p_exec
	shape = Aim.resolve_shape(style, parallel, p_shape)
	shot_seed = rng_seed if rng_seed != 0 else 1
	title = p_title
	legend = p_legend
	note = ""
	var rng := RandomNumberGenerator.new()
	rng.seed = shot_seed
	phase = rng.randf() * TAU
	t = 0.0
	point = Aim.start(db)
	done = false
	paused = false
	stick_on = false
	stick_moved = false
	stick_press_t = 0.0
	ignore_until_up = true
	skip_hitch = true
	position = Vector2.ZERO
	size = Vector2(480, 800)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = true
	queue_redraw()

func crosshair() -> Vector2:
	return Aim.pos(db, t, pr, point, phase)

func zone() -> String:
	var zs: Array = zones()
	return str(zs[0]) if not zs.is_empty() else "miss"

func zones() -> Array:
	return Aim.cover_zones(db, crosshair(), pr, fl, shape, shot_seed, gap, style, exec)

func zoom() -> Dictionary:
	return Aim.zoom_at(db, pr, crosshair(), fl, style)

func fire(forced: String = "") -> void:
	if done:
		return
	done = true
	stick_on = false
	ignore_until_up = false
	visible = false
	if forced != "":
		fired.emit(forced)
		return
	var zs: Array = zones()
	fired.emit(zs[0] if zs.size() <= 1 else zs)

func cancel() -> void:
	done = true
	stick_on = false
	ignore_until_up = false
	visible = false
	cancelled.emit()

func _process(delta: float) -> void:
	if not visible or done or paused:
		return
	if skip_hitch:
		skip_hitch = false
		if delta > 0.2 and delta < float(pr.time):
			delta = 0.016
	t += delta
	if t >= float(pr.time):
		t = float(pr.time)
		fire("miss")
		return
	queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if done:
		accept_event()
		return
	var down := _event_down(e)
	var up := _event_up(e)
	if ignore_until_up:
		if up:
			ignore_until_up = false
			stick_on = false
		accept_event()
		return
	if down:
		_press(e.position)
	elif up:
		_release()
	elif (e is InputEventMouseMotion or e is InputEventScreenDrag) and stick_on:
		_steer(e.position)
	accept_event()

func _event_down(e: InputEvent) -> bool:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		return e.pressed
	return e is InputEventScreenTouch and e.pressed

func _event_up(e: InputEvent) -> bool:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		return not e.pressed
	return e is InputEventScreenTouch and not e.pressed

func _press(p: Vector2) -> void:
	if BTN_CANCEL.has_point(p):
		cancel()
		return
	if BTN_FIRE.has_point(p):
		fire()
		return
	stick_on = true
	stick_moved = false
	stick_press_t = t
	stick_origin = p
	stick_base = point
	finger = p
	queue_redraw()

func _steer(p: Vector2) -> void:
	if not stick_on:
		return
	finger = p
	if finger.distance_to(stick_origin) >= STEER_PX:
		stick_moved = true
	var gain: float = float(pr.get("ease", 1.0))
	point = (stick_base + (p - stick_origin) / BOX.size * gain).clamp(Vector2(-0.1, -0.1), Vector2(1.1, 1.1))
	queue_redraw()

func _release() -> void:
	if not stick_on:
		return
	var held: float = t - stick_press_t
	var go: bool = stick_moved and held >= STEER_HOLD
	stick_on = false
	if go:
		fire()
	else:
		queue_redraw()

func _to_px(v: Vector2) -> Vector2:
	var z: Dictionary = zoom()
	var mapped: Vector2 = z.focus + (v - z.focus) * float(z.scale)
	return BOX.position + mapped * BOX.size

func _rect_px(r: Rect2) -> Rect2:
	var a := _to_px(r.position)
	var b := _to_px(r.end)
	return Rect2(a, b - a)

func _draw() -> void:
	if db.is_empty():
		return
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(0, 0, 480, 800), Color(0.04, 0.04, 0.05, 0.94))
	draw_string(font, Vector2(16, 40), title, HORIZONTAL_ALIGNMENT_LEFT, 450, 17)
	var sn: String = Aim.STYLE_CN.get(shape, Aim.STYLE_CN.get(style, style))
	draw_string(font, Vector2(16, 64), "按住拖动摇杆(轻点不关);松手按虚影覆盖开火。超时=打空。形状:%s" % sn, HORIZONTAL_ALIGNMENT_LEFT, 450, 12, Color(0.8, 0.8, 0.8))
	if note != "":
		draw_string(font, Vector2(16, 102), note, HORIZONTAL_ALIGNMENT_LEFT, 450, 13, Color(0.95, 0.82, 0.55))
	var left := 1.0 - t / float(pr.time)
	draw_rect(Rect2(16, 78, 448, 10), Color(0.25, 0.25, 0.25))
	draw_rect(Rect2(16, 78, 448 * left, 10), Color(0.95, 0.75, 0.2) if left > 0.3 else Color(0.95, 0.3, 0.2))
	draw_string(font, Vector2(16, 120), "%.1fs" % (float(pr.time) - t), HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
	draw_rect(BTN_FIRE, Color(0.28, 0.42, 0.28))
	draw_string(font, Vector2(268, 125), "出手", HORIZONTAL_ALIGNMENT_LEFT, -1, 17)
	draw_rect(BTN_CANCEL, Color(0.3, 0.3, 0.35))
	draw_string(font, Vector2(390, 125), "取消", HORIZONTAL_ALIGNMENT_LEFT, -1, 17)
	draw_rect(BOX, Color(0.12, 0.12, 0.14))
	RenderingServer.canvas_item_set_clip(get_canvas_item(), false)
	_draw_scope()
	draw_rect(BOX, Color(0.75, 0.75, 0.78, 0.85), false, 2.0)
	var z_now := zone()
	var hc := Color(1, 0.3, 0.3) if z_now in ["core", "head", "eye", "seam"] else (Color(0.95, 0.55, 0.2) if z_now in ["miss", "glance"] else Color(1, 1, 1))
	var bits: PackedStringArray = PackedStringArray()
	for z in zones():
		bits.append(str(NAMES.get(z, z)))
	var label: String = ("虚影:" + " / ".join(bits)) if bits.size() > 1 else "虚影:" + str(NAMES.get(z_now, z_now))
	var zm: Dictionary = zoom()
	if float(zm.amount) > 0.05:
		label += "  变焦×%.2f" % float(zm.scale)
	draw_string(font, Vector2(BOX.position.x, BOX.end.y + 24), label, HORIZONTAL_ALIGNMENT_LEFT, 300, 16, hc)
	var y := BOX.end.y + 48
	for row in legend:
		draw_string(font, Vector2(16, y), "%s:%s" % [NAMES.get(row[0], row[0]), row[1]], HORIZONTAL_ALIGNMENT_LEFT, 450, 13, Color(0.85, 0.85, 0.85))
		y += 19

func _draw_scope() -> void:
	Sil.draw_figure(self, db, fl, BOX, ThemeDB.fallback_font, zoom(), style)
	Sil.draw_shells(self, db, fl, BOX, ThemeDB.fallback_font, zoom(), style)
	_draw_ghost()
	var c := _to_px(crosshair())
	var z_now := zone()
	var hc := Color(1, 0.28, 0.28) if z_now in ["core", "head", "eye", "seam"] else (Color(0.95, 0.55, 0.2) if z_now in ["miss", "glance"] else Color(1, 1, 1))
	draw_arc(c, 11, 0, TAU, 24, hc, 2.0)
	draw_line(c + Vector2(-16, 0), c + Vector2(-5, 0), hc, 2.0)
	draw_line(c + Vector2(5, 0), c + Vector2(16, 0), hc, 2.0)
	draw_line(c + Vector2(0, -16), c + Vector2(0, -5), hc, 2.0)
	draw_line(c + Vector2(0, 5), c + Vector2(0, 16), hc, 2.0)
	if stick_on:
		draw_circle(stick_origin, 18, Color(0.4, 0.8, 1.0, 0.22))
		draw_arc(stick_origin, 18, 0, TAU, 28, Color(0.4, 0.8, 1.0, 0.95), 2.0)
		draw_line(stick_origin, finger, Color(0.4, 0.8, 1.0, 0.75), 2.0)
		draw_circle(finger, 11, Color(0.45, 0.85, 1.0, 0.95))

func _draw_ghost() -> void:
	for prim in Aim.ghost_prims(db, crosshair(), shape, shot_seed, gap, exec):
		match str(prim.get("kind", "")):
			"line":
				var a := _to_px(prim.a)
				var b := _to_px(prim.b)
				var w: float = maxf(float(prim.w) * BOX.size.x * float(zoom().scale), 4.0)
				draw_line(a, b, GHOST_FILL, w)
				draw_line(a, b, GHOST_LINE, maxf(w * 0.28, 2.0))
			"circle":
				var c := _to_px(prim.c)
				var r: float = maxf(float(prim.r) * BOX.size.x * float(zoom().scale), 5.0)
				draw_circle(c, r, GHOST_FILL)
				draw_arc(c, r, 0, TAU, 28, GHOST_LINE, 2.0)
			"rect":
				var rr := _rect_px(prim.rect)
				draw_rect(rr, GHOST_FILL)
				draw_rect(rr, GHOST_LINE, false, 2.0)
