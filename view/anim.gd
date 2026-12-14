## 事件播放:按顺序把规则事件变成滑动/飘字/震屏/顿帧。不改规则状态。
## 计时用 Time.get_ticks_msec,避免 main 未开 _process 时 get_process_delta_time=0 导致 busy 永真卡死。
extends RefCounted

const Fmt = preload("res://view/fmt.gd")
const Rules = preload("res://core/rules.gd")

static func play(m: Node, ev: Array, my: int) -> void:
	var fb: Dictionary = m.db.config.feedback
	var dt: float = fb.anim_ms / 1000.0
	# 地块/文本类事件合并顿帧,避免火蔓延等刷屏把回合拖死
	var soft := 0
	for e in ev:
		if my != m.gen:
			return
		match e.t:
			"move":
				for p in e.path:
					await _slide(m, e.id, Vector2(p), dt, my)
			"knock":
				await _slide(m, e.id, Vector2(e.to), dt * 0.7, my)
				if e.wall:
					m.board.shake = fb.shake_px * 1.5
			"split":
				m.board.sync()
			"dmg":
				m.board.shake = fb.shake_px
				m.board.add_float(m.board.disp.get(e.id, Vector2.ZERO), Fmt.float_text(m.db, e, m.detailed), Color.WHITE if e.n > 0 else Color.GRAY)
				await _wait(m, fb.hitstop_ms / 1000.0, my)
			"cast":
				var caster = Rules.unit(m.s, e.id)
				m.hud.info.text = "%s 使用 %s" % [caster.name if caster != null else e.id, e.skill]
				await _wait(m, dt, my)
			"tile", "tile_text":
				var t2: String = Fmt.float_text(m.db, e, m.detailed)
				if t2 != "" and e.has("c"):
					m.board.add_float(Vector2(e.c), t2, Color.ORANGE)
				soft += 1
				if soft >= 3:
					soft = 0
					await _wait(m, dt * 0.25, my)
			_:
				var t: String = Fmt.float_text(m.db, e, m.detailed)
				var big: bool = bool(e.get("big", false))
				if t != "" and e.has("id"):
					var col := Color(1, 0.95, 0.55) if big else Color.YELLOW
					m.board.add_float(m.board.disp.get(e.id, Vector2.ZERO) + Vector2(0, 0.4), t, col, big)
					await _wait(m, dt * (1.15 if big else 0.5), my)
				elif t != "" and e.has("c"):
					m.board.add_float(Vector2(e.c), t, Color.ORANGE, big)
					await _wait(m, dt * (1.15 if big else 0.5), my)
	m.board.sync()

static func _slide(m: Node, id: String, to: Vector2, sec: float, my: int) -> void:
	var from: Vector2 = m.board.disp.get(id, to)
	var t0: int = Time.get_ticks_msec()
	var dur: int = maxi(int(sec * 1000.0), 1)
	while my == m.gen:
		var elapsed: int = Time.get_ticks_msec() - t0
		var k: float = minf(float(elapsed) / float(dur), 1.0)
		m.board.disp[id] = from.lerp(to, k)
		if elapsed >= dur:
			break
		await m.get_tree().process_frame

static func _wait(m: Node, sec: float, my: int) -> void:
	var t0: int = Time.get_ticks_msec()
	var dur: int = maxi(int(sec * 1000.0), 1)
	while my == m.gen and Time.get_ticks_msec() - t0 < dur:
		await m.get_tree().process_frame
