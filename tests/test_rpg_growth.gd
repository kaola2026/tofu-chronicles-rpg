extends SceneTree

const Session = preload("res://rpg/session.gd")
const Fixture = preload("res://tests/rpg_fixture.gd")
const Growth = preload("res://rpg/growth.gd")
const Store = preload("res://rpg/store.gd")
const Rules = preload("res://core/rules.gd")
const Db = preload("res://core/db.gd")
const Chapters = preload("res://rpg/chapters.gd")

var failures := 0

func check(value: bool, message: String) -> void:
	if not value:
		printerr("FAIL " + message)
		failures += 1

func _init() -> void:
	var p := Growth.fresh()
	check(Growth.validate(p), "新建有效")
	check(Growth.command(p, "begin:3") != "", "不能跳关")
	var original := Fixture.build(p, 0)
	check("leather" in original.units[0].equip, "原有躯甲防护")
	check(not Rules.ready(original, original.units[0], "wind"), "未析构不能风推")
	check(Growth.command(p, "etch:1") == "", "析构皮甲")
	check(Growth.item(p, 1).is_empty() and not 1 in p.equipped, "实物与覆盖消失")
	var s := Fixture.build(p, 0)
	var h: Dictionary = s.units[0]
	check(not "leather" in h.equip and Rules.ready(s, h, "wind"), "印记改变动作集合与装备而非倍率")
	var foe: Dictionary = s.units[1]
	var old_pos: Vector2i = foe.pos
	var result := Rules.apply(s, {"type": "skill", "id": h.id, "skill": "wind", "target": foe.pos})
	check(result.ok and foe.pos != old_pos, "风推真实改变位置")
	check(Growth.command(p, "etch:2") == "", "铁盔换土墙")
	s = Fixture.build(p, 0)
	h = s.units[0]
	var c := Vector2i(4, 6)
	result = Rules.apply(s, {"type": "skill", "id": h.id, "skill": "earthwall", "target": c})
	check(result.ok and s.tiles[c.y][c.x].type == "wall", "土墙真实改变环境")
	check(Growth.command(p, "etch:3") == "" and p.slots.size() == 3 and "bolt" in p.marks and "bolt" in p.slots, "cost足够时第三印记也可自动装配")
	check(Growth.command(p, "slot:bolt") == "", "先卸下第三印记")
	p.skill_budget = 4
	check(Growth.command(p, "slot:bolt") != "", "cost预算不能超支")
	check(Growth.command(p, "slot:earthwall") == "" and Growth.command(p, "slot:bolt") == "", "换装印记")
	p.skill_budget = 8
	var world: Dictionary = Session.decode(p.continuum)
	Chapters.open(world, 2)
	Session.sync_build(world, p)
	world.units[0].pos = Vector2i(6, 3)
	Session.detect(world)
	Session.settle(world, p)
	var before: Array = p.inventory.duplicate(true)
	check(Growth.command(p, "slot:wind") != "", "战斗中不能改成长")
	world.units[0].hp = 0
	Session.settle(world, p)
	p.continuum = Session.encode(world)
	check(p.inventory == before and p.marks.size() == 3, "失败保留成长无奖励")
	check(Store.save_profile(p) == OK, "第一次保存")
	var loaded := Store.load_profile()
	check(loaded.ok and loaded.profile == p, "完整第一次恢复")
	Session.rescue(world, p)
	Rules.unit(world, "world_foe_0").hp = 0
	Session.settle(world, p)
	p.continuum = Session.encode(world)
	check(p.inventory.size() == 1 and p.cleared == [0], "首胜固定装备即时入库")
	var count: int = p.inventory.size()
	Session.settle(world, p)
	check(p.inventory.size() == count, "首胜唯一")
	check(Store.save_profile(p) == OK and Store.load_profile().profile == p, "第二次恢复")
	var invalid := p.duplicate(true)
	invalid.equipped = [999]
	check(Store.save_profile(invalid) == ERR_INVALID_DATA and Store.load_profile().profile == p, "损坏状态不覆盖旧档")
	var q := Growth.fresh()
	check(Growth.command(q, "etch:3") == "", "铜刃铭刻雷击")
	q.inventory.append({"uid": 4, "kind": "helm"})
	q.next_uid = 5
	check(Growth.command(q, "equip:4") == "" and not 2 in q.equipped, "重复装备同部位只能一件生效")
	check(Growth.command(q, "etch:4") == "", "重复实物可用于首次铭刻")
	count = q.inventory.size()
	check(Growth.command(q, "etch:2") != "" and q.inventory.size() == count, "已知印记不吞重复装备")
	var text := FileAccess.get_file_as_string(Store.PATH)
	var temp_dir := ProjectSettings.globalize_path(Store.PATH + ".tmp")
	check(DirAccess.make_dir_absolute(temp_dir) == OK, "真实写入失败夹具")
	check(Store.save_profile(p) != OK and FileAccess.get_file_as_string(Store.PATH) == text, "写失败保留上次成功档")
	DirAccess.remove_absolute(temp_dir)
	var file := FileAccess.open(Store.PATH, FileAccess.WRITE)
	file.store_string("{broken")
	file.close()
	check(not Store.load_profile().ok, "损坏存档不得静默新建")
	print("RPG GROWTH " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
