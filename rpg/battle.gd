extends "res://view/main.gd"

const Runtime = preload("res://rpg/runtime.gd")
var skill_scroll: ScrollContainer

func _ready() -> void:
	super._ready()
	skill_scroll = preload("res://rpg/drag_scroll.gd").new()
	skill_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	skill_scroll.enabled = func(): return not busy and not input_blocked and not aim_view.visible and not body_view.visible and not hud.part_box.visible
	hud.add_child(skill_scroll)
	hud.skill_box.reparent(skill_scroll)
	hud.skill_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func open_aim(target: Dictionary) -> void:
	if not s.has("team_mods"):
		s.team_mods = {"player": {}, "enemy": {}}
	var previous := float(s.team_mods.player.get("aim_time", 0.0))
	s.team_mods.player.aim_time = previous + Runtime.aim_seconds(s, hero().id)
	super.open_aim(target)
	s.team_mods.player.aim_time = previous

func _run(actions: Array) -> void:
	var actor := str(actions.back().get("id", "")) if not actions.is_empty() else ""
	var unit_before = Rules.unit(s, actor)
	var was_acted: bool = unit_before == null or unit_before.acted
	var generation := gen
	await super._run(actions)
	if generation != gen:
		return
	if not was_acted and Runtime.after_action(s, actor):
		sel_id = actor
		_refresh()

func _on_end() -> void:
	if busy or s.over != "":
		return
	await super._on_end()
	Runtime.round_start(s)
	board.sync()
	_refresh()
	_check_over()

func _refresh() -> void:
	super._refresh()
	if not s.has("rpg"):
		return
	var viewport_size := get_viewport_rect().size
	var overlay_scale := viewport_size / Vector2(480, 800)
	aim_view.scale = overlay_scale
	body_view.scale = overlay_scale
	hud.part_box.scale = overlay_scale
	hud.part_box.position = Vector2(36, 250) * overlay_scale
	var viewport_width := viewport_size.x
	var header_width := 48.0 if viewport_width < 440 else 56.0
	var header_x := viewport_width - 12.0 - header_width * 3 - 8.0
	hud.top.size.x = header_x - 24.0
	for button in [hud.detail_btn, hud.equip_btn, hud.map_btn]:
		button.position.x = header_x
		button.size.x = header_width
		header_x += header_width + 4.0
	hud.end_btn.size.x = viewport_width - 24.0 - (128.0 if hud.undo_btn.visible else 0.0)
	if Runtime.has(s, "mirror_self") and hero().id == "hero":
		var button := Button.new()
		button.text = "分身术"
		button.custom_minimum_size = Vector2(148, 42)
		button.disabled = busy or Runtime.summon_error(s) != ""
		button.pressed.connect(_summon)
		hud.skill_box.add_child(button)
	var status := []
	if Runtime.has(s, "parallel_thought") and hero().id == "hero":
		var used := int(s.rpg.extra_used) if int(s.rpg.extra_round) == int(s.round) else 0
		status.append("并列额外行动余%d" % (1 - used))
	if not s.rpg.echoes.is_empty():
		status.append("分身剩%d轮" % maxi(0, int(s.rpg.echoes.values()[0]) - int(s.round)))
	if skill_scroll != null:
		skill_scroll.position = hud.skill_box.position
		skill_scroll.size = Vector2(get_viewport_rect().size.x - 24, 88)
		hud.skill_box.position = Vector2.ZERO
		hud.skill_box.columns = 2 if skill_scroll.size.x < 400 else 3
		var width := floorf((skill_scroll.size.x - 26) / hud.skill_box.columns)
		for button in hud.skill_box.get_children():
			if button is Button:
				button.custom_minimum_size.x = width
	if not status.is_empty():
		hud.info.text = " · ".join(status) + "\n" + hud.info.text
		hud.settle_info()

func _summon() -> void:
	if busy or input_blocked or aim_view.visible or hud.part_box.visible:
		return
	var error := Runtime.summon(s)
	if error != "":
		hud.info.text = error
		return
	board.sync()
	_refresh()
