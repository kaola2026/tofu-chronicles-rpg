## 第十三批:五条防御招挂钩三条核。格挡/护要害/掩护/加固/闪避步。数据驱动,职业分配,开局一攻一防,敌人会用。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const AI = preload("res://core/ai.gd")
const Board = preload("res://core/board.gd")
const Run = preload("res://core/run.gd")
const Pace = preload("res://core/pace.gd")
const Learn = preload("res://core/learn.gd")
const Desc = preload("res://view/desc.gd")
const Aim = preload("res://core/aim.gd")

const NAMES := ["t_def_data", "t_guard_front", "t_guard_parry", "t_ward_execute",
	"t_cover", "t_patch", "t_dodge", "t_dodge_not_fire", "t_ai_defend",
	"t_enemy_duration", "t_starters", "t_def_desc",
	"t_starter_atk_role", "t_native_element", "t_heal_harm"]

var t: Object
var db: Dictionary

func run(main: Object) -> void:
	t = main
	db = Db.get_data()
	for n in NAMES:
		var before: int = t.fails
		db.config.difficulty = "normal"
		call(n)
		print(("PASS " if t.fails == before else "FAIL ") + n)
	db.config.difficulty = "normal"

func ok(c: bool, m: String) -> void:
	t.check(c, m)

func U(s, id):
	return Rules.unit(s, id)

func A(spec: Array) -> Dictionary:
	return t.arena(spec)

func texts(r: Dictionary, id: String) -> Array:
	return r.ev.filter(func(e): return e.t == "text" and e.get("id", "") == id).map(func(e): return e.s)

func give(u: Dictionary, sk: String) -> void:
	if not sk in u.skills:
		u.skills.append(sk)

func t_def_data() -> void:
	for id in ["guard_stance", "ward_vitals", "cover_ally", "patch_gear", "dodge_step"]:
		ok(db.skills.has(id), "技能表有 " + id)
	ok(db.skills.guard_stance.kind == "self" and db.skills.guard_stance.parry_expose, "格挡:自身+弹反")
	ok(db.skills.ward_vitals.kind == "self" and "head" in db.skills.ward_vitals.ward_parts, "护要害:头/躯")
	ok(db.skills.cover_ally.kind == "ally" and db.skills.cover_ally.cover, "掩护:相邻队友")
	ok(db.skills.patch_gear.patch and db.skills.patch_gear.need_broken, "加固:要破甲")
	ok(db.skills.dodge_step.kind == "step" and db.skills.dodge_step.step, "闪避步:移一格")
	ok(int(db.config.status_rounds.guard_stance) == 0 and int(db.config.status_rounds.ward_vitals) == 0, "本回合状态 rounds=0")
	ok(is_equal_approx(float(db.config.defense.guard_mult), 0.5), "正面减半")
	ok("guard_stance" in Pace.cfg().learn_early and "dodge_step" in Pace.cfg().learn_early, "一层就能学防御招")

func t_guard_front() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["thug", Vector2i(3, 3)]])
	var h = U(s, "hero")
	var g = U(s, "thug")
	h.equip = []
	give(h, "guard_stance")
	var r := Rules.apply(s, {"type": "skill", "id": "hero", "skill": "guard_stance", "target": h.pos})
	ok(r.ok and C.has(s, h, "guard_stance"), "放格挡后本回合生效")
	ok(h.facing == Board.toward(h.pos, g.pos), "格挡面向最近敌人")
	g.acted = false
	var hp0: int = h.hp
	var hit := Rules.apply(s, {"type": "skill", "id": "thug", "skill": "strike", "target": h.pos})
	ok("格挡!" in texts(hit, "hero"), "正面近战触发格挡")
	var taken: int = hp0 - h.hp
	var s2 := A([["hero", Vector2i(2, 3)], ["thug", Vector2i(3, 3)]])
	U(s2, "hero").equip = []
	var raw := Rules.apply(s2, {"type": "skill", "id": "thug", "skill": "strike", "target": Vector2i(2, 3)})
	var raw_n: int = U(s2, "hero").max_hp - U(s2, "hero").hp
	ok(taken > 0 and taken <= maxi(raw_n / 2 + 1, 1) and taken < raw_n, "正面物理大约减半 %d vs %d" % [taken, raw_n])
	var s3 := A([["hero", Vector2i(2, 3)], ["thug", Vector2i(1, 3)]])
	var h3 = U(s3, "hero")
	give(h3, "guard_stance")
	Rules.apply(s3, {"type": "skill", "id": "hero", "skill": "guard_stance", "target": h3.pos})
	h3.facing = Vector2i(1, 0)
	U(s3, "thug").acted = false
	var back := Rules.apply(s3, {"type": "skill", "id": "thug", "skill": "strike", "target": h3.pos})
	ok(not "格挡!" in texts(back, "hero"), "背面不格挡")

