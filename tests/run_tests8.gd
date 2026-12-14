## 第八批(ITERATION-7/8):打空、敌瞄准、斩刺砸、智力、教程;ITERATION-8 去掉敞门、四肢进镜、摇杆、平行斩、三维成长。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Aim = preload("res://core/aim.gd")
const AI = preload("res://core/ai.gd")
const Run = preload("res://core/run.gd")
const RB = preload("res://core/run_battle.gd")
const Rw = preload("res://core/rewards.gd")
const Learn = preload("res://core/learn.gd")
const AimView = preload("res://view/aim_view.gd")
const Xp = preload("res://core/xp.gd")

const NAMES := ["t_miss_empty", "t_timeout_miss", "t_styles", "t_enemy_aim", "t_telegraph",
	"t_aim_tip", "t_intellect_gate", "t_opened", "t_style_of",
	"t_joystick", "t_parallel", "t_triad_growth", "t_limb_overlay", "t_overlay_stay"]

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

func bare_torso(spec: Array) -> Dictionary:
	var s := A(spec)
	C.break_gear(db, [], U(s, "archer"), "leather")
	return s

func t_miss_empty() -> void:
	var s := bare_torso([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)], ["mage", Vector2i(7, 0)]])
	var a = U(s, "archer")
	var hp0: int = a.hp
	var r := Rules.apply(s, {"type": "skill", "id": "hero", "skill": "strike", "target": a.pos, "aim": "miss"})
	ok(a.hp == hp0 and not r.ev.any(func(e): return e.t == "dmg"), "打空:目标不掉血")
	ok("打空" in texts(r, "archer") and not "敞门!" in texts(r, "hero"), "打空文字,不再敞门")
	ok(not C.has(s, U(s, "hero"), "opened"), "打空不给出手者 opened")
	ok(U(s, "hero").acted and U(s, "hero").focus >= 0, "打空仍耗行动")

func t_timeout_miss() -> void:
	var v := AimView.new()
	var got := []
	v.fired.connect(func(z): got.append(z))
	v.open(db, Aim.params(db, 4), {"live": ["torso"], "has": {"head": true, "torso": true, "arm": true, "leg": true},
		"vital_torso": true, "vital_head": false}, "t", [], 1, "smash")
	v.point = Aim.rect(db, "core", v.pr, "smash").get_center()
	v._process(99.0)
	ok(got == ["miss"], "超时即使准星在心口也打空")
	v.free()

func t_styles() -> void:
	var p0 := Aim.params(db, 0)
	var core_t := Aim.rect(db, "core", p0, "thrust")
	var core_s := Aim.rect(db, "core", p0, "slash")
	var core_m := Aim.rect(db, "core", p0, "smash")
	var limb_t := Aim.rect(db, "arm_l", p0, "thrust")
	var limb_m := Aim.rect(db, "arm_l", p0, "smash")
	ok(core_s.size.x > core_t.size.x and core_s.size.y < core_t.size.y, "斩:心口更宽更扁")
	ok(core_m.get_area() < core_t.get_area(), "砸:心口更小(难单独打中)")
	ok(limb_m.get_area() > limb_t.get_area(), "砸:手脚更大(好打四肢)")
	var fl := {"live": ["head", "torso", "arm", "leg"], "has": {"head": true, "torso": true, "arm": true, "leg": true},
		"vital_torso": true, "vital_head": true}
	ok(Aim.zone_at(db, core_s.get_center(), p0, fl, "slash") == "core", "斩的心口中心仍是心口")
	ok(Aim.zone_at(db, Vector2(0.34, 0.45), p0, fl) == "outer", "无形状:躯干外圈命中")
	ok(Aim.zone_at(db, Aim.rect(db, "torso", p0, "thrust").get_center(), p0, fl, "thrust") == "outer", "刺的外圈中心仍是外圈")
	ok(Aim.zone_at(db, Vector2(0.34, 0.45), p0, fl, "thrust") == "miss", "刺缩小外圈后该点打空")

func t_enemy_aim() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["golem", Vector2i(3, 3)]])
	s.node = "boss"
	U(s, "golem").skills = ["strike"]
	C.break_gear(db, [], U(s, "hero"), "leather")
	ok(Aim.enemy_aims(s, db, U(s, "golem")), "Boss 会瞄准")
	ok(Aim.should_aim(s, db, U(s, "golem"), db.skills.strike, U(s, "hero")), "玩家裸躯:魔像可瞄")
	var acts := AI.plan(s, "golem")
	var sk: Array = acts.filter(func(a): return a.type == "skill")
	ok(not sk.is_empty() and sk[0].has("aim"), "精英/Boss AI 带 aim 落点")
	var b := A([["hero", Vector2i(2, 3)], ["slime", Vector2i(3, 3)]])
	b.node = "battle"
	C.break_gear(db, [], U(b, "hero"), "leather")
	ok(not Aim.enemy_aims(b, db, U(b, "slime")), "普通战斗杂兵不瞄")
	var acts2 := AI.plan(b, "slime")
	ok(acts2.filter(func(a): return a.type == "skill").all(func(a): return not a.has("aim")), "杂兵动作不带 aim")

