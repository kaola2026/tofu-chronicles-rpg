extends ScrollContainer

var enabled := Callable()
var tracking := false
var dragged := false
var origin := Vector2.ZERO
var initial_scroll := 0

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or (enabled.is_valid() and not enabled.call()):
		tracking = false
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			tracking = get_global_rect().has_point(event.position)
			dragged = false
			origin = event.position
			initial_scroll = scroll_vertical
		elif tracking:
			tracking = false
			if dragged:
				get_viewport().set_input_as_handled()
				propagate_notification(Control.NOTIFICATION_SCROLL_END)
	elif event is InputEventMouseMotion and tracking:
		if not dragged and absf(event.position.y - origin.y) > 12.0:
			var bar: VScrollBar = get_v_scroll_bar()
			if bar == null or bar.max_value <= bar.page + 0.5:
				return
			dragged = true
			propagate_notification(Control.NOTIFICATION_SCROLL_BEGIN)
		if dragged:
			scroll_vertical = initial_scroll + int(origin.y - event.position.y)
			get_viewport().set_input_as_handled()
