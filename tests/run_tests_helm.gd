## 头盔眼孔 / 甲缝:戴盔时头要害收成眼孔;甲缝绕过躯干和四肢这一片甲;脱盔后头裸露可处决。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Aim = preload("res://core/aim.gd")
const Binds = preload("res://core/binds.gd")

const NAMES := ["t_eye_small", "t_seam_bypass", "t_gap_magic", "t_helm_off", "t_boss_helm"]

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

func dmg_of(r: Dictionary, id: String) -> Dictionary:
	for e in r.ev:
		if e.t == "dmg" and e.id == id:
			return e
	return {}

func act(s, id, skill, c, zone) -> Dictionary:
	var u = U(s, id)
	u.acted = false
	if not skill in u.skills:
		u.skills.append(skill)
	return Rules.apply(s, {"type": "skill", "id": id, "skill": skill, "target": c, "aim": zone})

func act_part(s, id, skill, c, part) -> Dictionary:
	var u = U(s, id)
	u.acted = false
	if not skill in u.skills:
		u.skills.append(skill)
	return Rules.apply(s, {"type": "skill", "id": id, "skill": skill, "target": c, "part": part})

func t_eye_small() -> void:
	ok(db.config.version == "dent-tell", "版本号")
	var s := A([["hero", Vector2i(2, 3)], ["giant", Vector2i(3, 3)]])
	var g = U(s, "giant")
	var fl := Aim.flags(s, db, g)
	ok(fl.gaps.get("eye", false) and not fl.vital_head and not "head" in fl.live, "盔在:眼孔开着,头还不是要害")
	ok(C.armor(db, g, "head") > 0 and not Binds.vital(db, g, "head", s), "铁盔护住头")
	var p0 := Aim.params(db, 0)
	var eye_r := Aim.rect(db, "eye", p0, "thrust")
	var head_r := Aim.rect(db, "head", p0, "thrust")
	ok(eye_r.size.x * eye_r.size.y < head_r.size.x * head_r.size.y * 0.5, "眼孔比裸头热区小")
	var lu: Dictionary = Aim.execute_of(db.skills.lunge, null, db)
	var cl: Dictionary = Aim.execute_of(db.skills.cleave, null, db)
	var eye := eye_r.get_center()
	ok(Aim.cover_zones(db, eye, p0, fl, str(lu.shape), 1, 0.14, str(lu.style), lu)[0] == "eye", "突刺戳得进眼孔")
	ok(Aim.cover_zones(db, eye, p0, fl, str(cl.shape), 1, 0.14, str(cl.style), cl)[0] != "eye", "横斩蹭盔,进不了眼孔")
	var r := act(s, "hero", "strike", g.pos, "eye")
	var d: Dictionary = dmg_of(r, g.id)
	ok("眼孔!" in texts(r, g.id) and d.part == "head" and int(d.armor) == 0, "打中眼孔才算打到头,并绕过铁盔")
	ok(not g.broken.has("helm") and not "爆头!" in texts(r, g.id), "戳眼孔不拆盔,也不是爆头")
	C.expose(s, db, [], g)
	var fl2 := Aim.flags(s, db, g)
	var cheek := Vector2(0.44, 0.05)
	ok("head" in fl2.live and Aim.zone_at(db, cheek, p0, fl2, "") == "glance", "破绽时盔面不再是大头热区")
	ok(Aim.zone_at(db, eye, p0, fl2, "thrust") == "eye", "破绽时头要害仍是眼孔")
	var face := act(s, "hero", "strike", g.pos, "head")
	ok(not "爆头!" in texts(face, g.id) and int(dmg_of(face, g.id).armor) > 0, "瞄盔面不算爆头,甲还在挡")

