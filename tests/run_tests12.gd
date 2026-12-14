## 第十二批:招式分普通攻击 / 处决攻击。处决瞄准的形状、大小、段数、倍率、能否打甲缝由技能 execute 字段决定。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Aim = preload("res://core/aim.gd")
const Ranges = preload("res://core/ranges.gd")
const Desc = preload("res://view/desc.gd")

const NAMES := ["t_execute_profiles", "t_execute_battlefield", "t_execute_size",
	"t_execute_tradeoff_cover", "t_execute_mult", "t_execute_magic", "t_execute_desc",
	"t_execute_area_aim", "t_execute_hits"]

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

func aim_act(s, id, skill, c, zone) -> Dictionary:
	var u = U(s, id)
	u.acted = false
	if not skill in u.skills:
		u.skills.append(skill)
	return Rules.apply(s, {"type": "skill", "id": id, "skill": skill, "target": c, "aim": zone})

func full() -> Dictionary:
	return {"live": ["head", "torso", "arm", "leg"], "has": {"head": true, "torso": true, "arm": true, "leg": true},
		"vital_torso": true, "vital_head": true, "gaps": {}, "shells": []}

func t_execute_profiles() -> void:
	var lu: Dictionary = Aim.execute_of(db.skills.lunge, null, db)
	var cl: Dictionary = Aim.execute_of(db.skills.cleave, null, db)
	ok(lu.shape == "thrust" and float(lu.size) <= 0.02 and lu.gaps and float(lu.mult) >= 4.8, "突刺处决:小点、能打缝、高倍率")
	ok(cl.shape == "slash" and float(cl.size) >= 0.36 and not cl.gaps and float(cl.mult) <= 2.5, "横斩处决:宽浅斜线、难打缝、低倍率")
	ok(float(lu.mult) > float(cl.mult) + 2.0, "处决倍率刻意拉开")
	ok(Aim.execute_shape(db.skills.bolt, null, db) == "thrust" and Aim.execute_gaps(db.skills.bolt, db), "雷击处决:细针能戳缝")
	ok(Aim.execute_shape(db.skills.splash, null, db) == "smash" and not Aim.execute_gaps(db.skills.splash, db), "水泼处决:砸团难打缝")
	ok(Aim.can_execute(db.skills.lunge) and Aim.can_execute(db.skills.inferno), "近战和范围法术都能处决")
	ok(not Aim.can_execute(db.skills.heal) and not Aim.can_execute(db.skills.pry_armor), "治疗/撬甲不处决")

func t_execute_battlefield() -> void:
	ok(Ranges.shape_of(db.skills.cleave) == "row", "横斩普通攻击仍是横三")
	ok(Ranges.shape_of(db.skills.lunge) == "line", "突刺普通攻击仍是直线2")
	ok(Ranges.shape_of(db.skills.gale) == "line" and Aim.execute_shape(db.skills.gale, null, db) == "line", "风刃战场与处决都是线")
	ok(Aim.execute_shape(db.skills.cleave, null, db) == "slash", "横斩处决改成斜线,不改战场")
	ok(Aim.shape_of(db.skills.cleave) == "row", "Aim.shape_of 仍是普通形状(回落)")

func t_execute_size() -> void:
	var lu: Dictionary = Aim.execute_of(db.skills.lunge, null, db)
	var cl: Dictionary = Aim.execute_of(db.skills.cleave, null, db)
	var pt := Vector2(0.5, 0.30)
	var g_lu: Array = Aim.ghost_prims(db, pt, str(lu.shape), 1, 0.14, lu)
	var g_cl: Array = Aim.ghost_prims(db, pt, str(cl.shape), 1, 0.14, cl)
	var g_def: Array = Aim.ghost_prims(db, pt, "thrust", 1, 0.14)
	ok(g_lu.size() == 1 and g_lu[0].kind == "circle" and float(g_lu[0].r) <= 0.018, "突刺处决虚影是小点")
	ok(float(g_lu[0].r) < float(g_def[0].r), "突刺处决比默认突刺更细")
	ok(g_cl.size() == 1 and g_cl[0].kind == "line" and float(g_cl[0].w) >= 0.06, "横斩处决是宽斜线")
	var half: float = g_cl[0].a.distance_to(g_cl[0].b) * 0.5
	ok(half >= 0.38, "横斩处决斜线够长")
	var d: Vector2 = (g_cl[0].a - g_cl[0].b).normalized()
	ok(absf(d.x) > absf(d.y), "横斩处决是浅斜(更横)")

func t_execute_tradeoff_cover() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a = U(s, "archer")
	a.equip = ["helm", "leather"]
	var fl := Aim.flags(s, db, a)
	var p4 := Aim.params(db, 4)
	var eye := Aim.rect(db, "eye", p4, "thrust").get_center()
	var lu: Dictionary = Aim.execute_of(db.skills.lunge, null, db)
	var cl: Dictionary = Aim.execute_of(db.skills.cleave, null, db)
	var z_lu: String = Aim.cover_zones(db, eye, p4, fl, str(lu.shape), 1, 0.14, str(lu.style), lu)[0]
	var z_cl: String = Aim.cover_zones(db, eye, p4, fl, str(cl.shape), 1, 0.14, str(cl.style), cl)[0]
	ok(z_lu == "eye", "突刺处决能戳眼孔")
	ok(z_cl != "eye", "横斩处决宽浅斜线穿不进眼孔")
	ok(Aim.gap_friendly(db, str(lu.shape), db.skills.lunge), "突刺 execute.gaps=true")
	ok(not Aim.gap_friendly(db, str(cl.shape), db.skills.cleave), "横斩 execute.gaps=false")
	a.equip = ["plate"]
	var fl2 := Aim.flags(s, db, a)
	var seam := Aim.rect(db, "seam", p4, "thrust").get_center()
	ok(Aim.cover_zones(db, seam, p4, fl2, str(lu.shape), 1, 0.14, str(lu.style), lu)[0] == "seam", "突刺处决能戳甲缝")
	ok(Aim.cover_zones(db, seam, p4, fl2, str(cl.shape), 1, 0.14, str(cl.style), cl)[0] != "seam", "横斩处决戳不进甲缝")

