extends "res://rpg/battle.gd"

const Mimic = preload("res://rpg/mimic.gd")
const Scenery = preload("res://rpg/scenery.gd")
const Session = preload("res://rpg/session.gd")
const Haze = preload("res://rpg/haze.gd")
const Zones = preload("res://rpg/zones.gd")
const Clock = preload("res://rpg/clock.gd")
const Growth = preload("res://rpg/growth.gd")
const Chapters = preload("res://rpg/chapters.gd")
const Controls = preload("res://rpg/controls.gd")
const Skills = preload("res://rpg/skills.gd")
const Climate = preload("res://rpg/climate.gd")
const Loot = preload("res://rpg/loot.gd")
const OpenAct = preload("res://rpg/open_act.gd")
var profile: Dictionary
var persist: Callable
var map_clip: Control
var camera := Vector2.ZERO
var camera_ready := false
var pointer_down := false
var pointer_start := Vector2.ZERO
var pointer_last := Vector2.ZERO
var panning := false
var touch_index := -1
var world_ticking := false
var stick_on := false
var radial_on := false
var hold_time := 0.0
var radial_pick := Vector2i.ZERO
var pan_button := false
var attack_btn: Button
var touch_view: Control
var prompt_box: Control
var stick_vis := false
var stick_origin := Vector2.ZERO
var stick_knob := Vector2.ZERO
var stick_from := Vector2.ZERO
var stick_snap := 0.0
var stick_fade := 0.0
var stick_alpha := 1.0
var last_gesture := ""

func _ready() -> void:
	super._ready()
	if aim_view != null and not aim_view.cancelled.is_connected(_on_aim_cancelled):
		aim_view.cancelled.connect(_on_aim_cancelled)
	map_clip = Control.new()
	map_clip.name = "WorldViewport"
	map_clip.clip_contents = true
	map_clip.mouse_filter = Control.MOUSE_FILTER_STOP
	hud.add_child(map_clip)
	hud.move_child(map_clip, 0)
	board.reparent(map_clip)
	var scenery_view := preload("res://rpg/scenery_view.gd").new()
	scenery_view.controller = self
	board.add_child(scenery_view)
	var rest_view := preload("res://rpg/rest_view.gd").new()
	rest_view.name = "RestMark"
	rest_view.controller = self
	board.add_child(rest_view)
	var haze_view := preload("res://rpg/haze_view.gd").new()
	haze_view.name = "HazeMark"
	haze_view.controller = self
	board.add_child(haze_view)
	var gate_view := preload("res://rpg/gate_view.gd").new()
	gate_view.name = "GateMark"
	gate_view.controller = self
	board.add_child(gate_view)
	var loot_view := preload("res://rpg/loot_view.gd").new()
	loot_view.name = "LootMark"
	loot_view.controller = self
	board.add_child(loot_view)
	touch_view = preload("res://rpg/touch_view.gd").new()
	touch_view.name = "TouchOverlay"
	touch_view.controller = self
	map_clip.add_child(touch_view)
	map_clip.gui_input.connect(_map_input)
	hud.play_compact = true
	if skill_scroll != null:
		skill_scroll.visible = false
		skill_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.end_btn.visible = false
	hud.end_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.skill_box.visible = false
	prompt_box = Control.new()
	prompt_box.name = "WorldPrompts"
	prompt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_box.z_index = 9
	hud.add_child(prompt_box)