func t_seam_bypass() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a = U(s, "archer")
	a.equip = ["plate"]
	var fl := Aim.flags(s, db, a)
	ok(fl.gaps.get("seam", false) and fl.gaps.get("arm_seam_l", false) and not fl.vital_torso, "板甲:躯干缝和手臂缝都开着")
	var p0 := Aim.params(db, 0)
	var lu: Dictionary = Aim.execute_of(db.skills.lunge, null, db)
	var sm: Dictionary = Aim.execute_of(db.skills.strike, null, db)
	var arm_c := Aim.rect(db, "arm_seam_l", p0, "thrust").get_center()
	ok(Aim.cover_zones(db, arm_c, p0, fl, str(lu.shape), 1, 0.14, str(lu.style), lu)[0] == "arm_seam_l", "突刺戳得进手臂甲缝")
	ok(Aim.cover_zones(db, arm_c, p0, fl, str(sm.shape), 1, 0.14, str(sm.style), sm)[0] != "arm_seam_l", "砸团进不了手臂甲缝")
	var torso0: int = C.armor(db, a, "torso")
	var r := act(s, "hero", "strike", a.pos, "arm_seam_l")
	var d: Dictionary = dmg_of(r, a.id)
	ok("甲缝!" in texts(r, a.id) and d.part == "arm" and int(d.armor) == 0, "手臂甲缝绕过臂甲")
	ok(C.armor(db, a, "torso") == torso0 and not a.broken.has("plate"), "只绕过这一片,胸甲还在,也不拆甲")
	var s2 := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var b = U(s2, "archer")
	b.equip = ["leather"]
	var flb := Aim.flags(s2, db, b)
	ok(not flb.gaps.get("seam", false) and not flb.gaps.get("arm_seam_l", false), "皮甲一体,没有缝")
	var s3 := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var c = U(s3, "archer")
	c.equip = ["greaves"]
	var flc := Aim.flags(s3, db, c)
	var leg_c := Aim.rect(db, "leg_seam_l", p0, "thrust").get_center()
	ok(flc.gaps.get("leg_seam_l", false) and Aim.zone_at(db, leg_c, p0, flc, "thrust") == "leg_seam_l", "胫甲留腿缝")
	var rs := act(s3, "hero", "strike", c.pos, "leg_seam_l")
	ok(dmg_of(rs, c.id).part == "leg" and int(dmg_of(rs, c.id).armor) == 0 and not c.broken.has("greaves"), "腿缝绕过胫甲,甲不掉")

func t_gap_magic() -> void:
	var s := A([["hero", Vector2i(0, 3)], ["archer", Vector2i(3, 3)]])
	var a = U(s, "archer")
	a.equip = ["helm", "rubber_cloak"]
	var plain := act(s, "hero", "bolt", a.pos, "")
	ok(not "眼孔!" in texts(plain, a.id) and not "金属甲引雷(无视魔防)" in texts(plain, a.id), "没瞄准时雷仍落躯干")
	var eyed := act(s, "hero", "bolt", a.pos, "eye")
	var de: Dictionary = dmg_of(eyed, a.id)
	ok("眼孔!" in texts(eyed, a.id) and de.part == "head", "雷针落在眼孔,不改判躯干")
	ok("金属甲引雷(无视魔防)" in texts(eyed, a.id) and not a.broken.has("helm"), "雷从铁盔眼孔进去,盔不掉")
	var s2 := A([["hero", Vector2i(0, 3)], ["archer", Vector2i(3, 3)]])
	var p = U(s2, "archer")
	p.equip = ["plate"]
	var seam := act(s2, "hero", "flame", p.pos, "seam")
	ok("甲缝!" in texts(seam, p.id) and dmg_of(seam, p.id).part == "torso" and not p.broken.has("plate"), "火针落在甲缝,板甲不掉")
	var s3 := A([["hero", Vector2i(0, 3)], ["archer", Vector2i(3, 3)]])
	var g = U(s3, "archer")
	g.equip = ["gauntlets"]
	var bare_bolt := act(s3, "hero", "bolt", g.pos, "")
	ok(not "甲缝!" in texts(bare_bolt, g.id) and not "金属甲引雷(无视魔防)" in texts(bare_bolt, g.id), "没戳缝时雷不进臂甲")
	var arm := act(s3, "hero", "bolt", g.pos, "arm_seam_l")
	ok("甲缝!" in texts(arm, g.id) and dmg_of(arm, g.id).part == "arm", "雷针能落在手臂甲缝")
	ok("金属甲引雷(无视魔防)" in texts(arm, g.id) and not g.broken.has("gauntlets"), "缝上的金属仍引雷,甲不掉")

