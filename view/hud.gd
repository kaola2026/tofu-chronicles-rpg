## HUD:构建按钮/文字(大按钮,适配触屏竖屏),只发信号,不碰规则。
## 底栏与棋盘分区:info 在 ScrollContainer 里可拖滑;不透明底带挡住棋盘下沿。
extends CanvasLayer

signal skill_pressed(id: String)
signal end_pressed
signal restart_pressed
signal detail_toggled
signal part_pressed(part: String)
signal undo_pressed
signal enemy_skill_pressed(id: String)
signal menu_pressed(key: String)
signal map_pressed
signal bag_pressed
signal equip_pressed

const INFO_H := 72.0
const TAG_H := 36.0
const SKILL_H := 88.0
const END_H := 58.0
const BOTTOM_PAD := 8.0
const GAP := 4.0

var top: Label
var info: Label
var info_scroll: ScrollContainer
var chrome_bg: ColorRect
var more: Label
var skill_box: GridContainer
var part_box: GridContainer
var detail_btn: Button
var end_btn: Button
var undo_btn: Button
var enemy_box: HBoxContainer
var banner: Label
var restart_btn: Button
var map_btn: Button
var bag_btn: Button
var equip_btn: Button
var tag_box: Control
var _scroll_hooked := false
var _hint_on := false
var _chrome_top := 488.0
var play_compact := false

func _ready() -> void:
	top = _label(Rect2(12, 4, 184, 78), 13)
	top.clip_text = true
	top.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	detail_btn = _button(Rect2(196, 10, 56, 52), "精简", func(): detail_toggled.emit())
	equip_btn = _button(Rect2(254, 10, 56, 52), "装备", func(): equip_pressed.emit())
	restart_btn = _button(Rect2(312, 10, 56, 52), "重开", func(): restart_pressed.emit())
	bag_btn = _button(Rect2(312, 10, 56, 52), "物品", func(): bag_pressed.emit())
	bag_btn.visible = false
	map_btn = _button(Rect2(370, 10, 98, 52), "地图", func(): map_pressed.emit())
	map_btn.visible = false
	chrome_bg = ColorRect.new()
	chrome_bg.color = Color("#1d2330")
	chrome_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(chrome_bg)
	info_scroll = ScrollContainer.new()
	info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	info_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(info_scroll)
	info = Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_font_size_override("font_size", 13)
	info_scroll.add_child(info)
	tag_box = preload("res://view/capsules.gd").new()
	tag_box.tapped.connect(func(t):
		var h := str(t.get("hint", ""))
		if h == "":
			return
		var cur := str(info.text)
		var mark := "\n〔词条〕"
		var cut := cur.find(mark)
		if cut >= 0:
			cur = cur.substr(0, cut)
		info.text = cur + mark + h
		settle_info()
		_scroll_info_end())
	add_child(tag_box)
	skill_box = GridContainer.new()
	skill_box.columns = 3
	skill_box.add_theme_constant_override("h_separation", 6)
	skill_box.add_theme_constant_override("v_separation", 4)
	add_child(skill_box)
	end_btn = _button(Rect2(12, 734, 456, 58), "结束回合", func(): end_pressed.emit())
	undo_btn = _button(Rect2(348, 734, 120, 58), "撤回", func(): undo_pressed.emit())
	enemy_box = HBoxContainer.new()
	enemy_box.add_theme_constant_override("separation", 6)
	add_child(enemy_box)
	part_box = GridContainer.new()
	part_box.columns = 2
	part_box.position = Vector2(36, 250)
	part_box.size = Vector2(400, 200)
	part_box.visible = false
	add_child(part_box)
	banner = _label(Rect2(0, 330, 480, 80), 40)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	more = Label.new()
	more.name = "ScrollHint"
	more.text = "↓ 下滑还有"
	more.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	more.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	more.add_theme_font_size_override("font_size", 12)
	more.mouse_filter = Control.MOUSE_FILTER_IGNORE
	more.visible = false
	add_child(more)
	layout_battle_chrome()
	_hook_scroll()

func _view_size() -> Vector2:
	if is_inside_tree() and get_viewport() != null:
		var s: Vector2 = get_viewport().get_visible_rect().size
		if s.x > 8.0 and s.y > 8.0:
			return s
	return Vector2(480, 800)

