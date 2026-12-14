## shop-title-overlap:修理沙盒进店、以及买下皮甲后的结果句,抬头底边不压货架首行。
extends RefCounted

const Rw = preload("res://core/rewards.gd")

var t: Object

func measure(main: Object) -> void:
	t = main
	var before: int = t.fails
	await _shop()
	print(("PASS " if t.fails == before else "FAIL ") + "t_shop_title_gap")

func _shop() -> void:
	var g = load("res://view/game.tscn").instantiate()
	t.root.add_child(g)
	await t.process_frame
	await t.process_frame
	var vs: Vector2 = g.panel.get_viewport().get_visible_rect().size
	t.check(vs == Vector2(480, 800), "商店探针视口 480×800 实际 %s" % vs)
	g._on_choice("mend_sandbox")
	await t.process_frame
	var price := Rw.piece_mend_price(g.run)
	t.check(g.panel.body.text.contains("价签已吃遗物店价") and g.panel.body.text.contains("破损:"), "进店抬头有结果句和破损")
	t.check(_shows_price(g, price), "进店修价仍是 %d 金" % price)
	_gap(g, "进店")
	var i := _leather(g)
	var gold0: int = g.run.gold
	t.check(i >= 0, "货架上有皮甲修理")
	if i >= 0:
		g._on_choice("b:%d" % i)
		await t.process_frame
		t.check(g.run.gold == gold0 - price, "买皮甲只扣标价 %d" % price)
		t.check(g.panel.body.text.contains("已部分修理【皮甲】") and g.panel.body.text.contains("凹痕还在"), "买后结果句仍在抬头")
		t.check(g.panel.body.text.contains("破损:铁盔") and g.panel.body.text.contains("凹痕:皮甲"), "买后抬头仍写破损和凹痕")
		_gap(g, "买后")
	g.free()

func _shows_price(g, price: int) -> bool:
	for c in g.panel.box.get_children():
		if c is Button and str(c.text).contains("部分修理") and str(c.text).contains("%d金" % price):
			return true
	return false

func _leather(g) -> int:
	var stock: Array = g.run.pending.stock
	for i in stock.size():
		if stock[i].kind == "repair" and str(stock[i].id) == "leather":
			return i
	return -1

## 抬头文字底边、抬头框底边,都停在货架第一行顶边之上,第一行还在屏内。
func _gap(g, tag: String) -> void:
	var body: Label = g.panel.body
	var row: Control = g.panel.box.get_child(0)
	var text_bottom: float = body.global_position.y + body.get_combined_minimum_size().y
	var box_bottom: float = body.get_global_rect().end.y
	var row_top: float = row.global_position.y
	var vs_y: float = g.panel.get_viewport().get_visible_rect().size.y
	t.check(body.get_combined_minimum_size().y <= body.size.y + 0.5, "%s 抬头字在框内 %.0f/%.0f" % [tag, body.get_combined_minimum_size().y, body.size.y])
	t.check(text_bottom <= row_top + 0.5, "%s 抬头底 %.1f 不压货架顶 %.1f" % [tag, text_bottom, row_top])
	t.check(box_bottom <= row_top + 0.5, "%s 抬头框底 %.1f 不进货架 %.1f" % [tag, box_bottom, row_top])
	t.check(row_top < vs_y - 40.0, "%s 货架首行还在屏内 %.0f/%.0f" % [tag, row_top, vs_y])
	print("SHOP TITLE %s text_bottom=%.1f box_bottom=%.1f row_top=%.1f" % [tag, text_bottom, box_bottom, row_top])
