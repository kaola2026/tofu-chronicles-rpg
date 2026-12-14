## 建局与生成单位:levels.json(地图+模板引用) + units.json(单位模板,含玩家角色预设)。
extends RefCounted

const Db = preload("res://core/db.gd")

## opts: {level, character}。默认见 levels.json default/player。
static func new_game(difficulty: String = "", opts: Dictionary = {}) -> Dictionary:
	var db := Db.get_data()
	if difficulty != "":
		db.config.difficulty = difficulty
	var lv_id: String = opts.get("level", db.levels.default)
	var lv: Dictionary = db.levels[lv_id]
	var by_ch := {}
	for k in db.tiles:
		if not k.begins_with("_"):
			by_ch[db.tiles[k].ch] = k
	var tiles := []
	for row in lv.map:
		var r := []
		for ch in row:
			r.append({"type": by_ch[ch], "st": {}})
		tiles.append(r)
	var s := {"round": 1, "w": lv.map[0].length(), "h": lv.map.size(), "tiles": tiles, "units": [], "over": "", "level": lv_id}
	spawn(s, db, opts.get("character", db.levels.player), lv.player_pos)
	for d in lv.units:
		spawn(s, db, d.tpl, d.pos)
	return s

## 按模板生成单位并加入 s.units。玩家模板 id 固定 "hero";重名自动加序号。hp>0 覆盖 HP(分裂用)。
static func spawn(s: Dictionary, db: Dictionary, tpl_id: String, pos, hp: int = 0) -> Dictionary:
	var t: Dictionary = db.units[tpl_id]
	var race: Dictionary = db.races[t.race]
	var uid: String = "hero" if t.team == "player" else tpl_id
	var n := 2
	if uid == "hero" and s.units.any(func(v): return v.id == uid):
		uid = tpl_id
	while s.units.any(func(v): return v.id == uid):
		uid = "%s%d" % [tpl_id, n]
		n += 1
	var max_hp: int = t.get("hp", race.hp)
	if t.team == "enemy":
		max_hp = roundi(max_hp * float(db.difficulty[db.config.difficulty].enemy_hp_mult))
	var p: Vector2i = pos if pos is Vector2i else Vector2i(pos[0], pos[1])
	var u := {"id": uid, "tpl": tpl_id, "name": t.name, "team": t.team, "race": t.race, "equip": t.equip.duplicate(),
		"skills": t.skills.duplicate(), "ai": t.get("ai", ""), "pos": p, "hp": hp if hp > 0 else max_hp,
		"max_hp": max_hp, "base_hp": max_hp, "mass_mod": 0, "st": {}, "wounds": {}, "disabled": {},
		"moved": false, "acted": false, "spent_move": 0, "broken": {}, "dented": {}, "dent_scar": {}, "cd": {}, "ai_flags": t.get("ai_flags", {}).duplicate(),
		"facing": Vector2i(0, -1) if t.team == "player" else Vector2i(0, 1), "temp": 0,
		"focus": int(race.get("focus", 3)), "split_done": false, "bonus": {}, "level": 1, "xp": 0, "egg": null,
		"stats": t.get("stats", {}).duplicate(), "sockets": {}}
	preload("res://core/sign.gd").apply_opening(db, u)
	preload("res://core/tree.gd").ensure(db, u)
	s.units.append(u)
	return u
