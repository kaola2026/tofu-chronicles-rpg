extends Node2D
const Haze = preload("res://rpg/haze.gd")
var controller: Node

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	if controller == null or controller.s.is_empty():
		return
	var font := ThemeDB.fallback_font
	for at in Haze.cells(controller.s):
		var box := Rect2(Vector2(at) * 56, Vector2(56, 56)).grow(-3)
		draw_rect(box, Color(0.42, 0.18, 0.55, 0.34))
		draw_rect(box, Color(0.72, 0.38, 0.86, 0.9), false, 3)
		draw_string(font, Vector2(at) * 56 + Vector2(14, 36), "毒", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.93, 0.78, 1.0))