func t_guard_parry() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["thug", Vector2i(3, 3)]])
	var h = U(s, "hero")
	give(h, "guard_stance")
	Rules.apply(s, {"type": "skill", "id": "hero", "skill": "guard_stance", "target": h.pos})
	U(s, "thug").acted = false
	var r := Rules.apply(s, {"type": "skill", "id": "thug", "skill": "strike", "target": h.pos})
	ok("弹反!" in texts(r, "thug") and C.has(s, U(s, "thug"), "exposed"), "近战弹反使对方破绽")
	var s2 := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(5, 3)]])
	var h2 = U(s2, "hero")
	give(h2, "guard_stance")
	Rules.apply(s2, {"type": "skill", "id": "hero", "skill": "guard_stance", "target": h2.pos})
	h2.facing = Vector2i(1, 0)
	U(s2, "archer").acted = false
	var sh := Rules.apply(s2, {"type": "skill", "id": "archer", "skill": "shoot", "target": h2.pos})
	ok("格挡!" in texts(sh, "hero") and not C.has(s2, U(s2, "archer"), "exposed"), "远程正面减伤但不弹反")

func t_ward_execute() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a = U(s, "archer")
	C.break_gear(db, [], a, "leather")
	a.max_hp = 40
	a.hp = 16
	give(a, "ward_vitals")
	a.acted = false
	Rules.apply(s, {"type": "skill", "id": "archer", "skill": "ward_vitals", "target": a.pos})
	U(s, "hero").acted = false
	var r := Rules.apply(s, {"type": "skill", "id": "hero", "skill": "strike", "target": a.pos, "aim": "core"})
	ok("护住要害!" in texts(r, "archer") and not "处决!" in texts(r, "archer"), "护要害挡住处决")
	ok(a.hp > 0, "残血心口没有被处决打死")
	var s2 := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a2 = U(s2, "archer")
	C.break_gear(db, [], a2, "leather")
	a2.max_hp = 40
	a2.hp = 16
	var r2 := Rules.apply(s2, {"type": "skill", "id": "hero", "skill": "strike", "target": a2.pos, "aim": "core"})
	ok("处决!" in texts(r2, "archer") or a2.hp <= 0, "没有护要害时处决仍触发")

func t_cover() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["ally_tree", Vector2i(2, 4)], ["thug", Vector2i(3, 3)]])
	var tr = U(s, "ally_tree")
	give(tr, "cover_ally")
	ok(Vector2i(2, 3) in Rules.targets(s, tr, "cover_ally"), "掩护可选相邻队友")
	ok(not Vector2i(3, 3) in Rules.targets(s, tr, "cover_ally"), "不能掩护敌人")
	var c := Rules.apply(s, {"type": "skill", "id": "ally_tree", "skill": "cover_ally", "target": Vector2i(2, 3)})
	ok(c.ok and C.has(s, tr, "covering") and str(tr.cover_for) == "hero", "树精掩护转生者")
	var hp_h: int = U(s, "hero").hp
	var hp_t: int = tr.hp
	U(s, "thug").acted = false
	var r := Rules.apply(s, {"type": "skill", "id": "thug", "skill": "strike", "target": Vector2i(2, 3)})
	ok("掩护!" in texts(r, "hero") and "替挡!" in texts(r, "ally_tree"), "打被掩护者改打掩护者")
	ok(U(s, "hero").hp == hp_h and tr.hp < hp_t, "转生者不受伤,树精替挡")