func t_execute_mult() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a = U(s, "archer")
	C.break_gear(db, [], a, "leather")
	a.max_hp = 40
	a.hp = 40
	var lu := aim_act(s.duplicate(true), "hero", "lunge", a.pos, "core")
	var cl := aim_act(s.duplicate(true), "hero", "cleave", a.pos, "core")
	var st := aim_act(s.duplicate(true), "hero", "strike", a.pos, "core")
	var d_lu: Array = lu.ev.filter(func(e): return e.t == "dmg" and e.id == "archer")
	var d_cl: Array = cl.ev.filter(func(e): return e.t == "dmg" and e.id == "archer")
	var d_st: Array = st.ev.filter(func(e): return e.t == "dmg" and e.id == "archer")
	ok(not d_lu.is_empty() and is_equal_approx(float(d_lu[0].mult), 5.0), "突刺处决心口 ×5.0")
	ok(not d_cl.is_empty() and is_equal_approx(float(d_cl[0].mult), 2.2), "横斩处决心口 ×2.2")
	ok(not d_st.is_empty() and is_equal_approx(float(d_st[0].mult), 3.5), "重击处决心口仍 ×3.5")
	ok("心口!" in texts(lu, "archer") and "心口!" in texts(cl, "archer"), "两种处决都算热区")

func t_execute_magic() -> void:
	var bo: Dictionary = Aim.execute_of(db.skills.bolt, null, db)
	var sp: Dictionary = Aim.execute_of(db.skills.splash, null, db)
	var inf: Dictionary = Aim.execute_of(db.skills.inferno, null, db)
	ok(bo.shape == "thrust" and bo.gaps and float(bo.mult) >= 4.5, "单体法处决强:细针高倍能戳缝")
	ok(sp.shape == "smash" and not sp.gaps and float(sp.mult) <= 2.1, "范围法处决弱:砸团低倍难打要害")
	ok(float(bo.mult) > float(inf.mult) + 2.0, "雷击处决远强于业火处决")
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a = U(s, "archer")
	C.break_gear(db, [], a, "leather")
	a.max_hp = 40
	a.hp = 40
	var r := aim_act(s.duplicate(true), "hero", "shoot", a.pos, "core")
	var dmg: Array = r.ev.filter(func(e): return e.t == "dmg" and e.id == "archer")
	ok(not dmg.is_empty() and is_equal_approx(float(dmg[0].mult), 4.4), "射击处决心口走 execute.mult(物理远程,无元素叠乘)")
	var rb := aim_act(s.duplicate(true), "hero", "bolt", a.pos, "core")
	ok("心口!" in texts(rb, "archer"), "雷击处决同样打中心口热区")

func t_execute_desc() -> void:
	var lu: String = Desc.skill("lunge")
	var cl: String = Desc.skill("cleave")
	var bo: String = Desc.skill("bolt")
	var sp: String = Desc.skill("splash")
	ok("普通:" in lu and "处决:" in lu and "能打甲缝" in lu, "突刺说明同时写普通和处决")
	ok("普通:" in cl and "处决:" in cl and "难打甲缝" in cl, "横斩说明同时写普通和处决")
	ok("普通:" in bo and "处决:" in bo and "能打甲缝" in bo, "雷击说明两种状态")
	ok("普通:" in sp and "处决:" in sp and "难打甲缝" in sp, "水泼说明两种状态")
	ok("直线" in lu and "横" in cl, "普通行仍写战场形状")
	ok("heal" in db.skills and not "处决:" in Desc.skill("heal"), "治疗没有处决行")

func t_execute_area_aim() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a = U(s, "archer")
	C.set_status(s, db, [], a, "exposed")
	var h = U(s, "hero")
	ok(Aim.should_aim(s, db, h, db.skills.inferno, a), "破绽敌人:范围火也能处决瞄准")
	ok(Aim.should_aim(s, db, h, db.skills.gale, a), "破绽敌人:风刃也能处决瞄准")
	ok(not Aim.should_aim(s, db, h, db.skills.splash, a), "水泼威力0:不进处决镜")
	ok(not Aim.should_aim(s, db, h, db.skills.stomp, a), "踩踏是必中要害,不走处决镜")

func t_execute_hits() -> void:
	var pt: Dictionary = Aim.execute_of(db.skills.penta_thrust, null, db)
	var tw: Dictionary = Aim.execute_of(db.skills.twin_slash, null, db)
	ok(int(pt.hits) == 5 and pt.shape == "thrust_5" and pt.gaps, "五连处决:5段细点能戳缝")
	ok(int(tw.hits) == 2 and tw.shape == "twin_slash" and not tw.gaps, "双镰处决:2段斜斩难打缝")
	var g5: Array = Aim.ghost_prims(db, Vector2(0.5, 0.3), str(pt.shape), 11, 0.14, pt)
	ok(g5.size() == 5 and g5.all(func(g): return g.kind == "circle" and float(g.r) <= 0.02), "五连处决虚影更细")