func _process(dt: float) -> void:
	_tick_stick(dt)
	if pointer_down and not stick_on and not radial_on and not panning and not _overlay_up():
		hold_time += dt
		if hold_time >= Controls.HOLD and pointer_last.distance_to(pointer_start) <= Controls.DEADZONE:
			radial_on = true
			radial_pick = Vector2i.ZERO
			if touch_view:
				touch_view.queue_redraw()
	if stick_on and not busy and not input_blocked and not _overlay_up() and s.continuity.phase != "downed":
		_try_stick_step()
	if world_ticking or s.is_empty() or busy or input_blocked or body_view.visible or hud.part_box.visible or s.continuity.phase == "downed":
		return
	var deciding: bool = skill != "" or aim_view.visible
	var ev: Array = Clock.tick(s, profile, dt, deciding)
	if ev.is_empty():
		return
	_show_open_act(ev)
	world_ticking = true
	busy = true
	if not persist.call():
		busy = false
		world_ticking = false
		return
	await Anim.play(self, ev, gen)
	board.sync()
	busy = false
	world_ticking = false
	_refresh()
	if s.continuity.phase != "explore":
		follow()

func _apply_pace_chrome() -> void:
	super._apply_pace_chrome()
	hud.bag_btn.visible = false

func _fit_board() -> void:
	if map_clip == null or s.is_empty():
		return
	hud.layout_battle_chrome()
	if skill_scroll != null:
		skill_scroll.visible = false
		skill_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_clip.position = Vector2(8, 84)
	map_clip.size = Vector2(get_viewport_rect().size.x - 16, maxf(120, hud.chrome_top_y() - 84))
	if touch_view:
		touch_view.position = Vector2.ZERO
		touch_view.size = map_clip.size
	if prompt_box:
		prompt_box.position = Vector2.ZERO
		prompt_box.size = get_viewport_rect().size
	board.scale = Vector2.ONE * (44.0 / 56.0)
	if not camera_ready:
		camera = Vector2(hero().pos) * 44 + Vector2(22, 22) - map_clip.size / 2
		camera_ready = true
	_limit_camera()

func _tick_stick(dt: float) -> void:
	if stick_snap > 0.0:
		stick_snap = maxf(0.0, stick_snap - dt)
		var u := 1.0 - stick_snap / Controls.SNAP
		stick_knob = stick_from.lerp(Vector2.ZERO, clampf(u, 0.0, 1.0))
		if stick_snap <= 0.0:
			stick_knob = Vector2.ZERO
			stick_fade = Controls.FADE
		if touch_view:
			touch_view.queue_redraw()
	elif stick_fade > 0.0:
		stick_fade = maxf(0.0, stick_fade - dt)
		stick_alpha = clampf(stick_fade / Controls.FADE, 0.0, 1.0)
		if stick_fade <= 0.0:
			stick_vis = false
			stick_alpha = 1.0
		if touch_view:
			touch_view.queue_redraw()

func _limit_camera() -> void:
	camera = camera.clamp(Vector2.ZERO, Vector2(maxf(0, s.w * 44 - map_clip.size.x), maxf(0, s.h * 44 - map_clip.size.y)))
	board.origin = -camera
	board.position = board.origin

func follow() -> void:
	camera = Vector2(hero().pos) * 44 + Vector2(22, 22) - map_clip.size / 2
	_limit_camera()

func _overlay_up() -> bool:
	return aim_view.visible or body_view.visible or hud.part_box.visible or skill != ""

func _map_input(event: InputEvent) -> void:
	if input_blocked or busy or aim_view.visible or body_view.visible or hud.part_box.visible or s.continuity.phase == "downed":
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.pressed:
			pan_button = true
			pointer_down = true
			pointer_start = event.position
			pointer_last = event.position
			panning = true
		else:
			pan_button = false
			pointer_down = false
			panning = false
		return
	if event is InputEventScreenTouch:
		if event.pressed and touch_index == -1:
			touch_index = event.index
			_pointer_begin(event.position)
		elif event.index == touch_index and not event.pressed:
			_pointer_end(event.position)
			touch_index = -1
	elif event is InputEventScreenDrag and event.index == touch_index:
		_pointer_move(event.position)
	elif touch_index == -1 and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.pressed:
			_pointer_begin(event.position)
		else:
			_pointer_end(event.position)
	elif touch_index == -1 and event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		if pan_button and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT):
			camera -= event.position - pointer_last
			_limit_camera()
			pointer_last = event.position
		else:
			_pointer_move(event.position)

