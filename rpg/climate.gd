## 每格气温与湿度。不另开天气引擎，只喂现有湿/火/泥的留存与消退。
## 站在格子上的单位会慢慢把气温潮气吃进体温和护甲；金属更导热，布和皮更吸水。
## 打在已浸透的导电甲或过热金属上，会露出破绽或让甲松动，方便下一击追部位；不另加一层伤害倍率。
extends RefCounted

const Board = preload("res://core/board.gd")
const Db = preload("res://core/db.gd")
const Body = preload("res://core/body.gd")
const Combat = preload("res://core/combat.gd")
const Runtime = preload("res://rpg/runtime.gd")

const TEMP_MIN := -2
const TEMP_MAX := 2
const HUM_MIN := -1
const HUM_MAX := 2
const PUDDLE_BAKE := 2
const HOLD_ROUNDS := 4
const STEAM_LIFE := 1

static func temp_of(t: Dictionary) -> int:
	return clampi(int(t.get("heat", 0)), TEMP_MIN, TEMP_MAX)


static func humid_of(t: Dictionary) -> int:
	return clampi(int(t.get("damp", 0)), HUM_MIN, HUM_MAX)


static func is_wet(s: Dictionary, c: Vector2i) -> bool:
	return Board.inside(s, c) and "wet" in Board.tile_tags(s, Db.get_data(), c)


static func is_fire(s: Dictionary, c: Vector2i) -> bool:
	return Board.inside(s, c) and "fire" in Board.tile_tags(s, Db.get_data(), c)


static func ensure(s: Dictionary) -> void:
	if not s.get("tiles") is Array:
		return
	var pending: Array = []
	for y in s.tiles.size():
		var row = s.tiles[y]
		if not row is Array:
			continue
		for x in row.size():
			var t = row[x]
			if not t is Dictionary:
				continue
			if t.has("heat") or t.has("damp"):
				t.heat = temp_of(t)
				t.damp = humid_of(t)
				continue
			pending.append(Vector2i(x, y))
			_seed_from_flags(s, t, Vector2i(x, y))
	for c in pending:
		_bleed_from_neighbors(s, c)


static func _seed_from_flags(s: Dictionary, t: Dictionary, c: Vector2i) -> void:
	var wet := is_wet(s, c)
	var fire := is_fire(s, c)
	if fire and wet:
		t.heat = 1
		t.damp = 1
	elif fire:
		t.heat = TEMP_MAX
		t.damp = HUM_MIN
	elif wet:
		t.heat = -1
		t.damp = HUM_MAX
	else:
		t.heat = 0
		t.damp = 0


static func _bleed_from_neighbors(s: Dictionary, c: Vector2i) -> void:
	var t: Dictionary = Board.tile(s, c)
	if is_wet(s, c) or is_fire(s, c):
		return
	if temp_of(t) != 0 or humid_of(t) != 0:
		return
	var near_wet := false
	var near_fire := false
	for d in Board.DIRS:
		var n: Vector2i = c + d
		if is_wet(s, n):
			near_wet = true
		if is_fire(s, n):
			near_fire = true
	if near_fire:
		t.heat = 1
		t.damp = HUM_MIN
	elif near_wet:
		t.heat = 0
		t.damp = 1


static func tick(s: Dictionary, ev: Array = []) -> Array:
	if s.is_empty() or not s.get("tiles") is Array:
		return ev
	ensure(s)
	_clear_felt(s)
	# 先按当前冷热改留存、蒸水洼，再让火/湿把气温湿度推一把，避免一烫就立刻被湿地拉回去。
	_adjust_persist(s, ev)
	_evaporate_puddles(s, ev)
	_imprint_sources(s)
	_tick_steam(s)
	return ev


static func after_action(s: Dictionary, ev: Array, skill: String = "", target = null) -> void:
	if s.is_empty() or not s.get("tiles") is Array:
		return
	ensure(s)
	var seen := {}
	for e in ev:
		if not e is Dictionary or not e.has("c"):
			continue
		var c = e.c
		if not c is Vector2i or seen.has(c):
			continue
		seen[c] = true
		_imprint_cell(s, c, true)
		_steam_if_needed(s, c, ev)
	if skill == "wind_clear" and target is Vector2i:
		clear_breeze(s, target, ev)
	_after_hit(s, ev, skill, target)
	_announce_strip(s, ev)


