extends SceneTree

const Growth = preload("res://rpg/growth.gd")
const Skills = preload("res://rpg/skills.gd")
const Session = preload("res://rpg/session.gd")
const Rules = preload("res://core/rules.gd")
const Store = preload("res://rpg/store.gd")
const Zones = preload("res://rpg/zones.gd")
const Board = preload("res://core/board.gd")
const Haze = preload("res://rpg/haze.gd")
const Combat = preload("res://core/combat.gd")
const Ranges = preload("res://core/ranges.gd")
const Chapters = preload("res://rpg/chapters.gd")
var failures := 0

func check(value: bool, message: String) -> void:
	if not value:
		printerr("FAIL " + message)
		failures += 1

func same_cells(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for c in a:
		if not c in b:
			return false
	return true

func _init() -> void:
	var old := {"schema": 1, "next_uid": 4, "inventory": [{"uid": 1, "kind": "leather"}, {"uid": 2, "kind": "helm"}, {"uid": 3, "kind": "copper_dagger"}], "equipped": [1, 2], "marks": ["wind", "bolt"], "slots": ["wind", "bolt"], "cleared": [], "active": 0, "pending_reward": -1, "last_result": ""}
	check(Growth.validate(old), "真实v1数据有效")
	var text := JSON.stringify(old)
	var file := FileAccess.open(Store.PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	var loaded := Store.load_profile()
	var migrated: Dictionary = loaded.profile
	check(loaded.ok and int(migrated.schema) == 4 and migrated.levels == {"wind": 1, "bolt": 1}, "v1技能无损迁移为Lv1")
	for key in ["inventory", "equipped", "marks", "slots", "cleared", "active", "pending_reward"]:
		check(migrated[key] == old[key], "迁移保留 " + key)
	check(FileAccess.get_file_as_string(Store.PATH) == text, "读取迁移不改原文件")
	var snapshot := var_to_str(migrated)
	check(Growth.command(migrated, "study:rapid_thought") != "" and var_to_str(migrated) == snapshot, "迁移后中断战斗仍锁build")
	check(Store.save_profile(migrated) == OK and FileAccess.get_file_as_string(Store.PATH + ".schema1.bak") == text, "首次v2保存保留原v1字节备份")
	migrated = Store.load_profile().profile
	check(migrated.insight == 6 and Growth.command(migrated, "slot:wind") != "", "重启锁定且不重复发迁移点")
	var heavy := old.duplicate(true)
	heavy.inventory.append({"uid": 4, "kind": "firebrand"})
	heavy.inventory.append({"uid": 5, "kind": "tower_shield"})
	heavy.inventory.append({"uid": 6, "kind": "greaves"})
	heavy.next_uid = 7
	heavy.equipped = [1, 2, 4, 5, 6]
	check(Growth.validate(heavy), "v1无预算的旧重装组合仍可读")
	var heavy_new := Growth.migrate(heavy)
	check(heavy_new.gear_budget == 16 and heavy_new.equipped == heavy.equipped and Growth.validate(heavy_new), "无损迁移保留超出新默认预算的旧穿戴")
	var p := Growth.fresh()
	for id in ["sword_art", "magic_art", "rapid_thought", "parallel_thought", "mirror_self", "focus_aura"]:
		check(Growth.command(p, "study:" + id) == "", "导师学习 " + id)
	check(p.insight == 0 and p.slots.is_empty(), "学习不自动装配，不偷生效")
	check(Growth.command(p, "slot:sword_art") == "" and Growth.command(p, "slot:magic_art") == "", "装主动技能")
	snapshot = var_to_str(p)
	check(Growth.command(p, "train:sword_art") != "" and Growth.command(p, "evolve:sword_master") != "" and var_to_str(p) == snapshot, "等级资源前置失败不扣点或技能")
	check(Growth.command(p, "slot:parallel_thought") != "" and var_to_str(p) == snapshot, "技能cost拒绝超支")
	for stage in [4, 5, 6]:
		var state: Dictionary = Session.decode(p.continuum)
		Chapters.open(state, 2)
		Rules.unit(state, "world_foe_%d" % stage).hp = 0
		Session.settle(state, p)
		p.continuum = Session.encode(state)
	check(p.insight == 36 and p.lessons == [4, 5, 6] and p.cleared.is_empty(), "演练首胜不污染主线与装备奖励")
	check(Growth.command(p, "trainmax:sword_art") == "" and Skills.level(p, "sword_art") == 10, "连训到10")
	check("strip" in Skills.actions(p) and Skills.cost(p, "sword_art") == 2, "等级真正解锁动作与降低cost")
	var poor := p.duplicate(true)
	poor.insight = 0
	var poor_snapshot := var_to_str(poor)
	check(Growth.command(poor, "evolve:sword_master") != "" and var_to_str(poor) == poor_snapshot, "等级满足但点数不足也不吞传承源")
	snapshot = var_to_str(p)
	check(Growth.command(p, "train:sword_art") != "" and var_to_str(p) == snapshot, "10级封顶不扣资源")
	check(Growth.command(p, "evolve:sword_master") == "" and p.retired.sword_art == 10 and not "sword_art" in p.marks and not "sword_art" in p.slots, "晋升消耗源并保留传承记录")
	check(Skills.level(p, "sword_master") == 1 and not "sword_master" in p.slots, "上位1级需要重新装配")
	check(Growth.command(p, "trainmax:sword_master") == "" and Growth.command(p, "trainmax:magic_art") == "", "上位与魔法满级")
	check(Growth.command(p, "evolve:spellblade") == "", "满足前置成功融合")
	check(p.retired.sword_master == 10 and p.retired.magic_art == 10 and Skills.level(p, "spellblade") == 1, "源消耗与目标等级正确")
	check(Growth.command(p, "slot:spellblade") == "", "装配融合能力")
	for id in ["lunge", "cleave", "strip", "twin_slash", "bolt", "splash", "flame", "wind"]:
		check(id in Skills.actions(p), "融合继承动作 " + id)
	snapshot = var_to_str(p)
	check(Growth.command(p, "evolve:spellblade") != "" and var_to_str(p) == snapshot, "不能重复融合或重复扣点")
	check(Growth.command(p, "study:sword_art") != "", "已消耗的传承源不能复领")
	var state: Dictionary = Session.decode(p.continuum)
	Chapters.open(state, 2)
	Session.settle(state, p)
	check(p.insight == 4, "36点扣27级与5配方，重复尸体不再发点")
	check(Growth.command(p, "begin:4") != "", "旧独立战斗不可刷资源")
	p.inventory.append({"uid": 4, "kind": "firebrand"})
	p.inventory.append({"uid": 5, "kind": "tower_shield"})
	p.next_uid = 6
	check(Growth.command(p, "equip:4") == "", "装备cost可装")
	snapshot = var_to_str(p)
	check(Growth.command(p, "equip:5") != "" and var_to_str(p) == snapshot, "装备cost超支不替换或扣物品")
	check(Store.save_profile(p) == OK and Store.load_profile().profile == p, "升级融合后完整存取")
	var grown := p.duplicate(true)
	state = Session.decode(p.continuum)
	Chapters.open(state, 2)
	Rules.unit(state, "hero").hp = 0
	Session.settle(state, p)
	p.continuum = Session.encode(state)
	for key in ["levels", "retired", "slots", "insight", "inventory", "lessons"]:
		check(p[key] == grown[key], "败北保留 " + key)
	check(Store.save_profile(p) == OK and Store.load_profile().profile == p, "败北成长第二次完整存取")
	check(Skills.TYPES.size() == 4 and Skills.TYPES.sustain == "持续", "主动被动光环持续四类")
	var pyre := Growth.fresh()
	check(Growth.command(pyre, "study:fire_floor") == "" and pyre.insight == 5, "导师可学火毯")
	check(Growth.command(pyre, "slot:fire_floor") == "" and "fire_floor" in Skills.actions(pyre), "装配后获得火毯动作")
	var field: Dictionary = Session.decode(pyre.continuum)
	Chapters.open(field, 2)
	Session.sync_build(field, pyre)
	var laid := Session.apply(field, pyre, {"type": "skill", "id": "hero", "skill": "fire_floor", "target": Vector2i(4, 3)})
	check(laid.ok and field.continuity.phase == "explore" and field.continuity.engaged.is_empty(), "打空地铺火毯仍在探索")
	check(field.tiles[3][4].st.has("fire") and field.tiles[3][5].st.has("fire") and field.tiles[4][4].st.has("fire"), "3×3火焰带留在地上")
	var walk := Session.apply(field, pyre, {"type": "move", "id": "hero", "path": [Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3), Vector2i(6, 3)]})
	check(walk.ok and field.continuity.phase == "combat" and "world_foe_0" in field.continuity.engaged, "布火后再走进发现距离才开战")
	check(field.tiles[3][4].st.has("fire"), "开战时火焰带仍在")
	var hit := Growth.fresh()
	Growth.command(hit, "study:fire_floor")
	Growth.command(hit, "slot:fire_floor")
	var aimed: Dictionary = Session.decode(hit.continuum)
	Chapters.open(aimed, 2)
	Session.sync_build(aimed, hit)
	Rules.unit(aimed, "world_foe_1").pos = Vector2i(5, 3)
	var shot := Session.apply(aimed, hit, {"type": "skill", "id": "hero", "skill": "fire_floor", "target": Vector2i(4, 3)})
	check(shot.ok and aimed.continuity.phase == "combat" and "world_foe_1" in aimed.continuity.engaged, "火毯打到敌人则开战")
	var mason := Growth.fresh()
	check(Skills.catalog()["earthwall"].study and str(Skills.catalog()["earthwall"].desc).contains("挡路"), "导师详情可见土墙")
	check(Growth.command(mason, "study:earthwall") == "" and mason.insight == 5, "导师可学土墙")
	check(Growth.command(mason, "slot:earthwall") == "" and "earthwall" in Skills.actions(mason), "装配后获得土墙动作")
	check(Growth.command(mason, "study:earthwall") != "", "已学会不能再学")
	var yard: Dictionary = Session.decode(mason.continuum)
	Chapters.open(yard, 2)
	Session.sync_build(yard, mason)
	var raised := Session.apply(yard, mason, {"type": "skill", "id": "hero", "skill": "earthwall", "target": Vector2i(4, 3)})
	check(raised.ok and yard.tiles[3][4].type == "wall" and yard.continuity.phase == "explore" and yard.continuity.engaged.is_empty(), "探索空地立墙仍在探索")
	var blocked := Session.apply(yard, mason, {"type": "move", "id": "hero", "path": [Vector2i(3, 3), Vector2i(4, 3)]})
	check(Rules.unit(yard, "hero").pos != Vector2i(4, 3) and yard.tiles[3][4].type == "wall", "土墙挡路")
	Rules.unit(yard, "hero").acted = false
	Rules.unit(yard, "hero").moved = false
	Rules.unit(yard, "hero").spent_move = 0
	var smash := Session.apply(yard, mason, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(4, 3)})
	check(smash.ok and yard.tiles[3][4].type != "wall" and yard.continuity.phase == "explore", "探索中可按原规则破坏土墙")
	var cover := Growth.fresh()
	Growth.command(cover, "study:earthwall")
	Growth.command(cover, "slot:earthwall")
	var hid: Dictionary = Session.decode(cover.continuum)
	Chapters.open(hid, 2)
	Session.sync_build(hid, cover)
	Rules.unit(hid, "world_foe_0").pos = Vector2i(6, 3)
	var shroud := Session.apply(hid, cover, {"type": "skill", "id": "hero", "skill": "earthwall", "target": Vector2i(4, 3)})
	check(shroud.ok and hid.continuity.phase == "explore" and hid.tiles[3][4].type == "wall", "距敌4格立墙仍在探索")
	var sneak := Session.apply(hid, cover, {"type": "move", "id": "hero", "path": [Vector2i(3, 3)]})
	check(sneak.ok and hid.continuity.phase == "explore" and not Session.sees(hid, Vector2i(3, 3), Vector2i(6, 3)), "墙挡住发现视线")
	var flank := Session.apply(hid, cover, {"type": "move", "id": "hero", "path": [Vector2i(3, 4), Vector2i(4, 4), Vector2i(5, 4)]})
	check(flank.ok and hid.continuity.phase == "combat" and "world_foe_0" in hid.continuity.engaged, "绕开土墙后进入发现距离才开战")
	var ward := Growth.fresh()
	Growth.command(ward, "study:earthwall")
	Growth.command(ward, "slot:earthwall")
	var keep: Dictionary = Session.decode(ward.continuum)
	Chapters.open(keep, 2)
	Session.sync_build(keep, ward)
	Rules.unit(keep, "hero").pos = Vector2i(4, 10)
	var focus_gate: int = int(Rules.unit(keep, "hero").focus)
	var gate := Session.apply(keep, ward, {"type": "skill", "id": "hero", "skill": "earthwall", "target": Vector2i(4, 9)})
	check(not gate.ok and keep.tiles[9][4].type != "wall" and int(Rules.unit(keep, "hero").focus) == focus_gate, "不能盖住异空间门且不耗专注")
	check(Vector2i(4, 9) in Rules.targets(keep, Rules.unit(keep, "hero"), "earthwall") and not Vector2i(4, 9) in Session.targets(keep, Rules.unit(keep, "hero"), "earthwall"), "门格只在原规则目标里，会话层滤掉")
	Rules.unit(keep, "hero").pos = Vector2i(2, 4)
	var camp := Session.apply(keep, ward, {"type": "skill", "id": "hero", "skill": "earthwall", "target": Vector2i(2, 3)})
	check(not camp.ok and keep.tiles[3][2].type != "wall", "不能盖住营地")
	Rules.unit(keep, "world_foe_1").pos = Vector2i(4, 4)
	var body := Session.apply(keep, ward, {"type": "skill", "id": "hero", "skill": "earthwall", "target": Vector2i(4, 4)})
	check(not body.ok and keep.tiles[4][4].type != "wall", "不能盖住单位")
	var boxed := Growth.fresh()
	Growth.command(boxed, "study:earthwall")
	Growth.command(boxed, "slot:earthwall")
	var hall: Dictionary = Session.decode(boxed.continuum)
	Chapters.open(hall, 2)
	Session.sync_build(hall, boxed)
	var corridor: Array = [Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3)]
	for c in corridor:
		for d in Board.DIRS:
			var n: Vector2i = c + d
			if n in corridor or not Board.inside(hall, n):
				continue
			hall.tiles[n.y][n.x] = {"type": "stone", "st": {}}
	Rules.unit(hall, "hero").pos = Vector2i(4, 3)
	var choke := Session.apply(hall, boxed, {"type": "skill", "id": "hero", "skill": "earthwall", "target": Vector2i(3, 3)})
	check(not choke.ok and hall.tiles[3][3].type != "wall" and str(choke.get("why", "")).contains("出口"), "不能堵死唯一回营出口")
	hall.tiles[4][4] = {"type": "floor", "st": {}}
	hall.tiles[3][4] = {"type": "floor", "st": {}}
	hall.tiles[2][4] = {"type": "floor", "st": {}}
	var side := Session.apply(hall, boxed, {"type": "skill", "id": "hero", "skill": "earthwall", "target": Vector2i(3, 3)})
	check(side.ok and hall.tiles[3][3].type == "wall" and hall.continuity.phase == "explore", "还有第二条回营路时可以封其中一条")
	var parked := Growth.fresh()
	Growth.command(parked, "study:earthwall")
	Growth.command(parked, "slot:earthwall")
	var stored: Dictionary = Session.decode(parked.continuum)
	Chapters.open(stored, 2)
	Session.sync_build(stored, parked)
	var planted := Session.apply(stored, parked, {"type": "skill", "id": "hero", "skill": "earthwall", "target": Vector2i(4, 4)})
	check(planted.ok and stored.tiles[4][4].type == "wall", "另立一堵墙用于存盘")
	parked.continuum = Session.encode(stored)
	check(Store.save_profile(parked) == OK, "土墙世界可写入")
	var packed: Dictionary = Store.load_profile()
	var kept: Dictionary = packed.profile
	var revived: Dictionary = Session.decode(kept.continuum)
	Chapters.open(revived, 2)
	check(packed.ok and revived.tiles[4][4].type == "wall" and int(kept.schema) == 4, "读档后土墙仍在且 schema 仍为4")
	Rules.unit(revived, "world_foe_4").hp = 0
	Rules.unit(revived, "hero").pos = Vector2i(4, 10)
	Rules.unit(revived, "hero").acted = false
	Rules.unit(revived, "hero").moved = false
	Rules.unit(revived, "hero").spent_move = 0
	var entered := Session.apply(revived, kept, {"type": "move", "id": "hero", "path": [Vector2i(4, 9)]})
	check(entered.ok and Zones.current(revived) == Zones.RIFT, "带着地上土墙进入裂隙")
	check(revived.atlas.overworld.tiles[4][4].type == "wall", "地上土墙停在 atlas")
	Rules.unit(revived, "hero").pos = Vector2i(2, 5)
	Rules.unit(revived, "hero").acted = false
	Rules.unit(revived, "hero").moved = false
	Rules.unit(revived, "hero").spent_move = 0
	var exited := Session.apply(revived, kept, {"type": "move", "id": "hero", "path": [Vector2i(2, 6)]})
	check(exited.ok and Zones.current(revived) == Zones.OVERWORLD and revived.tiles[4][4].type == "wall", "从异空间返回后土墙仍在")
	var raw := FileAccess.get_file_as_string("res://tests/fixtures/v4_exact_profile.json")
	var oldp: Dictionary = JSON.parse_string(raw)
	var old_world: Dictionary = Session.decode(oldp.continuum)
	Chapters.open(old_world, 2)
	check(Session.valid(old_world) and not old_world.has("haze") and Haze.cells(old_world).is_empty() and int(oldp.schema) == 4, "旧精确快照无毒雾字段仍有效")
	var breeze := Growth.fresh()
	check(Skills.catalog()["wind_clear"].study and str(Skills.catalog()["wind_clear"].desc).contains("毒雾"), "导师详情可见清风")
	check(Growth.command(breeze, "study:wind_clear") == "" and breeze.insight == 5, "导师可学清风")
	check(Growth.command(breeze, "slot:wind_clear") == "" and "wind_clear" in Skills.actions(breeze), "装配后获得清风动作")
	var mist: Dictionary = Session.decode(breeze.continuum)
	Chapters.open(mist, 2)
	Session.sync_build(mist, breeze)
	check(Session.valid(mist) and Haze.has_at(mist, Vector2i(0, 4)) and Haze.has_at(mist, Vector2i(1, 4)) and Haze.has_at(mist, Vector2i(0, 5)), "新档驿舍旁有毒雾样例")
	check(not Haze.has_at(mist, Vector2i(2, 3)) and not Haze.has_at(mist, Vector2i(1, 3)) and not Haze.has_at(mist, Vector2i(4, 9)), "毒雾不占营地邻格或门阶")
	var empty_wind: Array = Rules.targets(mist, Rules.unit(mist, "hero"), "wind")
	check(empty_wind.is_empty() or not Vector2i(0, 4) in empty_wind, "原风推仍不能打空地")
	var hp0: int = int(Rules.unit(mist, "hero").hp)
	var step := Session.apply(mist, breeze, {"type": "move", "id": "hero", "path": [Vector2i(1, 3), Vector2i(1, 4)]})
	check(step.ok and mist.continuity.phase == "explore" and bool(Rules.unit(mist, "hero").get("poison", false)), "踩上毒雾仍在探索并中毒")
	check(int(Rules.unit(mist, "hero").hp) == hp0 - 1, "毒雾中毒按原毒沼在回合结束微伤")
	check(step.ev.any(func(e): return str(e.get("s", "")) == "吸入毒雾"), "吸入毒雾有事件反馈")
	Rules.unit(mist, "hero").acted = false
	Rules.unit(mist, "hero").moved = false
	Rules.unit(mist, "hero").spent_move = 0
	var swept := Session.apply(mist, breeze, {"type": "skill", "id": "hero", "skill": "wind_clear", "target": Vector2i(0, 4)})
	check(swept.ok and mist.continuity.phase == "explore" and mist.continuity.engaged.is_empty(), "空地吹散毒雾仍在探索")
	check(not Haze.has_at(mist, Vector2i(0, 4)) and not Haze.has_at(mist, Vector2i(1, 4)) and not Haze.has_at(mist, Vector2i(0, 5)), "清风驱散3×3毒雾")
	Rules.unit(mist, "hero").pos = Vector2i(2, 3)
	check(Session.rest(mist, breeze) == "" and not bool(Rules.unit(mist, "hero").get("poison", false)), "营地休整解除中毒")
	var shove := Growth.fresh()
	Growth.command(shove, "study:wind_clear")
	Growth.command(shove, "slot:wind_clear")
	var gust: Dictionary = Session.decode(shove.continuum)
	Chapters.open(gust, 2)
	Session.sync_build(gust, shove)
	Rules.unit(gust, "world_foe_0").pos = Vector2i(6, 3)
	var before: Vector2i = Rules.unit(gust, "world_foe_0").pos
	var blow := Session.apply(gust, shove, {"type": "skill", "id": "hero", "skill": "wind_clear", "target": Vector2i(5, 3)})
	check(blow.ok and gust.continuity.phase == "combat" and "world_foe_0" in gust.continuity.engaged, "清风推到敌人则开战")
	check(Rules.unit(gust, "world_foe_0").pos != before, "范围内敌人被原风推击退")
	var stash := Growth.fresh()
	Growth.command(stash, "study:wind_clear")
	Growth.command(stash, "slot:wind_clear")
	var held: Dictionary = Session.decode(stash.continuum)
	Chapters.open(held, 2)
	Session.sync_build(held, stash)
	check(Haze.has_at(held, Vector2i(1, 4)), "存盘前样例毒雾仍在")
	stash.continuum = Session.encode(held)
	check(Store.save_profile(stash) == OK, "含毒雾的世界可写入")
	var pack2: Dictionary = Store.load_profile()
	var recall: Dictionary = pack2.profile
	var again: Dictionary = Session.decode(recall.continuum)
	Chapters.open(again, 2)
	check(pack2.ok and Haze.has_at(again, Vector2i(0, 4)) and Haze.has_at(again, Vector2i(1, 4)) and int(recall.schema) == 4, "读档后毒雾仍在且 schema 仍为4")
	Rules.unit(again, "world_foe_4").hp = 0
	Rules.unit(again, "hero").pos = Vector2i(4, 10)
	Rules.unit(again, "hero").acted = false
	Rules.unit(again, "hero").moved = false
	Rules.unit(again, "hero").spent_move = 0
	var in_rift := Session.apply(again, recall, {"type": "move", "id": "hero", "path": [Vector2i(4, 9)]})
	check(in_rift.ok and Zones.current(again) == Zones.RIFT and Haze.cells(again).is_empty(), "进入裂隙不带走地上毒雾")
	check(int(again.atlas.overworld.haze.get("0,4", 0)) > 0 and int(again.atlas.overworld.haze.get("1,4", 0)) > 0, "地上毒雾停在 atlas")
	Rules.unit(again, "hero").pos = Vector2i(2, 5)
	Rules.unit(again, "hero").acted = false
	Rules.unit(again, "hero").moved = false
	Rules.unit(again, "hero").spent_move = 0
	var back := Session.apply(again, recall, {"type": "move", "id": "hero", "path": [Vector2i(2, 6)]})
	check(back.ok and Zones.current(again) == Zones.OVERWORLD and Haze.has_at(again, Vector2i(1, 4)), "从异空间返回后毒雾仍在")
	var wiped := Growth.fresh()
	Growth.command(wiped, "study:wind_clear")
	Growth.command(wiped, "slot:wind_clear")
	var bare: Dictionary = Session.decode(wiped.continuum)
	Chapters.open(bare, 2)
	Session.sync_build(bare, wiped)
	check(Session.apply(bare, wiped, {"type": "skill", "id": "hero", "skill": "wind_clear", "target": Vector2i(0, 4)}).ok and Haze.cells(bare).is_empty(), "先吹散样例毒雾")
	Rules.unit(bare, "world_foe_4").hp = 0
	Rules.unit(bare, "hero").pos = Vector2i(4, 10)
	Rules.unit(bare, "hero").acted = false
	Rules.unit(bare, "hero").moved = false
	Rules.unit(bare, "hero").spent_move = 0
	check(Session.apply(bare, wiped, {"type": "move", "id": "hero", "path": [Vector2i(4, 9)]}).ok and Zones.current(bare) == Zones.RIFT and Haze.cells(bare).is_empty(), "清空后进入裂隙仍无雾")
	Rules.unit(bare, "hero").pos = Vector2i(2, 5)
	Rules.unit(bare, "hero").acted = false
	Rules.unit(bare, "hero").moved = false
	Rules.unit(bare, "hero").spent_move = 0
	check(Session.apply(bare, wiped, {"type": "move", "id": "hero", "path": [Vector2i(2, 6)]}).ok and Zones.current(bare) == Zones.OVERWORLD and Haze.cells(bare).is_empty(), "清空后返回地上毒雾不重生")
	Haze.seed(bare)
	check(Haze.cells(bare).is_empty(), "已有 haze 字段时不再补种")
	var old_trip: Dictionary = Session.decode(oldp.continuum)
	Chapters.open(old_trip, 2)
	Rules.unit(old_trip, "hero").pos = Vector2i(2, 3)
	check(Session.valid(old_trip) and not old_trip.has("haze"), "准备让旧档旅行时仍无雾字段")
	var jam := Growth.fresh()
	Growth.command(jam, "study:wind_clear")
	Growth.command(jam, "slot:wind_clear")
	var stuck: Dictionary = Session.decode(jam.continuum)
	Chapters.open(stuck, 2)
	Session.sync_build(stuck, jam)
	Rules.unit(stuck, "world_foe_0").pos = Vector2i(6, 3)
	stuck.tiles[3][7] = {"type": "stone", "st": {}}
	var pinned: Vector2i = Rules.unit(stuck, "world_foe_0").pos
	var bump := Session.apply(stuck, jam, {"type": "skill", "id": "hero", "skill": "wind_clear", "target": Vector2i(5, 3)})
	check(bump.ok and stuck.continuity.phase == "combat" and "world_foe_0" in stuck.continuity.engaged, "清风推到墙仍按敌对技能开战")
	check(Rules.unit(stuck, "world_foe_0").pos == pinned, "撞墙时可以不位移")
	var beam := Growth.fresh()
	check(Skills.catalog()["light_ray"].study and str(Skills.catalog()["light_ray"].desc).contains("直线"), "导师详情可见光射")
	check(Growth.command(beam, "study:light_ray") == "" and beam.insight == 5, "导师可学光射")
	check(Growth.command(beam, "slot:light_ray") == "" and "light_ray" in Skills.actions(beam), "装配后获得光射动作")
	var raymap: Dictionary = Session.decode(beam.continuum)
	Chapters.open(raymap, 2)
	Session.sync_build(raymap, beam)
	var caster: Dictionary = Rules.unit(raymap, "hero")
	check(Vector2i(4, 3) in Rules.targets(raymap, caster, "light_ray") and Vector2i(4, 3) in Session.targets(raymap, caster, "light_ray"), "通视直线空地可瞄准且高亮一致")
	check(Vector2i(3, 4) in Rules.targets(raymap, caster, "light_ray") and Vector2i(3, 4) in Session.targets(raymap, caster, "light_ray"), "45度斜向可瞄准且高亮一致")
	check(not Vector2i(5, 5) in Rules.targets(raymap, caster, "light_ray"), "非45度斜向不能光射")
	Rules.unit(raymap, "hero").pos = Vector2i(3, 3)
	caster = Rules.unit(raymap, "hero")
	check(Vector2i(11, 11) in Rules.targets(raymap, caster, "light_ray") and Vector2i(11, 11) in Session.targets(raymap, caster, "light_ray"), "斜向直线8格可瞄准且高亮一致")
	check(not Vector2i(12, 12) in Rules.targets(raymap, caster, "light_ray") and not Vector2i(12, 12) in Session.targets(raymap, caster, "light_ray"), "斜向第9格超出射程")
	Rules.unit(raymap, "hero").pos = Vector2i(2, 3)
	caster = Rules.unit(raymap, "hero")
	check(Vector2i(9, 3) in Rules.targets(raymap, caster, "light_ray"), "射程8可打到东向距离7的敌人")
	var miss := Session.apply(raymap, beam, {"type": "skill", "id": "hero", "skill": "light_ray", "target": Vector2i(4, 3)})
	check(miss.ok and raymap.continuity.phase == "explore" and raymap.continuity.engaged.is_empty(), "光射打空地仍在探索")
	var snipe := Growth.fresh()
	Growth.command(snipe, "study:light_ray")
	Growth.command(snipe, "slot:light_ray")
	var long: Dictionary = Session.decode(snipe.continuum)
	Chapters.open(long, 2)
	Session.sync_build(long, snipe)
	check(Rules.unit(long, "world_foe_0").pos == Vector2i(9, 3), "默认第一名敌人在东向直线上")
	var sniped := Session.apply(long, snipe, {"type": "skill", "id": "hero", "skill": "light_ray", "target": Vector2i(9, 3)})
	check(sniped.ok and long.continuity.phase == "combat" and long.continuity.engaged == ["world_foe_0"], "打到敌人只与该敌开战")
	var waller := Growth.fresh()
	Growth.command(waller, "study:light_ray")
	Growth.command(waller, "slot:light_ray")
	Growth.command(waller, "study:earthwall")
	Growth.command(waller, "slot:earthwall")
	var lined: Dictionary = Session.decode(waller.continuum)
	Chapters.open(lined, 2)
	Session.sync_build(lined, waller)
	check(Vector2i(9, 3) in Session.targets(lined, Rules.unit(lined, "hero"), "light_ray"), "立墙前可以光射")
	check(Session.apply(lined, waller, {"type": "skill", "id": "hero", "skill": "earthwall", "target": Vector2i(5, 3)}).ok and lined.tiles[3][5].type == "wall", "在光路上立土墙")
	Rules.unit(lined, "hero").acted = false
	check(not Vector2i(9, 3) in Session.targets(lined, Rules.unit(lined, "hero"), "light_ray") and not Vector2i(9, 3) in Rules.targets(lined, Rules.unit(lined, "hero"), "light_ray"), "新土墙挡住光射且高亮一致")
	var denied := Session.apply(lined, waller, {"type": "skill", "id": "hero", "skill": "light_ray", "target": Vector2i(9, 3)})
	check(not denied.ok and lined.continuity.phase == "explore", "被墙挡住的光射不能施放")
	Rules.unit(lined, "hero").pos = Vector2i(4, 3)
	Rules.unit(lined, "hero").acted = false
	Rules.unit(lined, "hero").moved = false
	Rules.unit(lined, "hero").spent_move = 0
	check(Session.apply(lined, waller, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(5, 3)}).ok and lined.tiles[3][5].type != "wall", "拆掉土墙")
	Rules.unit(lined, "hero").pos = Vector2i(2, 3)
	Rules.unit(lined, "hero").acted = false
	check(Vector2i(9, 3) in Session.targets(lined, Rules.unit(lined, "hero"), "light_ray"), "拆墙后光射恢复")
	waller.continuum = Session.encode(lined)
	check(Store.save_profile(waller) == OK, "光射档案可写入")
	var packed_light: Dictionary = Store.load_profile()
	var kept_light: Dictionary = packed_light.profile
	check(packed_light.ok and "light_ray" in kept_light.slots and "light_ray" in Skills.actions(kept_light), "读档后光射仍装配")
	var drifted: Dictionary = Session.decode(kept_light.continuum)
	Chapters.open(drifted, 2)
	Session.sync_build(drifted, kept_light)
	Rules.unit(drifted, "world_foe_4").hp = 0
	Rules.unit(drifted, "hero").pos = Vector2i(4, 10)
	Rules.unit(drifted, "hero").acted = false
	Rules.unit(drifted, "hero").moved = false
	Rules.unit(drifted, "hero").spent_move = 0
	check(Session.apply(drifted, kept_light, {"type": "move", "id": "hero", "path": [Vector2i(4, 9)]}).ok and Zones.current(drifted) == Zones.RIFT, "带着光射进入裂隙")
	check("light_ray" in Rules.unit(drifted, "hero").skills, "跨区后本体仍有光射")

	var gloom := Growth.fresh()
	check(Skills.catalog()["dark_veil"].study and str(Skills.catalog()["dark_veil"].desc).contains("致盲") and str(Skills.catalog()["dark_veil"].desc).contains("开战"), "导师详情可见暗蔽范围与开战时机")
	check(Growth.command(gloom, "study:dark_veil") == "" and gloom.insight == 5, "导师可学暗蔽")
	check(Growth.command(gloom, "slot:dark_veil") == "" and "dark_veil" in Skills.actions(gloom), "装配后获得暗蔽动作")
	var dusk: Dictionary = Session.decode(gloom.continuum)
	Chapters.open(dusk, 2)
	Session.sync_build(dusk, gloom)
	var caster_d: Dictionary = Rules.unit(dusk, "hero")
	check(not Vector2i(4, 3) in Rules.targets(dusk, caster_d, "dark_veil") and not Vector2i(4, 3) in Session.targets(dusk, caster_d, "dark_veil"), "空地不能暗蔽且高亮一致")
	check(not Session.apply(dusk, gloom, {"type": "skill", "id": "hero", "skill": "dark_veil", "target": Vector2i(4, 3)}).ok and dusk.continuity.phase == "explore", "打空地失败且仍在探索")
	check(not Vector2i(9, 3) in Session.targets(dusk, caster_d, "dark_veil"), "营地距默认敌人7格超出暗蔽射程4")
	var shade := Growth.fresh()
	Growth.command(shade, "study:dark_veil")
	Growth.command(shade, "slot:dark_veil")
	var close: Dictionary = Session.decode(shade.continuum)
	Chapters.open(close, 2)
	Session.sync_build(close, shade)
	Rules.unit(close, "hero").pos = Vector2i(5, 3)
	var marked: Dictionary = Rules.unit(close, "world_foe_0")
	check(Board.dist(Rules.unit(close, "hero").pos, marked.pos) == 4 and close.continuity.phase == "explore", "先站在发现距离外的射程4处")
	var opened := Session.apply(close, shade, {"type": "skill", "id": "hero", "skill": "dark_veil", "target": Vector2i(9, 3)})
	var cursed: Dictionary = Rules.unit(close, "world_foe_0")
	var round0: int = int(close.round)
	check(opened.ok and Combat.has(close, cursed, "blind") and int(cursed.hp) > 0, "命中后先落致盲并保持该敌存活")
	check(close.continuity.phase == "combat" and close.continuity.engaged == ["world_foe_0"] and int(close.round) == round0, "减益落下后原地只与该敌开战且未推进回合")
	check(not Session.apply(close, shade, {"type": "skill", "id": "hero", "skill": "dark_veil", "target": Vector2i(9, 3)}).ok, "同一行动不能连施")
	check(Session.escape(close, shade) != "", "射程4处不能立刻脱战")
	var wait1: Array = Session.end_turn(close, shade)
	check(Combat.has(close, Rules.unit(close, "world_foe_0"), "blind"), "敌方行动后致盲仍在")
	Session.end_turn(close, shade)
	check(not Combat.has(close, Rules.unit(close, "world_foe_0"), "blind"), "再过一轮致盲结束")
	var packed_src := Growth.fresh()
	Growth.command(packed_src, "study:dark_veil")
	Growth.command(packed_src, "slot:dark_veil")
	check(Store.save_profile(packed_src) == OK, "暗蔽档案可写入")
	var packed_veil: Dictionary = Store.load_profile()
	var kept_veil: Dictionary = packed_veil.profile
	check(packed_veil.ok and "dark_veil" in kept_veil.slots and "dark_veil" in Skills.actions(kept_veil), "读档后暗蔽仍装配")
	var ferry: Dictionary = Session.decode(kept_veil.continuum)
	Chapters.open(ferry, 2)
	Session.sync_build(ferry, kept_veil)
	Rules.unit(ferry, "world_foe_4").hp = 0
	Rules.unit(ferry, "hero").pos = Vector2i(4, 10)
	Rules.unit(ferry, "hero").acted = false
	Rules.unit(ferry, "hero").moved = false
	Rules.unit(ferry, "hero").spent_move = 0
	check(Session.apply(ferry, kept_veil, {"type": "move", "id": "hero", "path": [Vector2i(4, 9)]}).ok and Zones.current(ferry) == Zones.RIFT, "带着暗蔽进入裂隙")
	check("dark_veil" in Rules.unit(ferry, "hero").skills, "跨区后本体仍有暗蔽")
	var old_veil: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v4_exact_profile.json"))
	check(Growth.validate(old_veil) and not "dark_veil" in old_veil.get("marks", []) and not "dark_veil" in old_veil.get("slots", []), "旧精确快照有效且不自动获得暗蔽")
	var audit := Growth.fresh()
	Growth.command(audit, "study:light_ray")
	Growth.command(audit, "slot:light_ray")
	var beammap: Dictionary = Session.decode(audit.continuum)
	Chapters.open(beammap, 2)
	Session.sync_build(beammap, audit)
	var viewer: Dictionary = Rules.unit(beammap, "hero")
	var legal: Array = Rules.targets(beammap, viewer, "light_ray")
	check(same_cells(legal, Session.targets(beammap, viewer, "light_ray")) and same_cells(legal, Ranges.skill_cells(beammap, viewer, "light_ray", viewer.pos)), "光射高亮与Rules.targets一致")
	check(Vector2i(9, 3) in legal, "实体目标格可瞄准")
	check(Vector2i(3, 4) in legal, "营地东南45度格可瞄准")
	check(not Vector2i(5, 5) in legal, "非45度斜向不能光射")
	Rules.unit(beammap, "hero").pos = Vector2i(3, 3)
	viewer = Rules.unit(beammap, "hero")
	legal = Rules.targets(beammap, viewer, "light_ray")
	check(same_cells(legal, Session.targets(beammap, viewer, "light_ray")) and same_cells(legal, Ranges.skill_cells(beammap, viewer, "light_ray", viewer.pos)), "挪到通视斜线后高亮仍一致")
	check(Vector2i(11, 11) in legal and not Vector2i(12, 12) in legal, "斜向8格可打、9格拒绝")
	Rules.unit(beammap, "hero").pos = Vector2i(2, 3)
	var pal: Dictionary = Rules.unit(beammap, "hero").duplicate(true)
	pal.id = "pal"
	pal.team = "player"
	pal.pos = Vector2i(5, 3)
	beammap.units.append(pal)
	var blocked_line: Array = Rules.targets(beammap, Rules.unit(beammap, "hero"), "light_ray")
	check(same_cells(blocked_line, Session.targets(beammap, Rules.unit(beammap, "hero"), "light_ray")) and same_cells(blocked_line, Ranges.skill_cells(beammap, Rules.unit(beammap, "hero"), "light_ray", Vector2i(2, 3))), "友军挡路时高亮仍一致")
	check(Vector2i(5, 3) in blocked_line and not Vector2i(9, 3) in blocked_line and not Vector2i(6, 3) in blocked_line, "不能穿过友军继续光射")
	var slash := Growth.fresh()
	Growth.command(slash, "study:light_ray")
	Growth.command(slash, "slot:light_ray")
	var diag: Dictionary = Session.decode(slash.continuum)
	Chapters.open(diag, 2)
	Session.sync_build(diag, slash)
	Rules.unit(diag, "hero").pos = Vector2i(3, 3)
	check(Vector2i(11, 11) in Session.targets(diag, Rules.unit(diag, "hero"), "light_ray"), "通视斜向8格可瞄准")
	Rules.unit(diag, "hero").pos = Vector2i(2, 3)
	diag.tiles[3][3].type = "wall"
	diag.tiles[4][2].type = "wall"
	var cornered: Array = Rules.targets(diag, Rules.unit(diag, "hero"), "light_ray")
	check(same_cells(cornered, Session.targets(diag, Rules.unit(diag, "hero"), "light_ray")) and same_cells(cornered, Ranges.skill_cells(diag, Rules.unit(diag, "hero"), "light_ray", Vector2i(2, 3))), "墙角阻挡时高亮一致")
	check(not Vector2i(3, 4) in cornered and not Vector2i(10, 11) in cornered, "不能斜射穿过两堵相邻墙的夹角")
	var one_wall := Growth.fresh()
	Growth.command(one_wall, "study:light_ray")
	Growth.command(one_wall, "slot:light_ray")
	Growth.command(one_wall, "study:earthwall")
	Growth.command(one_wall, "slot:earthwall")
	var nicked: Dictionary = Session.decode(one_wall.continuum)
	Chapters.open(nicked, 2)
	Session.sync_build(nicked, one_wall)
	check(Session.apply(nicked, one_wall, {"type": "skill", "id": "hero", "skill": "earthwall", "target": Vector2i(3, 3)}).ok, "新立土墙挡住斜向一侧")
	Rules.unit(nicked, "hero").acted = false
	check(not Vector2i(3, 4) in Session.targets(nicked, Rules.unit(nicked, "hero"), "light_ray"), "单侧实心墙角也不能斜穿")
	var pal2: Dictionary = Rules.unit(beammap, "hero").duplicate(true)
	pal2.id = "pal2"
	pal2.team = "player"
	pal2.pos = Vector2i(4, 5)
	# 恢复营地再测斜向友军: beammap 英雄可能已被挪到贴边
	Rules.unit(beammap, "hero").pos = Vector2i(2, 3)
	beammap.units.append(pal2)
	var diag_ally: Array = Rules.targets(beammap, Rules.unit(beammap, "hero"), "light_ray")
	check(same_cells(diag_ally, Session.targets(beammap, Rules.unit(beammap, "hero"), "light_ray")) and same_cells(diag_ally, Ranges.skill_cells(beammap, Rules.unit(beammap, "hero"), "light_ray", Vector2i(2, 3))), "斜向友军挡路时高亮一致")
	check(Vector2i(4, 5) in diag_ally and not Vector2i(5, 6) in diag_ally and not Vector2i(10, 11) in diag_ally, "不能穿过斜向友军继续光射")
	Rules.unit(beammap, "hero").pos = Vector2i(0, 3)
	var edge_cells: Array = Ranges.skill_cells(beammap, Rules.unit(beammap, "hero"), "light_ray", Vector2i(0, 3))
	check(same_cells(edge_cells, Rules.targets(beammap, Rules.unit(beammap, "hero"), "light_ray")), "贴边光射不越界且高亮一致")

	var trail := Growth.fresh()
	Growth.command(trail, "study:wind_clear")
	Growth.command(trail, "slot:wind_clear")
	var roam: Dictionary = Session.decode(trail.continuum)
	Chapters.open(roam, 2)
	Session.sync_build(roam, trail)
	roam.haze[Haze.key(Vector2i(3, 3))] = 1
	var through := Session.apply(roam, trail, {"type": "move", "id": "hero", "path": [Vector2i(3, 3), Vector2i(4, 3)]})
	check(through.ok and roam.continuity.phase == "explore" and roam.continuity.engaged.is_empty(), "探索途经毒雾后离开仍在探索")
	check(bool(Rules.unit(roam, "hero").get("poison", false)) and Rules.unit(roam, "hero").pos == Vector2i(4, 3) and not Haze.has_at(roam, Vector2i(4, 3)), "探索多步途经毒雾即使终点离开也中毒")
	var march := Growth.fresh()
	Growth.command(march, "study:wind_clear")
	Growth.command(march, "slot:wind_clear")
	var fight: Dictionary = Session.decode(march.continuum)
	Chapters.open(fight, 2)
	Session.sync_build(fight, march)
	Session.engage(fight, "world_foe_0")
	fight.haze[Haze.key(Vector2i(3, 3))] = 1
	Rules.unit(fight, "hero").acted = false
	Rules.unit(fight, "hero").moved = false
	Rules.unit(fight, "hero").spent_move = 0
	var crossed := Session.apply(fight, march, {"type": "move", "id": "hero", "path": [Vector2i(3, 3), Vector2i(4, 3)]})
	check(crossed.ok and fight.continuity.phase == "combat", "交战中多步移动仍合法")
	check(bool(Rules.unit(fight, "hero").get("poison", false)) and Rules.unit(fight, "hero").pos == Vector2i(4, 3) and not Haze.has_at(fight, Vector2i(4, 3)), "交战多步途经毒雾即使终点离开也中毒")
	var distant := Growth.fresh()
	Growth.command(distant, "study:wind_clear")
	Growth.command(distant, "slot:wind_clear")
	Growth.command(distant, "study:light_ray")
	Growth.command(distant, "slot:light_ray")
	var wild: Dictionary = Session.decode(distant.continuum)
	Chapters.open(wild, 2)
	Session.sync_build(wild, distant)
	var far_id := "world_foe_1"
	var far_at: Vector2i = Rules.unit(wild, far_id).pos
	check(Board.dist(Rules.unit(wild, "hero").pos, far_at) > 3, "远敌超出侦察距离")
	wild.haze[Haze.key(far_at)] = 1
	var sidestep := Session.apply(wild, distant, {"type": "move", "id": "hero", "path": [Vector2i(2, 4)]})
	check(sidestep.ok and wild.continuity.phase == "explore" and wild.continuity.engaged.is_empty(), "远敌被环境初次中毒不拉开战")
	check(bool(Rules.unit(wild, far_id).get("poison", false)) and Rules.unit(wild, far_id).pos == far_at, "远敌仍会中毒且未移动")
	Rules.unit(wild, "hero").acted = false
	Rules.unit(wild, "hero").moved = false
	Rules.unit(wild, "hero").spent_move = 0
	var again_step := Session.apply(wild, distant, {"type": "move", "id": "hero", "path": [Vector2i(2, 3)]})
	check(again_step.ok and wild.continuity.phase == "explore" and wild.continuity.engaged.is_empty(), "已中毒的远敌也不会被环境变化拉战")
	var shove_fog := Growth.fresh()
	Growth.command(shove_fog, "study:wind_clear")
	Growth.command(shove_fog, "slot:wind_clear")
	var gust_fog: Dictionary = Session.decode(shove_fog.continuum)
	Chapters.open(gust_fog, 2)
	Session.sync_build(gust_fog, shove_fog)
	Rules.unit(gust_fog, "world_foe_0").pos = Vector2i(6, 3)
	gust_fog.haze[Haze.key(Vector2i(7, 3))] = 1
	var into_fog := Session.apply(gust_fog, shove_fog, {"type": "skill", "id": "hero", "skill": "wind_clear", "target": Vector2i(5, 3)})
	check(into_fog.ok and gust_fog.continuity.phase == "combat" and "world_foe_0" in gust_fog.continuity.engaged, "敌对技能把敌人推进毒雾仍按原机制开战")
	check(Rules.unit(gust_fog, "world_foe_0").pos == Vector2i(7, 3) and bool(Rules.unit(gust_fog, "world_foe_0").get("poison", false)), "被推进毒雾的敌人中毒")
	var snare := Growth.fresh()
	Growth.command(snare, "study:light_ray")
	Growth.command(snare, "slot:light_ray")
	var aimed_fog: Dictionary = Session.decode(snare.continuum)
	Chapters.open(aimed_fog, 2)
	Session.sync_build(aimed_fog, snare)
	var prey := "world_foe_0"
	aimed_fog.haze[Haze.key(Rules.unit(aimed_fog, prey).pos)] = 1
	var ray_hit := Session.apply(aimed_fog, snare, {"type": "skill", "id": "hero", "skill": "light_ray", "target": Rules.unit(aimed_fog, prey).pos})
	check(ray_hit.ok and aimed_fog.continuity.phase == "combat" and prey in aimed_fog.continuity.engaged, "敌对技能打中站在毒雾上的敌人仍开战")
	var mid := Growth.fresh()
	for id in ["earthwall", "wind_clear", "light_ray", "dark_veil"]:
		Growth.command(mid, "study:" + id)
		Growth.command(mid, "slot:" + id)
	var midfight: Dictionary = Session.decode(mid.continuum)
	Chapters.open(midfight, 2)
	Session.sync_build(midfight, mid)
	Session.engage(midfight, "world_foe_0")
	var hero: Dictionary = Rules.unit(midfight, "hero")
	hero.hp = maxi(1, int(hero.max_hp) - 5)
	hero.focus = 1
	hero.spent_move = 2
	hero.acted = true
	hero.moved = true
	hero.poison = true
	hero.cd["earthwall"] = 2
	hero.cd["light_ray"] = 1
	hero.st["blind"] = int(midfight.round) + 1
	hero.temp = 3
	hero.wounds["cut"] = 1
	var kept_hp: int = hero.hp
	var kept_focus: int = hero.focus
	var kept_move: int = hero.spent_move
	var kept_temp: int = hero.temp
	var kept_round: int = int(midfight.round)
	var kept_phase: String = str(midfight.continuity.phase)
	var kept_engaged: Array = midfight.continuity.engaged.duplicate()
	var stale: Dictionary = mid.duplicate(true)
	stale.continuum = Session.encode(midfight)
	var continued: Dictionary = Session.decode(stale.continuum)
	Chapters.open(continued, 2)
	var tired: Dictionary = Rules.unit(continued, "hero")
	tired.skills = ["strike", "guard_stance"]
	Session.sync_build(continued, stale)
	tired = Rules.unit(continued, "hero")
	check(int(tired.hp) == kept_hp and int(tired.focus) == kept_focus and int(tired.spent_move) == kept_move, "续档同步不回血、不刷焦点与已用步数")
	check(bool(tired.acted) and bool(tired.moved) and bool(tired.get("poison", false)) and int(tired.temp) == kept_temp, "续档同步不重置行动次数、位移与中毒")
	check(int(tired.cd.get("earthwall", 0)) == 2 and int(tired.cd.get("light_ray", 0)) == 1 and int(tired.st.get("blind", 0)) == kept_round + 1, "续档同步不刷新冷却与状态")
	check(int(tired.wounds.get("cut", 0)) == 1 and int(continued.round) == kept_round and str(continued.continuity.phase) == kept_phase and continued.continuity.engaged == kept_engaged, "续档同步不改伤势、回合与交战名单")
	check("earthwall" in tired.skills and "wind_clear" in tired.skills and "light_ray" in tired.skills and "dark_veil" in tired.skills, "续档同步仍会补上已装配技能")


	var camped := Growth.fresh()
	Growth.command(camped, "study:earthwall")
	Growth.command(camped, "slot:earthwall")
	Growth.command(camped, "study:light_ray")
	Growth.command(camped, "slot:light_ray")
	Growth.command(camped, "study:dark_veil")
	Growth.command(camped, "slot:dark_veil")
	var camp_world: Dictionary = Session.decode(camped.continuum)
	Chapters.open(camp_world, 2)
	Session.sync_build(camp_world, camped)
	var camp_hero: Dictionary = Rules.unit(camp_world, "hero")
	check(Board.dist(camp_hero.pos, Vector2i(4, 5)) > 3, "从营地到(4,5)确实超过土墙射程3")
	check(Session.target_error(camp_world, camp_hero, "earthwall", Vector2i(4, 5)).contains("超出射程"), "营地打(4,5)土墙说明超射程，不改射程")
	check(Session.target_error(camp_world, camp_hero, "earthwall", Vector2i(3, 3)) == "", "营地旁空地可立土墙")
	Rules.unit(camp_world, "hero").pos = Vector2i(5, 3)
	camp_hero = Rules.unit(camp_world, "hero")
	check(Session.target_error(camp_world, camp_hero, "earthwall", Vector2i(4, 5)) == "" and Vector2i(4, 5) in Session.targets(camp_world, camp_hero, "earthwall"), "从(5,3)点(4,5)土墙合法")
	check(Session.target_error(camp_world, camp_hero, "dark_veil", Vector2i(6, 3)).contains("须指定单位"), "暗蔽点空地说明须指定单位")
	check(Session.target_error(camp_world, camp_hero, "light_ray", Vector2i(5, 5)) == "", "从(5,3)南向光射空地合法")
	check(Session.target_error(camp_world, camp_hero, "light_ray", Vector2i(6, 5)).contains("直线"), "非45度斜向光射说明须沿直线")
	Rules.unit(camp_world, "hero").acted = true
	check(Session.skill_block_reason(camp_world, Rules.unit(camp_world, "hero"), "earthwall") == "本轮已行动", "已行动时给出原因")
	Rules.unit(camp_world, "hero").acted = false
	Rules.unit(camp_world, "hero").cd["earthwall"] = int(camp_world.round) + 2
	check(Session.skill_block_reason(camp_world, Rules.unit(camp_world, "hero"), "earthwall") == "冷却中", "冷却中给出原因")


	print("RPG SKILLS " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