func _pointer_begin(pos: Vector2) -> void:
	pointer_down = true
	pointer_start = pos
	pointer_last = pos
	panning = false
	pan_button = false
	stick_on = false
	stick_vis = false
	stick_snap = 0.0
	stick_fade = 0.0
	stick_alpha = 1.0
	stick_knob = Vector2.ZERO
	stick_origin = pos
	radial_on = false
	hold_time = 0.0
	radial_pick = Vector2i.ZERO
	if touch_view:
		touch_view.queue_redraw()

func _pointer_move(pos: Vector2) -> void:
	if not pointer_down:
		return
	pointer_last = pos
	var delta: Vector2 = pos - pointer_start
	if radial_on:
		if delta.length() > Controls.DEADZONE:
			radial_pick = Controls.card_dir(delta)
		else:
			radial_pick = Vector2i.ZERO
		if touch_view:
			touch_view.queue_redraw()
		return
	if skill != "":
		return
	if delta.length() > Controls.DEADZONE:
		stick_on = true
		stick_vis = true
		stick_snap = 0.0
		stick_fade = 0.0
		stick_alpha = 1.0
		stick_origin = pointer_start
		stick_knob = delta.limit_length(36.0)
		hold_time = 0.0
		if touch_view:
			touch_view.queue_redraw()

func _pointer_end(pos: Vector2) -> void:
	if not pointer_down:
		return
	pointer_down = false
	pointer_last = pos
	if radial_on:
		var pick := radial_pick
		if pos.distance_to(pointer_start) > Controls.DEADZONE:
			pick = Controls.card_dir(pos - pointer_start)
		radial_on = false
		stick_on = false
		if touch_view:
			touch_view.queue_redraw()
		last_gesture = "radial"
		if pick != Vector2i.ZERO:
			use_radial(pick)
		return
	if stick_on:
		_start_snap()
		panning = false
		return
	if panning:
		panning = false
		return
	if skill != "" or aim_view.visible:
		var cell: Vector2i = board.cell_at((pos - board.origin) / board.scale)
		_tap(cell, false)
		if aim_view.visible:
			aim_view.ignore_until_up = false
		return
	if pos.distance_to(pointer_start) <= Controls.DEADZONE and hold_time < Controls.HOLD:
		press_attack(true)

func _unhandled_input(_event: InputEvent) -> void:
	pass

func _input(event: InputEvent) -> void:
	if busy or input_blocked or aim_view.visible or body_view.visible or hud.part_box.visible or s.is_empty():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var step := Vector2i.ZERO
		match event.physical_keycode:
			KEY_W, KEY_UP: step = Vector2i.UP
			KEY_S, KEY_DOWN: step = Vector2i.DOWN
			KEY_A, KEY_LEFT: step = Vector2i.LEFT
			KEY_D, KEY_RIGHT: step = Vector2i.RIGHT
			KEY_SPACE, KEY_J:
				get_viewport().set_input_as_handled()
				press_attack()
				return
			KEY_C: follow()
			KEY_ESCAPE: map_requested.emit()
		if step != Vector2i.ZERO:
			get_viewport().set_input_as_handled()
			_step(step)


func _try_stick_step() -> void:
	if not stick_on or busy or input_blocked:
		return
	var delta: Vector2 = pointer_last - pointer_start
	if delta.length() <= Controls.DEADZONE:
		return
	_step(Controls.card_dir(delta))


func _step(step: Vector2i) -> void:
	if busy or input_blocked or s.is_empty() or step == Vector2i.ZERO:
		return
	var h := hero()
	if not Clock.is_ready(s, h):
		return
	var dest: Vector2i = h.pos + step
	var why := Chapters.blocked(s, dest)
	if why != "":
		_refresh()
		hud.info.text = why + "\n" + hud.info.text
		hud.settle_info()
		return
	_run([{"type": "move", "id": sel_id, "path": [dest]}])


