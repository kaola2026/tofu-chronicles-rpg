## 只读查看浮层:角色 / 装备(人体视图) / 遗物。关闭回到原界面,不改状态。
extends CanvasLayer

signal closed

const Desc = preload("res://view/desc.gd")
const Tags = preload("res://view/tags.gd")
const Card = preload("res://view/card.gd")
const BodyView = preload("res://view/body_view.gd")
const Db = preload("res://core/db.gd")
const Sc = preload("res://view/screens.gd")

var shade: ColorRect
var title: Label
var body: Label
var close_btn: Button
var scroll: ScrollContainer
var box: VBoxContainer
var body_view: Control
var run: Dictionary = {}
var mode := "equip"  # char | equip | relic
var char_skill_uid := ""  # 角色页点进的技能所属单位
var char_skill_id := ""   # 角色页点进的技能 id;空=列表
var peek_direct := false  # 加点/学技能直接 peek,返回即关

func _ready() -> void:
	layer = 60
	shade = ColorRect.new()
	shade.color = Color("#1d2330")
	shade.size = Vector2(480, 800)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	title = Label.new()
	title.text = "装备"
	title.position = Vector2(16, 16)
	title.size = Vector2(300, 40)
	title.add_theme_font_size_override("font_size", 24)
	add_child(title)
	body = Label.new()
	body.position = Vector2(16, 64)
	body.size = Vector2(448, 1)
	body.visible = false
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 16)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(body)
	scroll = ScrollContainer.new()
	scroll.position = Vector2(16, 60)
	scroll.size = Vector2(448, 660)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	box = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.custom_minimum_size = Vector2(432, 0)
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	close_btn = Button.new()
	close_btn.text = "关闭"
	close_btn.position = Vector2(24, 730)
	close_btn.size = Vector2(432, 56)
	close_btn.add_theme_font_size_override("font_size", 18)
	close_btn.pressed.connect(close)
	add_child(close_btn)
	body_view = BodyView.new()
	body_view.visible = false
	add_child(body_view)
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
	if scroll != null:
		scroll.size = Vector2(vs.x - 32, vs.y - 150)
	if close_btn != null:
		close_btn.position = Vector2(24, vs.y - 70)
		close_btn.size = Vector2(vs.x - 48, 56)
	if box != null:
		box.custom_minimum_size.x = vs.x - 48

## mode: char=角色技能属性与遗物加成; equip=装备+人体视图; relic=遗物列表。
func open(p_run: Dictionary, p_mode: String = "equip") -> void:
	run = p_run
	mode = p_mode if p_mode in ["char", "equip", "relic"] else "equip"
	char_skill_uid = ""
	char_skill_id = ""
	peek_direct = false
	_layout()
	title.text = {"char": "角色", "equip": "装备", "relic": "遗物"}[mode]
	close_btn.text = "关闭"
	# body 隐藏,但仍填 inventory 文本供冒烟/旧断言读取
	body.text = Desc.inventory(run)
	_fill()
	visible = true

func open_body(uid: String) -> void:
	var u = _member(uid)
	if u == null:
		return
	var db := Db.get_data()
	var st: Dictionary = run.battle if (str(run.get("phase", "")) == "battle" and run.has("battle")) else {}
	body_view.open(db, st, u)

func _member(uid: String):
	for u in _members():
		if u.id == uid:
			return u
	return null

func _members() -> Array:
	var members: Array = run.party
	if str(run.get("phase", "")) == "battle" and run.has("battle"):
		members = run.battle.units.filter(func(u): return u.team == "player" and u.hp > 0)
	return members

func _fill() -> void:
	for c in box.get_children():
		c.queue_free()
	match mode:
		"char":
			_fill_char()
		"relic":
			_fill_relic()
		_:
			_fill_equip()

func _fill_char() -> void:
	if char_skill_id != "":
		_fill_skill_detail()
		return
	close_btn.text = "关闭"
	_head("金币 %d · 点技能看详情与相关遗物" % int(run.get("gold", 0)))
	var db := Db.get_data()
	for u in _members():
		_head(Sc.member_line(u, run))
		var sks: Array = []
		for sid in u.get("skills", []):
			if not db.skills.has(sid):
				continue
			if db.skills[sid].kind == "passive":
				continue
			sks.append(str(sid))
		if sks.is_empty():
			_head("  无主动技能")
			continue
		for sid in sks:
			var sk: Dictionary = db.skills[sid]
			var card := Card.new()
			card.setup({"key": "sk:%s:%s" % [u.id, sid], "title": sk.name, "action": "详情",
				"normal": Tags.skill_tags(sid), "execute": [], "h": 110, "w": 408})
			var uid: String = u.id
			var skill_id: String = sid
			card.chosen.connect(func(_k): open_skill(uid, skill_id))
			box.add_child(card)

