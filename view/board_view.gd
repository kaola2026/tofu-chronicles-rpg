## 棋盘绘制:只读 state + 叠加层(可移动格/目标格/预览),外加飘字与震屏。不改规则状态。
extends Node2D

const CELL := 56
const FLOAT_W := 160
const TEAM_COL := {"player": Color("#4a90d9"), "enemy": Color("#c0504d")}
const PART_CH := {"head": "头", "torso": "躯", "arm": "手", "leg": "脚"}
const PART_ORDER := ["head", "torso", "arm", "leg"]
const INNER_COL := Color("#c08020")
const BARE_VITAL_COL := Color("#d0204a")
const BARE_LIMB_COL := Color("#b03cc8")
const TELL_COL := {"凹": Color("#3d6f9a"), "撬": Color("#c45a18"), "破": Color("#6e2430")}
const Db = preload("res://core/db.gd")
const C = preload("res://core/combat.gd")

var s: Dictionary
var db: Dictionary
var disp := {}           # id -> Vector2 显示位置(格坐标,可插值)
var move_cells := []
var path_cells: Array = []
var green_cells := []    # 查看敌人:移动范围
var threat_all := []     # 技能威胁区(移动+射程)
var threat_now := []     # 原地射程(深红)
var target_cells := []
var picked = null        # 已点选的目标格
var sel_id := ""         # 选中的我方单位(白框)
var tile_ghost := []     # 预览:受影响地块
var ghost := {}          # 预览:id -> 落点格
var slide_cells: Array = []  # 预览:冰滑经过的格(含落点)
var volt_cells: Array = []   # 预览:连通水面/避雷针(不是只湿)
var volt_ids: Array = []     # 预览:铁甲等导电单位(湿身不算)
var burn_cells: Array = []   # 预览:{c, text} 已有火焰地板
var mud_cells: Array = []    # 预览:泥地(减速)
var wet_cells: Array = []    # 预览:积水或临时湿。纯湿格不跟电叠在同一格上。
var heat_cells: Array = []   # 强热且当前没有火焰时标「热」。
var damp_cells: Array = []   # 强潮且不是积水/临时湿时标「潮」。
var steam_cells: Array = []  # 火蒸湿留下的短汽。
var unit_tells := {}     # id -> ["湿","热","松","破","裸"]，干温完好的单位不进表。
var floats := []         # {p, text, col, t}
var shake := 0.0
var font: Font
var origin := Vector2(16, 84)  # 震屏基准;fit_in 写入,避免盖住底栏

func _ready() -> void:
	font = ThemeDB.fallback_font

func sync() -> void:
	for u in s.units:
		disp[u.id] = Vector2(u.pos)
	queue_redraw()

## 把整块棋盘缩进 rect,不越过 HUD 底栏(互不遮挡)。
func fit_in(rect: Rect2) -> void:
	if s.is_empty() or rect.size.x < 8.0 or rect.size.y < 8.0:
		return
	var need := Vector2(float(s.w) * CELL, float(s.h) * CELL)
	var sc: float = minf(1.0, minf(rect.size.x / need.x, rect.size.y / need.y))
	scale = Vector2(sc, sc)
	var drawn := need * sc
	origin = Vector2(rect.position.x + maxf(0.0, (rect.size.x - drawn.x) * 0.5), rect.position.y)
	position = origin

func cell_at(local: Vector2) -> Vector2i:
	var c := Vector2i(floori(local.x / CELL), floori(local.y / CELL))
	return c if c.x >= 0 and c.y >= 0 and c.x < s.w and c.y < s.h else Vector2i(-1, -1)

func add_float(c: Vector2, text: String, col: Color, big: bool = false) -> void:
	floats.append({"p": c * CELL + Vector2(CELL / 2.0, 8), "text": text, "col": col, "t": 0.0, "big": big, "life": 1.7 if big else 1.1})

func _process(dt: float) -> void:
	for f in floats:
		f.t += dt
		f.p.y -= 30 * dt
	floats = floats.filter(func(f): return f.t < float(f.get("life", 1.1)))
	shake = maxf(shake - dt * 30, 0)
	position = origin + Vector2(randf_range(-shake, shake), randf_range(-shake, shake))
	queue_redraw()