static func clear_breeze(s: Dictionary, center: Vector2i, ev: Array = []) -> void:
	ensure(s)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c := center + Vector2i(dx, dy)
			if not Board.inside(s, c):
				continue
			var t: Dictionary = Board.tile(s, c)
			var before := humid_of(t)
			t.damp = maxi(HUM_MIN, before - 1)
			if t.has("steam"):
				t.erase("steam")
				ev.append({"t": "tile_text", "c": c, "s": "风散"})


## 积水或临时湿才标「湿」。强潮但不是积水标「潮」。单纯潮气的地貌不标。
static func is_standing_water(s: Dictionary, c: Vector2i) -> bool:
	if not Board.inside(s, c):
		return false
	var t: Dictionary = Board.tile(s, c)
	if str(t.get("type", "")) == "puddle":
		return true
	return Board.active(t.st, "wet", int(s.round))


## 只陈述当前格已经成立的地形事实，不预告还没发生的反应，也不把泥地或单纯强潮说成积水。
static func local_facts(s: Dictionary, c: Vector2i) -> PackedStringArray:
	var bits: PackedStringArray = PackedStringArray()
	if not Board.inside(s, c):
		return bits
	ensure(s)
	if is_standing_water(s, c):
		bits.append("积水会传电")
	var tile: Dictionary = Board.tile(s, c)
	var steaming := int(tile.get("steam", -1)) >= int(s.round)
	if is_fire(s, c) and (is_wet(s, c) or humid_of(tile) >= 1 or steaming):
		bits.append("火会蒸湿")
	elif steaming:
		bits.append("火会蒸湿")
	return bits


static func local_hint(s: Dictionary, c: Vector2i) -> String:
	var bits := local_facts(s, c)
	if bits.is_empty():
		return ""
	return "。".join(bits) + "。"


static func marks(s: Dictionary) -> Dictionary:
	var wet: Array = []
	var heat: Array = []
	var damp: Array = []
	var steam: Array = []
	if s.is_empty() or not s.get("tiles") is Array or not s.has("w"):
		return {"wet": wet, "heat": heat, "damp": damp, "steam": steam}
	ensure(s)
	for y in int(s.h):
		for x in int(s.w):
			var c := Vector2i(x, y)
			if not Board.inside(s, c):
				continue
			var t: Dictionary = Board.tile(s, c)
			var standing := is_standing_water(s, c)
			var fire_here := is_fire(s, c)
			if standing:
				wet.append(c)
			if int(t.get("steam", -1)) >= int(s.round):
				steam.append(c)
			if not fire_here and temp_of(t) >= TEMP_MAX:
				heat.append(c)
			if not standing and humid_of(t) >= HUM_MAX:
				damp.append(c)
	return {"wet": wet, "heat": heat, "damp": damp, "steam": steam}


## 查看/预览与常驻叠标用同一套规则。泥地只在真正积水或临时湿时标「湿」，强潮标「潮」。
static func preview_marks(s: Dictionary, db: Dictionary, cells: Array) -> Dictionary:
	var base: Dictionary = Board.ground_marks(s, db, cells)
	var all: Dictionary = marks(s)
	var wet: Array = []
	var heat: Array = []
	var damp: Array = []
	var steam: Array = []
	var seen := {}
	for c in cells:
		if not c is Vector2i or seen.has(c) or not Board.inside(s, c):
			continue
		seen[c] = true
		if c in all.wet:
			wet.append(c)
		if c in all.heat:
			heat.append(c)
		if c in all.damp:
			damp.append(c)
		if c in all.steam:
			steam.append(c)
	base.wet = wet
	base.heat = heat
	base.damp = damp
	base.steam = steam
	return base


static func tile_keys_ok(t: Dictionary) -> bool:
	for key in ["heat", "damp"]:
		if t.has(key) and not _band(t[key], TEMP_MIN if key == "heat" else HUM_MIN, TEMP_MAX if key == "heat" else HUM_MAX):
			return false
	if t.has("steam") and not _band(t.steam, 0, 999999):
		return false
	if t.has("hold") and not _band(t.hold, 0, 999999):
		return false
	if t.has("bake") and not _band(t.bake, 0, 99):
		return false
	if t.has("felt") and not _band(t.felt, TEMP_MIN, TEMP_MAX):
		return false
	if t.has("felt_damp") and not _band(t.felt_damp, HUM_MIN, HUM_MAX):
		return false
	return true


static func unit_keys_ok(u: Dictionary) -> bool:
	if u.has("soak") and not _band(u.soak, 0, 99):
		return false
	if u.has("soak_at") and not _band(u.soak_at, 0, 999999):
		return false
	if not u.has("gear_wet"):
		return true
	if not u.gear_wet is Dictionary:
		return false
	for key in u.gear_wet:
		if not key is String:
			return false
		var value = u.gear_wet[key]
		if not (value is bool or _band(value, 0, 999999)):
			return false
	return true


