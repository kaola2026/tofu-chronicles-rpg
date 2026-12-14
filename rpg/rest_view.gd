extends Node2D
const Session = preload("res://rpg/session.gd")
var controller: Node

func _process(_delta: float) -> void:
	queue_redraw()

func cells() -> Array:
	return [] if controller == null or controller.s.is_empty() else Session.rest_cells(controller.s)

func _draw() -> void:
	var font := ThemeDB.fallback_font
	for at in cells():
		var box := Rect2(Vector2(at) * 56, Vector2(56, 56)).grow(-2)
		draw_rect(box, Color(1.0, 0.82, 0.25, 0.22))
		draw_rect(box, Color(1.0, 0.92, 0.35, 0.98), false, 5)
		draw_string(font, Vector2(at) * 56 + Vector2(14, 36), "休", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1.0, 0.97, 0.82))