func _start_snap() -> void:
	last_gesture = "stick"
	stick_on = false
	stick_vis = true
	stick_from = stick_knob
	if stick_from == Vector2.ZERO:
		stick_from = (pointer_last - pointer_start).limit_length(36.0)
	stick_snap = Controls.SNAP
	stick_fade = 0.0
	stick_alpha = 1.0
	if touch_view:
		touch_view.queue_redraw()


func open_aim(target: Dictionary) -> void:
	super.open_aim(target)
	if aim_view == null:
		return
	var line := ""
	if not target.is_empty():
		line = Climate.aim_marks_line(s, target)
	aim_view.note = line
	aim_view.queue_redraw()


func _on_aim_cancelled() -> void:
	skill = ""
	picked = null
	_refresh()


func press_attack(from_tap := false) -> void:
	last_gesture = "strike"
	if busy or input_blocked or _overlay_up() or s.is_empty() or s.continuity.phase == "downed":
		return
	var h := hero()
	if from_tap and not Controls.can_strike(s, h):
		return
	if not Clock.is_ready(s, h):
		_refresh()
		hud.info.text = "尚未就绪\n" + hud.info.text
		hud.settle_info()
		return
	var action: Dictionary = Controls.strike_action(h)
	var chase: Dictionary = Controls.followup_aim(s, h, "strike", action.target)
	if not chase.is_empty():
		skill = "strike"
		picked = action.target
		open_aim(chase)
		return
	_run([action])


func use_radial(d: Vector2i) -> void:
	if busy or input_blocked or aim_view.visible or body_view.visible or hud.part_box.visible or s.is_empty() or s.continuity.phase == "downed":
		return
	var result: Dictionary = Controls.slot_action(s, profile, d)
	if not result.ok:
		_refresh()
		hud.info.text = str(result.get("why", "无法释放")) + "\n" + hud.info.text
		hud.settle_info()
		return
	var action: Dictionary = result.action
	var chase: Dictionary = Controls.followup_aim(s, hero(), str(action.get("skill", "")), action.get("target", null))
	if not chase.is_empty():
		skill = str(action.skill)
		picked = action.target
		open_aim(chase)
		return
	_run([action])


func radial_labels() -> Dictionary:
	var out := {"up": "上", "down": "下", "left": "左", "right": "右"}
	if profile.is_empty():
		return out
	var slots: Dictionary = Growth.radial_of(profile)
	for key in out:
		var skill: String = slots[key]
		if skill != "" and db.skills.has(skill):
			out[key] = db.skills[skill].name
		elif skill == "":
			out[key] = "空"
	return out


func skill_targets(u: Dictionary, sk_id: String) -> Array:
	return Session.targets(s, u, sk_id)

