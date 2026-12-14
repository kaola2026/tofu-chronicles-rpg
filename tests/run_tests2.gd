## 第二批内容测试(种族/属性/新技能/装备)。由 run_tests.gd 调用。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Body = preload("res://core/body.gd")
const Db = preload("res://core/db.gd")
const Spawn = preload("res://core/spawn.gd")
const AI = preload("res://core/ai.gd")
const Intel = preload("res://core/intel.gd")

const NAMES := ["t_slime_partless", "t_slime_split", "t_slime_fire", "t_slime_conduct", "t_dwarf", "t_raise", "t_dragon",
	"t_ghost", "t_weight", "t_temp", "t_focus", "t_runup", "t_earthwall", "t_freeze", "t_ice_slide", "t_wind",
	"t_throw", "t_iron", "t_oiled", "t_shield", "t_presets", "t_ai_new"]

var t: Object   # 主测试(提供 check/arena/skill)
var db: Dictionary

func run(main: Object) -> void:
	t = main
	db = Db.get_data()
	for n in NAMES:
		var before: int = t.fails
		call(n)
		print(("PASS " if t.fails == before else "FAIL ") + n)

func ok(c: bool, m: String) -> void:
	t.check(c, m)

func U(s, id):
	return Rules.unit(s, id)

func t_slime_partless():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 0)], ["slime", Vector2i(3, 3)]])
	var sl = U(s, "slime")
	C.expose(s, db, [], sl)
	var ev := []
	C.hit(s, db, ev, sl, 3, "leg")
	ok(not ev.any(func(e): return e.t == "wound") and sl.disabled.is_empty(), "史莱姆无部位:不重伤不残疾")

func t_slime_split():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 0)], ["slime", Vector2i(3, 3)]])
	var sl = U(s, "slime")
	var ev := []
	C.hit(s, db, ev, sl, 10)
	var smalls: Array = s.units.filter(func(u): return u.race == "slime_small" and u.hp > 0)
	ok(smalls.size() == 2 and ev.any(func(e): return e.t == "split"), "半血以下分裂为两只小史莱姆")
	ok(smalls.all(func(u): return u.team == "enemy") and smalls[0].pos != smalls[1].pos, "分裂体为敌方,位置不同")
	C.hit(s, db, [], smalls[0], 1)
	ok(s.units.size() == 3, "只分裂一次")

func t_slime_fire():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 0)], ["slime", Vector2i(3, 3)]])
	var sl = U(s, "slime")
	var w0 := Body.weight(db, sl)
	C.element_unit(s, db, [], sl, "fire", 1)
	ok(Body.weight(db, sl) < w0, "遇火缩小(体重 %d->%d)" % [w0, Body.weight(db, sl)])

func t_slime_conduct():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 0)], ["slime", Vector2i(3, 0)], ["mage", Vector2i(4, 0)]])
	var m = U(s, "mage")
	var h0: int = m.hp
	t.skill(s, "hero", "bolt", Vector2i(3, 0))
	ok(m.hp < h0, "雷击史莱姆传导到相邻单位")

func t_dwarf():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 0)], ["dwarf", Vector2i(3, 3)], ["hero_dwarf", Vector2i(6, 6)]])
	var d = U(s, "dwarf")
	var m = Spawn.spawn(s, db, "mage", Vector2i(5, 5))
	ok(C.armor(db, d, "torso") > int(db.equipment.iron.cover.torso), "矮人护甲倍率加成")
	C.expose(s, db, [], d)
	C.expose(s, db, [], m)
	var e1 := []
	C.hit(s, db, e1, d, 6, "head")
	var e2 := []
	C.hit(s, db, e2, m, 6, "head")
	ok(e1[0].n < e2[0].n, "矮人头部难打 %d < %d" % [e1[0].n, e2[0].n])
	var e3 := []
	C.hit(s, db, e3, d, 6, "torso")
	ok(e3[0].armor > floori(C.armor(db, d, "torso") * 0.5), "破绽对矮人护甲减半效果弱")

