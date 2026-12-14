extends SceneTree
const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Store = preload("res://rpg/store.gd")
const Legacy = preload("res://rpg/world.gd")
const Rules = preload("res://core/rules.gd")
const Runtime = preload("res://rpg/runtime.gd")
const Chapters = preload("res://rpg/chapters.gd")
var failures := 0
func check(value: bool, label: String) -> void:
	if not value:
		printerr("FAIL " + label)
		failures += 1
func _init() -> void:
	for schema in [1, 2, 3]:
		var old := Growth.fresh()
		Growth.command(old, "etch:1")
		old.schema = schema
		old.erase("continuum")
		old.erase("legacy_world")
		old.erase("legacy_active")
		old.cleared = [0]
		if schema == 1:
			for key in ["levels", "retired", "insight", "lessons", "skill_budget", "gear_budget"]:
				old.erase(key)
		else:
			old.lessons = [4]
		if schema == 3:
			old.world = Legacy.fresh()
			old.world.pos = [6, 3]
			old.world.changes = {"8,3": {"type": "grass", "st": {"wet": 4}}}
		var bytes := JSON.stringify(old, "\t")
		var file := FileAccess.open(Store.PATH, FileAccess.WRITE)
		file.store_string(bytes)
		file.close()
		var loaded := Store.load_profile()
		check(loaded.ok and loaded.profile.schema == 4 and FileAccess.get_file_as_string(Store.PATH) == bytes, "读取schema%d不改原字节" % schema)
		var profile: Dictionary = loaded.profile
		for key in ["inventory", "equipped", "marks", "slots", "cleared"]:
			check(profile[key] == old[key], "schema%d无损保留%s" % [schema, key])
		var world: Dictionary = Session.decode(profile.continuum)
		Chapters.open(world, 2)
		check(Rules.unit(world, "world_foe_0").hp == 0, "首胜旧敌不重生奖励")
		if schema == 3:
			check(Rules.unit(world, "hero").pos == Vector2i(6, 3) and world.tiles[3][8].st.wet == 4, "旧实际坐标与环境迁入同Board")
		check(Store.save_profile(profile) == OK and FileAccess.get_file_as_string(Store.PATH + ".schema%d.bak" % schema) == bytes, "首次保存schema%d备份原字节" % schema)
		check(Store.load_profile().profile == profile, "迁移后再次载入不重复发成长/奖励")
	var p := Growth.fresh()
	Growth.command(p, "study:mirror_self")
	Growth.command(p, "study:parallel_thought")
	Growth.command(p, "slot:mirror_self")
	Growth.command(p, "slot:parallel_thought")
	var s: Dictionary = Session.decode(p.continuum)
	Chapters.open(s, 2)
	Session.sync_build(s, p)
	Rules.unit(s, "hero").pos = Vector2i(6, 3)
	Session.detect(s)
	Session.settle(s, p)
	check(Runtime.summon(s) == "" and int(s.rpg.extra_used) == 1, "同世界真实分身与并列预算")
	p.continuum = Session.encode(s)
	check(Store.save_profile(p) == OK, "战中含分身保存")
	var loaded := Store.load_profile()
	var restored: Dictionary = Session.decode(loaded.profile.continuum)
	Chapters.open(restored, 2)
	check(restored == s and Runtime.summon(restored) != "" and Rules.unit(restored, "rpg_echo") != null, "重启分身/到期轮数/已召唤/已用并列预算精确保留")
	Session.end_turn(restored, loaded.profile)
	Session.end_turn(restored, loaded.profile)
	check(Rules.unit(restored, "rpg_echo") == null and restored.rpg.echoes.is_empty(), "分身按原时限消失，不变成永久资源")
	Rules.unit(restored, "hero").pos = Vector2i(2, 3)
	Rules.unit(restored, "world_foe_0").pos = Vector2i(10, 3)
	Session.apply(restored, loaded.profile, {"type": "wait", "id": "hero"})
	check(Session.escape(restored, loaded.profile) == "", "远离参与敌群才能原地脱战")
	Session.engage(restored, "world_foe_0")
	Session.settle(restored, loaded.profile)
	check(restored.rpg.extra_used == 1 and restored.rpg.summoned and Runtime.summon(restored) != "", "脱战再战不刷新并列/分身资源")
	var corrupt := restored.duplicate(true)
	Rules.unit(corrupt, "hero").pos = Vector2i(-100, 999)
	check(not Session.valid(corrupt), "坏世界坐标拒绝载入")
	corrupt = restored.duplicate(true)
	Rules.unit(corrupt, "hero").cd = "broken"
	check(not Session.valid(corrupt), "坏单位字段不能进入UI再崩溃")
	corrupt = restored.duplicate(true)
	Rules.unit(corrupt, "hero").hp = 0
	Session.settle(corrupt, loaded.profile)
	corrupt.tiles[3][2].type = "wall"
	check(Session.rescue(corrupt, loaded.profile) == "" and Rules.unit(corrupt, "hero").pos != Session.HOME and Session.valid(corrupt), "营地被原技能筑墙后救援选近处空地，不卡墙")
	var previous := FileAccess.get_file_as_string(Store.PATH)
	var malformed: Dictionary = Store.load_profile().profile
	malformed.legacy_world = {}
	var bad_file := FileAccess.open(Store.PATH, FileAccess.WRITE)
	bad_file.store_string(JSON.stringify(malformed))
	bad_file.close()
	check(not Store.load_profile().ok, "坏归档字段在加载边界报错，不进入属性崩溃")
	bad_file = FileAccess.open(Store.PATH, FileAccess.WRITE)
	bad_file.store_string(previous)
	bad_file.close()
	var legacy := Growth.fresh()
	legacy.schema = 3
	for key in ["continuum", "legacy_world", "legacy_active"]:
		legacy.erase(key)
	legacy.world = Legacy.fresh()
	legacy.world.pos = [-9, 999]
	var raw := JSON.stringify(legacy)
	var first_backup := FileAccess.get_file_as_string(Store.PATH + ".schema3.bak")
	bad_file = FileAccess.open(Store.PATH, FileAccess.WRITE)
	bad_file.store_string(raw)
	bad_file.close()
	var original_hash := FileAccess.get_sha256(Store.PATH)
	var repaired := Store.load_profile()
	check(repaired.ok and repaired.recovered and Rules.unit(Session.decode(repaired.profile.continuum), "hero").pos == Session.HOME and FileAccess.get_file_as_string(Store.PATH) == raw, "旧坏坐标修复，但读取不覆写原字节")
	check(Store.save_profile(repaired.profile) == OK and FileAccess.get_file_as_string(Store.PATH + ".schema3.%s.bak" % original_hash) == raw and FileAccess.get_file_as_string(Store.PATH + ".schema3.bak") == first_backup, "已有不同同代备份时新增hash备份，不丢当前原字节也不覆盖旧备份")
	print("CONTINUOUS STORE " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
