## 只读节点图浮层(战斗/事件/商店/营地/宝箱/掉落/招募界面的「地图」按钮):
## 复用 map_view 绘制完整路线(当前位置白圈、已走过变暗、下一步可达黄圈),顶部显示队伍摘要。
## 全屏 ColorRect 吞掉所有点击,不会漏到下面的棋盘/按钮;只读,不改任何状态。
extends CanvasLayer

signal closed

const MapView = preload("res://view/map_view.gd")
const Run = preload("res://core/run.gd")
const Sc = preload("res://view/screens.gd")

var shade: ColorRect
var view: Node2D
var header: Label
var close_btn: Button

func _ready() -> void:
	layer = 50
	shade = ColorRect.new()
	shade.color = Color(0.29, 0.29, 0.29, 1.0)
	shade.size = Vector2(480, 800)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	view = MapView.new()
	view.readonly = true
	add_child(view)
	header = Label.new()
	header.position = Vector2(14, 8)
	header.size = Vector2(350, 248)
	header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_theme_font_size_override("font_size", 14)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(header)
	close_btn = Button.new()
	close_btn.text = "关闭"
	close_btn.size = Vector2(96, 56)
	close_btn.add_theme_font_size_override("font_size", 18)
	close_btn.pressed.connect(close)
	add_child(close_btn)
	visible = false
	_layout()

func _layout() -> void:
	var vs := Vector2(480, 800)
	if is_inside_tree():
		var s: Vector2 = get_viewport().get_visible_rect().size
		if s.x > 8.0:
			vs = s
	if shade != null:
		shade.size = vs
	if close_btn != null:
		close_btn.position = Vector2(vs.x - 108, 10)
	if header != null:
		header.size.x = vs.x - 130

func open(run: Dictionary) -> void:
	_layout()
	view.run = run
	view.avail = Run.available(run) if run.phase == "map" else _next(run)
	header.text = "地图(只读)  白圈=当前 黄圈=下一步可去\n" + Sc.status(run, true)
	visible = true

func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()

## 当前节点之后可去的节点(不在地图阶段时 Run.available 可能为空)。
func _next(run: Dictionary) -> Array:
	if int(run.at) < 0:
		return run.map.nodes.filter(func(n): return n.row == 0).map(func(n): return n.id)
	return run.map.nodes[int(run.at)].next.duplicate()