func t_patch() -> void:
	var s := A([["hero_dwarf", Vector2i(2, 3)], ["thug", Vector2i(6, 6)]])
	var d = U(s, "hero")
	give(d, "patch_gear")
	ok(Rules.targets(s, d, "patch_gear").is_empty(), "完好装备时加固不可用")
	var arm0: int = C.armor(db, d, "torso")
	C.break_gear(db, [], d, "oiled")
	ok(d.broken.has("oiled") and C.armor(db, d, "torso") > 0 and C.armor(db, d, "torso") < arm0, "油皮碎了,木盾还盖着躯干")
	ok(d.pos in Rules.targets(s, d, "patch_gear"), "有破甲才能加固")
	var r := Rules.apply(s, {"type": "skill", "id": "hero", "skill": "patch_gear", "target": d.pos})
	ok(r.ok and not d.broken.has("oiled") and d.patch.has("oiled"), "临时修好油皮")
	ok(C.armor(db, d, "torso") == arm0, "修好后躯甲回来")
	Rules.end_round(s)
	ok(not d.broken.has("oiled"), "第一回合结束仍在")
	Rules.end_round(s)
	ok(not d.broken.has("oiled"), "第二回合结束仍在")
	var ev := Rules.end_round(s)
	ok(d.broken.has("oiled") and ev.any(func(e): return e.get("s", "") == "加固消退"), "到期再裂开")

func t_dodge() -> void:
	var s := A([["hero", Vector2i(3, 3)], ["thug", Vector2i(4, 2)]])
	var h = U(s, "hero")
	give(h, "dodge_step")
	var dest := Vector2i(3, 2)
	ok(dest in Rules.targets(s, h, "dodge_step") and not Vector2i(4, 2) in Rules.targets(s, h, "dodge_step"), "闪避步只能进空邻格")
	var r := Rules.apply(s, {"type": "skill", "id": "hero", "skill": "dodge_step", "target": dest})
	ok(r.ok and h.pos == dest and C.has(s, h, "dodge_next"), "移到目标格并获得闪避")
	var hp0: int = h.hp
	U(s, "thug").acted = false
	var hit := Rules.apply(s, {"type": "skill", "id": "thug", "skill": "strike", "target": dest})
	ok("闪避步!" in texts(hit, "hero") and h.hp == hp0, "下一击完全躲开")
	ok(not C.has(s, h, "dodge_next"), "闪过一次就消耗")
	s.actor = "thug"
	var hp1: int = h.hp
	C.hit(s, db, [], h, 3)
	ok(h.hp < hp1, "第二击不再闪")

func t_dodge_not_fire() -> void:
	var s := A([["hero", Vector2i(2, 2)], ["thug", Vector2i(6, 6)]])
	var h = U(s, "hero")
	give(h, "dodge_step")
	Rules.apply(s, {"type": "skill", "id": "hero", "skill": "dodge_step", "target": Vector2i(2, 3)})
	Board.tile(s, h.pos).st["fire"] = s.round + 2
	var hp0: int = h.hp
	Rules.end_round(s)
	ok(h.hp < hp0, "闪避步不挡回合结束的火")

func t_ai_defend() -> void:
	var old_g: float = float(db.skills.guard_stance.ai.chance)
	var old_p: float = float(db.skills.patch_gear.ai.chance)
	var old_c: float = float(db.skills.cover_ally.ai.chance)
	db.skills.guard_stance.ai.chance = 1.0
	db.skills.patch_gear.ai.chance = 1.0
	db.skills.cover_ally.ai.chance = 1.0
	var s := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(4, 3)]])
	var acts: Array = AI.plan(s, "thug")
	ok(acts.size() == 1 and acts[0].get("skill", "") == "guard_stance", "受威胁无赖会格挡 %s" % [acts])
	var s2 := A([["hero", Vector2i(2, 3)], ["dwarf", Vector2i(5, 5)]])
	var dw = U(s2, "dwarf")
	C.break_gear(db, [], dw, "iron")
	var p2: Array = AI.plan(s2, "dwarf")
	ok(p2.any(func(a): return a.get("skill", "") == "patch_gear"), "破甲矮人会加固 %s" % [p2])
	var s3 := A([["hero", Vector2i(3, 3)], ["tree", Vector2i(2, 4)], ["mage", Vector2i(2, 3)]])
	var p3: Array = AI.plan(s3, "tree")
	ok(p3.any(func(a): return a.get("skill", "") == "cover_ally"), "邻友被贴身时树精会掩护 %s" % [p3])
	var s4 := A([["hero", Vector2i(3, 3)], ["giant", Vector2i(6, 6)]])
	var gi = U(s4, "giant")
	gi.hp = gi.max_hp / 2
	db.skills.ward_vitals.ai.chance = 1.0
	var p4: Array = AI.plan(s4, "giant")
	ok(p4.any(func(a): return a.get("skill", "") == "ward_vitals"), "残血巨人护要害 %s" % [p4])
	db.skills.guard_stance.ai.chance = old_g
	db.skills.patch_gear.ai.chance = old_p
	db.skills.cover_ally.ai.chance = old_c
	db.skills.ward_vitals.ai.chance = 0.65

