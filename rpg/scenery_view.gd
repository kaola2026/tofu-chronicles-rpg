extends Node2D
const Scenery = preload("res://rpg/scenery.gd")
var controller: Node

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	if controller.s.is_empty() or controller.s.get("scenery", "") != Scenery.ID:
		return
	var font := ThemeDB.fallback_font
	for y in controller.s.h:
		for x in controller.s.w:
			var origin := Vector2(x, y) * 56
			var type: String = controller.s.tiles[y][x].type
			if type == "wood":
				for offset in [12, 28, 44]:
					draw_line(origin + Vector2(4, offset), origin + Vector2(52, offset), Color("b88a55"), 1)
			elif type == "puddle":
				for offset in [16, 36]:
					draw_polyline(PackedVector2Array([origin + Vector2(8, offset), origin + Vector2(20, offset - 3), origin + Vector2(34, offset + 3), origin + Vector2(48, offset)]), Color("6cacc6"), 1)
			elif type == "grass" and x >= 10:
				for offset in [14, 30, 44]:
					draw_line(origin + Vector2(offset, 48), origin + Vector2(offset - 3, 25), Color("9cab63"), 1)
			elif type in ["wall", "stone"]:
				draw_line(origin + Vector2(4, 8), origin + Vector2(28, 2), Color("d2b890"), 2)
				draw_line(origin + Vector2(28, 2), origin + Vector2(52, 8), Color("d2b890"), 2)
	for at in Scenery.LANDMARKS:
		var text: String = Scenery.LANDMARKS[at]
		var pos := Vector2(at) * 56 + Vector2(2, 3)
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 8
		draw_style_box(_sign(), Rect2(pos, Vector2(width, 22)))
		draw_string(font, pos + Vector2(4, 16), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("fff0c5"))

func _sign() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.12, 0.18, 0.15, 0.88)
	return box
