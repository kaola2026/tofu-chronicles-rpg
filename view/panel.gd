## 通用全屏面板(一局模式的非战斗界面):标题 + 正文 + 可滚动一列大按钮。只发信号。
extends CanvasLayer

signal chosen(key: String)

var bg: ColorRect
var title: Label
var body: Label
var scroll: ScrollContainer
var box: VBoxContainer
var map_btn: Button
var char_btn: Button
var equip_btn: Button
var relic_btn: Button
var bag_btn: Button  # 兼容旧引用=equip_btn
var more: Label
var _hint_on := false
var _scroll_hooked := false
var ignore_until_up := false

func _ready() -> void:
	bg = ColorRect.new()
	bg.color = Color("#1d2330")
	bg.size = Vector2(480, 800)
	add_child(bg)
	title = _label(Rect2(16, 20, 280, 44), 26)
	body = _label(Rect2(16, 70, 448, 230), 16)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scroll = ScrollContainer.new()
	scroll.position = Vector2(24, 300)
	scroll.size = Vector2(432, 480)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	box = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.custom_minimum_size = Vector2(432, 0)
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	_hook_scroll()
	more = Label.new()
	more.name = "ScrollHint"
	more.text = "↓ 下滑还有"
	more.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	more.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	more.add_theme_font_size_override("font_size", 13)
	more.mouse_filter = Control.MOUSE_FILTER_IGNORE
	more.visible = false
	add_child(more)
	char_btn = _top_btn("角色", func(): chosen.emit("char"))
	equip_btn = _top_btn("装备", func(): chosen.emit("equip"))
	relic_btn = _top_btn("遗物", func(): chosen.emit("relic"))
	map_btn = _top_btn("地图", func(): chosen.emit("map"))
	bag_btn = equip_btn  # 兼容旧截图/引用
	layout_chrome()

func _top_btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.size = Vector2(68, 48)
	b.add_theme_font_size_override("font_size", 15)
	b.pressed.connect(cb)
	add_child(b)
	return b

func _view_size() -> Vector2:
	if is_inside_tree() and get_viewport() != null:
		var s: Vector2 = get_viewport().get_visible_rect().size
		if s.x > 8.0 and s.y > 8.0:
			return s
	return Vector2(480, 800)

func layout_chrome() -> void:
	var vs: Vector2 = _view_size()
	if bg != null:
		bg.size = vs
	# 右上:角色 装备 遗物 地图(自右向左排)
	var tops := [map_btn, relic_btn, equip_btn, char_btn]
	var x := vs.x - 14.0
	for b in tops:
		if b == null:
			continue
		x -= b.size.x
		b.position = Vector2(x, 14)
		x -= 4.0
	if title != null:
		title.size.x = maxf(120.0, x - 16.0)
	if body != null:
		body.size.x = vs.x - 32
	if scroll != null:
		scroll.size.x = vs.x - 48
		if box != null:
			box.custom_minimum_size.x = vs.x - 48