func t_enemy_duration() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["thug", Vector2i(3, 3)]])
	var g = U(s, "thug")
	give(g, "guard_stance")
	Rules.apply(s, {"type": "skill", "id": "thug", "skill": "guard_stance", "target": g.pos})
	ok(C.has(s, g, "guard_stance"), "敌人放下格挡立刻生效")
	Rules.end_round(s)
	ok(C.has(s, g, "guard_stance"), "敌人的本回合防御活过下一回合我方阶段")
	Rules.end_round(s)
	ok(not C.has(s, g, "guard_stance"), "再一回合才消退")
	var s2 := A([["hero", Vector2i(2, 3)], ["thug", Vector2i(6, 6)]])
	var h = U(s2, "hero")
	give(h, "guard_stance")
	Rules.apply(s2, {"type": "skill", "id": "hero", "skill": "guard_stance", "target": h.pos})
	Rules.end_round(s2)
	ok(not C.has(s2, h, "guard_stance"), "玩家格挡只活过本回合敌方阶段")

func t_starters() -> void:
	var want := {
		"hero": ["strike", "guard_stance"],
		"hero_dwarf": ["strike", "patch_gear"],
		"hero_dragon": ["flame", "ward_vitals"],
		"ally_tree": ["lash", "cover_ally"],
		"ally_mage": ["flame", "ward_vitals"],
		"ally_healer": ["light_bolt", "cover_ally", "heal"],
		"ally_monk": ["strike", "dodge_step"],
		"ally_spark": ["bolt", "dodge_step"],
		"ally_warden": ["strike", "guard_stance"],
		"ally_blade": ["strike", "dodge_step"]
	}
	var defs := ["guard_stance", "ward_vitals", "cover_ally", "patch_gear", "dodge_step"]
	for tpl in want:
		var kit: Array = Pace.cfg().starters[tpl].filter(func(sk): return sk != "analyze")
		ok(kit == want[tpl], "%s 起步 %s" % [tpl, kit])
		ok(kit.any(func(sk): return sk in defs), "%s 有防御招" % tpl)
		ok(kit.any(func(sk): return not sk in defs), "%s 有攻击招" % tpl)
		if tpl == "ally_healer":
			ok(kit.size() == 3 and "light_bolt" in kit and "cover_ally" in kit and "heal" in kit, "治疗师弱攻+掩护+治愈")
		else:
			ok(kit.size() == 2, "%s 正好两招" % tpl)
	ok("guard_stance" in db.units.thug.skills and "dodge_step" in db.units.archer.skills, "无赖格挡,弓手闪避")
	ok("patch_gear" in db.units.dwarf.skills and "cover_ally" in db.units.tree.skills, "矮人加固,树精掩护")
	ok("ward_vitals" in db.units.giant.skills and "guard_stance" in db.units.dullahan.skills, "巨人护要害,骑士格挡")
	var r := Run.new_run("hero", "normal", 4)
	ok(r.party[0].skills.filter(func(sk): return sk != "analyze") == ["strike", "guard_stance"], "一局转生者开局一攻一防")
	ok("bolt" in db.units.hero.skills and "guard_stance" in db.units.hero.skills, "沙盒模板仍是全套")

func t_def_desc() -> void:
	ok("正面减伤" in Desc.skill("guard_stance") and "弹反" in db.skills.guard_stance.desc, "格挡说明挂钩破绽")
	ok("防处决" in Desc.skill("ward_vitals") and "处决" in db.skills.ward_vitals.desc, "护要害说明挂钩处决")
	ok("替挡" in Desc.skill("cover_ally") and "护甲" in db.skills.cover_ally.desc, "掩护说明挂钩装备")
	ok("修甲" in Desc.skill("patch_gear") and "破损" in db.skills.patch_gear.desc, "加固说明挂钩装备")
	ok("闪一步" in Desc.skill("dodge_step"), "闪避步说明")
	ok(not "处决:" in Desc.skill("guard_stance"), "防御招没有处决行")

