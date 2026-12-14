## ITERATION-14b 回归:治疗师开局弱攻+一防;本属元素招开局可学;元素地形第2层。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const Pace = preload("res://core/pace.gd")
const Learn = preload("res://core/learn.gd")

const NAMES := ["t_healer_weak_atk", "t_native_element_f1", "t_terrain_f2"]

var t: Object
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

func t_healer_weak_atk() -> void:
	var kit: Array = Pace.cfg().starters.ally_healer.filter(func(sk): return sk != "analyze")
	ok(kit == ["light_bolt", "cover_ally", "heal"], "治疗师起步 光弹+掩护+治愈 %s" % [kit])
	ok("light_bolt" in kit and "cover_ally" in kit, "一攻一防:弱远程+掩护")
	var sk: Dictionary = db.skills.light_bolt
	ok(sk.kind == "ranged" and int(sk.range) >= 3 and int(sk.power) > 0 and int(sk.power) <= 2, "光弹是弱远程攻击")
	ok(not sk.has("throw") and sk.get("element", "") == "", "光弹不靠碎石、不吃元素层门")
	ok(kit[0] != "strike" and kit[0] != "heal", "开局攻击不是重击,也不再只靠治愈")
	ok(not "light_bolt" in Pace.cfg().element_skills and not "light_bolt" in Pace.cfg().high_skills, "光弹开局就能学")
	ok(Pace.skill_ok(Run.new_run("hero", "normal", 3), "light_bolt"), "一层 skill_ok 光弹")
	var r := Run.new_run("ally_healer", "normal", 4)
	var got: Array = r.party[0].skills.filter(func(s): return s != "analyze")
	ok(got == ["light_bolt", "cover_ally", "heal"], "一局治疗师开局就是这三招 %s" % [got])
	var s: Dictionary = t.arena([["ally_healer", Vector2i(2, 3)], ["thug", Vector2i(5, 3)]])
	var h = Rules.unit(s, "hero")
	ok("light_bolt" in h.skills, "沙盒治疗师模板也有光弹")
	ok(Vector2i(5, 3) in Rules.targets(s, h, "light_bolt"), "治疗师光弹打得到敌人")
	var hp0: int = Rules.unit(s, "thug").hp
	var res: Dictionary = Rules.apply(s, {"type": "skill", "id": "hero", "skill": "light_bolt", "target": Vector2i(5, 3)})
	ok(res.ok and Rules.unit(s, "thug").hp < hp0, "光弹造成伤害")

func t_native_element_f1() -> void:
	var r := Run.new_run("hero", "normal", 3)
	ok(int(Pace.cfg().flags.element_skills.floor) == 3, "他人基础元素招仍第3层")
	ok(not Pace.skill_ok(r, "bolt", {"tpl": "hero"}), "转生者一层学不到雷击")
	ok(Pace.skill_ok(r, "bolt", {"tpl": "ally_spark"}), "雷行者开局可用雷击")
	ok(Pace.skill_ok(r, "flame", {"tpl": "ally_mage"}) and Pace.skill_ok(r, "flame", {"tpl": "hero_dragon"}), "火职开局可用火焰")
	ok(Pace.skill_ok(r, "splash", {"tpl": "ally_tree"}), "树精灵开局可学水泼")
	ok(not Pace.skill_ok(r, "flame", {"tpl": "ally_spark"}) and not Pace.skill_ok(r, "bolt", {"tpl": "ally_mage"}), "开局学不到他人元素招")
	var natives: Dictionary = Pace.cfg().native_element
	for tpl in ["ally_spark", "ally_mage", "hero_dragon"]:
		ok(natives.has(tpl) and not natives[tpl].is_empty(), "%s 登记了本属基础元素招" % tpl)
		for sk in natives[tpl]:
			ok(Pace.skill_ok(r, sk, {"tpl": tpl}), "%s 一层 skill_ok %s" % [tpl, sk])
	var sp: Dictionary = r.party[0].duplicate(true)
	sp.tpl = "ally_spark"
	sp.skills = ["dodge_step", "analyze"]
	sp.level = 2
	sp.stats = db.units.ally_spark.stats.duplicate()
	ok(Learn.pool(db, sp, r).is_empty() and "bolt" in Pace.cfg().starters.ally_spark, "雷行者开局就有雷击,不再走旧升级池")
	var mg: Dictionary = sp.duplicate(true)
	mg.tpl = "ally_mage"
	mg.skills = ["ward_vitals", "analyze"]
	mg.stats = db.units.ally_mage.stats.duplicate()
	ok(Learn.pool(db, mg, r).is_empty(), "火术士试装不走旧学习池")
	ok("flame" in Pace.cfg().starters.ally_mage, "火焰留在火术士开局招牌")

func t_terrain_f2() -> void:
	var r := Run.new_run("hero", "normal", 9)
	ok(int(Pace.cfg().flags.elements.floor) == 2, "元素地形从第2层")
	ok(not Pace.open(r, "elements"), "一层没有元素地形")
	ok(Pace.tile_p(r, {"type": "battle"}) != null, "一层用地形压扁,无水草泥")
	r.floor = 2
	ok(Pace.open(r, "elements"), "二层元素地形开")
	ok(Pace.tile_p(r, {"type": "battle"}) == null, "二层用主题地图,元素地块按主题出")
	ok(not Pace.skill_ok(r, "bolt", {"tpl": "hero"}), "二层转生者仍学不到他人雷击")
	ok(Pace.skill_ok(r, "bolt", {"tpl": "ally_spark"}), "二层雷行者本属雷击仍可用")
	r.floor = 3
	ok(Pace.skill_ok(r, "bolt", {"tpl": "hero"}) and Pace.skill_ok(r, "flame", {"tpl": "hero"}), "三层起他人也能学基础元素招")
