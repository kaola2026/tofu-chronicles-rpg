## start-list-fit:竖屏 480×800 开局十职业末位一屏可见;难度还在下面时有下滑提示,滚到底能看到出发。
extends RefCounted

const Sc = preload("res://view/screens.gd")
const Db = preload("res://core/db.gd")

var t: Object

func ok(c: bool, m: String) -> void:
	t.check(c, m)

func measure(main: Object) -> void:
	t = main
	var before: int = t.fails
	await _portrait()
	print(("PASS " if t.fails == before else "FAIL ") + "t_portrait_list")

func _portrait() -> void:
	ok(str(Db.get_data().config.version) == "dent-tell", "版本 dent-tell")
	var sc: Array = Sc.start("hero", "normal")
	ok(str(sc[1]).contains("dent-tell"), "开局正文写出版本")
	var panel = load("res://view/panel.gd").new()
	t.root.add_child(panel)
	await t.process_frame
	await t.process_frame
	var vs: Vector2 = panel.get_viewport().get_visible_rect().size
	ok(vs == Vector2(480, 800), "竖屏视口 480×800 实际 %s" % vs)
	panel.show_screen(sc[0], sc[1], sc[2], sc[3] if sc.size() > 3 else 300.0)
	await t.process_frame
	var body_need: float = panel.body.get_combined_minimum_size().y
	ok(body_need <= panel.body.size.y + 0.5, "开局正文没被裁 %.0f/%.0f" % [body_need, panel.body.size.y])
	ok(panel.scroll.scroll_vertical == 0, "开局列表从顶上开始")
	var seen := 0
	var blade_end := -1.0
	for i in range(1, 11):
		var b := panel.box.get_child(i) as Button
		var r: Rect2 = b.get_rect()
		ok(r.size.y <= 41.0, "职业行单行 %.0f %s" % [r.size.y, b.text])
		if r.position.y > 40.0 and r.end.y <= panel.scroll.size.y + 0.5:
			seen += 1
		if str(b.text).contains("盾卫"):
			ok(r.end.y <= panel.scroll.size.y + 0.5, "盾卫一屏可见 %.0f/%.0f" % [r.end.y, panel.scroll.size.y])
		if str(b.text).contains("疾刃"):
			blade_end = r.end.y
	ok(seen == 10, "十职业一屏可见 %d(改前约 6)" % seen)
	ok(blade_end > 0.0 and blade_end <= panel.scroll.size.y + 0.5, "疾刃在视口内 %.0f/%.0f" % [blade_end, panel.scroll.size.y])
	var hint: Label = panel.find_child("ScrollHint", true, false)
	ok(hint != null and hint.visible and str(hint.text).contains("下滑"), "难度还在下面,有下滑提示")
	panel.scroll.scroll_vertical = 100000
	var go: Button = null
	for c in panel.box.get_children():
		if c is Button and str((c as Button).text) == "出发":
			go = c
	if go == null:
		ok(false, "有出发按钮")
	else:
		var top: float = float(panel.scroll.scroll_vertical)
		var bot: float = top + panel.scroll.size.y
		var gr: Rect2 = go.get_rect()
		ok(gr.position.y >= top - 0.5 and gr.end.y <= bot + 0.5, "出发可滚达 %.0f-%.0f 视口 %.0f-%.0f" % [gr.position.y, gr.end.y, top, bot])
	ok(hint != null and not hint.visible, "滚到底提示消失")
	print("START FIT seen=%d blade_end=%.0f scroll=%.0f body=%.0f/%.0f" % [seen, blade_end, panel.scroll.size.y, body_need, panel.body.size.y])
	panel.free()