func t_helm_off() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["giant", Vector2i(3, 3)]])
	var g = U(s, "giant")
	if not g.has("dented"):
		g.dented = {}
	g.dented["helm"] = true
	var pried := act_part(s, "hero", "pry_armor", g.pos, "head")
	ok(g.broken.has("helm") and "head" in C.bare_parts(db, g), "撬掉铁盔:头裸露")
	ok(pried.ev.any(func(e): return e.t == "shatter" and e.equip == "helm" and "head" in e.bare), "撬盔事件带上头裸露")
	var fl := Aim.flags(s, db, g)
	ok(not fl.gaps.get("eye", false) and fl.vital_head and Binds.vital(db, g, "head", s), "盔掉了:眼孔关闭,头变成要害")
	ok(fl.gaps.get("seam", false), "板甲还在,甲缝还在")
	g.hp = maxi(1, int(float(g.max_hp) * 0.4))
	var fin := act(s, "hero", "strike", g.pos, "head")
	ok("爆头!" in texts(fin, g.id) and "处决!" in texts(fin, g.id), "脱盔后残血爆头可处决")
	var s2 := A([["hero", Vector2i(2, 3)], ["tree", Vector2i(3, 3)]])
	var tr = U(s2, "tree")
	ok("head" in db.equipment.bark.cover and not tr.broken.has("bark"), "树皮护着头")
	C.burn_gear(s2, db, [], tr)
	ok(tr.broken.has("bark") and "head" in C.bare_parts(db, tr) and Binds.vital(db, tr, "head", s2), "烧毁护头的树皮:头裸露可处决")
	ok(Aim.should_aim(s2, db, U(s2, "hero"), db.skills.strike, tr), "裸头不用先破绽也能进镜")
	var s3 := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a = U(s3, "archer")
	a.equip = ["helm"]
	C.burn_gear(s3, db, [], a)
	ok(not a.broken.has("helm") and Aim.flags(s3, db, a).gaps.get("eye", false), "铁盔不怕火,眼孔还在")

func t_boss_helm() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["giant", Vector2i(3, 3)]])
	ok(Aim.should_aim(s, db, U(s, "hero"), db.skills.strike, U(s, "giant")), "戴盔巨人不用破绽也能瞄")
	ok(Aim.goal(Aim.flags(s, db, U(s, "giant"))) == "eye", "巨人优先瞄眼孔")
	ok("golem" in db.themes.ruins.bosses and "stone_face" in db.units.golem.equip, "废墟 Boss 数据里就有石面")
	var side := A([["hero", Vector2i(4, 2)], ["golem", Vector2i(4, 3)]])
	var g = U(side, "golem")
	g.facing = Vector2i(-1, 0)
	var fl := Aim.flags(side, db, g)
	ok(fl.gaps.get("eye", false) and not fl.vital_head and Aim.should_aim(side, db, U(side, "hero"), db.skills.strike, g), "石面留眼孔,头仍被护住")
	var r := act(side, "hero", "strike", g.pos, "eye")
	ok("眼孔!" in texts(r, g.id) and int(dmg_of(r, g.id).armor) == 0 and not g.broken.has("stone_face"), "侧面能戳石面眼孔")
	var front := A([["hero", Vector2i(3, 3)], ["golem", Vector2i(4, 3)]])
	var gf = U(front, "golem")
	gf.facing = Vector2i(-1, 0)
	var blocked := act(front, "hero", "strike", gf.pos, "eye")
	ok("盾挡!" in texts(blocked, gf.id) and not "眼孔!" in texts(blocked, gf.id), "正面近战仍被石面挡住")
	var gen := A([["hero", Vector2i(2, 3)], ["general", Vector2i(3, 3)]])
	var gn = U(gen, "general")
	var fg := Aim.flags(gen, db, gn)
	ok(fg.gaps.get("seam", false) and fg.gaps.get("arm_seam_l", false) and not fg.gaps.get("eye", false), "无头将军只有甲缝")
	ok(Aim.should_aim(gen, db, U(gen, "hero"), db.skills.strike, gn), "重铠甲缝可瞄")
	var rs := act(gen, "hero", "strike", gn.pos, "seam")
	ok("甲缝!" in texts(rs, gn.id) and int(dmg_of(rs, gn.id).armor) == 0 and not gn.broken.has("general_plate"), "将军重铠的甲缝可绕甲")