func _refresh() -> void:
	if s.is_empty():
		return
	super._refresh()
	var phase: String = s.continuity.phase
	var h := hero()
	var label: String = {"explore": "探索", "combat": "战斗", "downed": "倒下待救援"}[phase]
	var ready: String = "就绪" if Clock.is_ready(s, h) else "冷却%.1f" % maxf(0.0, Clock.ready_at(h) - Clock.time_of(s))
	var style: String = str({"rapid_thought": "子弹时间", "auto_cast": "自动释放", "skill_link": "技能连携"}.get(Growth.playstyle_of(profile), "即时"))
	var chapter := (" · " + Chapters.title(s)) if Chapters.has_track(s) else ""
	hud.top.text = "%s%s (%d,%d) 轮%d %s\nHP%d/%d 专%d 温%+d · %s\n敌视3格·墙挡 参战%d" % [label, chapter, h.pos.x, h.pos.y, s.round, ready, h.hp, h.max_hp, h.focus, h.temp, style, s.continuity.engaged.size()]
	if Zones.current(s) != Zones.OVERWORLD:
		hud.top.text = Zones.title(s) + " · " + hud.top.text
	elif s.get("scenery", "") == Scenery.ID:
		hud.top.text = Scenery.area(h.pos) + " · " + hud.top.text
	hud.map_btn.text = "营地"
	hud.end_btn.visible = false
	hud.end_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if skill_scroll != null:
		skill_scroll.visible = false
		skill_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.skill_box.visible = false
	var marks: Array = []
	for id in Runtime.active_ids(s):
		marks.append(Skills.display_name(id) + "中")
	if not marks.is_empty():
		hud.top.text += "\n持续：" + "、".join(marks)
	hud.info.text = hud.info.text.replace("逐格点(或拖)出路线", "轻点出重击，拉动为虚拟摇杆")
	hud.info.text = hud.info.text + "\n轻点屏幕对面前一格重击；面前没有可打目标时轻点不会出招。空地拉动虚拟摇杆移动，松开回正并停下。按住0.5秒打开四向技能槽，滑向方向松手释放。C归中；右键拖动浏览。方向键或WASD也可走，空格或J攻击。格上「湿」是积水或临时湿，「潮」是强潮不是积水，「热」是强热；「电」只标导电结构。单位上「湿」「热」「松」「破」「裸」表示甲湿了、过热、松动、露出破绽，或甲脱落后部位裸露；瞄准打中裸露的手、脚或头后会标「手残」「脚残」「头残」，残标随倒数消失，不是永久封印。有破绽或裸露部位时再点会进入瞄准。站在热格或湿地时体温和护甲会慢慢跟着变。甲脱落后那一件会留在格上，走近或点附近提示可拾进库存，不会自动穿上。"
	_append_inspect_tells()
	_refresh_climate()
	if Haze.has_at(s, h.pos):
		hud.info.text = "你站在毒雾里，会中毒微伤，营地休整后解除。\n" + hud.info.text
	var local := Climate.local_hint(s, h.pos)
	if local != "" and local not in str(hud.info.text):
		hud.info.text = local + "\n" + hud.info.text
	if Runtime.has(s, "environment_mimic") and h.id == "hero":
		hud.info.text = "储能%s · 汲取冷却%d轮。附近水洼/燃烧/土会出现汲取提示；释放用拟态原技，照付原技代价。\n" % [Mimic.NAMES[Mimic.charge(s)], maxi(0, int(s.rpg.get("mimic_ready", 0)) - s.round)] + hud.info.text
	_refresh_prompts()
	hud.settle_info()



func _set_ground(cells: Array) -> void:
	var g: Dictionary = Climate.preview_marks(s, db, cells)
	board.burn_cells = g.burn
	board.mud_cells = g.mud
	board.wet_cells = g.wet
	board.heat_cells = g.heat
	board.damp_cells = g.damp
	board.steam_cells = g.steam


func _ground_line() -> String:
	var bits: Array = []
	if not board.burn_cells.is_empty():
		bits.append("橙字「火」:这格已有火焰地板")
	if not board.mud_cells.is_empty():
		bits.append("褐字「泥」:走进去更费步")
	if not board.wet_cells.is_empty():
		bits.append("蓝字「湿」:这格是积水或临时湿")
	if not board.damp_cells.is_empty():
		bits.append("蓝字「潮」:这格潮但不是积水")
	if not board.heat_cells.is_empty():
		bits.append("「热」:这格足够热")
	if not board.steam_cells.is_empty():
		bits.append("「汽」:火蒸湿留下的短汽")
	if bits.is_empty():
		return ""
	return "\n" + "。".join(bits) + "。"