## 底栏分区:棋盘只能画到 chrome_top 之上;info 固定高度可拖滑。
func layout_battle_chrome() -> void:
	var vs: Vector2 = _view_size()
	var end_y: float = vs.y - BOTTOM_PAD - END_H
	end_btn.position = Vector2(12, end_y)
	end_btn.size = Vector2(456.0 if not undo_btn.visible else 328.0, END_H)
	undo_btn.position = Vector2(vs.x - 12.0 - 120.0, end_y)
	undo_btn.size = Vector2(120, END_H)
	var skill_y: float = end_y - GAP - SKILL_H
	skill_box.position = Vector2(12, skill_y)
	skill_box.size = Vector2(vs.x - 24.0, SKILL_H)
	if play_compact:
		end_btn.visible = false
		end_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
		undo_btn.visible = false
		undo_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
		skill_box.visible = false
		skill_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		skill_y = vs.y - BOTTOM_PAD
	var tag_y: float = skill_y - GAP - TAG_H
	tag_box.position = Vector2(12, tag_y)
	tag_box.size = Vector2(vs.x - 24.0, TAG_H)
	enemy_box.position = Vector2(12, tag_y)
	enemy_box.size = Vector2(vs.x - 24.0, TAG_H)
	var info_y: float = tag_y - GAP - INFO_H
	info_scroll.position = Vector2(12, info_y)
	info_scroll.size = Vector2(vs.x - 24.0, INFO_H)
	_chrome_top = info_y - 2.0
	chrome_bg.position = Vector2(0, _chrome_top)
	chrome_bg.size = Vector2(vs.x, vs.y - _chrome_top)
	# 顶栏随宽度微调,保持原坐标体系。
	top.size.x = mini(184.0, vs.x - 280.0)
	banner.size.x = vs.x
	settle_info()
	_sync_scroll_hint()

func chrome_top_y() -> float:
	return _chrome_top

## 文字变长后让 Label 按滚动区宽度折行,高度交给 ScrollContainer。
func settle_info() -> void:
	if info == null or info_scroll == null:
		return
	var w: float = maxf(info_scroll.size.x - 12.0, 100.0)
	info.custom_minimum_size = Vector2(w, 0)
	info.size.x = w
	_hint_on = true
	_sync_scroll_hint()

func _scroll_info_end() -> void:
	if info_scroll == null:
		return
	await get_tree().process_frame
	var bar: VScrollBar = info_scroll.get_v_scroll_bar()
	if bar != null:
		info_scroll.scroll_vertical = int(bar.max_value)

func _hook_scroll() -> void:
	if _scroll_hooked or info_scroll == null:
		return
	var bar: VScrollBar = info_scroll.get_v_scroll_bar()
	if bar == null:
		return
	bar.value_changed.connect(func(_v): _sync_scroll_hint())
	_scroll_hooked = true

func _sync_scroll_hint() -> void:
	if more == null or info_scroll == null or info == null:
		return
	if not _hint_on:
		more.visible = false
		return
	var hidden: float = info.get_combined_minimum_size().y - float(info_scroll.scroll_vertical) - info_scroll.size.y
	more.visible = hidden > 8.0
	if more.visible:
		more.position = Vector2(info_scroll.position.x, info_scroll.position.y + info_scroll.size.y - 2.0)
		more.size = Vector2(info_scroll.size.x, 18.0)

func set_skills(list: Array, selected: String) -> void:
	for c in skill_box.get_children():
		c.queue_free()
	for sk in list:
		var b := _button(Rect2(0, 0, 0, 42), ("[%s]" % sk.name) if sk.id == selected else sk.name, func(): skill_pressed.emit(sk.id))
		b.custom_minimum_size = Vector2(148, 42)
		b.disabled = not sk.get("ok", true)
		b.reparent(skill_box)

## 撤回按钮仅在可撤回时显示,结束回合按钮相应让位。
func set_undo(on: bool) -> void:
	undo_btn.visible = on
	end_btn.size.x = 328.0 if on else 456.0
	if undo_btn.visible:
		var vs: Vector2 = _view_size()
		undo_btn.position.x = vs.x - 12.0 - 120.0

## 查看敌人时的技能按钮(点击显示攻击范围);空数组=隐藏。
func set_enemy_skills(list: Array, selected: String) -> void:
	for c in enemy_box.get_children():
		c.queue_free()
	for sk in list:
		var b := _button(Rect2(0, 0, 0, 36), ("[%s]" % sk.name) if sk.id == selected else sk.name, func(): enemy_skill_pressed.emit(sk.id))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 15)
		b.reparent(enemy_box)

## 开局菜单:选角色/关卡。opts: [{key, text, on}],复用 part_box 网格。
func show_menu(opts: Array) -> void:
	show_parts([])
	part_box.visible = true
	for o in opts:
		var b := _button(Rect2(0, 0, 200, 60), ("[%s]" % o.text) if o.get("on", false) else o.text, func(): menu_pressed.emit(o.key))
		b.custom_minimum_size = Vector2(200, 60)
		b.reparent(part_box)

## parts: [{part, text}],空数组=关闭菜单。
func show_parts(parts: Array) -> void:
	for c in part_box.get_children():
		c.queue_free()
	part_box.visible = not parts.is_empty()
	for p in parts:
		var b := _button(Rect2(0, 0, 200, 86), p.text, func(): part_pressed.emit(p.part))
		b.custom_minimum_size = Vector2(200, 86)
		b.clip_text = true
		b.reparent(part_box)

func _label(r: Rect2, size: int) -> Label:
	var l := Label.new()
	l.position = r.position
	l.size = r.size
	l.add_theme_font_size_override("font_size", size)
	add_child(l)
	return l

func _button(r: Rect2, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.position = r.position
	b.size = r.size
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(cb)
	add_child(b)
	return b

func set_tags(list: Array) -> void:
	if tag_box != null and tag_box.has_method("set_tags"):
		tag_box.set_tags(list)

func tap_tag(id: String) -> void:
	if tag_box != null and tag_box.has_method("tap_id"):
		tag_box.tap_id(id)
