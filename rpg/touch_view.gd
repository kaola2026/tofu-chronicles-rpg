extends Control

var controller


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if controller == null:
		return
	if controller.stick_vis or controller.stick_on:
		var origin: Vector2 = controller.stick_origin if controller.stick_origin != Vector2.ZERO else controller.pointer_start
		var alpha: float = float(controller.stick_alpha)
		draw_circle(origin, 42.0, Color(1, 1, 1, 0.18 * alpha))
		draw_arc(origin, 42.0, 0.0, TAU, 32, Color(1, 1, 1, 0.55 * alpha), 2.0)
		var knob: Vector2 = origin + controller.stick_knob
		draw_circle(knob, 16.0, Color(1, 1, 1, 0.7 * alpha))
	if controller.radial_on:
		var origin: Vector2 = controller.pointer_start
		draw_circle(origin, 8.0, Color(1, 0.92, 0.55, 0.85))
		var slots: Dictionary = controller.radial_labels()
		for key in ["up", "down", "left", "right"]:
			var d: Vector2i = {"up": Vector2i.UP, "down": Vector2i.DOWN, "left": Vector2i.LEFT, "right": Vector2i.RIGHT}[key]
			var at: Vector2 = origin + Vector2(d) * 64.0
			var active: bool = controller.radial_pick == d
			var fill := Color(0.12, 0.16, 0.24, 0.88) if not active else Color(0.85, 0.7, 0.2, 0.92)
			draw_circle(at, 28.0, fill)
			var text := str(slots.get(key, key))
			var font := ThemeDB.fallback_font
			if font:
				var size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 12)
				draw_string(font, at - size / 2 + Vector2(0, 5), text, HORIZONTAL_ALIGNMENT_CENTER, -1, 12, Color.WHITE)
