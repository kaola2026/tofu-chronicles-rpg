## 仅单元回归使用的原生小棋盘夹具；正式游戏没有独立遭遇工厂。
extends RefCounted
const Growth = preload("res://rpg/growth.gd")
const Db = preload("res://core/db.gd")
const Spawn = preload("res://core/spawn.gd")
const Skills = preload("res://rpg/skills.gd")
const Runtime = preload("res://rpg/runtime.gd")

static func build(p: Dictionary, stage: int) -> Dictionary:
	var db := Db.get_data()
	db.config.difficulty = "normal"
	var encounter: Dictionary = Growth.catalog().stages[stage]
	var chars := {}
	for id in db.tiles:
		if not str(id).begins_with("_"):
			chars[db.tiles[id].ch] = id
	var tiles := []
	for row in encounter.map:
		var line := []
		for ch in row:
			line.append({"type": chars[ch], "st": {}})
		tiles.append(line)
	var s := {"round": 1, "w": encounter.map[0].length(), "h": encounter.map.size(), "tiles": tiles,
		"units": [], "over": "", "level": "rpg", "node": "battle"}
	var h := Spawn.spawn(s, db, "hero", encounter.player)
	h.equip = []
	for uid in p.equipped:
		h.equip.append(Growth.item(p, int(uid)).kind)
	h.skills = Skills.actions(p)
	for foe in encounter.foes:
		Spawn.spawn(s, db, foe.tpl, foe.pos)
	Runtime.install(s, p)
	return s
