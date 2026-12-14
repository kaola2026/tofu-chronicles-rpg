extends RefCounted
const Board = preload("res://core/board.gd")
const Db = preload("res://core/db.gd")
const Rules = preload("res://core/rules.gd")
const Combat = preload("res://core/combat.gd")
const Skills = preload("res://rpg/skills.gd")
const ACTIONS := {"water": "splash", "fire": "flame", "earth": "earthwall"}
const NAMES := {"": "空", "water": "水", "fire": "火", "earth": "土"}

static func charge(s: Dictionary) -> String:
	return s.rpg.get("mimic", "")

static func action(s: Dictionary) -> String:
	return ACTIONS.get(charge(s), "") if "environment_mimic" in s.rpg.slots else ""

static func sync(s: Dictionary, p: Dictionary) -> void:
	var h: Dictionary = Rules.unit(s, "hero")
	h.skills = Skills.actions(p)
	var extra := action(s)
	if extra != "" and not extra in h.skills:
		h.skills.append(extra)

static func source(s: Dictionary, at: Vector2i) -> String:
	if not Board.inside(s, at):
		return ""
	var t := Board.tile(s, at)
	if t.type == "puddle":
		return "water"
	if Board.active(t.st, "fire", s.round):
		return "fire"
	return "earth" if t.type == "dirt" else ""

static func absorb(s: Dictionary, a: Dictionary) -> Dictionary:
	var h = Rules.unit(s, "hero")
	var reason := ""
	var kind := source(s, a.get("target", Vector2i(-1, -1)))
	var lv := int(s.rpg.levels.get("environment_mimic", 1))
	if a.get("id") != "hero" or not "environment_mimic" in s.rpg.slots:
		reason = "只有装配环境拟态的本体可汲取"
	elif charge(s) != "":
		reason = "单槽储能已满，先释放"
	elif h == null or h.hp <= 0 or h.focus < 1 or s.round < int(s.rpg.get("mimic_ready", 0)):
		reason = "需要1专注且汲取冷却结束"
	elif Board.dist(h.pos, a.get("target", Vector2i(-1, -1))) > 1 or kind == "" or (kind == "fire" and lv < 5) or (kind == "earth" and lv < 10):
		reason = "范围为脚下/相邻格；Lv1水洼、Lv5燃烧、Lv10土"
	if reason != "":
		return {"ok": false, "ev": [], "why": reason}
	var result := Rules.apply(s, {"type": "wait", "id": "hero"})
	if not result.ok:
		return {"ok": false, "ev": [], "why": "本体当前不能行动"}
	h.focus -= 1
	var tile := Board.tile(s, a.target)
	if kind == "fire":
		tile.st.erase("fire")
	else:
		tile.type = "floor"
		tile.st.clear()
	s.rpg.mimic = kind
	s.rpg.mimic_ready = s.round + (2 if lv >= 10 else 3 if lv >= 5 else 4)
	result.ev.append({"t": "text", "id": "hero", "s": "汲取" + NAMES[kind] + "，储能一发"})
	return result

static func release(s: Dictionary, a: Dictionary) -> Dictionary:
	var kind := charge(s)
	var result := Rules.apply(s, a)
	if result.ok:
		s.rpg.mimic = ""
		if kind == "water" and "water_reflux" in s.rpg.slots:
			var h: Dictionary = Rules.unit(s, "hero")
			var radius := 1 if int(s.rpg.levels.get("water_reflux", 1)) >= 10 else 0
			for ally in s.units:
				if ally.team == "player" and ally.hp > 0 and Board.dist(h.pos, ally.pos) <= radius:
					Combat.element_unit(s, Db.get_data(), result.ev, ally, "water", 0)
	return result