static func _band(value, lo: int, hi: int) -> bool:
	if not (value is int or value is float) or not is_finite(float(value)) or float(value) != floorf(float(value)):
		return false
	var n := int(value)
	return n >= lo and n <= hi


static func _imprint_sources(s: Dictionary) -> void:
	var sourced := {}
	for y in int(s.h):
		for x in int(s.w):
			var c := Vector2i(x, y)
			if is_fire(s, c) or is_wet(s, c):
				# 回合里火会烤邻格；湿地只维持自身，避免整片湿地把潮气刷满棋盘。
				_imprint_cell(s, c, is_fire(s, c))
				sourced[c] = true
	for y in int(s.h):
		for x in int(s.w):
			var c := Vector2i(x, y)
			if sourced.has(c):
				continue
			var t: Dictionary = Board.tile(s, c)
			# 火或积水刚离开的余温余潮，以及旧档里没有 hold 的残留，先留几轮再消退。
			if (temp_of(t) != 0 or humid_of(t) != 0) and not t.has("hold"):
				_stamp_hold(s, t)
			_drift(t, int(s.round))


static func _imprint_cell(s: Dictionary, c: Vector2i, neighbors: bool) -> void:
	if not Board.inside(s, c):
		return
	var t: Dictionary = Board.tile(s, c)
	var fire := is_fire(s, c)
	var wet := is_wet(s, c)
	if fire:
		t.heat = TEMP_MAX
		t.damp = maxi(HUM_MIN, humid_of(t) - 2)
	if wet and not fire:
		t.damp = HUM_MAX
		var heat := temp_of(t)
		if heat > -1:
			t.heat = heat - 1
		elif heat < -1:
			t.heat = heat + 1
	if not fire and not wet and (temp_of(t) != 0 or humid_of(t) != 0):
		_stamp_hold(s, t)
	if not neighbors:
		return
	for d in Board.DIRS:
		var n: Vector2i = c + d
		if not Board.inside(s, n):
			continue
		var nt: Dictionary = Board.tile(s, n)
		if fire:
			nt.heat = mini(TEMP_MAX, temp_of(nt) + 1)
			nt.damp = maxi(HUM_MIN, humid_of(nt) - 1)
		if wet:
			nt.damp = mini(HUM_MAX, humid_of(nt) + 1)
			if temp_of(nt) > 0 and not is_fire(s, n):
				nt.heat = temp_of(nt) - 1
		if not is_fire(s, n) and not is_wet(s, n) and (temp_of(nt) != 0 or humid_of(nt) != 0):
			_stamp_hold(s, nt)


static func felt_temp(t: Dictionary) -> int:
	if t.has("felt"):
		return clampi(int(t.felt), TEMP_MIN, TEMP_MAX)
	return temp_of(t)


static func felt_humid(t: Dictionary) -> int:
	if t.has("felt_damp"):
		return clampi(int(t.felt_damp), HUM_MIN, HUM_MAX)
	return humid_of(t)


static func _stamp_hold(s: Dictionary, t: Dictionary) -> void:
	# 只留住布置出来的强热强潮；邻格渗出的一档潮气仍按原速度散，避免远程水技把身边人免费打湿。
	if absi(temp_of(t)) < TEMP_MAX and humid_of(t) < HUM_MAX:
		return
	t.hold = maxi(int(t.get("hold", 0)), int(s.round) + HOLD_ROUNDS)


static func _leave_steam(t: Dictionary, rnd: int) -> void:
	t.steam = maxi(int(t.get("steam", -1)), rnd + STEAM_LIFE)


static func _drift(t: Dictionary, rnd: int) -> void:
	var heat := temp_of(t)
	var damp := humid_of(t)
	t.felt = heat
	t.felt_damp = damp
	if heat == 0 and damp == 0:
		t.erase("hold")
		return
	# hold 是还可维持的最后一轮；过了再按原速度每轮回落一档。
	if int(t.get("hold", 0)) > rnd:
		return
	t.heat = heat - signi(heat)
	t.damp = damp - signi(damp)
	t.hold = 0
	if temp_of(t) == 0 and humid_of(t) == 0:
		t.erase("hold")


static func _clear_felt(s: Dictionary) -> void:
	if not s.get("tiles") is Array:
		return
	for row in s.tiles:
		if not row is Array:
			continue
		for tile in row:
			if tile is Dictionary:
				tile.erase("felt")
				tile.erase("felt_damp")