func _draw() -> void:
	if s.is_empty():
		return
	for y in s.h:
		for x in s.w:
			_draw_tile(Vector2i(x, y))
	for c in green_cells:
		draw_rect(_r(c).grow(-3), Color(0.3, 0.9, 0.35, 0.4))
		draw_rect(_r(c).grow(-5), Color(0.55, 1, 0.55, 0.9), false, 2)
	for c in threat_all:
		draw_rect(_r(c).grow(-3), Color(1, 0.25, 0.2, 0.22))
	for c in threat_now:
		draw_rect(_r(c).grow(-3), Color(0.85, 0.05, 0.05, 0.4))
	for c in move_cells:
		draw_rect(_r(c).grow(-3), Color(0.4, 0.7, 1, 0.35))
	var pi := 0
	for c in path_cells:
		pi += 1
		draw_rect(_r(c).grow(-2), Color(1, 0.85, 0.2, 0.45))
		draw_rect(_r(c).grow(-2), Color(1, 0.75, 0.1), false, 3)
		draw_string(font, Vector2(c) * CELL + Vector2(0, 18), str(pi), HORIZONTAL_ALIGNMENT_CENTER, CELL, 16, Color.WHITE)
	for c in target_cells:
		draw_rect(_r(c).grow(-3), Color(1, 0.3, 0.3, 0.9), false, 3)
	if picked != null:
		draw_rect(_r(picked).grow(-1), Color.YELLOW, false, 4)
	for c in s.get("ground_eggs", {}):
		draw_circle(_r(c).get_center(), 9, Color("#f3e9c6"))
	# 掷出的武器:灰色菱形;金属武器=避雷针(黄边+"避雷")
	for c in s.get("ground_items", {}):
		var ctr := _r(c).get_center() + Vector2(14, -14)
		var rod := preload("res://core/track.gd").rod_at(s, db, c)
		draw_colored_polygon(PackedVector2Array([ctr + Vector2(0, -8), ctr + Vector2(8, 0), ctr + Vector2(0, 8), ctr + Vector2(-8, 0)]), Color("#b8c0c8"))
		if rod:
			draw_polyline(PackedVector2Array([ctr + Vector2(0, -8), ctr + Vector2(8, 0), ctr + Vector2(0, 8), ctr + Vector2(-8, 0), ctr + Vector2(0, -8)]), Color.YELLOW, 2)
			draw_string(font, Vector2(c) * CELL + Vector2(CELL - 30, 12), "避雷", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.YELLOW)
	for u in s.units:
		if u.hp > 0:
			_draw_unit(u)
	for c in tile_ghost:
		draw_rect(_r(c).grow(-10), Color(1, 1, 0.3, 0.9), false, 2)
	# 湿先画。泥/火/滑盖住同一格时沿用原叠标;电只画结构性导电,纯湿格不跟电叠。
	for c in wet_cells:
		if c in volt_cells:
			continue
		_glyph_cell(c, "湿", Color(0.12, 0.32, 0.78, 0.46), Color(0.28, 0.55, 0.98, 0.95), Color(0.9, 0.95, 1), Color(0.02, 0.06, 0.18))
	for c in mud_cells:
		_glyph_cell(c, "泥", Color(0.45, 0.32, 0.14, 0.42), Color(0.78, 0.58, 0.28, 0.95), Color(0.98, 0.9, 0.7), Color(0.18, 0.1, 0.04))
	for b in burn_cells:
		_glyph_cell(b.c, str(b.get("text", "火")), Color(1, 0.42, 0.08, 0.42), Color(1, 0.62, 0.18, 0.95), Color(1, 0.95, 0.8), Color(0.28, 0.08, 0.02))
	for c in slide_cells:
		_glyph_cell(c, "滑", Color(0.55, 0.86, 0.98, 0.38), Color(0.72, 0.94, 1, 0.95), Color(0.9, 0.98, 1), Color(0.06, 0.14, 0.24))
	var burning := {}
	for b in burn_cells:
		if b is Dictionary and b.has("c"):
			burning[b.c] = true
	for c in heat_cells:
		if burning.has(c):
			continue
		_glyph_cell(c, "热", Color(0.85, 0.22, 0.08, 0.32), Color(0.95, 0.4, 0.12, 0.9), Color(1, 0.92, 0.8), Color(0.28, 0.06, 0.02))
	for c in damp_cells:
		if c in wet_cells:
			continue
		_glyph_cell(c, "潮", Color(0.1, 0.4, 0.42, 0.32), Color(0.3, 0.7, 0.68, 0.9), Color(0.86, 0.98, 0.96), Color(0.02, 0.12, 0.14))
	for c in steam_cells:
		_glyph_cell(c, "汽", Color(0.72, 0.76, 0.8, 0.3), Color(0.88, 0.9, 0.92, 0.9), Color(0.96, 0.97, 0.98), Color(0.16, 0.18, 0.2))
	for c in volt_cells:
		_glyph_cell(c, "电", Color(0.95, 0.82, 0.2, 0.4), Color(1, 0.95, 0.45, 0.95), Color(1, 0.98, 0.8), Color(0.2, 0.14, 0.02))
	for id in ghost:
		var from: Vector2 = disp.get(id, Vector2(ghost[id])) * CELL + Vector2(CELL, CELL) / 2
		var to: Vector2 = Vector2(ghost[id]) * CELL + Vector2(CELL, CELL) / 2
		draw_line(from, to, Color.YELLOW, 3)
		draw_rect(_r(ghost[id]).grow(-8), Color(1, 1, 0, 0.8), false, 2)
	for f in floats:
		var big: bool = bool(f.get("big", false))
		var sz := 22 if big else 16
		var w := float(FLOAT_W)
		var a: float = clampf((1.9 if big else 1.6) - f.t * (1.05 if big else 1.5), 0, 1)
		var col: Color = Color(1, 0.97, 0.72) if big else f.col
		draw_string_outline(font, f.p - Vector2(w / 2.0, 0), f.text, HORIZONTAL_ALIGNMENT_CENTER, w, sz, 4, Color(0, 0, 0, a))
		draw_string(font, f.p - Vector2(w / 2.0, 0), f.text, HORIZONTAL_ALIGNMENT_CENTER, w, sz, Color(col, a))

