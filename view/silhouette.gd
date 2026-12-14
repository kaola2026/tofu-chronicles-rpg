## 人体轮廓:和处决瞄准同一套分区/护甲壳。装备人体视图和瞄准浮层共用。
extends RefCounted

const Aim = preload("res://core/aim.gd")
const BOX := Rect2(90, 150, 300, 420)
const MAT_COL := {
	"leather": Color(0.56, 0.38, 0.20),
	"iron": Color(0.58, 0.60, 0.66),
	"wood": Color(0.46, 0.32, 0.16),
	"cloth": Color(0.42, 0.36, 0.58),
	"chitin": Color(0.50, 0.42, 0.16),
	"stone": Color(0.52, 0.52, 0.50),
	"rubber": Color(0.20, 0.20, 0.22),
	"copper": Color(0.74, 0.44, 0.18)
}

static func to_px(v: Vector2, box: Rect2 = BOX, zoom: Dictionary = {}) -> Vector2:
	var focus := Vector2(0.5, 0.36)
	var sc := 1.0
	if not zoom.is_empty():
		focus = zoom.get("focus", focus)
		sc = float(zoom.get("scale", 1.0))
	var mapped: Vector2 = focus + (v - focus) * sc
	return box.position + mapped * box.size

static func rect_px(r: Rect2, box: Rect2 = BOX, zoom: Dictionary = {}) -> Rect2:
	var a := to_px(r.position, box, zoom)
	var b := to_px(r.end, box, zoom)
	return Rect2(a, b - a)

static func mat_color(mat: String, broken := false) -> Color:
	var c: Color = MAT_COL.get(mat, Color(0.50, 0.50, 0.54))
	if broken:
		return Color(c.r * 0.40, c.g * 0.40, c.b * 0.40, 0.62)
	return Color(c.r, c.g, c.b, 0.96)

static func shell_of(db: Dictionary, eid: String) -> Dictionary:
	var raw: Dictionary = db.aim.get("shells", {}).get(eid, {})
	if not raw.is_empty():
		return raw
	return _fallback(db, eid)

static func _fallback(db: Dictionary, eid: String) -> Dictionary:
	var e: Dictionary = db.equipment.get(eid, {})
	if e.is_empty():
		return {}
	var cover: Dictionary = e.get("cover", {})
	var slot: String = str(e.get("slot", ""))
	var mat: String = str(e.get("material", ""))
	var polys: Array = []
	var gaps: Array = []
	var part := ""
	if cover.has("head") or eid in ["helm", "gorget", "stone_face"]:
		polys.append([[0.38, 0.005], [0.62, 0.005], [0.655, 0.075], [0.61, 0.165], [0.39, 0.165], [0.345, 0.075]])
		if mat in ["iron", "copper", "stone"]:
			gaps.append("eye")
		part = "head"
	if cover.has("torso") or eid in ["plate", "iron", "leather", "bark", "oiled", "general_plate", "silk_mail", "crystal_mail", "holy_robe", "chitin"]:
		if mat in ["iron", "copper", "stone"]:
			polys.append([[0.30, 0.175], [0.70, 0.175], [0.72, 0.50], [0.28, 0.50]])
			gaps.append("seam")
		elif mat == "cloth":
			polys.append([[0.28, 0.17], [0.72, 0.17], [0.70, 0.52], [0.30, 0.52]])
		else:
			polys.append([[0.305, 0.185], [0.695, 0.185], [0.675, 0.495], [0.325, 0.495]])
		part = "torso" if part == "" else part
	if cover.has("arm") or eid in ["gauntlets", "plate", "iron", "general_plate", "chitin", "silk_mail"]:
		polys.append([[0.12, 0.18], [0.28, 0.18], [0.27, 0.50], [0.11, 0.50]])
		polys.append([[0.72, 0.18], [0.88, 0.18], [0.89, 0.50], [0.73, 0.50]])
		if part == "":
			part = "arm"
	if cover.has("leg") or eid in ["greaves", "charm_boots", "general_plate", "iron"]:
		polys.append([[0.32, 0.52], [0.47, 0.52], [0.46, 0.94], [0.31, 0.94]])
		polys.append([[0.53, 0.52], [0.68, 0.52], [0.69, 0.94], [0.54, 0.94]])
		if part == "":
			part = "leg"
	if e.get("block_front", false) or eid in ["shield", "bark_shield", "tower_shield"]:
		polys.append([[0.04, 0.28], [0.22, 0.22], [0.24, 0.58], [0.06, 0.62]])
		if part == "":
			part = "arm"
	if slot == "weapon":
		polys.append([[0.78, 0.08], [0.86, 0.04], [0.90, 0.42], [0.82, 0.46]])
		if part == "":
			part = "arm"
	if slot == "accessory" or eid in ["cloak", "rubber_cloak", "wet_cloak"]:
		if polys.is_empty():
			polys.append([[0.22, 0.14], [0.78, 0.14], [0.82, 0.42], [0.18, 0.42]])
			if part == "":
				part = "torso"
	if polys.is_empty():
		return {}
	var out := {"part": part, "solid": mat in ["leather", "cloth", "wood", "chitin"], "gaps": gaps}
	out.poly = polys[0]
	if polys.size() > 1:
		out.polys = polys
	return out