static func _adjust_persist(s: Dictionary, ev: Array) -> void:
	var rnd := int(s.round)
	for y in int(s.h):
		for x in int(s.w):
			var c := Vector2i(x, y)
			var t: Dictionary = Board.tile(s, c)
			if t.st.has("wet") and int(t.st.wet) <= rnd:
				if humid_of(t) >= 1 and temp_of(t) < TEMP_MAX:
					t.st.wet = rnd + 1
				elif temp_of(t) >= TEMP_MAX or (temp_of(t) >= 1 and humid_of(t) <= 0):
					t.st.erase("wet")
					_leave_steam(t, rnd)
					t.damp = maxi(HUM_MIN, humid_of(t) - 1)
					ev.append({"t": "tile_text", "c": c, "s": "汽"})
			if t.st.has("fire") and int(t.st.fire) == rnd:
				if temp_of(t) >= 1 and humid_of(t) <= 0:
					t.st.fire = rnd + 1
				elif humid_of(t) >= HUM_MAX and temp_of(t) <= 0:
					t.st.erase("fire")
					ev.append({"t": "tile", "c": c, "into": ""})


static func _evaporate_puddles(s: Dictionary, ev: Array) -> void:
	for y in int(s.h):
		for x in int(s.w):
			var c := Vector2i(x, y)
			var t: Dictionary = Board.tile(s, c)
			if str(t.get("type", "")) != "puddle":
				if t.has("bake"):
					t.erase("bake")
				continue
			if temp_of(t) >= TEMP_MAX:
				t.bake = int(t.get("bake", 0)) + 1
			else:
				t.erase("bake")
				continue
			if int(t.bake) < PUDDLE_BAKE:
				continue
			t.type = "floor"
			t.erase("bake")
			t.st.erase("wet")
			_leave_steam(t, int(s.round))
			t.damp = maxi(HUM_MIN, humid_of(t) - 1)
			ev.append({"t": "tile_text", "c": c, "s": "蒸干"})
			ev.append({"t": "tile", "c": c, "into": "floor"})


static func _steam_if_needed(s: Dictionary, c: Vector2i, ev: Array) -> void:
	if not Board.inside(s, c):
		return
	var t: Dictionary = Board.tile(s, c)
	var fire := is_fire(s, c)
	var wet := is_wet(s, c)
	# 火刚蒸掉湿，或火与湿仍叠在一格：留短汽。
	if fire and (wet or humid_of(t) >= 1):
		if int(t.get("steam", -1)) < int(s.round) + STEAM_LIFE:
			_leave_steam(t, int(s.round))
			t.damp = maxi(HUM_MIN, humid_of(t) - 1)
			ev.append({"t": "tile_text", "c": c, "s": "汽"})


static func _tick_steam(s: Dictionary) -> void:
	var rnd := int(s.round)
	for y in int(s.h):
		for x in int(s.w):
			var t: Dictionary = Board.tile(s, Vector2i(x, y))
			if t.has("steam") and int(t.steam) < rnd:
				t.erase("steam")

static func soak(s: Dictionary, ev: Array = []) -> Array:
	if s.is_empty() or not s.get("units") is Array:
		return ev
	ensure(s)
	for u in s.units:
		if not u is Dictionary or int(u.get("hp", 0)) <= 0:
			continue
		_soak_one(s, u, ev)
	_clear_felt(s)
	return ev


static func after_step(s: Dictionary, u: Dictionary, ev: Array, was_hot: bool = false) -> void:
	if s.is_empty() or int(u.get("hp", 0)) <= 0:
		return
	ensure(s)
	_steam_step(s, u, ev, was_hot or int(u.get("temp", 0)) >= 1)
	if str(s.get("continuity", {}).get("phase", "")) == "combat":
		_soak_one(s, u, ev)
	_announce_local(s, u, ev)


## 传送或不走 after_step 的位移不算连续踏步；清掉记录后，第一句同类提示仍能出。
static func break_local_hint(s: Dictionary) -> void:
	if s.is_empty():
		return
	s.erase("local_hint_last")


static func _announce_local(s: Dictionary, u: Dictionary, ev: Array) -> void:
	if str(u.get("team", "")) != "player" and str(u.get("id", "")) != "hero":
		return
	# 只压连续两步事实没变的重复浮字；信息条仍按当前格前置同一句。
	var facts := local_facts(s, u.pos)
	var key := "。".join(facts)
	var same := s.has("local_hint_last") and str(s.local_hint_last) == key
	s.local_hint_last = key
	if same:
		return
	for line in facts:
		var already := false
		for e in ev:
			if e is Dictionary and str(e.get("t", "")) == "tile_text" and e.get("c") == u.pos and str(e.get("s", "")) == line:
				already = true
				break
		if already:
			continue
		ev.append({"t": "tile_text", "c": u.pos, "s": line})