func t_raise():
	var s: Dictionary = t.arena([["hero_dwarf", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	Board.tile(s, Vector2i(2, 0)).type = "dirt"
	var h = U(s, "hero")
	ok(not Vector2i(1, 0) in Rules.targets(s, h, "raise") and Vector2i(2, 0) in Rules.targets(s, h, "raise"), "土起只能对土")
	t.skill(s, "hero", "raise", Vector2i(2, 0))
	ok(Board.tile(s, Vector2i(2, 0)).type == "wall", "土 -> 土墙")

func t_dragon():
	var s: Dictionary = t.arena([["hero_dragon", Vector2i(0, 0)], ["mage", Vector2i(3, 0)]])
	var h = U(s, "hero")
	var hp0: int = h.hp
	t.skill(s, "mage", "fireball", Vector2i(0, 0))
	ok(hp0 - h.hp <= 1 and h.temp == 0, "龙人抗火且不升温")
	var mv := C.stat(db, h, "move")
	C.element_unit(s, db, [], h, "water", 0)
	ok(C.has(s, h, "chilled") and C.stat(db, h, "move") == mv - 1, "湿身鳞冷 移动-1")

func t_ghost():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 3)], ["ghost", Vector2i(3, 3)]])
	var g = U(s, "ghost")
	var h0: int = g.hp
	t.skill(s, "hero", "strike", Vector2i(3, 3))
	ok(g.hp == h0 and g.pos == Vector2i(3, 3), "幽灵免物理与击退")
	U(s, "hero").acted = false
	t.skill(s, "hero", "bolt", Vector2i(3, 3))
	ok(g.hp < h0, "雷能伤幽灵")
	ok(not C.partless(db, U(s, "hero")) and C.partless(db, g), "幽灵无部位")

func t_weight():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 0)], ["dwarf", Vector2i(3, 3)], ["giant", Vector2i(6, 6)]])
	ok(C.stat(db, U(s, "hero"), "move") == 3 and C.stat(db, U(s, "dwarf"), "move") == 2, "总重决定移动(轻3 重2)")
	var d = U(s, "dwarf")
	var w0 := Body.weight(db, d)
	d.equip.erase("shield")
	ok(Body.weight(db, d) == w0 - int(db.equipment.shield.weight), "装备计重")
	ok(Body.weight(db, U(s, "giant")) > w0, "巨人更重")

func t_temp():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 0)], ["mage", Vector2i(3, 0)]])
	var m = U(s, "mage")
	C.element_unit(s, db, [], m, "fire", 1)
	ok(m.temp == 1 and not C.has(s, m, "burning"), "第一次火:体温+1 不燃")
	C.element_unit(s, db, [], m, "fire", 1)
	ok(C.has(s, m, "burning") and m.temp == 0, "体温到 2 -> 燃烧并归零")
	C.element_unit(s, db, [], m, "ice", 1)
	C.element_unit(s, db, [], m, "ice", 1)
	ok(C.has(s, m, "frozen"), "体温到 -2 -> 冻结")
	var info: Dictionary = Intel.inspect(s, db, U(s, "hero"), m)
	ok(info.has("temp") and info.has("focus") and info.has("weight") and info.has("facing"), "解析显示体温/专注/重量/面朝")

func t_focus():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 0)], ["mage", Vector2i(1, 0)]])
	var h = U(s, "hero")
	for i in 3:
		C.hit(s, db, [], h, 6)
	ok(h.focus == 0, "受伤掉专注到 0")
	ok(Rules.targets(s, h, "bolt").is_empty() and not Rules.targets(s, h, "strike").is_empty(), "专注0:魔法不可用,物理可用")
	Rules.end_round(s)
	ok(h.focus == 1 and not Rules.targets(s, h, "bolt").is_empty(), "回合结束恢复专注")

func t_runup():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 3)], ["mage", Vector2i(3, 3)]])
	var h = U(s, "hero")
	ok(Vector2i(3, 3) in Rules.targets(s, h, "strike"), "物理近战可助跑")
	var r: Dictionary = t.skill(s, "hero", "strike", Vector2i(3, 3))
	ok(h.pos == Vector2i(2, 3) and h.moved and r.ev.any(func(e): return e.t == "move"), "助跑算移动")
	var s2: Dictionary = t.arena([["hero", Vector2i(0, 3)], ["mage", Vector2i(4, 3)]])
	Rules.apply(s2, {"type": "move", "id": "hero", "to": Vector2i(1, 3)})
	ok(not Vector2i(4, 3) in Rules.targets(s2, U(s2, "hero"), "strike"), "移动后不能再助跑")
	var s3: Dictionary = t.arena([["hero", Vector2i(0, 3)], ["mage", Vector2i(5, 3)]])
	ok(not Vector2i(5, 3) in Rules.targets(s3, U(s3, "hero"), "strike"), "助跑不超过移动力")