static func all_polys(sh: Dictionary) -> Array:
	if sh.has("polys"):
		return sh.polys
	if sh.has("poly"):
		return [sh.poly]
	return []

static func poly_has(poly: Array, pt: Vector2) -> bool:
	var n: int = poly.size()
	if n < 3:
		return false
	var inside := false
	var j: int = n - 1
	for i in n:
		var ai := Vector2(float(poly[i][0]), float(poly[i][1]))
		var aj := Vector2(float(poly[j][0]), float(poly[j][1]))
		if ((ai.y > pt.y) != (aj.y > pt.y)) and (pt.x < (aj.x - ai.x) * (pt.y - ai.y) / (aj.y - ai.y + 0.00001) + ai.x):
			inside = not inside
		j = i
	return inside

static func local_to_uv(local: Vector2, box: Rect2 = BOX) -> Vector2:
	return (local - box.position) / box.size

static func gear_at(db: Dictionary, u: Dictionary, local: Vector2, box: Rect2 = BOX) -> String:
	if not box.has_point(local):
		return ""
	var pt := local_to_uv(local, box)
	var eqs: Array = u.get("equip", []).duplicate()
	eqs.reverse()
	for e in eqs:
		var sh: Dictionary = shell_of(db, str(e))
		for poly in all_polys(sh):
			if poly_has(poly, pt):
				return str(e)
	return ""

static func draw_figure(ci: CanvasItem, db: Dictionary, fl: Dictionary, box: Rect2 = BOX, font: Font = null, zoom: Dictionary = {}, style := "", mannequin := false) -> void:
	if font == null:
		font = ThemeDB.fallback_font
	var pr := {"hot": 1.0}
	for z in ["arm_l", "arm_r", "leg_l", "leg_r", "torso", "head", "core"]:
		var part: String = db.aim.zones[z].part
		if not fl.has.get(part, false):
			continue
		if z == "core" and not fl.get("vital_torso", false) and not fl.get("show_core", false):
			continue
		var r := rect_px(Aim.rect(db, z, pr, style), box, zoom)
		var live: bool = part in fl.get("live", [])
		var vital: bool = (z == "core" and fl.get("vital_torso", false)) or (z == "head" and fl.get("vital_head", false))
		var col: Color
		if mannequin:
			col = Color(0.22, 0.22, 0.24, 1)
		else:
			col = Color(0.85, 0.22, 0.22) if vital else (Color(0.72, 0.48, 0.22) if z == "torso" and live else (Color(0.55, 0.56, 0.62) if live else Color(0.38, 0.38, 0.42)))
		ci.draw_rect(r, col)
		ci.draw_rect(r, Color(1, 1, 1, 0.5) if vital and not mannequin else Color(0, 0, 0, 0.55), false, 2.0)
		if not live and not mannequin:
			ci.draw_string(font, r.get_center() + Vector2(-6, 6), "×", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.7, 0.7, 0.7))

static func _draw_gap(ci: CanvasItem, db: Dictionary, gid: String, pr: Dictionary, box: Rect2, font: Font, zoom: Dictionary, style: String) -> void:
	var gr := rect_px(Aim.rect(db, gid, pr, style), box, zoom)
	ci.draw_rect(gr, Color(0.95, 0.22, 0.28, 0.88))
	ci.draw_rect(gr, Color(1.0, 0.92, 0.35, 0.95), false, 2.0)
	ci.draw_string(font, gr.get_center() + Vector2(-18, 5), Aim.gap_name(gid), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 0.85))

static func draw_shells(ci: CanvasItem, db: Dictionary, fl: Dictionary, box: Rect2 = BOX, font: Font = null, zoom: Dictionary = {}, style := "") -> void:
	if font == null:
		font = ThemeDB.fallback_font
	var pr := {"hot": 1.0}
	if float(fl.get("seam", 1.0)) > 1.001:
		pr.seam = float(fl.seam)
	var drawn := {}
	for e in fl.get("shells", []):
		var sh: Dictionary = db.aim.get("shells", {}).get(e, {})
		if sh.is_empty():
			continue
		_draw_one_shell(ci, db, sh, Color(0.22, 0.24, 0.28, 0.78), Color(0.72, 0.74, 0.78, 0.95), box, zoom, false)
		for gid in sh.get("gaps", []):
			if not fl.get("gaps", {}).get(str(gid), false) or not db.aim.zones.has(gid):
				continue
			drawn[str(gid)] = true
			_draw_gap(ci, db, str(gid), pr, box, font, zoom, style)
	for gid in fl.get("gaps", {}):
		if drawn.has(str(gid)) or not fl.gaps.get(gid, false) or not db.aim.zones.has(str(gid)):
			continue
		_draw_gap(ci, db, str(gid), pr, box, font, zoom, style)