static func _soak_one(s: Dictionary, u: Dictionary, ev: Array) -> void:
	if not Board.inside(s, u.pos):
		return
	var t: Dictionary = Board.tile(s, u.pos)
	var heat := felt_temp(t)
	var damp := felt_humid(t)
	var water := is_standing_water(s, u.pos)
	var wet_ground := is_wet(s, u.pos)
	var metal := _conducts(u)
	var cloth := _absorbs(u)
	var open := _exposed(s, u)
	var vein: bool = str(u.get("id", "")) == "hero" and Runtime.has(s, "heat_conduct") and metal
	var rnd := int(s.round)
	if int(u.get("soak_at", -1)) != rnd:
		u.soak_at = rnd
		u.soak = clampi(int(u.get("soak", 0)) + 1, 0, 99)
	var want := 0
	if heat >= 1:
		want = 1
		if vein and heat >= TEMP_MAX:
			want = 2
	elif heat <= -1 or (water and heat <= 0) or (wet_ground and heat < 0) or (damp >= HUM_MAX and heat <= 0):
		want = -1
	if want == 0:
		if int(u.get("soak", 0)) > 0 and heat == 0 and not water and damp <= 0:
			u.soak = maxi(0, int(u.soak) - 1)
			if int(u.soak) == 0:
				u.erase("soak")
				u.erase("soak_at")
	else:
		var needed := 1 if (metal or vein) else 2
		var bands := mini(int(int(u.get("soak", 0)) / needed), absi(want))
		var held := signi(want) * bands
		if vein and want >= 2 and int(u.get("soak", 0)) >= needed * 2:
			if not Combat.has(s, u, "burning"):
				var bump := Body.add_temp(Db.get_data(), u, 2 - int(u.temp))
				ev.append({"t": "temp", "id": u.id, "v": u.temp})
				if bump != "":
					Combat.set_status(s, Db.get_data(), ev, u, bump)
					ev.append({"t": "text", "id": u.id, "s": "热甲灼身"})
					u.soak = 0
		elif held != int(u.temp):
			var before := int(u.temp)
			u.temp = clampi(held, -1, 1)
			if int(u.temp) != before:
				ev.append({"t": "temp", "id": u.id, "v": u.temp})
				ev.append({"t": "text", "id": u.id, "s": "体热" if int(u.temp) > before else "体凉"})
	if not water and (int(u.temp) >= 1 or heat >= 1):
		_dry_gear(s, u, ev, 1 if (metal or vein) else 2)
	elif water or ((cloth or open) and (wet_ground or damp >= HUM_MAX)):
		if water or cloth or open:
			_wet_gear(s, u, ev, water)


static func _steam_step(s: Dictionary, u: Dictionary, ev: Array, was_hot: bool = false) -> void:
	if (not was_hot and int(u.get("temp", 0)) < 1) or not is_standing_water(s, u.pos):
		return
	var t: Dictionary = Board.tile(s, u.pos)
	if int(t.get("steam", -1)) < int(s.round) + STEAM_LIFE:
		_leave_steam(t, int(s.round))
		ev.append({"t": "tile_text", "c": u.pos, "s": "汽"})
	_wet_gear(s, u, ev, true)


static func _dry_gear(s: Dictionary, u: Dictionary, ev: Array, needed: int) -> void:
	var wet_body := Combat.has(s, u, "wet")
	var gear: Dictionary = u.gear_wet if u.get("gear_wet") is Dictionary else {}
	if not wet_body and gear.is_empty():
		return
	if int(u.get("soak", 0)) < needed:
		if wet_body and u.st.has("wet"):
			u.st.wet = int(u.st.wet) - 1
			if int(u.st.wet) < int(s.round):
				u.st.erase("wet")
		return
	if wet_body:
		u.st.erase("wet")
	u.erase("gear_wet")
	ev.append({"t": "text", "id": u.id, "s": "烘干"})