## opts: [{key, text, off}];top = 按钮区起始 y。
func show_screen(t: String, text: String, opts: Array, top := 300.0, map := false, bag := false) -> void:
	visible = true
	_hook_scroll()
	layout_chrome()
	# 非战斗屏常驻角色/装备/遗物(只读),不再跟 Pace.bag 藏起
	for b in [char_btn, equip_btn, relic_btn, map_btn]:
		if b != null:
			b.visible = map
	title.text = t
	body.text = text
	var start_list := false
	for o in opts:
		if str(o.get("kind", "")) == "radar":
			start_list = true
			break
	var slot := top - 80.0
	body.size.y = slot
	## 字比槽高时控件会被最小高度撑开,却仍按调用方的 top 排货架,字就压进行里。开局列表的 top 是量过的,不动。
	if not start_list:
		var need: float = body.get_combined_minimum_size().y
		if need > slot + 0.5:
			body.size.y = need
			top = body.position.y + need + 10.0
	scroll.position.y = top
	var vs: Vector2 = _view_size()
	scroll.size.y = maxf(120.0, vs.y - top - 16.0)
	box.add_theme_constant_override("separation", 4 if start_list else 8)
	if start_list:
		scroll.scroll_vertical = 0
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	for o in opts:
		if str(o.get("kind", "")) == "radar":
			box.add_child(_radar(o, vs.x))
			continue
		if str(o.get("kind", "")) == "card":
			var card = preload("res://view/card.gd").new()
			o.w = maxf(vs.x - 72.0, 280.0)
			card.setup(o)
			card.chosen.connect(func(k): chosen.emit(k))
			box.add_child(card)
			continue
		if str(o.get("kind", "")) == "heads":
			box.add_child(_two_labels(str(o.get("left", "")), str(o.get("right", "")), vs.x))
			continue
		if str(o.get("kind", "")) == "attrrow":
			box.add_child(_attr_row(o.get("items", []), vs.x))
			continue
		if str(o.get("kind", "")) == "cols":
			box.add_child(_two_cards(o.get("left", {}), o.get("right", {}), vs.x))
			continue
		if str(o.get("kind", "")) == "tree":
			box.add_child(_tree(o.get("branches", []), vs.x))
			continue
		if str(o.get("kind", "")) == "forgetfold":
			box.add_child(_forget_fold(o, vs.x))
			continue
		var b := Button.new()
		b.text = o.text
		b.disabled = o.get("off", false)
		b.custom_minimum_size = Vector2(maxf(vs.x - 72.0, 280.0), o.get("h", 58))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 17)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.pressed.connect(func(): chosen.emit(o.key))
		box.add_child(b)
	_apply_list_fit(top, start_list)
	arm_guard()

## 开局列表比视口高时,底部留一行「下滑还有」,不盖住职业按钮。
func _apply_list_fit(top: float, start_list: bool) -> void:
	var vs := _view_size()
	var margin := 16.0
	_hint_on = false
	if start_list:
		var full: float = maxf(120.0, vs.y - top - 16.0)
		if box.get_combined_minimum_size().y > full + 1.0:
			_hint_on = true
			margin = 22.0
	scroll.size.y = maxf(120.0, vs.y - top - margin)
	_sync_scroll_hint()

func _hook_scroll() -> void:
	if _scroll_hooked or scroll == null:
		return
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	if bar == null:
		return
	bar.value_changed.connect(_on_scroll_value)
	_scroll_hooked = true

func _on_scroll_value(_v: float) -> void:
	_sync_scroll_hint()

func _sync_scroll_hint() -> void:
	if more == null or scroll == null:
		return
	if not _hint_on:
		more.visible = false
		return
	var hidden: float = box.get_combined_minimum_size().y - float(scroll.scroll_vertical) - scroll.size.y
	more.visible = hidden > 8.0
	if more.visible:
		more.position = Vector2(scroll.position.x, scroll.position.y + scroll.size.y)
		more.size = Vector2(scroll.size.x, 22.0)

## 选中职业的三维条 + 招牌。名字固定,测试按节点找。
func _radar(o: Dictionary, vs_x: float) -> VBoxContainer:
	var box_col := VBoxContainer.new()
	box_col.name = "StartRadar"
	box_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box_col.custom_minimum_size = Vector2(maxf(vs_x - 72.0, 280.0), 0)
	box_col.add_theme_constant_override("separation", 4)
	var passive := Label.new()
	passive.name = "PassiveLabel"
	passive.text = "招牌 %s:%s" % [str(o.get("passive", "")), str(o.get("effect", ""))]
	passive.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	passive.custom_minimum_size = Vector2(maxf(vs_x - 72.0, 280.0), 0)
	passive.add_theme_font_size_override("font_size", 15)
	box_col.add_child(passive)
	var bars := VBoxContainer.new()
	bars.name = "TriadBars"
	bars.add_theme_constant_override("separation", 3)
	var mx := maxi(int(o.get("max", 6)), 1)
	var track_w := 168.0
	for b in o.get("bars", []):
		var row := HBoxContainer.new()
		row.name = "bar_%s" % str(b.get("key", ""))
		row.add_theme_constant_override("separation", 8)
		var lab := Label.new()
		lab.name = "BarLabel"
		lab.text = "%s %d" % [str(b.get("cn", "")), int(b.get("n", 0))]
		lab.custom_minimum_size = Vector2(72, 18)
		lab.add_theme_font_size_override("font_size", 15)
		row.add_child(lab)
		var track := Control.new()
		track.custom_minimum_size = Vector2(track_w, 16)
		var track_bg := ColorRect.new()
		track_bg.color = Color(0.16, 0.18, 0.24)
		track_bg.position = Vector2(0, 2)
		track_bg.size = Vector2(track_w, 12)
		track.add_child(track_bg)
		var n := int(b.get("n", 0))
		var fill := ColorRect.new()
		fill.name = "BarFill"
		fill.color = Color(0.42, 0.74, 0.55)
		fill.position = Vector2(0, 2)
		fill.size = Vector2(track_w * float(clampi(n, 0, mx)) / float(mx), 12)
		track.add_child(fill)
		row.add_child(track)
		bars.add_child(row)
	box_col.add_child(bars)
	return box_col