func _atk_of(tpl: String) -> String:
	var defs := ["guard_stance", "ward_vitals", "cover_ally", "patch_gear", "dodge_step"]
	var kit: Array = Pace.cfg().starters[tpl].filter(func(sk): return sk != "analyze" and not sk in defs)
	return str(kit[0]) if not kit.is_empty() else ""

func t_starter_atk_role() -> void:
	var roles: Dictionary = Pace.cfg().starter_role
	for tpl in roles:
		if str(tpl).begins_with("_"):
			continue
		ok(db.units[tpl].get("recruit", false), "%s 可招募" % tpl)
		var atk: String = _atk_of(tpl)
		ok(atk != "", "%s 有开局攻击招" % tpl)
		var sk: Dictionary = db.skills[atk]
		var role: String = str(roles[tpl])
		if role == "ranged":
			ok(atk != "strike", "%s 远程定位不能开局重击" % tpl)
			ok(sk.kind in ["ranged", "area", "heal"] and int(sk.get("range", 0)) >= 3, "%s 开局攻击是远程(射程>=3) %s %s" % [tpl, sk.kind, sk.get("range", 0)])
		else:
			ok(sk.kind == "melee" and int(sk.get("range", 1)) <= 1, "%s 开局攻击是近战 %s" % [tpl, atk])
	ok(_atk_of("ally_spark") == "bolt", "雷行者开局雷击")
	ok(_atk_of("ally_mage") == "flame" and _atk_of("hero_dragon") == "flame", "火职开局火焰")
	ok(_atk_of("ally_healer") == "light_bolt", "治疗师开局弱光弹,不是重击也不是只靠治愈")
	ok("cover_ally" in Pace.cfg().starters.ally_healer and "heal" in Pace.cfg().starters.ally_healer, "治疗师仍有掩护和治愈")

func t_native_element() -> void:
	var r := Run.new_run("hero", "normal", 3)
	ok(not Pace.skill_ok(r, "bolt") and not Pace.skill_ok(r, "bolt", {"tpl": "hero"}), "转生者一层学不到雷击")
	ok(Pace.skill_ok(r, "bolt", {"tpl": "ally_spark"}), "雷行者一层就能学/用雷击")
	ok(Pace.skill_ok(r, "flame", {"tpl": "ally_mage"}) and Pace.skill_ok(r, "flame", {"tpl": "hero_dragon"}), "火职一层就能用火焰")
	ok(Pace.skill_ok(r, "splash", {"tpl": "ally_tree"}), "树精灵一层能学水泼")
	ok(not Pace.skill_ok(r, "flame", {"tpl": "ally_spark"}), "雷行者一层学不到他人火焰")
	ok(not Pace.skill_ok(r, "bolt", {"tpl": "ally_mage"}), "火术士一层学不到雷击")
	var sp: Dictionary = r.party[0].duplicate(true)
	sp.tpl = "ally_spark"
	sp.skills = ["dodge_step", "analyze"]
	sp.level = 2
	sp.stats = db.units.ally_spark.stats.duplicate()
	ok(Learn.pool(db, sp, r).is_empty() and "bolt" in Pace.cfg().starters.ally_spark, "雷行者开局就有雷击,升级改走加点")
	r.floor = 2
	ok(Pace.open(r, "elements") and not Pace.skill_ok(r, "bolt", {"tpl": "hero"}), "二层元素地形开,转生者仍无雷击")
	r.floor = 3
	ok(Pace.skill_ok(r, "bolt", {"tpl": "hero"}), "三层起他人也能学基础元素招")

func t_heal_harm() -> void:
	var s := A([["ally_healer", Vector2i(2, 3)], ["thug", Vector2i(5, 3)]])
	var h = U(s, "hero")
	var g = U(s, "thug")
	ok(g.pos in Rules.targets(s, h, "heal"), "治愈能选敌人")
	var hp0: int = g.hp
	var r := Rules.apply(s, {"type": "skill", "id": "hero", "skill": "heal", "target": g.pos})
	ok(r.ok and g.hp < hp0 and r.ev.any(func(e): return e.t == "dmg" and e.id == "thug"), "治愈打敌人出伤害")
	ok(not r.ev.any(func(e): return e.t == "heal" and e.id == "thug"), "打敌人不当成治疗")