static func _wet_gear(s: Dictionary, u: Dictionary, ev: Array, include_metal: bool) -> void:
	var db := Db.get_data()
	if not u.get("gear_wet") is Dictionary:
		u.gear_wet = {}
	var added := false
	for e in u.equip:
		if u.broken.has(e) or not db.equipment.has(e):
			continue
		var eq: Dictionary = db.equipment[e]
		var mat := str(eq.get("material", ""))
		var soakable: bool = mat in ["cloth", "leather"] or "wet_absorb" in eq.get("tags", [])
		var metallic: bool = mat in ["iron", "copper"] or "conductive" in eq.get("tags", [])
		var open: bool = Combat.surfaced(db, u, e) or u.get("dented", {}).has(e)
		if not soakable and not (include_metal and metallic):
			continue
		if not open and not soakable:
			continue
		if not bool(u.gear_wet.get(e, false)):
			u.gear_wet[e] = true
			added = true
	if Combat.has(s, u, "wet"):
		return
	Combat.set_status(s, db, ev, u, "wet")
	if _has_mat(u, "cloth"):
		ev.append({"t": "text", "id": u.id, "s": "布吸水!"})
		if u.st.has("wet"):
			u.st.wet = int(u.st.wet) + 1
	elif added or include_metal:
		ev.append({"t": "text", "id": u.id, "s": "湿甲"})


static func _conducts(u: Dictionary) -> bool:
	return _has_kind(u, true)


static func _absorbs(u: Dictionary) -> bool:
	return _has_kind(u, false)


static func _has_mat(u: Dictionary, mat: String) -> bool:
	var db := Db.get_data()
	for e in u.equip:
		if u.broken.has(e) or not db.equipment.has(e):
			continue
		if str(db.equipment[e].get("material", "")) == mat:
			return true
	return false


static func _has_kind(u: Dictionary, metal: bool) -> bool:
	var db := Db.get_data()
	for e in u.equip:
		if u.broken.has(e) or not db.equipment.has(e):
			continue
		var eq: Dictionary = db.equipment[e]
		var mat := str(eq.get("material", ""))
		if metal:
			if mat in ["iron", "copper"] or "conductive" in eq.get("tags", []):
				return true
		elif mat in ["cloth", "leather"] or "wet_absorb" in eq.get("tags", []):
			return true
	return false


static func _exposed(s: Dictionary, u: Dictionary) -> bool:
	if Combat.has(s, u, "wet") or not u.get("dented", {}).is_empty() or not u.get("broken", {}).is_empty():
		return true
	var db := Db.get_data()
	for e in u.equip:
		if u.broken.has(e) or not db.equipment.has(e):
			continue
		if int(db.equipment[e].get("cover", {}).get("torso", 0)) > 0:
			return false
	return true


## 布置好的湿或热被打中后，用现有破绽/凹甲，而不是另开一层伤害。
static func _after_hit(s: Dictionary, ev: Array, skill: String, target) -> void:
	if skill == "":
		return
	var u = _hit_unit(s, ev, target)
	if u.is_empty():
		return
	var wet_metal := _wet_conductive(s, u)
	var hot_plate := _hot_metal(s, u)
	var wet_cloth := _soaked_cloth(s, u)
	if not wet_metal and not hot_plate and not wet_cloth:
		return
	var part := _hit_part(ev, u)
	if hot_plate:
		_loosen(s, ev, u, part, true)
	elif wet_cloth:
		_loosen(s, ev, u, part, false)
	if wet_metal:
		_open_climate(s, ev, u, "湿甲破绽!")
	elif hot_plate:
		_open_climate(s, ev, u, "热甲破绽!")
	else:
		_open_climate(s, ev, u, "湿衣破绽!")


static func _unit_by_id(s: Dictionary, id: String) -> Dictionary:
	for u in s.get("units", []):
		if u is Dictionary and str(u.get("id", "")) == id:
			return u
	return {}


static func _hit_unit(s: Dictionary, ev: Array, target) -> Dictionary:
	# 击退可能把人打离瞄准格，所以先看命中事件里的单位，再回退到格子上还站着的人。
	for e in ev:
		if not e is Dictionary:
			continue
		var kind := str(e.get("t", ""))
		var msg := str(e.get("s", ""))
		var hit: bool = kind == "dmg" or kind == "shatter"
		if kind == "text" and (msg.contains("刃上引雷") or msg.contains("触电")):
			hit = true
		if not hit:
			continue
		var u: Dictionary = _unit_by_id(s, str(e.get("id", "")))
		if u.is_empty() or int(u.get("hp", 0)) <= 0:
			continue
		return u
	if target is Vector2i:
		var standing = Board.unit_at(s, target)
		if standing != null and standing is Dictionary and int(standing.get("hp", 0)) > 0 and _hit_landed(ev, standing):
			return standing
	return {}


