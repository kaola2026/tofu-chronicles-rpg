extends RefCounted

const Growth = preload("res://rpg/growth.gd")
const World = preload("res://rpg/world.gd")
const PATH := "user://rpg_profile_v1.json"

static func load_profile() -> Dictionary:
	if not FileAccess.file_exists(PATH):
		return {"ok": true, "exists": false, "profile": {}, "error": ""}
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file == null:
		return {"ok": false, "exists": true, "profile": {}, "error": "无法读取 RPG 存档"}
	var parser := JSON.new()
	var parsed := parser.parse(file.get_as_text())
	var value = parser.data if parsed == OK else null
	var recovered := false
	if value is Dictionary and int(value.get("schema", 0)) == 3 and value.get("world") is Dictionary:
		recovered = World.repair_position(value.world)
	if not value is Dictionary or not Growth.validate(value):
		return {"ok": false, "exists": true, "profile": {}, "error": "RPG 存档损坏或版本不支持，未覆盖文件"}
	for k in ["schema", "next_uid", "active", "pending_reward"]:
		value[k] = int(value[k])
	for k in ["equipped", "cleared"]:
		value[k] = value[k].map(func(v): return int(v))
	for it in value.inventory:
		it.uid = int(it.uid)
	if int(value.schema) >= 2:
		for key in ["insight", "skill_budget", "gear_budget"]:
			value[key] = int(value[key])
		for key in ["levels", "retired"]:
			for id in value[key]:
				value[key][id] = int(value[key][id])
		value.lessons = value.lessons.map(func(v): return int(v))
	if int(value.schema) == 3:
		value.world.pos = value.world.pos.map(func(v): return int(v))
		value.world.battle_stage = int(value.world.battle_stage)
		for tile in value.world.changes.values():
			for state in tile.st:
				tile.st[state] = int(tile.st[state])
	if int(value.schema) == 4:
		value.legacy_active = int(value.get("legacy_active", -1))
		if value.get("legacy_world") is Dictionary:
			value.legacy_world.pos = value.legacy_world.pos.map(func(v): return int(v))
			value.legacy_world.battle_stage = int(value.legacy_world.battle_stage)
			for tile in value.legacy_world.changes.values():
				for state in tile.st:
					tile.st[state] = int(tile.st[state])
	return {"ok": true, "exists": true, "profile": Growth.migrate(value), "error": "", "recovered": recovered}

static func save_profile(p: Dictionary) -> Error:
	if not Growth.validate(p):
		return ERR_INVALID_DATA
	var file := FileAccess.open(PATH + ".tmp", FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(p, "\t"))
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		return error
	if FileAccess.file_exists(PATH):
		var parser := JSON.new()
		if parser.parse(FileAccess.get_file_as_string(PATH)) == OK and parser.data is Dictionary and int(parser.data.get("schema", 0)) in [1, 2, 3]:
			var suffix := ".schema%d.bak" % int(parser.data.schema)
			var backup_path := PATH + suffix
			var original_hash := FileAccess.get_sha256(PATH)
			if FileAccess.file_exists(backup_path) and FileAccess.get_sha256(backup_path) != original_hash:
				backup_path = PATH + ".schema%d.%s.bak" % [int(parser.data.schema), original_hash]
			if FileAccess.file_exists(backup_path):
				if FileAccess.get_sha256(backup_path) != original_hash:
					return ERR_FILE_CORRUPT
			else:
				var backup := DirAccess.copy_absolute(ProjectSettings.globalize_path(PATH), ProjectSettings.globalize_path(backup_path))
				if backup != OK:
					return backup
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(PATH + ".tmp"), ProjectSettings.globalize_path(PATH))
