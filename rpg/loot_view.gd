extends Node2D
const Loot = preload("res://rpg/loot.gd")
var controller: Node

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	if controller == null or controller.s.is_empty():
		return
	Loot.ensure(controller.s)
	var font := ThemeDB.fallback_font
	var seen := {}
	for it in controller.s.loot:
		if not it is Dictionary or not it.get("c") is Vector2i:
			continue
		var at: Vector2i = it.c
		if seen.has(at):
			continue
		seen[at] = true
		var pile: Array = Loot.items_at(controller.s, at)
		var text := Loot.label(str(pile[0].kind)) if pile.size() == 1 else "甲×%d" % pile.size()
		var box := Rect2(Vector2(at) * 56, Vector2(56, 56)).grow(-3)
		draw_rect(box, Color(0.82, 0.72, 0.28, 0.22))
		draw_string(font, Vector2(at) * 56 + Vector2(4, 50), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.95, 0.7))
