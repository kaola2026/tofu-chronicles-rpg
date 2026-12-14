extends RefCounted

const Db = preload("res://core/db.gd")

const KIND := "cloth_robe"
const FOE_ID := "world_foe_6"
const FROM_KIND := "robe"

static func spec() -> Dictionary:
	return {
		"name": "布袍",
		"cover": {"torso": 1},
		"weight": 1,
		"material": "cloth",
		"mdef": 0,
		"slot": "armor",
		"tags": ["wet_absorb"],
		"sockets": 1,
	}


## 只把这件有躯干覆盖的布袍登记进当前进程的 RPG 用装备表。不改共享 equipment.json，也不写入原规则的掉落表。
static func install() -> void:
	var db := Db.get_data()
	if not db.get("equipment") is Dictionary:
		return
	if db.equipment.has(KIND):
		return
	db.equipment[KIND] = spec().duplicate(true)


static func ensure(s: Dictionary) -> void:
	install()
	outfit(s)


## 只给还活着、仍穿着无覆盖法袍的协作课火术士就地换上罩身布袍。已穿着罩身布袍的不改套；没有或已死的不重刷。
static func outfit(s: Dictionary) -> void:
	install()
	if s.is_empty() or not s.get("units") is Array:
		return
	_outfit_list(s.units)
	if not s.get("atlas") is Dictionary:
		return
	for parked in s.atlas.values():
		if parked is Dictionary and parked.get("units") is Array:
			_outfit_list(parked.units)


static func _outfit_list(units: Array) -> void:
	for u in units:
		if u is Dictionary:
			_outfit_unit(u)


static func _outfit_unit(u: Dictionary) -> void:
	if str(u.get("id", "")) != FOE_ID or int(u.get("hp", 0)) <= 0:
		return
	var eq: Array = u.get("equip", [])
	if KIND in eq:
		return
	if not FROM_KIND in eq:
		return
	for i in eq.size():
		if str(eq[i]) == FROM_KIND:
			eq[i] = KIND
	u.equip = eq
	_rename_key(u, "broken")
	_rename_key(u, "dented")
	_rename_key(u, "dent_scar")
	_rename_key(u, "sockets")
	if u.get("gear_wet") is Dictionary and u.gear_wet.has(FROM_KIND):
		u.gear_wet[KIND] = u.gear_wet[FROM_KIND]
		u.gear_wet.erase(FROM_KIND)


static func _rename_key(u: Dictionary, field: String) -> void:
	if not u.get(field) is Dictionary or not u[field].has(FROM_KIND):
		return
	if not u[field].has(KIND):
		u[field][KIND] = u[field][FROM_KIND]
	u[field].erase(FROM_KIND)
