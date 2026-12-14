## 学技能/看装备卡片:标题 + 胶囊 + 普通|处决两列。竖屏 480 宽可读。
extends PanelContainer

signal chosen(key: String)
signal tag_tapped(tag: Dictionary)

const Capsules = preload("res://view/capsules.gd")
const Tags = preload("res://view/tags.gd")

var key := ""
var title_s := ""
var off := false

func setup(o: Dictionary) -> void:
	key = str(o.get("key", ""))
	title_s = str(o.get("title", o.get("text", "")))
	off = bool(o.get("off", false))
	custom_minimum_size = Vector2(o.get("w", 408), o.get("h", 128))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.18, 0.24, 1) if not off else Color(0.12, 0.12, 0.14, 1)
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_bottom_right = 10
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.35, 0.38, 0.46)
	add_theme_stylebox_override("panel", sb)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 4)
	add_child(root)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	root.add_child(head)
	var lab := Label.new()
	lab.text = title_s
	lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lab.add_theme_font_size_override("font_size", 16)
	lab.autowrap_mode = TextServer.AUTOWRAP_OFF
	lab.clip_text = true
	head.add_child(lab)
	var detail_key := str(o.get("detail", ""))
	if detail_key != "":
		var detail := Button.new()
		detail.text = "详情"
		detail.disabled = false
		detail.custom_minimum_size = Vector2(64, 32)
		detail.add_theme_font_size_override("font_size", 15)
		detail.pressed.connect(func(): chosen.emit(detail_key))
		head.add_child(detail)
	var act: String = str(o.get("action", "选择"))
	if key != "" and not key.begins_with("locked:") and act != "":
		var go := Button.new()
		go.text = act
		go.disabled = off
		go.custom_minimum_size = Vector2(72, 32)
		go.add_theme_font_size_override("font_size", 15)
		go.pressed.connect(func(): chosen.emit(key))
		head.add_child(go)
	var exec: Array = o.get("execute", [])
	var nrm: Array = o.get("normal", o.get("tags", []))
	if bool(o.get("plain", false)):
		pass
	elif exec.is_empty():
		var row := Capsules.new()
		row.custom_minimum_size = Vector2(380, 30)
		root.add_child(row)
		row.set_tags(nrm)
		row.tapped.connect(func(t): tag_tapped.emit(t))
	else:
		var cols := HBoxContainer.new()
		cols.add_theme_constant_override("separation", 8)
		root.add_child(cols)
		cols.add_child(_col("普通", nrm))
		cols.add_child(_col("处决", exec))
	var hint := Label.new()
	hint.name = "hint"
	hint.add_theme_font_size_override("font_size", 12)
	hint.modulate = Color(0.85, 0.82, 0.7)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.visible = false
	root.add_child(hint)

func _col(title: String, list: Array) -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.custom_minimum_size = Vector2(180, 56)
	var cap := Label.new()
	cap.text = title
	cap.add_theme_font_size_override("font_size", 12)
	cap.modulate = Color(0.75, 0.75, 0.8)
	box.add_child(cap)
	var row := Capsules.new()
	row.custom_minimum_size = Vector2(180, 52)
	box.add_child(row)
	row.set_tags(list)
	row.tapped.connect(_on_tag)
	return box

func _on_tag(t: Dictionary) -> void:
	var h: Label = get_node_or_null("hint")
	if h == null:
		for c in get_children():
			if c is VBoxContainer:
				h = c.get_node_or_null("hint")
	if h != null:
		h.text = str(t.get("hint", ""))
		h.visible = h.text != ""
	tag_tapped.emit(t)