func _r(c) -> Rect2:
	return Rect2(Vector2(c) * CELL, Vector2(CELL, CELL))

## 与湿/燃/汽同一套:半透明填色、描边、居中短字。
func _glyph_cell(c: Vector2i, text: String, fill: Color, edge: Color, ink: Color, shade: Color) -> void:
	draw_rect(_r(c).grow(-8), fill)
	draw_rect(_r(c).grow(-8), edge, false, 2)
	var p := Vector2(c) * CELL + Vector2(0, 20)
	draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_CENTER, CELL, 14, 3, shade)
	draw_string(font, p, text, HORIZONTAL_ALIGNMENT_CENTER, CELL, 14, ink)

func _draw_tile(c: Vector2i) -> void:
	var t: Dictionary = s.tiles[c.y][c.x]
	draw_rect(_r(c).grow(-1), Color(db.tiles[t.type].color))
	var st := []
	if t.st.has("wet"):
		draw_rect(_r(c).grow(-4), Color(0.3, 0.6, 1, 0.6), false, 2)
	if t.st.has("fire"):
		draw_rect(_r(c).grow(-6), Color(1, 0.45, 0.1, 0.75))
		st.append("火")
	if t.st.has("rubble"):
		st.append("碎石")
	if db.tiles[t.type].has("label"):
		st.append(db.tiles[t.type].label)
	if not st.is_empty():
		draw_string(font, Vector2(c) * CELL + Vector2(4, CELL - 6), " ".join(st), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.8))

static func hp_bar_rect(origin: Vector2) -> Rect2:
	return Rect2(origin + Vector2(4, CELL - 8), Vector2(CELL - 8, 5))

static func _sorted_parts(parts: Array) -> Array:
	var out: Array = parts.duplicate()
	out.sort_custom(func(a, b): return PART_ORDER.find(str(a)) < PART_ORDER.find(str(b)))
	return out

static func _chip(prefix: String, parts: Array) -> String:
	var chip := prefix
	for p in _sorted_parts(parts):
		chip += str(PART_CH.get(p, ""))
	return chip

static func _glyph(fnt: Font, baseline: Vector2, text: String, size: int) -> Rect2:
	var w := fnt.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var top := baseline.y - fnt.get_ascent(size)
	return Rect2(baseline.x, top, w, fnt.get_ascent(size) + fnt.get_descent(size))

