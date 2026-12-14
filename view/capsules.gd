## 胶囊词条流:按类配色,点开弹出解释。不改规则。
extends Control

signal tapped(tag: Dictionary)

const Tags = preload("res://view/tags.gd")

var tags: Array = []
var hint := ""
var _btns: Array = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS

func set_tags(list: Array) -> void:
	tags = list
	hint = ""
	_rebuild()

func tap_id(id: String) -> void:
	for t in tags:
		if str(t.id) == id or str(t.cat) == id:
			_on_tap(t)
			return

func _rebuild() -> void:
	for b in _btns:
		if is_instance_valid(b):
			b.queue_free()
	_btns.clear()
	var x := 0.0
	var y := 0.0
	var w: float = maxf(size.x, 200.0)
	var h := 26.0
	var font := ThemeDB.fallback_font
	for t in tags:
		var lab: String = str(t.label)
		var tw: float = font.get_string_size(lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 18.0
		tw = clampf(tw, 44.0, w)
		if x + tw > w and x > 0:
			x = 0.0
			y += h + 4.0
		var b := Button.new()
		b.text = lab
		b.position = Vector2(x, y)
		b.size = Vector2(tw, h)
		b.custom_minimum_size = Vector2(tw, h)
		b.add_theme_font_size_override("font_size", 13)
		var col: Color = Tags.color(str(t.cat))
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.corner_radius_top_left = 13
		sb.corner_radius_top_right = 13
		sb.corner_radius_bottom_left = 13
		sb.corner_radius_bottom_right = 13
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
		var captured: Dictionary = t
		b.pressed.connect(func(): _on_tap(captured))
		add_child(b)
		_btns.append(b)
		x += tw + 6.0
	custom_minimum_size = Vector2(w, y + h + 2.0)
	if size.y < custom_minimum_size.y:
		size.y = custom_minimum_size.y

func _on_tap(t: Dictionary) -> void:
	hint = str(t.get("hint", ""))
	tapped.emit(t)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and not tags.is_empty() and _btns.size() != tags.size():
		_rebuild()