func t_earthwall():
	var s: Dictionary = t.arena([["hero_dwarf", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	var h = U(s, "hero")
	for x in 3:
		Board.tile(s, Vector2i(x, 1)).type = "grass"
	ok(t.skill(s, "hero", "earthwall", Vector2i(1, 1)).ok, "土墙可放空地")
	ok(Board.solid(s, db, Vector2i(1, 1)) and not Rules.move_cells(s, h).has(Vector2i(1, 1)), "土墙阻挡移动")
	ok(not t.skill(s, "hero", "earthwall", Vector2i(2, 2)).ok, "一回合只能行动一次")
	C.element_tile(s, db, [], Vector2i(0, 1), "fire")
	Rules.end_round(s)
	Rules.end_round(s)
	ok(not "fire" in Board.tile_tags(s, db, Vector2i(2, 1)) and Board.tile(s, Vector2i(2, 1)).type == "grass", "土墙挡火")

func t_freeze():
	var s: Dictionary = t.arena([["hero_dragon", Vector2i(0, 0)], ["mage", Vector2i(3, 0)]])
	var m = U(s, "mage")
	Board.tile(s, Vector2i(1, 2)).type = "puddle"
	t.skill(s, "hero", "freeze", Vector2i(1, 2))
	ok(Board.tile(s, Vector2i(1, 2)).type == "ice", "冰冻:水洼 -> 冰")
	C.set_status(s, db, [], m, "wet")
	U(s, "hero").acted = false
	t.skill(s, "hero", "freeze", m.pos)
	ok(C.has(s, m, "frozen") and Rules.targets(s, m, "fireball").is_empty() and AI.plan(s, "mage").is_empty(), "湿身被冻结:不能行动")
	var ev := []
	var hp0: int = m.hp
	C.hit(s, db, ev, m, 2)
	ok(hp0 - m.hp >= 6 and ev.any(func(e): return e.t == "wound") and not C.has(s, m, "frozen"), "冻结被打碎冰:大伤害+重伤 %d" % (hp0 - m.hp))

func t_ice_slide():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 3)], ["mage", Vector2i(1, 3)]])
	Board.tile(s, Vector2i(2, 3)).type = "ice"
	t.skill(s, "hero", "strike", Vector2i(1, 3))
	var m = U(s, "mage")
	ok(m.pos.x >= 4, "冰面额外滑 2 格 -> x=%d" % m.pos.x)

func t_wind():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 3)], ["giant", Vector2i(3, 3)]])
	t.skill(s, "hero", "wind", Vector2i(3, 3))
	ok(U(s, "giant").pos == Vector2i(4, 3), "风推:无视重量推 1 格")

func t_throw():
	var s: Dictionary = t.arena([["hero_dwarf", Vector2i(0, 3)], ["mage", Vector2i(3, 2)]])
	var h = U(s, "hero")
	ok(Rules.targets(s, h, "throw").is_empty(), "没有碎石不能投掷")
	Board.tile(s, Vector2i(1, 3)).type = "wall"
	t.skill(s, "hero", "strike", Vector2i(1, 3))
	ok(Board.tile(s, Vector2i(1, 3)).type == "dirt" and "rubble" in Board.tile_tags(s, db, Vector2i(1, 3)), "墙碎留下碎石")
	h.acted = false
	var m = U(s, "mage")
	var hp0: int = m.hp
	ok(t.skill(s, "hero", "throw", m.pos).ok and m.hp < hp0, "拾取碎石投掷造成物理伤害")
	ok(not "rubble" in Board.tile_tags(s, db, Vector2i(1, 3)), "碎石被拿走")

func t_iron():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 0)], ["dwarf", Vector2i(3, 0)], ["mage", Vector2i(0, 3)]])
	var d = U(s, "dwarf")
	d.equip.erase("shield")
	var pv: Dictionary = Rules.preview(s, {"type": "skill", "id": "hero", "skill": "bolt", "target": d.pos})
	ok(pv.ev.any(func(e): return e.t == "status" and e.s == "shocked" and e.id == "dwarf"), "铁甲导电:全身触电")
	var dm = pv.ev.filter(func(e): return e.t == "dmg" and e.id == "dwarf")[0]
	ok(dm.mult > 1.0, "铁甲雷伤倍率 >1")

