extends Node2D
const Zones = preload("res://rpg/zones.gd")
var controller: Node

func _process(_delta: float) -> void:
	queue_redraw()

func cells() -> Array:
	return [] if controller == null or controller.s.is_empty() else Zones.gate_cells(controller.s)

func _draw() -> void:
	var font := ThemeDB.fallback_font
	for at in cells():
		var box := Rect2(Vector2(at) * 56, Vector2(56, 56)).grow(-2)
		draw_rect(box, Color(0.12, 0.72, 0.78, 0.34))
		draw_rect(box, Color(0.35, 0.95, 0.98, 0.98), false, 5)
		draw_string(font, Vector2(at) * 56 + Vector2(6, 36), "裂隙", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.86, 1.0, 1.0))