func _half(vs_x: float) -> float:
	return maxf((vs_x - 88.0) / 2.0, 120.0)

func _two_labels(l: String, r: String, vs_x: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	for text in [l, r]:
		var lab := Label.new()
		lab.text = text
		lab.custom_minimum_size = Vector2(_half(vs_x), 28)
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lab.add_theme_font_size_override("font_size", 16)
		row.add_child(lab)
	return row

func _attr_row(items: Array, vs_x: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	var w := maxf((vs_x - 72.0 - 16.0) / maxi(items.size(), 1), 88.0)
	for it in items:
		var b := Button.new()
		b.text = str(it.get("text", ""))
		b.disabled = bool(it.get("off", false))
		b.custom_minimum_size = Vector2(w, 48)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 16)
		var key := str(it.get("key", ""))
		b.pressed.connect(chosen.emit.bind(key))
		row.add_child(b)
	return row

## 满额遗忘卡默认收起。展开只在树下面加一列,不把树顶出屏幕。点选仍发 forget: 键。
func _forget_fold(o: Dictionary, vs_x: float) -> VBoxContainer:
	var items: Array = o.get("items", [])
	var box_col := VBoxContainer.new()
	box_col.name = "forget_fold"
	box_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box_col.add_theme_constant_override("separation", 8)
	var w := maxf(vs_x - 72.0, 280.0)
	var list := VBoxContainer.new()
	list.name = "forget_list"
	list.visible = bool(o.get("open", false))
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	for it in items:
		var spec: Dictionary = (it as Dictionary).duplicate()
		spec["w"] = w
		var card = preload("res://view/card.gd").new()
		card.setup(spec)
		card.chosen.connect(func(k): chosen.emit(k))
		list.add_child(card)
	var toggle := Button.new()
	toggle.name = "forget_toggle"
	toggle.custom_minimum_size = Vector2(w, 48)
	toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toggle.add_theme_font_size_override("font_size", 16)
	var picked := str(o.get("picked", ""))
	_forget_caption(toggle, list.visible, picked, items.size())
	toggle.pressed.connect(_toggle_forget.bind(toggle, list, picked, items.size()))
	box_col.add_child(toggle)
	box_col.add_child(list)
	return box_col

func _toggle_forget(toggle: Button, list: VBoxContainer, picked: String, n: int) -> void:
	list.visible = not list.visible
	_forget_caption(toggle, list.visible, picked, n)

func _forget_caption(toggle: Button, open: bool, picked: String, n: int) -> void:
	var verb := "收起遗忘" if open else "展开遗忘"
	if picked != "":
		toggle.text = "%s（将遗忘 %s，%d）" % [verb, picked, n]
	else:
		toggle.text = "%s（%d）" % [verb, n]

func _tree(branches: Array, vs_x: float) -> VBoxContainer:
	var box_col := VBoxContainer.new()
	box_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box_col.add_theme_constant_override("separation", 4)
	var inner := maxf(vs_x - 72.0, 280.0)
	for b in branches:
		var head := Label.new()
		head.text = str(b.get("name", ""))
		head.add_theme_font_size_override("font_size", 16)
		box_col.add_child(head)
		for n in b.get("nodes", []):
			box_col.add_child(_tree_node(n, inner))
	return box_col

func _tree_node(n: Dictionary, inner: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.custom_minimum_size = Vector2(inner, 44)
	row.add_theme_constant_override("separation", 8)
	var depth := int(n.get("depth", 0))
	var gutter := VBoxContainer.new()
	gutter.custom_minimum_size = Vector2(16 + depth * 14, 36)
	gutter.alignment = BoxContainer.ALIGNMENT_CENTER
	if depth > 0:
		var line := ColorRect.new()
		line.name = "link"
		line.color = Color(0.62, 0.7, 0.82)
		line.custom_minimum_size = Vector2(2, 14)
		gutter.add_child(line)
	var dot := ColorRect.new()
	dot.custom_minimum_size = Vector2(8, 8)
	dot.color = Color(0.45, 0.62, 0.45) if not bool(n.get("off", false)) else Color(0.38, 0.38, 0.42)
	gutter.add_child(dot)
	row.add_child(gutter)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	var lab := Label.new()
	lab.name = "node_name"
	lab.text = str(n.get("name", ""))
	lab.clip_text = false
	lab.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	lab.add_theme_font_size_override("font_size", 16)
	var tw := ThemeDB.fallback_font.get_string_size(lab.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	lab.custom_minimum_size = Vector2(tw, 22)
	text.add_child(lab)
	var req := Label.new()
	req.text = str(n.get("req", ""))
	req.add_theme_font_size_override("font_size", 12)
	req.modulate = Color(0.75, 0.75, 0.8)
	req.clip_text = false
	text.add_child(req)
	row.add_child(text)
	var detail_key := str(n.get("detail", ""))
	if detail_key != "":
		var detail := Button.new()
		detail.text = "详情"
		detail.custom_minimum_size = Vector2(56, 36)
		detail.add_theme_font_size_override("font_size", 14)
		detail.pressed.connect(chosen.emit.bind(detail_key))
		row.add_child(detail)
	var go := Button.new()
	go.text = str(n.get("action", ""))
	go.disabled = bool(n.get("off", false))
	go.custom_minimum_size = Vector2(64, 36)
	go.add_theme_font_size_override("font_size", 14)
	var key := str(n.get("key", ""))
	go.pressed.connect(chosen.emit.bind(key))
	row.add_child(go)
	return row

func _two_cards(left: Dictionary, right: Dictionary, vs_x: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	var half := _half(vs_x)
	for cell in [left, right]:
		if cell.is_empty():
			var sp := Control.new()
			sp.custom_minimum_size = Vector2(half, 8)
			sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(sp)
			continue
		cell.w = half
		var card = preload("res://view/card.gd").new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.setup(cell)
		card.chosen.connect(func(k): chosen.emit(k))
		row.add_child(card)
	return row

## 进入新界面时若手指还按着,吞掉这一下松手,避免自动点到第一个选项(营地休息/商店第一件等)。
func arm_guard() -> void:
	ignore_until_up = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	apply_guard()

func apply_guard() -> void:
	var block: bool = ignore_until_up
	var fil: Control.MouseFilter = Control.MOUSE_FILTER_IGNORE if block else Control.MOUSE_FILTER_STOP
	for c in box.get_children():
		if c is BaseButton:
			c.mouse_filter = fil
		for n in c.find_children("*", "BaseButton", true, false):
			n.mouse_filter = fil
	for b in [char_btn, equip_btn, relic_btn, map_btn]:
		if b != null:
			b.mouse_filter = fil

func _input(e: InputEvent) -> void:
	if not visible or not ignore_until_up:
		return
	var up := false
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
		up = true
	elif e is InputEventScreenTouch and not e.pressed:
		up = true
	if get_viewport() != null:
		get_viewport().set_input_as_handled()
	if up:
		ignore_until_up = false
		apply_guard()

func _label(r: Rect2, size: int) -> Label:
	var l := Label.new()
	l.position = r.position
	l.size = r.size
	l.add_theme_font_size_override("font_size", size)
	add_child(l)
	return l
