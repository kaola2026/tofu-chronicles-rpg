## 杀戮尖塔式节点图:自下而上,底部起点、顶部 Boss。可前往的节点黄圈闪烁;点节点发 node_pressed。
## 选节点在松手确认,避免按下进入新界面后同一下点击漏到新按钮。
extends Node2D

signal node_pressed(id: int)

const Run = preload("res://core/run.gd")
const ICON := {"battle": ["战", "#7a8794"], "elite": ["精", "#c0504d"], "shop": ["店", "#d9a441"], "chest": ["宝", "#b58a3a"],
	"event": ["?", "#6c7ae0"], "camp": ["营", "#4caf6d"], "boss": ["王", "#8e3b8e"], "unknown": ["迷", "#5a5a62"]}
const R := 25.0
const TOP_SAFE := 268.0
const BOT_SAFE := 120.0
const SIDE := 52.0

var run: Dictionary
var avail := []
var font: Font
var t := 0.0
var readonly := false   # 只读浮层:不响应点击
var size_override := Vector2.ZERO
var press_id := -1

func _ready() -> void:
	font = ThemeDB.fallback_font

func view_size() -> Vector2:
	if size_override.x > 8.0 and size_override.y > 8.0:
		return size_override
	if is_inside_tree():
		var s: Vector2 = get_viewport().get_visible_rect().size
		if s.x > 8.0 and s.y > 8.0:
			return s
	return Vector2(480, 800)

func pos_of(n: Dictionary) -> Vector2:
	var vs: Vector2 = view_size()
	var rows: int = run.map.rows
	var cols: int = run.map.cols
	var top: float = TOP_SAFE
	var bot: float = vs.y - BOT_SAFE
	var span: float = maxf(bot - top, 80.0)
	var x: float = vs.x * 0.5 if n.type == "boss" else SIDE + n.col * ((vs.x - SIDE * 2.0) / maxf(cols - 1, 1))
	var y: float = bot - n.row * (span / maxf(rows, 1))
	return Vector2(x + (0.0 if n.type == "boss" else float((n.id * 37) % 21 - 10)), y)

func node_radius(n: Dictionary) -> float:
	return R * (1.3 if n.type == "boss" else 1.0)

func overlaps_rect(n: Dictionary, r: Rect2) -> bool:
	var p: Vector2 = pos_of(n)
	var rad: float = node_radius(n) + 6.0
	var closest := Vector2(clampf(p.x, r.position.x, r.position.x + r.size.x), clampf(p.y, r.position.y, r.position.y + r.size.y))
	return p.distance_to(closest) < rad

func _process(dt: float) -> void:
	t += dt
	queue_redraw()

func _draw() -> void:
	if run.is_empty():
		return
	for n in run.map.nodes:
		for x in n.next:
			var on: bool = n.id == int(run.at) and x in avail
			var bait: bool = int(n.get("bait_to", -1)) == int(x)
			var col := Color(1, 0.45, 0.15, 0.95) if bait else (Color(1, 0.9, 0.4, 0.9) if on else Color(1, 1, 1, 0.25))
			draw_line(pos_of(n), pos_of(run.map.nodes[x]), col, 4 if on or bait else 2)
			if bait:
				var mid: Vector2 = (pos_of(n) + pos_of(run.map.nodes[x])) * 0.5
				var lab := "火" if str(n.get("bait_kind", "")) == "fire" else "洼"
				draw_string(font, mid + Vector2(-12, 6), lab, HORIZONTAL_ALIGNMENT_CENTER, 24, 16, Color(1, 0.9, 0.45))
	for n in run.map.nodes:
		var p := pos_of(n)
		var ic: Array = _icon(n)
		var rad := node_radius(n)
		var ink := Color(ic[1])
		if n.id in run.visited and n.id != int(run.at):
			ink = ink.darkened(0.6)
		draw_circle(p, rad, ink)
		if n.id == int(run.at):
			draw_arc(p, rad + 4, 0, TAU, 32, Color.WHITE, 3)
		if n.id in avail:
			draw_arc(p, rad + 5 + sin(t * 6) * 2, 0, TAU, 32, Color.YELLOW, 3)
		draw_string(font, p + Vector2(-rad, 7), ic[0], HORIZONTAL_ALIGNMENT_CENTER, rad * 2, 20, Color.WHITE)
		var mark := Run.shop_mark(run, n)
		if mark != "":
			draw_string(font, p + Vector2(-rad, rad - 4), mark, HORIZONTAL_ALIGNMENT_CENTER, rad * 2, 12, Color(1, 0.95, 0.75))

func _icon(n: Dictionary) -> Array:
	return ICON.get(Run.face_type(run, n), ICON.unknown)

func _hit(p: Vector2) -> int:
	for id in avail:
		if pos_of(run.map.nodes[id]).distance_to(p) < R + 10:
			return id
	return -1

func _unhandled_input(e: InputEvent) -> void:
	if readonly or not visible or not (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT):
		return
	var hit: int = _hit(e.position)
	if e.pressed:
		press_id = hit
		return
	if press_id >= 0 and press_id == hit:
		node_pressed.emit(press_id)
	press_id = -1