func t_telegraph() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["golem", Vector2i(3, 3)]])
	s.node = "boss"
	ok(not Aim.telegraph(s, db, U(s, "golem")), "玩家有甲:不预告瞄")
	C.break_gear(db, [], U(s, "hero"), "leather")
	ok(Aim.telegraph(s, db, U(s, "golem")), "玩家裸躯:Boss 预告瞄")

func t_aim_tip() -> void:
	var run := Run.new_run("hero", "normal", 7)
	var first: int = Run.available(run)[0]
	Rw.enter(run, first)
	ok(run.phase == "battle" and run.has("battle"), "第一场直接开战,无教程弹窗")
	var foes: Array = run.battle.units.filter(func(u): return u.team == "enemy")
	ok(not foes.is_empty(), "有开局杂兵")
	var foe: Dictionary = foes[0]
	ok(foe.broken.has("leather") or foe.equip.is_empty() or foe.equip.all(func(e): return e in ["leather", "robe"]), "开局敌人裸露或只有布/皮")
	var hero = run.battle.units.filter(func(u): return u.team == "player")[0]
	ok(Aim.should_aim(run.battle, db, hero, db.skills.strike, foe), "开局第一场就能处决瞄准")
	var run2 := Run.new_run("hero", "normal", 8)
	run2.seen_elite = true
	var bid := -1
	for n in run2.map.nodes:
		if n.type == "boss":
			bid = n.id
			break
	RB.build(run2, run2.map.nodes[bid])
	ok(run2.phase == "battle", "Boss 也直接开战")

func t_intellect_gate() -> void:
	ok(int(db.skills.inferno.min_intellect) >= 3 and int(db.skills.fireball.min_intellect) == 2, "上层火术有智力门槛")
	var run := Run.new_run("hero", "normal", 3)
	var h: Dictionary = run.party[0]
	h.level = 5
	ok(Learn.can_learn(db, h, "fireball") and not Learn.can_learn(db, h, "inferno"), "转生者智2:能学火球,不能学业火")
	var mage_run: Dictionary = Run.new_run("ally_mage", "normal", 3)
	var mage: Dictionary = mage_run.party[0]
	mage.level = 5
	ok(C.stat(db, mage, "intellect") >= 3 and Learn.can_learn(db, mage, "blaze"), "火术士智3:能学烈焰")
	h.stats.intellect = 0
	ok(not Learn.can_learn(db, h, "fireball"), "智力 0 过不了火球的智力门槛")
	var q: Array = Learn.queue_for(run, {"hero": 1})
	ok(not q.is_empty() and str(q[0].get("mode", "")) == "tree" and q[0].get("locked", []).is_empty(), "玩家升级走加点,不再用旧 locked 列表")

func t_opened() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["dwarf", Vector2i(3, 3)]])
	var h = U(s, "hero")
	var d = U(s, "dwarf")
	h.facing = Vector2i(1, 0)
	d.facing = Vector2i(-1, 0)
	ok(C.blocked(db, d, h.pos, db.skills.strike), "矮人持盾挡正面近战")
	C.set_status(s, db, [], d, "opened")
	ok(not C.blocked(db, d, h.pos, db.skills.strike), "敞门:盾挡失效")
	var ev := []
	var arm0: int = C.armor(db, d, "torso")
	C.hit(s, db, ev, d, 6, "torso")
	var hit: Dictionary = ev.filter(func(e): return e.t == "dmg")[0]
	ok(arm0 > 0 and hit.armor < arm0, "敞门:护甲折半")

func t_style_of() -> void:
	ok(Aim.style_of(db.skills.strike) == "smash" and Aim.style_of(db.skills.lunge) == "thrust", "重击砸 / 突刺刺")
	ok(Aim.style_of(db.skills.twin_slash) == "slash" and Aim.style_of(db.skills.cleave) == "slash", "斩系")
	ok(Aim.style_of(db.skills.bolt) == "thrust" and Aim.style_of(db.skills.inferno) == "smash", "法术:弹=刺,团=砸")
	ok(Aim.style_of(db.skills.tempest) == "slash" and Aim.style_of(db.skills.tide) == "slash", "十字法术=斩")
	ok(db.equipment.rapier.strike_style == "thrust" and db.equipment.firebrand.strike_style == "slash", "武器也标了 strike_style")
	ok(float(db.aim.hot_mult) == 3.5 and float(db.aim.hot_execute_below) == 0.5, "处决数字未砍")