static func _hit_landed(ev: Array, u: Dictionary) -> bool:
	for e in ev:
		if not e is Dictionary or str(e.get("id", "")) != str(u.id):
			continue
		var kind := str(e.get("t", ""))
		if kind == "dmg" or kind == "shatter":
			return true
		if kind == "text":
			var msg := str(e.get("s", ""))
			if msg.contains("刃上引雷") or msg.contains("触电"):
				return true
	return false


static func _hit_part(ev: Array, u: Dictionary) -> String:
	for e in ev:
		if e is Dictionary and e.get("t") == "dmg" and str(e.get("id", "")) == str(u.id):
			var part := str(e.get("part", ""))
			if part != "":
				return part
	return "torso"


static func _wet_conductive(s: Dictionary, u: Dictionary) -> bool:
	if not _conducts(u):
		return false
	if Combat.has(s, u, "wet"):
		return true
	if is_standing_water(s, u.pos) or is_wet(s, u.pos):
		return true
	return _gear_wet_kind(u, true)


static func _soaked_cloth(s: Dictionary, u: Dictionary) -> bool:
	if not _absorbs(u):
		return false
	if Combat.has(s, u, "wet"):
		return true
	if is_standing_water(s, u.pos) or is_wet(s, u.pos):
		return true
	return _gear_wet_kind(u, false)


static func _hot_metal(s: Dictionary, u: Dictionary) -> bool:
	if not _conducts(u):
		return false
	if int(u.get("temp", 0)) >= 1 or Combat.has(s, u, "burning"):
		return true
	if is_fire(s, u.pos):
		return true
	if not Board.inside(s, u.pos):
		return false
	var heat := felt_temp(Board.tile(s, u.pos))
	if heat >= TEMP_MAX:
		return true
	return Runtime.has(s, "tide_open") and heat >= 1


static func _gear_wet_kind(u: Dictionary, metal: bool) -> bool:
	var gear: Dictionary = u.gear_wet if u.get("gear_wet") is Dictionary else {}
	var db := Db.get_data()
	for e in gear:
		if not bool(gear[e]) or u.get("broken", {}).has(e) or not db.equipment.has(e):
			continue
		var eq: Dictionary = db.equipment[e]
		var mat := str(eq.get("material", ""))
		if metal:
			if mat in ["iron", "copper"] or "conductive" in eq.get("tags", []):
				return true
		elif mat in ["cloth", "leather"] or "wet_absorb" in eq.get("tags", []):
			return true
	return false


static func _loosen(s: Dictionary, ev: Array, u: Dictionary, part: String, heated: bool) -> void:
	var db := Db.get_data()
	var e := Combat.outer_gear(db, u, part if part != "" else "torso")
	if e == "" or u.get("broken", {}).has(e):
		return
	if not u.has("dented"):
		u.dented = {}
	if u.dented.has(e):
		if heated and Runtime.has(s, "tide_open") and float(u.get("seam_wide", 0.0)) <= 1.001:
			u.seam_wide = 1.5
			ev.append({"t": "text", "id": u.id, "s": "热甲裂缝!"})
		return
	u.dented[e] = true
	if not u.has("dent_scar"):
		u.dent_scar = {}
	u.dent_scar[e] = true
	ev.append({"t": "text", "id": u.id, "s": "热甲松动!" if heated else "湿衣松动!"})


static func _open_climate(s: Dictionary, ev: Array, u: Dictionary, text: String) -> void:
	var db := Db.get_data()
	var had := Combat.has(s, u, "exposed")
	var before := int(u.st.get("exposed", 0))
	if not had:
		Combat.expose(s, db, ev, u)
	var until := maxi(int(u.st.get("exposed", 0)), int(s.round) + 1)
	if had:
		until = maxi(until, before + 1)
	if Runtime.has(s, "tide_open"):
		until += 1
	u.st.exposed = until
	# 这一击已经因触电露出破绽时，只在破绽被延长时再写一句，避免盖住原雷字。
	var shocked := ev.any(func(e): return e is Dictionary and str(e.get("id", "")) == str(u.id) and str(e.get("s", "")).contains("触电"))
	if shocked and had:
		if until > before:
			ev.append({"t": "text", "id": u.id, "s": "破绽还在!"})
		return
	if not ev.any(func(e): return e is Dictionary and str(e.get("id", "")) == str(u.id) and str(e.get("s", "")) == text):
		ev.append({"t": "text", "id": u.id, "s": text})

