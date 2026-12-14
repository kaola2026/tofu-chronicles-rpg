extends CanvasLayer

signal chosen(key: String)

var canvas: Control
var title: Label
var body: Label
var scroll: ScrollContainer
var box: VBoxContainer
var buttons := {}

func _ready() -> void:
	layer = 30
	canvas = Control.new()
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(canvas)
	var bg := ColorRect.new()
	bg.color = Color("#18232d")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	canvas.add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	margin.add_child(layout)
	title = Label.new()
	title.add_theme_font_size_override("font_size", 25)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(title)
	body = Label.new()
	body.add_theme_font_size_override("font_size", 16)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(body)
	scroll = preload("res://rpg/drag_scroll.gd").new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	layout.add_child(scroll)
	box = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	scroll.add_child(box)

func show_screen(heading: String, text: String, opts: Array) -> void:
	visible = true
	title.text = heading
	body.text = text
	buttons.clear()
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	for opt in opts:
		if opt.get("info", false):
			var label := Label.new()
			label.text = opt.text
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.add_theme_font_size_override("font_size", 16)
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box.add_child(label)
			continue
		var button := Button.new()
		button.text = opt.text
		button.mouse_filter = Control.MOUSE_FILTER_PASS
		button.custom_minimum_size.y = 64
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_font_size_override("font_size", 18)
		button.disabled = opt.get("off", false)
		button.pressed.connect(func(): chosen.emit(opt.key))
		buttons[opt.key] = button
		box.add_child(button)
	scroll.scroll_vertical = 0