func _mb(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	return e

func t_joystick() -> void:
	var v := AimView.new()
	v.open(db, Aim.params(db, 2), {"live": ["torso"], "has": {"head": true, "torso": true, "arm": true, "leg": true},
		"vital_torso": true, "vital_head": false}, "t", [], 1, "slash")
	v._gui_input(_mb(Vector2(200, 400), false))
	var p0: Vector2 = v.point
	v._gui_input(_mb(Vector2(200, 400), true))
	ok(v.stick_on and v.stick_origin == Vector2(200, 400), "按下任意处:摇杆原点=触点")
	var mv := InputEventMouseMotion.new()
	mv.position = Vector2(200, 400) + Vector2(AimView.BOX.size.x * 0.2, 0)
	v._gui_input(mv)
	ok(is_equal_approx(v.point.x, p0.x + 0.2 * float(v.pr.ease)) and is_equal_approx(v.point.y, p0.y), "拖动:准星按相对位移×手感,不是跟手指")
	var hover := InputEventMouseMotion.new()
	hover.position = Vector2(10, 10)
	var mid: Vector2 = v.point
	v.stick_on = false
	v._gui_input(hover)
	ok(v.point == mid, "没按下:悬停不改准星")
	v.free()

func t_overlay_stay() -> void:
	var fl := {"live": ["torso"], "has": {"head": true, "torso": true, "arm": true, "leg": true},
		"vital_torso": true, "vital_head": false}
	var v := AimView.new()
	var got := []
	v.fired.connect(func(z): got.append(z))
	v.cancelled.connect(func(): got.append("cancel"))
	v.open(db, Aim.params(db, 2), fl, "stay", [], 1, "slash")
	ok(v.ignore_until_up and v.visible and not v.done, "打开后先吞确认点击")
	v._process(0.05)
	ok(v.visible and not v.done and v.t >= 0.05 and v.t < float(v.pr.time), "打开后至少 50ms 不关,窗口在走")
	v._gui_input(_mb(Vector2(200, 400), true))
	ok(not v.stick_on and v.visible, "打开当帧残留按下不开始摇杆")
	v._gui_input(_mb(Vector2(200, 400), false))
	ok(got.is_empty() and v.visible and not v.done, "残留松手不开火不取消")
	ok(not v.ignore_until_up, "确认手势结束后才接输入")
	var v_sw := AimView.new()
	v_sw.open(db, Aim.params(db, 2), fl, "sw", [], 3, "slash")
	v_sw._gui_input(_mb(AimView.BTN_CANCEL.position + Vector2(8, 8), true))
	ok(v_sw.visible and not v_sw.done, "吞手势阶段点到取消区也不关")
	v_sw._gui_input(_mb(AimView.BTN_CANCEL.position + Vector2(8, 8), false))
	ok(v_sw.visible and not v_sw.done, "吞手势阶段在取消区松手也不关")
	v_sw.free()
	var v2 := AimView.new()
	v2.open(db, Aim.params(db, 2), fl, "hitch", [], 2, "slash")
	v2._process(0.45)
	ok(v2.visible and not v2.done and v2.t < 0.2, "打开当帧卡顿不一次吃掉窗口")
	v2.free()
	v._gui_input(_mb(Vector2(180, 420), true))
	v._gui_input(_mb(Vector2(180, 420), false))
	ok(v.visible and not v.done and got.is_empty(), "轻点不松手开火")
	v._gui_input(_mb(Vector2(180, 420), true))
	var drag := InputEventMouseMotion.new()
	drag.position = Vector2(180, 420) + Vector2(AimView.STEER_PX + 8, 0)
	v._gui_input(drag)
	v.t = v.stick_press_t + AimView.STEER_HOLD + 0.01
	v._gui_input(_mb(drag.position, false))
	ok(got.size() == 1 and not v.visible, "拖够再松手才开火")
	v.free()

func t_parallel() -> void:
	var p0 := Aim.params(db, 0)
	var pts: Array = Aim.sample_points(Vector2(0.5, 0.30), 0.14, 2)
	ok(pts.size() == 2 and is_equal_approx(pts[0].y, 0.23) and is_equal_approx(pts[1].y, 0.37), "平行采样上下错开")
	ok(int(db.skills.twin_slash.parallel) == 2 and float(db.skills.twin_slash.parallel_gap) > 0.0, "双镰标了平行两带")
	var fl := {"live": ["head", "torso", "arm", "leg"], "has": {"head": true, "torso": true, "arm": true, "leg": true},
		"vital_torso": true, "vital_head": true}
	var zs: Array = Aim.zones_at(db, Vector2(0.50, 0.285), p0, fl, "slash", 2, 0.20)
	ok(zs.size() == 2 and zs[0] != "" and zs[1] != "", "一次瞄两条落点同时判定")
	var s := bare_torso([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)], ["mage", Vector2i(7, 0)]])
	var a = U(s, "archer")
	var h = U(s, "hero")
	if not "twin_slash" in h.skills:
		h.skills.append("twin_slash")
	var both := Rules.apply(s.duplicate(true), {"type": "skill", "id": "hero", "skill": "twin_slash", "target": a.pos, "aims": ["core", "arm"]})
	ok(both.ev.filter(func(e): return e.t == "dmg").size() == 2, "双斩两条同时打出两下")
	ok("心口!" in texts(both, "archer"), "其中一带打中心口")
	var one := s.duplicate(true)
	U(one, "hero").skills.append("twin_slash")
	var r1 := Rules.apply(one, {"type": "skill", "id": "hero", "skill": "twin_slash", "target": a.pos, "aims": ["core", "miss"]})
	ok(r1.ev.filter(func(e): return e.t == "dmg").size() == 1 and "心口!" in texts(r1, "archer"), "一中一空:只结算中的那条")
	var empty := s.duplicate(true)
	U(empty, "hero").skills.append("twin_slash")
	var hp0: int = U(empty, "archer").hp
	var r0 := Rules.apply(empty, {"type": "skill", "id": "hero", "skill": "twin_slash", "target": a.pos, "aims": ["miss", "miss"]})
	ok(U(empty, "archer").hp == hp0 and not C.has(empty, U(empty, "hero"), "opened"), "双斩都空:0伤不敞门")
	ok(U(empty, "hero").acted, "双斩打空仍耗行动")