func t_oiled():
	var s: Dictionary = t.arena([["hero_dwarf", Vector2i(1, 3)], ["mage", Vector2i(4, 3)]])
	var h = U(s, "hero")
	var ev := []
	C.element_unit(s, db, ev, h, "fire", 2)
	ok(ev.any(func(e): return e.t == "dmg" and e.mult > 1.0), "浸油皮甲怕火")
	var s2: Dictionary = t.arena([["hero_dwarf", Vector2i(6, 3)]])
	var e2 := []
	C.knock(s2, db, e2, U(s2, "hero"), Vector2i(1, 0), 999)
	var s3: Dictionary = t.arena([["hero", Vector2i(6, 3)]])
	var e3 := []
	C.knock(s3, db, e3, U(s3, "hero"), Vector2i(1, 0), 999)
	var dmg := func(evs): return evs.filter(func(e): return e.t == "dmg")[0].n
	ok(dmg.call(e2) < dmg.call(e3), "浸油皮甲碰撞伤害减半 %d < %d" % [dmg.call(e2), dmg.call(e3)])

func t_shield():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 3)], ["dwarf", Vector2i(1, 3)]])
	var d = U(s, "dwarf")
	d.facing = Vector2i(-1, 0)
	var h0: int = d.hp
	var r: Dictionary = t.skill(s, "hero", "strike", d.pos)
	ok(d.hp == h0 and r.ev.any(func(e): return e.get("blocked", false)), "正面被盾挡")
	var s1b: Dictionary = t.arena([["hero", Vector2i(0, 3)], ["dwarf", Vector2i(1, 3)]])
	U(s1b, "dwarf").facing = Vector2i(-1, 0)
	var pv: Dictionary = Rules.preview(s1b, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(1, 3), "part": ""})
	ok(preload("res://view/fmt.gd").summary(s1b, db, pv.ev, false).contains("会被盾挡"), "预览显示会被盾挡")
	var s1c: Dictionary = t.arena([["hero", Vector2i(0, 3)], ["dwarf", Vector2i(4, 3)]])
	var dc = U(s1c, "dwarf")
	dc.facing = Vector2i(-1, 0)
	var hc: int = dc.hp
	var rc: Dictionary = t.skill(s1c, "hero", "bolt", dc.pos)
	ok(rc.ok and dc.hp < hc and not rc.ev.any(func(e): return e.get("blocked", false)) and U(s1c, "hero").pos == Vector2i(0, 3), "矮人盾不挡正面魔法,施法者不被拉近")
	var s2: Dictionary = t.arena([["hero", Vector2i(1, 2)], ["dwarf", Vector2i(1, 3)]])
	var d2 = U(s2, "dwarf")
	d2.facing = Vector2i(-1, 0)
	t.skill(s2, "hero", "strike", d2.pos)
	ok(d2.hp < h0, "侧面绕过盾")
	var s3: Dictionary = t.arena([["hero", Vector2i(0, 0)], ["dwarf", Vector2i(4, 4)]])
	Rules.apply(s3, {"type": "move", "id": "dwarf", "to": Vector2i(4, 2)})
	ok(U(s3, "dwarf").facing == Vector2i(0, -1), "移动更新面朝")

func t_presets():
	for ch in db.levels.chars:
		for lv in ["plain", "ruins"]:
			var s := Rules.new_game("normal", {"level": lv, "character": ch})
			ok(U(s, "hero") != null and U(s, "hero").tpl == ch and s.level == lv, "角色 %s 关卡 %s" % [ch, lv])
	ok(U(Rules.new_game("normal", {"level": "ruins"}), "ghost") != null, "废墟有幽灵")

func t_ai_new():
	for ch in db.levels.chars:
		var s := Rules.new_game("normal", {"level": "ruins", "character": ch})
		for i in 8:
			for id in Rules.enemy_queue(s):
				for a in AI.plan(s, id):
					ok(Rules.apply(s, a).ok, "AI 动作合法 %s %s" % [id, a])
			Rules.end_round(s)
