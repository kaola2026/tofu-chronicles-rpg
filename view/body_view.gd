## 装备人体视图:和处决瞄准同一套轮廓,装备画在身上,点一件看详情。
extends Control

const Aim = preload("res://core/aim.gd")
const Sil = preload("res://view/silhouette.gd")
const Tags = preload("res://view/tags.gd")
const Capsules = preload("res://view/capsules.gd")
const C = preload("res://core/combat.gd")
const Binds = preload("res://core/binds.gd")

signal closed
signal picked_changed(eid: String)

const BTN_CLOSE := Rect2(360, 16, 104, 44)
const BOX := Sil.BOX

var db: Dictionary
var s: Dictionary
var u: Dictionary
var selected := ""
var hint := ""
var title := ""
var caps: Control

func _ready() -> void:
	position = Vector2.ZERO
	size = Vector2(480, 800)
	z_index = 40
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	caps = Capsules.new()
	caps.position = Vector2(16, 600)
	caps.size = Vector2(448, 140)
	caps.tapped.connect(func(t): hint = str(t.get("hint", "")); queue_redraw())
	add_child(caps)

func open(p_db: Dictionary, p_s: Dictionary, p_u: Dictionary) -> void:
	db = p_db
	s = p_s
	u = p_u
	selected = ""
	hint = ""
	var side: String = "敌" if str(u.get("team", "")) == "enemy" else "我"
	title = "装备 · %s(%s)" % [u.name, side]
	if not u.get("equip", []).is_empty():
		selected = str(u.equip[0])
	_refresh_caps()
	visible = true
	move_to_front()
	queue_redraw()

func pick(eid: String) -> void:
	if eid == "" or not eid in u.get("equip", []):
		return
	selected = eid
	hint = ""
	_refresh_caps()
	picked_changed.emit(eid)
	queue_redraw()

func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()

func _refresh_caps() -> void:
	if selected == "":
		caps.set_tags([])
		return
	caps.set_tags(Tags.equip_tags(selected, u))

func _flags() -> Dictionary:
	var fl: Dictionary = Aim.flags(s, db, u) if not s.is_empty() else {"live": ["head", "torso", "arm", "leg"], "has": {"head": true, "torso": true, "arm": true, "leg": true}, "vital_torso": false, "vital_head": false, "gaps": {}, "shells": []}
	fl.show_core = true
	if fl.get("live", []).is_empty():
		fl.live = ["head", "torso", "arm", "leg"]
	return fl

func _gui_input(e: InputEvent) -> void:
	var down := false
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
		down = true
	elif e is InputEventScreenTouch and e.pressed:
		down = true
	if not down:
		return
	if BTN_CLOSE.has_point(e.position):
		close()
		accept_event()
		return
	var hit: String = Sil.gear_at(db, u, e.position, BOX)
	if hit != "":
		pick(hit)
		accept_event()
		return
	var y := 88
	for eid in u.get("equip", []):
		var r := Rect2(16, y - 14, 448, 16)
		if r.has_point(e.position):
			pick(str(eid))
			accept_event()
			return
		y += 16
	accept_event()

func _draw() -> void:
	if db.is_empty() or u.is_empty():
		return
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(0, 0, 480, 800), Color(0.06, 0.06, 0.08, 1))
	draw_string(font, Vector2(16, 44), title, HORIZONTAL_ALIGNMENT_LEFT, 330, 18)
	draw_rect(BTN_CLOSE, Color(0.30, 0.30, 0.35))
	draw_string(font, Vector2(384, 46), "关闭", HORIZONTAL_ALIGNMENT_LEFT, -1, 17)
	draw_string(font, Vector2(16, 72), "点身上的装备看形状、覆盖、甲缝/眼孔、破损和材质。", HORIZONTAL_ALIGNMENT_LEFT, 450, 12, Color(0.78, 0.78, 0.8))
	var y := 88
	if u.get("equip", []).is_empty():
		draw_string(font, Vector2(16, y), "没有装备(裸身)。", HORIZONTAL_ALIGNMENT_LEFT, 450, 14, Color(0.85, 0.7, 0.7))
	else:
		for eid in u.equip:
			var eq: Dictionary = db.equipment[eid]
			var broken: bool = u.get("broken", {}).has(eid)
			var col := Color(1, 0.92, 0.4) if selected == str(eid) else (Color(1, 0.45, 0.4) if broken else Color(0.88, 0.88, 0.9))
			var matn: String = C.mat_short(str(eq.get("material", "")))
			var role: String = C.layer_role(db, u, str(eid))
			var layer := ""
			if role == "outer":
				layer = " · 外层可撬"
			elif role == "inner":
				layer = " · 里层完好"
			elif role == "holding":
				layer = " · 里层仍挡"
			var line: String = eq.name + ("·破" if broken else "") + " · " + matn + layer
			draw_string(font, Vector2(16, y), line, HORIZONTAL_ALIGNMENT_LEFT, 448, 13, col)
			y += 16
	draw_rect(BOX, Color(0.12, 0.12, 0.14))
	var fl := _flags()
	Sil.draw_figure(self, db, fl, BOX, font, {}, "", true)
	Sil.draw_gear(self, db, u, BOX, font, selected)
	draw_rect(BOX, Color(0.75, 0.75, 0.78, 0.85), false, 2.0)
	if selected != "" and db.equipment.has(selected):
		var eq2: Dictionary = db.equipment[selected]
		draw_string(font, Vector2(16, 580), eq2.name + (" · 已损坏" if u.get("broken", {}).has(selected) else ""), HORIZONTAL_ALIGNMENT_LEFT, 448, 16, Color(1, 0.95, 0.75))
	if hint != "":
		draw_string(font, Vector2(16, 780), hint, HORIZONTAL_ALIGNMENT_LEFT, 448, 12, Color(0.9, 0.86, 0.7))