func t_triad_growth() -> void:
	ok(int(db.run.xp.gains[1].get("skill", 0)) == 1 and int(db.run.xp.gains[3].get("control", 0)) == 1, "升级表加技巧/操控")
	ok(int(db.run.xp.gains[4].get("intellect", 0)) == 1, "升级表加智力")
	var u := {"level": 1, "xp": 0, "hp": 20, "max_hp": 20, "base_hp": 20, "bonus": {}}
	Xp.gain(db, u, int(db.run.xp.levels[1]))
	ok(int(u.bonus.get("skill", 0)) == 1 and u.level == 2, "升到 2 级:技巧+1")
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var h = U(s, "hero")
	var sk0: int = C.stat(db, h, "skill")
	h.equip.append("rapier")
	ok(C.stat(db, h, "skill") == sk0 + int(db.equipment.rapier.stats.skill), "装备加技巧")
	ok(int(db.equipment.storm_rod.stats.control) == 1 and int(db.equipment.blessed_staff.stats.intellect) == 1, "杖加操控/智力")
	ok(db.relics.caliper.stats.skill == 1 and int(db.relics.caliper.hooks.skill_if_exposed) == 1, "卡尺:三维+条件技巧")
	if not s.has("team_mods"):
		s.team_mods = {}
	s.team_mods["player"] = {"skill_if_exposed": 1}
	var base: int = C.stat(db, h, "skill", s)
	ok(base == C.stat(db, h, "skill"), "没破绽:条件不加")
	C.set_status(s, db, [], h, "exposed")
	ok(C.stat(db, h, "skill", s) == base + 1, "自己破绽:遗物条件技巧+1")

func t_limb_overlay() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a = U(s, "archer")
	a.equip = ["leather", "plate"]
	C.break_gear(db, [], a, "plate")
	ok(Aim.should_aim(s, db, U(s, "hero"), db.skills.strike, a), "裸手追击进瞄准镜")
	ok(not Aim.flags(s, db, a).vital_torso and not Aim.flags(s, db, a).vital_head, "不是头/核心也弹")
	var r := Rules.apply(s, {"type": "skill", "id": "hero", "skill": "strike", "target": a.pos, "aim": "arm"})
	ok(r.ev.any(func(e): return e.t == "bind" and e.part == "arm") or r.ev.any(func(e): return e.t == "dmg" and e.part == "arm"), "瞄准打手结算到手")
	ok(not Aim.enemy_aims(s, db, a), "杂兵仍不瞄")