static func _draw_one_shell(ci: CanvasItem, _db: Dictionary, sh: Dictionary, fill: Color, line: Color, box: Rect2, zoom: Dictionary, hatch: bool) -> void:
	for poly in all_polys(sh):
		var pts := PackedVector2Array()
		for p in poly:
			pts.append(to_px(Vector2(float(p[0]), float(p[1])), box, zoom))
		if pts.size() < 3:
			continue
		ci.draw_colored_polygon(pts, fill)
		for i in pts.size():
			ci.draw_line(pts[i], pts[(i + 1) % pts.size()], line, 2.0)
		if hatch:
			var mn := pts[0]
			var mx := pts[0]
			for p in pts:
				mn = Vector2(minf(mn.x, p.x), minf(mn.y, p.y))
				mx = Vector2(maxf(mx.x, p.x), maxf(mx.y, p.y))
			var y: float = mn.y
			while y < mx.y:
				ci.draw_line(Vector2(mn.x, y), Vector2(mx.x, y + 8), Color(0.9, 0.2, 0.25, 0.55), 1.2)
				y += 10

## 这件若是某部位的当前外层,把该部位的凹/撬/破写在甲上。脱落的不写。
static func _shell_tell(db: Dictionary, u: Dictionary, eid: String) -> String:
	var C = preload("res://core/combat.gd")
	var got := {}
	for p in db.parts.order:
		if C.outer_gear(db, u, str(p)) != eid:
			continue
		var w := C.outer_tell(db, u, str(p))
		if w != "":
			got[w] = true
	var marks := ""
	for w in ["凹", "撬", "破"]:
		if got.has(w):
			marks += w
	return marks

static func first_poly(sh: Dictionary) -> Array:
	var polys: Array = all_polys(sh)
	return polys[0] if not polys.is_empty() else []

static func _slot_rank(db: Dictionary, eid: String) -> int:
	var e: Dictionary = db.equipment.get(eid, {})
	if str(e.get("slot", "")) == "weapon":
		return 50
	if e.get("block_front", false):
		return 40
	var cover: Dictionary = e.get("cover", {})
	if cover.has("head"):
		return 30
	if cover.has("arm"):
		return 20
	if cover.has("leg"):
		return 10
	return 0

static func draw_gear(ci: CanvasItem, db: Dictionary, u: Dictionary, box: Rect2 = BOX, font: Font = null, selected := "", zoom: Dictionary = {}) -> void:
	if font == null:
		font = ThemeDB.fallback_font
	var pr := {"hot": 1.0}
	var eqs: Array = u.get("equip", []).duplicate()
	eqs.sort_custom(func(a, b): return _slot_rank(db, str(a)) < _slot_rank(db, str(b)))
	for e in eqs:
		var sh: Dictionary = shell_of(db, str(e))
		if sh.is_empty():
			continue
		var eq: Dictionary = db.equipment.get(e, {})
		var broken: bool = u.get("broken", {}).has(e)
		var fill := mat_color(str(eq.get("material", "")), broken)
		if selected == str(e):
			fill = Color(fill.r + 0.12, fill.g + 0.12, fill.b + 0.08, 0.95)
		var line := Color(1.0, 0.92, 0.35, 0.98) if selected == str(e) else (Color(0.85, 0.25, 0.28, 0.95) if broken else Color(fill.lightened(0.25), 0.95))
		_draw_one_shell(ci, db, sh, fill, line, box, zoom, broken)
		if not broken:
			for gid in sh.get("gaps", []):
				if not db.aim.zones.has(str(gid)):
					continue
				var gr := rect_px(Aim.rect(db, str(gid), pr, ""), box, zoom)
				ci.draw_rect(gr, Color(0.08, 0.08, 0.10, 0.92))
				ci.draw_rect(gr, Color(1.0, 0.92, 0.35, 0.95), false, 2.0)
				ci.draw_string(font, gr.get_center() + Vector2(-16, 5), Aim.gap_name(str(gid)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 0.85))
		var told := _shell_tell(db, u, str(e))
		if told != "" and not first_poly(sh).is_empty():
			var c := to_px(Vector2(float(first_poly(sh)[0][0]), float(first_poly(sh)[0][1])), box, zoom) + Vector2(4, 16)
			ci.draw_string_outline(font, c, told, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color(0.05, 0.04, 0.03))
			ci.draw_string(font, c, told, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 0.95, 0.82))
