extends RefCounted

const Rules = preload("res://core/rules.gd")
const Zones = preload("res://rpg/zones.gd")
const Spawn = preload("res://core/spawn.gd")
const Db = preload("res://core/db.gd")
const Board = preload("res://core/board.gd")
const Combat = preload("res://core/combat.gd")

const ID := "world_foe_prologue"
const TPL := "training_drill"
const PIECE := "leather"
const POS := Vector2i(2, 7)
const NAMES := {0: "序章", 1: "第一章", 2: "第二章"}

const OPEN_TELL := "训练体没有防具，部位都露着，可以瞄准追击。"
const ARMOR_TELL := "训练体穿上了皮甲"
const SOLO_TELL := "一人两回合也能撕开破绽，两人更快"

static func install(s: Dictionary) -> void:
	outfit(s)
	if _prologue(s) != null:
		return
	if not Board.inside(s, POS) or Board.solid(s, Db.get_data(), POS) or Board.unit_at(s, POS) != null:
		return
	var u: Dictionary = Spawn.spawn(s, Db.get_data(), TPL, POS)
	u.id = ID
	u.name = "训练体"
	u.equip = []
	if u.get("broken") is Dictionary:
		u.broken.clear()
	if u.get("dented") is Dictionary:
		u.dented.clear()
	_keep_opening(s, u)


## 只给还活着、仍是无甲小史莱姆的序章训练体换上弱甲。已清序章、没有该单位的旧档不补兵。
static func outfit(s: Dictionary) -> void:
	if s.is_empty() or not s.get("units") is Array:
		return
	_outfit_list(s.units)
	if s.get("atlas") is Dictionary:
		for parked in s.atlas.values():
			if parked is Dictionary and parked.get("units") is Array:
				_outfit_list(parked.units)
	var pro = Rules.unit(s, ID)
	if pro != null:
		_keep_opening(s, pro)


static func _outfit_list(units: Array) -> void:
	for u in units:
		if u is Dictionary:
			_outfit_unit(u)


static func _outfit_unit(u: Dictionary) -> void:
	if str(u.get("id", "")) != ID or int(u.get("hp", 0)) <= 0:
		return
	if str(u.get("tpl", "")) == TPL:
		return
	if str(u.get("tpl", "")) != "slime_small" and str(u.get("race", "")) != "slime_small":
		return
	if not u.get("equip", []).is_empty():
		return
	u.tpl = TPL
	u.race = "human"
	u.name = "训练体"
	u.equip = [PIECE]
	u.skills = ["strike"]
	u.ai = "melee"
	if not u.get("stats") is Dictionary:
		u.stats = {}
	if not u.stats.has("power"):
		u.stats.power = -1


## 新档序章第一段：训练体还没穿甲，部位都露着。旧档活着的无甲史莱姆仍走 outfit 换弱甲，不进这一段。
static func is_opening(u) -> bool:
	if u == null or not u is Dictionary:
		return false
	if str(u.get("id", "")) != ID:
		return false
	if str(u.get("tpl", "")) != TPL:
		return false
	if int(u.get("hp", 0)) <= 0:
		return false
	return u.get("equip", []).is_empty()


## 无甲训练体本身没有「曾经穿过再脱落」的裸露部位；用持续破绽让全部部位都能瞄准。走动或同步时续上，避免一轮就过期。
static func _keep_opening(s: Dictionary, u: Dictionary) -> void:
	if not is_opening(u) or int(u.get("hp", 0)) <= 0:
		return
	if not u.get("st") is Dictionary:
		u.st = {}
	u.st["exposed"] = int(s.get("round", 1)) + 99


## 第一段瞄准追击结束后穿上弱皮甲，进入原来的借湿、撞墙、剥甲。
static func finish_opening_lesson(s: Dictionary, ev: Array = []) -> void:
	var pro = Rules.unit(s, ID)
	if pro == null or not is_opening(pro):
		return
	if int(pro.get("hp", 0)) <= 0:
		return
	pro.equip = [PIECE]
	if pro.get("st") is Dictionary:
		pro.st.erase("exposed")
	if ev != null:
		ev.append({"t": "text", "id": ID, "s": ARMOR_TELL})
		ev.append({"t": "text", "id": ID, "s": SOLO_TELL})


## 第一段未瞄准的打击不能打死训练体。第一次瞄准打中后留下一口气并换上弱皮甲。不改第一次剥甲的手下留情。
## 只处理这一击刚写下的死亡；已经死掉的序章单位不再救活。
static func hold_first_open(s: Dictionary, ev: Array, act: Dictionary = {}) -> void:
	if s.is_empty() or ev.is_empty():
		return
	var pro = Rules.unit(s, ID)
	if pro == null or str(pro.get("tpl", "")) != TPL or not pro.get("equip", []).is_empty():
		return
	var just_killed := ev.any(func(e): return e is Dictionary and str(e.get("t", "")) == "death" and str(e.get("id", "")) == ID)
	var aimed := str(act.get("type", "")) == "skill" and (str(act.get("aim", "")) != "" or str(act.get("part", "")) != "")
	if not aimed:
		if just_killed:
			_hold_open_hit(s, ev, pro)
			ev.append({"t": "text", "id": ID, "s": OPEN_TELL})
		return
	if just_killed:
		_hold_open_hit(s, ev, pro)
	finish_opening_lesson(s, ev)