## 凹/撬/破贴在格子顶上,字形刚好包住,给下面的名字留空。
static func _tight_top(origin: Vector2, fnt: Font, specs: Array) -> Array:
	var fs := 10
	var ascent := fnt.get_ascent(fs)
	var descent := fnt.get_descent(fs)
	var baseline_y := origin.y + ascent
	var x := origin.x + 1.0
	var badges: Array = []
	for sp in specs:
		var tw: float = fnt.get_string_size(sp.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var w := tw + 2.0
		badges.append({
			"text": sp.text, "color": sp.color, "size": fs,
			"rect": Rect2(x, baseline_y - ascent, w, ascent + descent),
			"baseline": Vector2(x + 1.0, baseline_y),
		})
		x += w
	return badges

## 一排徽章,底边停在 limit_y。排不下就缩小,仍不压过这条线。
static func _row(origin: Vector2, fnt: Font, specs: Array, limit_y: float) -> Array:
	var fs := 12
	var badges: Array = []
	while fs >= 10:
		var ascent := fnt.get_ascent(fs)
		var descent := fnt.get_descent(fs)
		var baseline_y := limit_y - 2.0 - descent
		var top := baseline_y - ascent - 1.0
		# 底边多 1px,接住字形抗锯齿,仍停在血条上沿之前
		var h := baseline_y + descent + 2.0 - top
		var x := origin.x + 1.0
		badges = []
		for sp in specs:
			var tw: float = fnt.get_string_size(sp.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var w := tw + 2.0
			badges.append({
				"text": sp.text, "color": sp.color, "size": fs,
				"rect": Rect2(x, top, w, h),
				"baseline": Vector2(x + 1.0, baseline_y),
			})
			x += w
		if x <= origin.x + CELL - 1.0:
			break
		fs -= 1
	return badges

## 有「里/裸」或凹/撬/破时排名字、状态和徽章。无徽章则 marks=false,其它字位置不动。
## 徽章字形停在血条上沿之上。凹撬破另起一行,不盖住琥珀「里」。
static func mark_layout(origin: Vector2, fnt: Font, bare: Array, inner: Array, status: String, unit_name: String, stages: Variant = null) -> Dictionary:
	var stage_map: Dictionary = stages if typeof(stages) == TYPE_DICTIONARY else {}
	var stage_specs: Array = []
	for word in ["凹", "撬", "破"]:
		var parts: Array = stage_map.get(word, [])
		if parts.is_empty():
			continue
		stage_specs.append({"text": _chip(word, parts), "color": TELL_COL[word]})
	if bare.is_empty() and inner.is_empty() and stage_specs.is_empty():
		return {"marks": false}
	var r := Rect2(origin + Vector2(6, 6), Vector2(CELL - 12, CELL - 12))
	var bar := hp_bar_rect(origin)
	var low_specs: Array = []
	if not bare.is_empty():
		var vital := "head" in bare or "torso" in bare
		low_specs.append({"text": _chip("裸", bare), "color": BARE_VITAL_COL if vital else BARE_LIMB_COL})
	if not inner.is_empty():
		low_specs.append({"text": _chip("里", inner), "color": INNER_COL})
	var specs: Array = low_specs if not low_specs.is_empty() else stage_specs
	var badges: Array = _row(origin, fnt, specs, bar.position.y)
	var above: Array = []
	if not low_specs.is_empty() and not stage_specs.is_empty():
		above = _tight_top(origin, fnt, stage_specs)
	var baseline_y: float = badges[0].baseline.y
	var fs: int = int(badges[0].size)
	var name_anchor: Dictionary = above[0] if not above.is_empty() else badges[0]
	var name_size := 15
	var name_y: float = name_anchor.rect.position.y - 2.0 - fnt.get_descent(name_size)
	var st := status
	var st_size := fs
	var st_pos := Vector2.ZERO
	var st_on_name := false
	var badge_end: float = badges[badges.size() - 1].rect.end.x
	if st != "":
		var sw: float = fnt.get_string_size(st, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if badge_end + 2.0 + sw <= origin.x + CELL - 1.0:
			st_pos = Vector2(badge_end + 2.0, baseline_y)
		else:
			st_on_name = true
			st_size = 11
			var fitted := false
			for ns in [15, 14, 13, 12, 11]:
				for ss in [11, 10]:
					var nw: float = fnt.get_string_size(unit_name, HORIZONTAL_ALIGNMENT_LEFT, -1, ns).x
					sw = fnt.get_string_size(st, HORIZONTAL_ALIGNMENT_LEFT, -1, ss).x
					if nw + 2.0 + sw <= CELL - 2.0:
						name_size = ns
						st_size = ss
						fitted = true
						break
				if fitted:
					break
			name_y = name_anchor.rect.position.y - 2.0 - fnt.get_descent(name_size)
			sw = fnt.get_string_size(st, HORIZONTAL_ALIGNMENT_LEFT, -1, st_size).x
			st_pos = Vector2(origin.x + CELL - 1.0 - sw, name_y)
	var name_text_w := fnt.get_string_size(unit_name, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x
	var name_pos := Vector2(r.position.x, name_y)
	var name_align := HORIZONTAL_ALIGNMENT_CENTER
	var name_draw_w := r.size.x
	var name_x := r.position.x + (r.size.x - name_text_w) * 0.5
	if st_on_name:
		name_align = HORIZONTAL_ALIGNMENT_LEFT
		name_pos = Vector2(origin.x + 1.0, name_y)
		name_draw_w = -1.0
		name_x = name_pos.x
	var name_top := name_y - fnt.get_ascent(name_size)
	if not above.is_empty():
		# 凹撬破贴在格顶,名字夹在它和「里/裸」之间,不盖住里。
		var floor_y: float = above[0].rect.end.y
		var ceiling: float = badges[0].rect.position.y
		name_size = 10
		for ns in [12, 11, 10]:
			if fnt.get_ascent(ns) + fnt.get_descent(ns) <= ceiling - floor_y:
				name_size = ns
				break
		name_y = floor_y + fnt.get_ascent(name_size)
		if name_y + fnt.get_descent(name_size) > ceiling:
			name_y = ceiling - fnt.get_descent(name_size)
		name_pos.y = name_y
		if st_on_name:
			st_pos.y = name_y
			st_size = mini(st_size, name_size)
		name_text_w = fnt.get_string_size(unit_name, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x
		if st_on_name:
			name_x = name_pos.x
		else:
			name_x = r.position.x + (r.size.x - name_text_w) * 0.5
	elif name_top < origin.y:
		name_y += origin.y - name_top
		name_pos.y = name_y
		if st_on_name:
			st_pos.y = name_y
	var name_glyph := _glyph(fnt, Vector2(name_x, name_y), unit_name, name_size)
	var status_glyph := Rect2()
	if st != "":
		status_glyph = _glyph(fnt, st_pos, st, st_size)
	if not above.is_empty():
		var stacked: Array = []
		stacked.append_array(above)
		stacked.append_array(badges)
		badges = stacked
	return {
		"marks": true,
		"name_pos": name_pos, "name_align": name_align, "name_w": name_draw_w, "name_size": name_size,
		"name_glyph": name_glyph,
		"status_pos": st_pos, "status_size": st_size, "status_text": st, "status_glyph": status_glyph,
		"badges": badges,
	}

func _draw_unit(u: Dictionary) -> void:
	var p: Vector2 = disp.get(u.id, Vector2(u.pos)) * CELL
	var r := Rect2(p + Vector2(6, 6), Vector2(CELL - 12, CELL - 12))
	var col: Color = TEAM_COL[u.team]
	if u.team == "player" and u.acted:
		col = col.darkened(0.45)
	draw_rect(r, col)
	if u.id == sel_id and u.team == "player":
		draw_rect(r.grow(4), Color.WHITE, false, 3)
	if u.get("egg") != null:
		draw_circle(r.position + Vector2(r.size.x - 6, 8), 6, Color("#f3e9c6"))
	if u.st.has("frozen"):
		draw_rect(r.grow(-4), Color(0.7, 0.9, 1, 0.5))
	# 面朝:边缘小三角;持盾者在面朝一侧画青色粗边 = 会挡正面近战的方向
	var f := Vector2(u.facing)
	if C.has_shield(Db.get_data(), u) and f != Vector2.ZERO:
		var ec := r.get_center() + f * (r.size.x / 2 + 3)
		var half := Vector2(-f.y, f.x) * (r.size.x / 2 + 3)
		draw_line(ec - half, ec + half, Color("#4fd8ff"), 5.0)
	var tip := r.get_center() + f * (r.size.x / 2 + 5)
	var side := Vector2(-f.y, f.x) * 7
	draw_colored_polygon(PackedVector2Array([tip, tip - f * 8 + side, tip - f * 8 - side]), Color.WHITE)
	if u.id in volt_ids:
		draw_rect(r.grow(3), Color(1, 0.95, 0.45), false, 3)
		var vp := r.position + Vector2(r.size.x - 16, 14)
		draw_string_outline(font, vp, "电", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color(0.2, 0.14, 0.02))
		draw_string(font, vp, "电", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 0.98, 0.8))
	if u.st.has("exposed"):
		draw_rect(r.grow(2), Color.YELLOW, false, 3)
	var tpl: Dictionary = Db.get_data().units.get(u.get("tpl", ""), {})
	if tpl.get("boss", false):
		draw_rect(r.grow(-1), Color.GOLD, false, 2.0)
	var tags := []
	var binds := []
	for k in u.st:
		if k.begins_with("bind_"):
			binds.append({"bind_head": "头", "bind_arm": "手", "bind_leg": "脚"}.get(k, ""))
		elif k.begins_with("crip_"):
			pass
		else:
			tags.append({"wet": "湿", "burning": "燃", "exposed": "破", "shocked": "电", "rooted": "缠", "anchored": "根", "frozen": "冻", "chilled": "冷", "blind": "盲", "opened": "敞",
				"guard_stance": "挡", "ward_vitals": "护", "covering": "掩", "dodge_next": "闪", "riposte": "反"}.get(k, ""))
	var has_part := func(bp): return preload("res://core/binds.gd").has_part(db, u, bp)
	var bare: Array = C.bare_parts(db, u).filter(has_part)
	var inner: Array = C.inner_parts(db, u).filter(has_part)
	var extra = unit_tells.get(str(u.id), [])
	if extra is Array or extra is PackedStringArray:
		for mark in extra:
			var word := str(mark)
			# 单纯潮湿不得标「电」；已有的状态字不重复。甲脱落后的「裸」由部位徽章来画，避免再叠一个字。
			if word == "" or word == "电" or word in tags:
				continue
			if word == "裸" and not bare.is_empty():
				continue
			tags.append(word)
	var unit_name := str(tpl.get("short", "")).strip_edges()
	if unit_name.is_empty():
		unit_name = str(u.name)
		if unit_name.length() > 4:
			unit_name = unit_name.substr(0, 4)
	var lay: Dictionary = mark_layout(p, font, bare, inner, "".join(tags), unit_name, C.tell_map(db, u))
	if lay.marks:
		draw_string(font, lay.name_pos, unit_name, lay.name_align, lay.name_w, lay.name_size, Color.WHITE)
	else:
		var bare_name_size := 15
		for ns in [15, 14, 13, 12, 11, 10]:
			if font.get_string_size(unit_name, HORIZONTAL_ALIGNMENT_LEFT, -1, ns).x <= r.size.x:
				bare_name_size = ns
				break
		draw_string(font, r.position + Vector2(0, 20), unit_name, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, bare_name_size, Color.WHITE)
		draw_string(font, r.position + Vector2(2, 36), "".join(tags), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.YELLOW)
	# 精英/Boss 能打裸露要害时预告"瞄"(对称:他们也会进瞄准小游戏)
	if u.team == "enemy" and preload("res://core/aim.gd").telegraph(s, db, u):
		var ab := Rect2(r.position + Vector2(r.size.x - 18, 18), Vector2(22, 16))
		draw_rect(ab, Color("#c06010"))
		draw_string(font, ab.position + Vector2(1, 13), "瞄", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	if not binds.is_empty():
		var br := Rect2(r.position + Vector2(r.size.x - 14 * binds.size() - 2, -6), Vector2(14 * binds.size() + 2, 15))
		draw_rect(br, Color("#e0702a"))
		draw_string(font, br.position + Vector2(1, 12), "".join(binds), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	var chips: Array = C.cripple_badges(s, u)
	for i in chips.size():
		var lab: String = str(chips[i])
		var tw: float = font.get_string_size(lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		var cr := Rect2(r.position + Vector2(0, -8.0 - float(chips.size() - 1 - i) * 14.0), Vector2(tw + 4.0, 13.0))
		draw_rect(cr, Color("#7a2030"))
		draw_string(font, cr.position + Vector2(2, 11), lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
	# 双血条:灰=已损上限,暗=空,绿=HP。先画,徽章再盖在血条上方,绿条不压字。
	var bar := hp_bar_rect(p)
	var w := bar.size.x / float(u.base_hp)
	draw_rect(bar, Color(0.5, 0.1, 0.1))
	draw_rect(Rect2(bar.position + Vector2(w * u.max_hp, 0), Vector2(w * (u.base_hp - u.max_hp), 5)), Color(0.45, 0.45, 0.45))
	draw_rect(Rect2(bar.position, Vector2(w * u.hp, 5)), Color(0.3, 0.9, 0.3))
	if lay.marks:
		for b in lay.badges:
			draw_rect(b.rect, b.color)
			draw_string(font, b.baseline, b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(b.size), Color.WHITE)
		if str(lay.status_text) != "":
			draw_string(font, lay.status_pos, str(lay.status_text), HORIZONTAL_ALIGNMENT_LEFT, -1, int(lay.status_size), Color.YELLOW)