func _append_inspect_tells() -> void:
	if inspect_id == "" or s.is_empty() or hud == null:
		return
	var u = Rules.unit(s, inspect_id)
	if u == null or int(u.get("hp", 0)) <= 0:
		return
	var line := Climate.inspect_marks_line(s, u)
	if line == "" or line in str(hud.info.text):
		return
	var text := str(hud.info.text)
	var hook := "点「装备」看人体轮廓"
	var at := text.find(hook)
	if at >= 0:
		var end := at + hook.length()
		hud.info.text = text.substr(0, end) + "\n" + line + text.substr(end)
	else:
		hud.info.text = line + "\n" + text


func _refresh_climate() -> void:
	if s.is_empty() or board == null:
		return
	var marks: Dictionary = Climate.marks(s)
	board.wet_cells = marks.wet
	board.heat_cells = marks.heat
	board.damp_cells = marks.damp
	board.steam_cells = marks.steam
	board.unit_tells = Climate.field_mark_map(s)
	if board.has_method("queue_redraw"):
		board.queue_redraw()


func _refresh_prompts() -> void:
	if prompt_box == null:
		return
	for child in prompt_box.get_children():
		child.queue_free()
	if s.is_empty() or input_blocked or s.continuity.phase == "downed":
		return
	var h := hero()
	if h == null or h.id != "hero":
		return
	if s.continuity.phase == "combat" and OpenAct.is_open(s, h):
		var mend := Button.new()
		mend.name = "OpenMend"
		mend.text = "修整"
		mend.custom_minimum_size = Vector2(120, 36)
		mend.disabled = busy or h.acted or not Clock.is_ready(s, h)
		mend.pressed.connect(func(): _run([{"type": "wait", "id": "hero"}]))
		prompt_box.add_child(mend)
		_place_prompt(mend, h.pos, Vector2(0, -28))
	var cells: Array = [h.pos]
	for d in Board.DIRS:
		cells.append(h.pos + d)
	if Runtime.has(s, "environment_mimic"):
		var extra := Mimic.action(s)
		if extra != "" and db.skills.has(extra):
			var release := Button.new()
			release.name = "MimicRelease"
			release.text = "释放·" + str(db.skills[extra].name)
			release.custom_minimum_size = Vector2(120, 36)
			release.disabled = busy or not Clock.is_ready(s, h)
			release.pressed.connect(func(): _on_skill(extra))
			prompt_box.add_child(release)
			_place_prompt(release, h.pos, Vector2(0, -28))
		for at in cells:
			var kind := Mimic.source(s, at)
			if kind == "":
				continue
			var button := Button.new()
			button.text = "汲取%s(%d,%d)" % [Mimic.NAMES[kind], at.x, at.y]
			button.custom_minimum_size = Vector2(120, 36)
			button.disabled = busy or h.acted or Mimic.charge(s) != "" or s.round < int(s.rpg.get("mimic_ready", 0)) or h.focus < 1 or (kind == "fire" and Runtime.level(s, "environment_mimic") < 5) or (kind == "earth" and Runtime.level(s, "environment_mimic") < 10)
			var target: Vector2i = at
			button.pressed.connect(func(): _run([{"type": "absorb", "id": "hero", "target": target}]))
			prompt_box.add_child(button)
			_place_prompt(button, at, Vector2(0, -20))
	for at in Loot.reachable(s, h.pos):
		var pile: Array = Loot.items_at(s, at)
		if pile.is_empty():
			continue
		var button := Button.new()
		button.text = "拾取%s" % Loot.label(str(pile[0].kind))
		button.custom_minimum_size = Vector2(120, 36)
		button.disabled = busy
		var target: Vector2i = at
		button.pressed.connect(func(): _run([{"type": "loot", "id": "hero", "target": target}]))
		prompt_box.add_child(button)
		_place_prompt(button, at, Vector2(0, 24))