static func _hold_open_hit(s: Dictionary, ev: Array, pro: Dictionary) -> void:
	pro.max_hp = maxi(int(pro.get("max_hp", 1)), 1)
	pro.hp = 1
	var i := ev.size() - 1
	while i >= 0:
		var e = ev[i]
		if e is Dictionary and str(e.get("t", "")) == "death" and str(e.get("id", "")) == ID:
			ev.remove_at(i)
		i -= 1
	if s.get("kills") is Array:
		s.kills = s.kills.filter(func(k): return not (k is Dictionary and str(k.get("id", "")) == ID))
	if str(s.get("over", "")) == "win":
		s.over = ""


## 第一次成功剥甲并露出部位的这一击，不会把训练体打到 1 血以下。后续攻击可正常击败。
static func hold_first_strip(s: Dictionary, ev: Array) -> void:
	if s.is_empty() or ev.is_empty():
		return
	var pro = Rules.unit(s, ID)
	if pro == null or int(pro.get("hp", 0)) > 0:
		return
	if not _first_bare_hit(ev, pro):
		return
	pro.max_hp = maxi(int(pro.get("max_hp", 1)), 1)
	pro.hp = 1
	var i := ev.size() - 1
	while i >= 0:
		var e = ev[i]
		if e is Dictionary and str(e.get("t", "")) == "death" and str(e.get("id", "")) == ID:
			ev.remove_at(i)
		i -= 1
	if s.get("kills") is Array:
		s.kills = s.kills.filter(func(k): return not (k is Dictionary and str(k.get("id", "")) == ID))
	if str(s.get("over", "")) == "win":
		s.over = ""


static func _first_bare_hit(ev: Array, u: Dictionary) -> bool:
	var added: Array = []
	for e in ev:
		if not e is Dictionary or str(e.get("t", "")) != "shatter":
			continue
		if str(e.get("id", "")) != str(u.get("id", "")):
			continue
		for part in e.get("bare", []):
			if not part in added:
				added.append(part)
	if added.is_empty():
		return false
	var now: Array = Combat.bare_parts(Db.get_data(), u)
	for part in now:
		if not part in added:
			return false
	return true


static func open(s: Dictionary, level: int) -> void:
	if not s.get("continuity") is Dictionary:
		return
	s.continuity.gates_open = level
	var pro = Rules.unit(s, ID)
	if pro != null and level >= 1:
		pro.hp = 0


static func has_track(s: Dictionary) -> bool:
	return _prologue(s) != null


static func _prologue(s: Dictionary):
	var live = Rules.unit(s, ID)
	if live != null:
		return live
	if not s.get("atlas") is Dictionary:
		return null
	for parked in s.atlas.values():
		if not parked is Dictionary or not parked.get("units") is Array:
			continue
		for u in parked.units:
			if u is Dictionary and str(u.get("id", "")) == ID:
				return u
	return null


static func current(s: Dictionary) -> int:
	if s.is_empty() or not s.get("continuity") is Dictionary:
		return 2
	var forced := int(s.continuity.get("gates_open", -1))
	var derived := _derived(s)
	return maxi(forced, derived) if forced >= 0 else derived


static func _derived(s: Dictionary) -> int:
	var pro = _prologue(s)
	if pro == null:
		return 2
	if int(pro.get("hp", 0)) > 0:
		return 0
	var claimed: Array = s.continuity.claimed
	if 0 in claimed and 1 in claimed:
		return 2
	return 1


static func title(s: Dictionary) -> String:
	return str(NAMES.get(current(s), "第二章"))


static func required_at(s: Dictionary, cell: Vector2i) -> int:
	if Zones.current(s) != Zones.OVERWORLD:
		return 0
	if cell == Vector2i(4, 9) or cell.y >= 10 or cell.x >= 15:
		return 2
	if cell.x >= 6 or (cell.y >= 7 and cell.x >= 4):
		return 1
	return 0


static func blocked(s: Dictionary, cell: Vector2i) -> String:
	var need := required_at(s, cell)
	if need <= current(s):
		return ""
	if need == 1:
		return "先击败附近的训练体，再进入第一章"
	return "先击败铜哨与甲壳哨，再进入第二章"


static func foe_chapter(u: Dictionary) -> int:
	var id := str(u.get("id", ""))
	if id == ID:
		return 0
	if id.begins_with("rift_foe"):
		return 2
	if u.has("world_stage"):
		var st := int(u.world_stage)
		if st in [0, 1, 4]:
			return 1
		if st in [2, 3, 5, 6]:
			return 2
	return 0


static func can_detect(s: Dictionary, u: Dictionary) -> bool:
	return foe_chapter(u) <= current(s)
