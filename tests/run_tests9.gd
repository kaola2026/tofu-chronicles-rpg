## 第九批:事件升级进学技能;Scheme A 无晃动;攻击形状虚影覆盖;自动变焦;护甲眼孔/甲缝。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Aim = preload("res://core/aim.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Learn = preload("res://core/learn.gd")
const Ev = preload("res://core/events.gd")
const AimView = preload("res://view/aim_view.gd")
const Xp = preload("res://core/xp.gd")

const NAMES := ["t_event_levelup_learn", "t_event_no_level_stays_map", "t_no_sway",
	"t_triad_window_stick_zoom", "t_shapes_cover", "t_ghost_follows", "t_release_cover",
	"t_auto_zoom", "t_eye_gap", "t_seam_gap", "t_gap_shape_bias"]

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

func full() -> Dictionary:
	return {"live": ["head", "torso", "arm", "leg"], "has": {"head": true, "torso": true, "arm": true, "leg": true},
		"vital_torso": true, "vital_head": true, "gaps": {}, "shells": []}

func texts(r: Dictionary, id: String) -> Array:
	return r.ev.filter(func(e): return e.t == "text" and e.get("id", "") == id).map(func(e): return e.s)

func _mb(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	return e

func t_event_levelup_learn() -> void:
	var r := Run.new_run("hero", "normal", 5)
	var u: Dictionary = r.party[0]
	u.xp = 0
	u.level = 1
	if r.party.size() > 1:
		r.party[1].hp = 2
	u.hp = u.max_hp
	r.gold = 50
	r.pending = {"id": "knight", "plan": Ev.plan(r, "knight")}
	r.phase = "event"
	ok(r.pending.plan[1].one == u.id, "练习打在经验将升级的队员上")
	var res: Dictionary = Rw.choose_event(r, 1)
	ok(int(res.ups.get(u.id, 0)) > 0 and u.level >= 2, "事件经验升级")
	ok(r.phase == "learn" and r.pending.has("learn") and not r.pending.learn.is_empty(), "事件升级进入与战后相同的学技能界面")
	ok(r.pending.get("after_learn", "") == "map", "学完回地图")
	var q: Array = r.pending.learn
	ok(q[0].id == u.id and str(q[0].get("mode", "")) == "tree" and int(u.tree.points) >= 2, "队列里是刚升级的人,发了属性点")
	Learn.skip(r)
	ok(r.phase == "map", "放弃学习后回地图")

func t_event_no_level_stays_map() -> void:
	var r := Run.new_run("hero", "normal", 5)
	r.gold = 50
	r.pending = {"id": "knight", "plan": Ev.plan(r, "knight")}
	r.phase = "event"
	var res: Dictionary = Rw.choose_event(r, 2)
	ok(res.ups.is_empty() and r.phase == "map", "没给经验的选项不进学技能")

func t_no_sway() -> void:
	var p := Aim.params(db, 3)
	var pt := Vector2(0.4, 0.3)
	ok(Aim.sway(db, 0.8, p, 1.2) == Vector2.ZERO, "Scheme A:不再自动晃")
	ok(Aim.pos(db, 0.8, p, pt, 1.2) == pt, "准星=摇杆指向点")

func t_triad_window_stick_zoom() -> void:
	var a := Aim.params(db, 0)
	var b := Aim.params(db, 4)
	ok(b.time > a.time + 0.8, "技巧/操控加长窗口")
	ok(b.ease > a.ease, "技巧/操控加快准星手感")
	ok(b.hot > a.hot, "技巧/操控放大热区")
	ok(b.zoom_near > a.zoom_near and b.zoom_max > a.zoom_max, "技巧/操控:变焦更早、更明显")
	ok(Aim.stat_key(db.skills.strike) == "skill" and Aim.stat_key(db.skills.bolt) == "control", "近战技巧,魔法操控")

func t_shapes_cover() -> void:
	var p0 := Aim.params(db, 2)
	var fl := full()
	var core := Aim.rect(db, "core", p0, "slash").get_center()
	ok(Aim.shape_of(db.skills.lash) == "slash", "斜斩")
	ok(Aim.shape_of(db.skills.twin_slash) == "twin_slash", "双排斜斩")
	ok(Aim.shape_of(db.skills.penta_thrust) == "thrust_5", "五连突刺")
	ok(Aim.shape_of(db.skills.strike) == "smash", "砸")
	ok(Aim.shape_of(db.skills.cleave) == "row", "横斩=横排")
	ok(Aim.shape_of(db.skills.bolt) == "thrust", "单体法术=突刺点")
	var sl: Array = Aim.cover_zones(db, core, p0, fl, "slash", 1, 0.14, "slash")
	ok("core" in sl or sl[0] == "core", "斜斩盖住心口")
	var five: Array = Aim.ghost_prims(db, core, "thrust_5", 11, 0.14)
	ok(five.size() == 5 and five.all(func(g): return g.kind == "circle"), "五连=五个点")
	var zs5: Array = Aim.cover_zones(db, core, p0, fl, "thrust_5", 11, 0.14, "thrust")
	ok(zs5.size() == 5, "五连各自结算")
	var tw: Array = Aim.ghost_prims(db, core, "twin_slash", 1, 0.14)
	ok(tw.size() == 2 and tw[0].kind == "line" and tw[1].kind == "line", "双排=两条斜线")
	var smash: Array = Aim.cover_zones(db, core, p0, fl, "smash", 1, 0.14, "smash")
	ok(smash.size() >= 1 and smash.has("core"), "砸的冲击区盖住心口")
	var mag: Array = Aim.ghost_prims(db, Vector2(0.5, 0.3), "cross", 1)
	ok(mag.size() == 2, "魔法十字=横+竖")

func t_ghost_follows() -> void:
	var a := Aim.ghost_prims(db, Vector2(0.40, 0.30), "slash", 3)
	var b := Aim.ghost_prims(db, Vector2(0.55, 0.40), "slash", 3)
	ok(a[0].a != b[0].a and is_equal_approx((b[0].a - a[0].a).x, 0.15), "斜斩虚影跟随准星")
	var p0 := Aim.thrust_offsets(db, 9)
	var p1 := Aim.thrust_offsets(db, 9)
	ok(p0 == p1 and p0.size() == 5, "五连相对偏移由种子固定")
	var g0 := Aim.ghost_prims(db, Vector2(0.4, 0.3), "thrust_5", 9)
	var g1 := Aim.ghost_prims(db, Vector2(0.5, 0.3), "thrust_5", 9)
	ok(is_equal_approx((g1[0].c - g0[0].c).x, 0.1), "五连簇整体跟着摇杆平移")

func t_release_cover() -> void:
	var v := AimView.new()
	var got := []
	v.fired.connect(func(z): got.append(z))
	v.open(db, Aim.params(db, 2), full(), "t", [], 4, "slash", 1, 0.14, "slash")
	v._gui_input(_mb(Vector2(10, 10), false))
	v.point = Aim.rect(db, "core", v.pr, "slash").get_center()
	v.queue_redraw()
	var zs: Array = v.zones()
	ok(not zs.is_empty() and not Aim.is_empty(str(zs[0])), "松手前虚影已盖住热区")
	v._gui_input(_mb(Vector2(180, 420), true))
	var drag := InputEventMouseMotion.new()
	drag.position = Vector2(180, 420) + Vector2(AimView.STEER_PX + 8, 0)
	v._gui_input(drag)
	v.t = v.stick_press_t + AimView.STEER_HOLD + 0.01
	v._gui_input(_mb(drag.position, false))
	ok(got.size() == 1, "松手按虚影覆盖开火")
	v.free()

func t_auto_zoom() -> void:
	var fl := full()
	var p0 := Aim.params(db, 0)
	var p4 := Aim.params(db, 4)
	var core := Aim.rect(db, "core", p0).get_center()
	var far := Vector2(0.08, 0.90)
	var z0: Dictionary = Aim.zoom_at(db, p0, far, fl)
	ok(is_equal_approx(float(z0.scale), 1.0) and float(z0.amount) == 0.0, "离要害远:不变焦")
	var z4: Dictionary = Aim.zoom_at(db, p4, core, fl)
	var zlow: Dictionary = Aim.zoom_at(db, p0, core, fl)
	ok(float(z4.scale) > 1.2 and float(z4.amount) > 0.5, "贴心脏:高技巧明显放大")
	ok(float(z4.scale) >= float(zlow.scale) and p4.zoom_near > p0.zoom_near, "技巧越高放大越早越明显")
	var mid := core + Vector2(p0.zoom_near * 0.7, 0)
	ok(float(Aim.zoom_at(db, p4, mid, fl).scale) > float(Aim.zoom_at(db, p0, mid, fl).scale), "同一距离:高技巧先变焦")

func t_eye_gap() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a = U(s, "archer")
	a.equip = ["helm", "leather"]
	ok(Aim.should_aim(s, db, U(s, "hero"), db.skills.strike, a), "完好头盔可进镜打眼孔")
	var fl := Aim.flags(s, db, a)
	ok(fl.gaps.get("eye", false) and "helm" in fl.shells, "画出头盔轮廓和眼孔")
	ok(not "head" in fl.live, "头还没裸露")
	var p4 := Aim.params(db, 4)
	var eye_c := Aim.rect(db, "eye", p4, "thrust").get_center()
	ok(Aim.zone_at(db, eye_c, p4, fl, "thrust") == "eye", "突刺焦点在眼孔")
	var hit := Aim.cover_zones(db, eye_c, p4, fl, "thrust", 1, 0.14, "thrust")
	ok(hit[0] == "eye", "突刺虚影穿眼孔")
	var r := Rules.apply(s.duplicate(true), {"type": "skill", "id": "hero", "skill": "strike", "target": a.pos, "aim": "eye"})
	ok("眼孔!" in texts(r, "archer"), "眼孔文字")
	var dmg: Array = r.ev.filter(func(e): return e.t == "dmg" and e.id == "archer")
	ok(not dmg.is_empty() and dmg[0].armor == 0 and dmg[0].part == "head", "眼孔绕过头盔,打头、护甲0")
	ok(dmg[0].mult >= float(db.aim.hot_mult) - 0.01, "眼孔享受要害倍率")

func t_seam_gap() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a = U(s, "archer")
	a.equip = ["plate"]
	ok(Aim.should_aim(s, db, U(s, "hero"), db.skills.strike, a), "非一体胸甲可进镜打甲缝")
	var fl := Aim.flags(s, db, a)
	ok(fl.gaps.get("seam", false) and "plate" in fl.shells, "画出胸甲轮廓和甲缝")
	var p4 := Aim.params(db, 4)
	var sc := Aim.rect(db, "seam", p4, "thrust").get_center()
	ok(Aim.zone_at(db, sc, p4, fl, "thrust") == "seam", "突刺焦点在甲缝")
	ok(Aim.cover_zones(db, sc, p4, fl, "thrust", 1, 0.14, "thrust")[0] == "seam", "突刺穿甲缝")
	var r := Rules.apply(s, {"type": "skill", "id": "hero", "skill": "strike", "target": a.pos, "aim": "seam"})
	ok("甲缝!" in texts(r, "archer"), "甲缝文字")
	var dmg: Array = r.ev.filter(func(e): return e.t == "dmg" and e.id == "archer")
	ok(not dmg.is_empty() and dmg[0].armor == 0 and dmg[0].part == "torso", "甲缝绕过胸甲,打躯干、护甲0")

func t_gap_shape_bias() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a = U(s, "archer")
	a.equip = ["helm", "leather"]
	var fl := Aim.flags(s, db, a)
	var p0 := Aim.params(db, 0)
	var eye := Aim.rect(db, "eye", p0, "thrust").get_center()
	var thrust_z: String = Aim.cover_zones(db, eye, p0, fl, "thrust", 1, 0.14, "thrust")[0]
	var smash_z: String = Aim.cover_zones(db, eye, p0, fl, "smash", 1, 0.14, "smash")[0]
	ok(thrust_z == "eye", "突刺适合眼孔")
	ok(smash_z != "eye", "砸的冲击区蹭到盔体,穿不进眼孔")
	var slash_z: String = Aim.cover_zones(db, eye, p0, fl, "slash", 1, 0.14, "slash")[0]
	ok(slash_z != "eye", "斜斩也容易蹭盔,较难穿缝")
	ok(Aim.gap_friendly(db, "thrust") and not Aim.gap_friendly(db, "smash"), "缝隙友好形状写在数据里")