func _show_open_act(events: Array) -> void:
	if hud == null or events == null:
		return
	var wrote := false
	for e in events:
		if not e is Dictionary or str(e.get("t", "")) != "text":
			continue
		var line := str(e.get("s", ""))
		if line == AI.MEND_DIVERT_TELL or line in [OpenAct.RECOVER_TELL, OpenAct.COUNTER_TELL, OpenAct.FLEE_TELL]:
			hud.info.text = line + "\n" + hud.info.text
			wrote = true
	if wrote:
		hud.settle_info()


func _place_prompt(button: Button, cell: Vector2i, shift: Vector2) -> void:
	var local: Vector2 = Vector2(cell) * 44.0 + Vector2(22, 8) + shift
	var world: Vector2 = board.to_global(local)
	button.position = world - prompt_box.global_position - Vector2(button.custom_minimum_size.x * 0.5, 0)
	button.z_index = 9


func _tap(c: Vector2i, from_drag := false) -> void:
	var h := hero()
	if skill != "" and not from_drag and c.x >= 0 and not c in skill_targets(h, skill):
		var why := Session.target_error(s, h, skill, c)
		inspect_tile = null
		_refresh()
		if why != "":
			hud.info.text = why + "\n" + hud.info.text
			hud.settle_info()
		return
	super._tap(c, from_drag)

func _on_skill(id: String) -> void:
	if busy:
		return
	var why := Session.skill_block_reason(s, hero(), id)
	if why != "":
		_refresh()
		hud.info.text = why + "\n" + hud.info.text
		hud.settle_info()
		return
	super._on_skill(id)

func _run(actions: Array) -> void:
	if busy or input_blocked or s.continuity.phase == "downed":
		return
	busy = true
	var events := []
	var error := ""
	var from := Zones.current(s)
	for action in actions:
		var result := Session.apply(s, profile, action)
		if not result.ok:
			error = result.get("why", "操作不合法")
			break
		events.append_array(result.ev)
	_show_open_act(events)
	if not persist.call():
		busy = false
		return
	if Zones.current(s) != from:
		camera_ready = false
		inspect_tile = null
		inspect_id = ""
		inspect_skill = ""
		route.clear()
		picked = null
		skill = ""
		# 换图后不再把地上走过来的路线在新地图上重放，避免越界刷新和画面停在旧坐标。
		# 落点当地提示浮字属于新区，要留下来立刻出，不必再走一步。
		var land: Vector2i = hero().pos
		var kept := []
		for e in events:
			if e is Dictionary and e.get("t") == "text" and str(e.get("s", "")).contains("异空间"):
				kept.append(e)
			elif e is Dictionary and str(e.get("t", "")) == "tile_text" and e.get("c") == land:
				kept.append(e)
		events = kept
		board.sync()
		follow()
	await Anim.play(self, events, gen)
	board.sync()
	busy = false
	route.clear()
	skill = ""
	picked = null
	_next_unit()
	follow()
	_refresh()
	if Zones.current(s) != from:
		for e in events:
			if e.get("t") == "text" and str(e.get("s", "")).contains("异空间"):
				hud.info.text = str(e.s) + "\n" + hud.info.text
				hud.settle_info()
				break
	if error != "":
		hud.info.text = error + "\n" + hud.info.text

func _on_end() -> void:
	if busy or input_blocked or s.continuity.phase == "downed":
		return
	busy = true
	var events := Session.end_turn(s, profile)
	_show_open_act(events)
	if not persist.call():
		busy = false
		return
	await Anim.play(self, events, gen)
	board.sync()
	busy = false
	route.clear()
	_refresh()
	follow()

func _check_over() -> void:
	pass

func undo() -> void:
	_run([{"type": "undo", "id": sel_id}])

func _summon() -> void:
	if busy or input_blocked or s.continuity.phase != "combat" or aim_view.visible or hud.part_box.visible:
		return
	var error := Runtime.summon(s)
	if error != "":
		hud.info.text = error
		return
	Session.detect(s)
	Session.settle(s, profile)
	if persist.call():
		board.sync()
		_refresh()