## 甲脱落时给一句短报，不另开教程横幅。同一轮已报过的不再重复。
static func _announce_strip(s: Dictionary, ev: Array) -> void:
	var seen := {}
	for e in ev:
		if e is Dictionary and str(e.get("t", "")) == "text" and str(e.get("s", "")) == "甲脱落了":
			seen[str(e.get("id", ""))] = true
	var add: Array = []
	for e in ev:
		if not e is Dictionary or str(e.get("t", "")) != "shatter":
			continue
		var id := str(e.get("id", ""))
		if id == "" or seen.has(id):
			continue
		var u: Dictionary = _unit_by_id(s, id)
		if u.is_empty():
			continue
		seen[id] = true
		add.append({"t": "text", "id": id, "s": "甲脱落了"})
	ev.append_array(add)


## 场上短标：湿甲、过热、松动、破绽、甲脱落后的裸露部位，以及暂时的手残/脚残/头残。残标带剩余倒数，和棋盘徽章同一写法，例如「手残2」。干温完好的单位不标。单纯潮湿不标「电」。还穿着完好甲的部位不标「裸」。残标只在致残倒数未结束时出现，不是「裸」也不是「破」。
static func unit_tells(s: Dictionary, u: Dictionary) -> Array:
	var out: Array = []
	if u.is_empty() or int(u.get("hp", 0)) <= 0:
		return out
	if _unit_wet(s, u):
		out.append("湿")
	if _unit_hot(u):
		out.append("热")
	if _unit_loose(u):
		out.append("松")
	if Combat.has(s, u, "exposed"):
		out.append("破")
	if not Combat.bare_parts(Db.get_data(), u).is_empty():
		out.append("裸")
	for part in ["arm", "leg", "head"]:
		var n := Combat.cripple_left(s, u, part)
		if n > 0:
			out.append(str(Combat.CRIP_WORD[part]) + str(n))
	return out


## 查看面板上的同一组短标，避免和场上字各写一套。
static func inspect_marks_line(s: Dictionary, u: Dictionary) -> String:
	var marks: Array = unit_tells(s, u)
	if marks.is_empty():
		return ""
	return "短标：" + " ".join(marks)


## 瞄准窗口短标：当前可追的裸露部位（部位名＋已有「裸露」角标），以及还在倒数里的残标。不另造字。
static func aim_marks_line(s: Dictionary, u: Dictionary) -> String:
	if u.is_empty() or int(u.get("hp", 0)) <= 0:
		return ""
	var db := Db.get_data()
	var bits: PackedStringArray = PackedStringArray()
	var bare: Array = Combat.bare_parts(db, u)
	for p in db.parts.order:
		if p in bare:
			var nm := str(db.parts[p].name)
			bits.append(nm + "(裸露)")
	for mark in Combat.cripple_badges(s, u):
		bits.append(str(mark))
	if bits.is_empty():
		return ""
	return "短标：" + " ".join(bits)


static func unit_mark_map(s: Dictionary) -> Dictionary:
	return _mark_map(s, false)


## 场上短标不重复画残：棋盘徽章已经写出「手残2」，这里只保留湿/热/松/破/裸。查看面板仍用完整的 unit_tells。
static func field_tells(s: Dictionary, u: Dictionary) -> Array:
	var out: Array = []
	for mark in unit_tells(s, u):
		if not _is_cripple_tell(mark):
			out.append(mark)
	return out


static func field_mark_map(s: Dictionary) -> Dictionary:
	return _mark_map(s, true)


static func _is_cripple_tell(mark) -> bool:
	var m := str(mark)
	for word in Combat.CRIP_WORD.values():
		if m == word or m.begins_with(str(word)):
			return true
	return false


static func _mark_map(s: Dictionary, field: bool) -> Dictionary:
	var out := {}
	if s.is_empty() or not s.get("units") is Array:
		return out
	for u in s.units:
		if not u is Dictionary:
			continue
		var marks: Array = field_tells(s, u) if field else unit_tells(s, u)
		if not marks.is_empty():
			out[str(u.id)] = marks
	return out


static func _unit_wet(s: Dictionary, u: Dictionary) -> bool:
	if Combat.has(s, u, "wet"):
		return true
	var gear: Dictionary = u.gear_wet if u.get("gear_wet") is Dictionary else {}
	var db := Db.get_data()
	for e in u.get("equip", []):
		if u.get("broken", {}).has(e) or not db.equipment.has(e):
			continue
		var value = gear.get(e, false)
		if value is bool and value:
			return true
		if (value is int or value is float) and int(value) != 0:
			return true
	return false


static func _unit_hot(u: Dictionary) -> bool:
	return int(u.get("temp", 0)) >= 1


static func _unit_loose(u: Dictionary) -> bool:
	var db := Db.get_data()
	for p in db.parts.order:
		if Combat.outer_tell(db, u, str(p)) in ["凹", "撬"]:
			return true
	return false