func open_skill(uid: String, skill_id: String) -> void:
	if mode != "char":
		return
	if _member(uid) == null or not Db.get_data().skills.has(skill_id):
		return
	peek_direct = false
	char_skill_uid = uid
	char_skill_id = skill_id
	_fill()

## 加点/学技能候选:直接打开某技能详情(说明+相关遗物),不要求已学会。
func open_peek(p_run: Dictionary, skill_id: String) -> void:
	if not Db.get_data().skills.has(skill_id):
		return
	run = p_run
	mode = "char"
	peek_direct = true
	char_skill_uid = ""
	char_skill_id = skill_id
	_layout()
	title.text = "技能"
	body.text = Desc.inventory(run)
	_fill()
	visible = true

func _fill_skill_detail() -> void:
	var db := Db.get_data()
	var u = _member(char_skill_uid) if char_skill_uid != "" else null
	var sk: Dictionary = db.skills.get(char_skill_id, {})
	if sk.is_empty():
		char_skill_uid = ""
		char_skill_id = ""
		peek_direct = false
		close_btn.text = "关闭"
		_fill_char()
		return
	title.text = "技能 · %s" % sk.name
	close_btn.text = "返回"
	if u != null:
		_head("%s · %s" % [u.name, sk.name])
	else:
		_head(sk.name)
	_head(Desc.skill(char_skill_id))
	var related: Array = Desc.relics_for_skill(run.get("relics", []), char_skill_id)
	_head("— 对这招有效的遗物(%d) —" % related.size())
	if related.is_empty():
		_head("当前持有遗物里,没有改这招结算/瞄准/元素副作用的。")
		return
	for rid in related:
		var r: Dictionary = db.relics[rid]
		var rc := Card.new()
		rc.setup({"key": "rsk:" + str(rid), "title": r.name, "action": "",
			"normal": Tags.relic_tags(str(rid)), "execute": [], "h": 110, "w": 408})
		box.add_child(rc)
		_head("  " + Desc.hooks_text(str(rid)))

func _fill_equip() -> void:
	_head("点「人体视图」或装备卡片,看覆盖与破损")
	for u in _members():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var lab := Label.new()
		lab.text = u.name
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lab.add_theme_font_size_override("font_size", 17)
		row.add_child(lab)
		var bv := Button.new()
		bv.text = "人体视图"
		bv.custom_minimum_size = Vector2(110, 36)
		bv.add_theme_font_size_override("font_size", 14)
		var uid: String = u.id
		bv.pressed.connect(func(): open_body(uid))
		row.add_child(bv)
		box.add_child(row)
		if u.equip.is_empty():
			_head("  无装备")
		for eid in u.equip:
			var card := Card.new()
			card.setup({"key": "e:" + str(eid), "title": Db.get_data().equipment[eid].name + ("  已损坏" if u.broken.has(eid) else ""),
				"action": "详情", "normal": Tags.equip_tags(eid, u), "execute": [], "h": 110, "w": 408})
			card.chosen.connect(func(_k): pick_equip(u, eid))
			box.add_child(card)

func _fill_relic() -> void:
	_head("遗物 %d 件(只读浏览)" % run.get("relics", []).size())
	if run.get("relics", []).is_empty():
		_head("无")
		return
	for rid in run.relics:
		var r: Dictionary = Db.get_data().relics[rid]
		var rc := Card.new()
		rc.setup({"key": "r:" + str(rid), "title": r.name, "action": "", "normal": Tags.relic_tags(str(rid)),
			"execute": [], "h": 110, "w": 408})
		box.add_child(rc)
		_head("  " + Desc.hooks_text(str(rid)))

func pick_equip(u: Dictionary, eid: String) -> void:
	open_body(u.id)
	if body_view.visible:
		body_view.pick(str(eid))

func _head(s: String) -> void:
	var l := Label.new()
	l.text = s
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 15)
	l.custom_minimum_size = Vector2(400, 0)
	box.add_child(l)

func close() -> void:
	if not visible:
		return
	if body_view != null and body_view.visible:
		body_view.close()
		return
	if mode == "char" and char_skill_id != "":
		if peek_direct:
			peek_direct = false
			char_skill_uid = ""
			char_skill_id = ""
			visible = false
			closed.emit()
			return
		char_skill_uid = ""
		char_skill_id = ""
		title.text = "角色"
		close_btn.text = "关闭"
		_fill()
		return
	visible = false
	closed.emit()
