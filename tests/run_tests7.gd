## 第七批(ITERATION-6):瞄准小游戏(分区/技巧操控参数/何时弹出/落点结算/模拟玩家)、三维属性、营地手工修理 vs 商店付费修理、宝石孔脚手架。由 run_tests.gd 调用。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Aim = preload("res://core/aim.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Auto = preload("res://tools/autoplay.gd")
const AimView = preload("res://view/aim_view.gd")

const NAMES := ["t_aim_zones", "t_aim_params", "t_should_aim", "t_aim_rules", "t_aim_limb", "t_aim_magic",
	"t_aim_skill_curve", "t_aim_view", "t_autoplay_aim", "t_triads", "t_camp_manual_repair", "t_shop_paid_repair", "t_sockets"]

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
		"vital_torso": true, "vital_head": true}

## 弓手:皮甲碎了 → 躯干裸露 = 要害。
func bare_torso(spec: Array) -> Dictionary:
	var s := A(spec)
	C.break_gear(db, [], U(s, "archer"), "leather")
	return s

func t_aim_zones() -> void:
	var p0 := Aim.params(db, 0)
	var fl := full()
	var c := func(z): return Aim.rect(db, z, p0).get_center()
	ok(Aim.zone_at(db, c.call("core"), p0, fl) == "core", "心口中心 → core(热区优先于躯干)")
	ok(Aim.zone_at(db, c.call("head"), p0, fl) == "head", "头中心 → head")
	ok(Aim.zone_at(db, Vector2(0.34, 0.45), p0, fl) == "outer", "躯干外圈 → outer(大、现行要害)")
	ok(Aim.zone_at(db, c.call("arm_l"), p0, fl) == "arm" and Aim.zone_at(db, c.call("leg_r"), p0, fl) == "leg", "四肢 → arm/leg")
	ok(Aim.zone_at(db, Vector2(0.02, 0.98), p0, fl) == "miss", "剪影外 → miss")
	var only_head := {"live": ["head"], "has": fl.has, "vital_torso": false, "vital_head": true}
	ok(Aim.zone_at(db, Vector2(0.34, 0.45), p0, only_head) == "glance", "躯干没露:外圈=擦过")
	ok(Aim.zone_at(db, Aim.rect(db, "arm_l", p0).get_center(), p0, only_head) == "glance", "没露出来的手 → glance(擦过)")
	var headless := {"live": ["torso"], "has": {"head": false, "torso": true, "arm": true, "leg": true}, "vital_torso": true, "vital_head": false}
	ok(Aim.zone_at(db, c.call("head"), p0, headless) == "miss", "无头者:头的位置是空气")
	var p4 := Aim.params(db, 4)
	ok(Aim.rect(db, "core", p4).get_area() > Aim.rect(db, "core", p0).get_area() * 1.4, "技巧4:心口热区放大")
	ok(Aim.rect(db, "torso", p4) == Aim.rect(db, "torso", p0), "非热区不放大")
	ok(Aim.part_of("core") == "torso" and Aim.part_of("outer") == "torso" and Aim.part_of("head") == "head" and Aim.part_of("miss") == "" and Aim.part_of("glance") == "", "落点区 → 部位")
	ok(Aim.is_empty("miss") and Aim.is_empty("glance") and not Aim.is_empty("outer"), "打空/擦过才是空;外圈是命中")

func t_aim_params() -> void:
	var prev := Aim.params(db, 0)
	var mono := true
	for k in range(1, 7):
		var p := Aim.params(db, k)
		mono = mono and p.time > prev.time and p.speed < prev.speed and p.hot >= prev.hot
		prev = p
	ok(mono, "技巧越高:窗口越长、晃动越慢、热区不缩")
	ok(Aim.params(db, 6).hot <= float(db.aim.params.hot_cap) + 0.0001, "热区放大有上限")
	ok(Aim.params(db, -3).points == 0 and Aim.params(db, 99).points == int(db.aim.params.max_points), "点数夹在 0..max")
	ok(Aim.stat_key(db.skills.strike) == "skill" and Aim.stat_key(db.skills.bolt) == "control", "物理用技巧,魔法用操控")

func t_should_aim() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)], ["ally_monk", Vector2i(2, 4)]])
	var h = U(s, "hero")
	var a = U(s, "archer")
	ok(not Aim.should_aim(s, db, h, db.skills.strike, a), "皮甲完好:普通攻击不弹瞄准")
	C.break_gear(db, [], a, "leather")
	ok(Aim.should_aim(s, db, h, db.skills.strike, a), "躯干裸露=要害:近战弹瞄准")
	ok(Aim.should_aim(s, db, h, db.skills.bolt, a), "魔法单体打裸露要害也弹")
	ok(not Aim.should_aim(s, db, h, db.skills.splash, a), "范围技不弹")
	ok(not Aim.should_aim(s, db, h, db.skills.head_bash, a) and not Aim.should_aim(s, db, h, db.skills.stomp, a), "定部位技/踩踏不弹")
	ok(not Aim.should_aim(s, db, h, db.skills.strike, U(s, "ally_monk")), "打队友不弹")
	C.set_status(s, db, [], h, "blind")
	ok(not Aim.should_aim(s, db, h, db.skills.strike, a), "致盲时不弹(瞄不准)")
	var b := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a2 = U(b, "archer")
	a2.equip = ["helm", "leather"]
	ok(Aim.should_aim(b, db, U(b, "hero"), db.skills.strike, a2), "完好头盔:可瞄眼孔")
	ok(Aim.goal(Aim.flags(b, db, a2)) == "eye", "只有眼孔可打时瞄眼孔")
	C.break_gear(db, [], a2, "helm")
	ok(Aim.should_aim(b, db, U(b, "hero"), db.skills.strike, a2), "头盔碎了 → 裸头=要害:弹")
	ok(Aim.goal(Aim.flags(b, db, a2)) == "head", "模拟玩家优先打裸头")
	var c := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a3 = U(c, "archer")
	a3.equip = ["leather", "plate"]
	C.break_gear(db, [], a3, "plate")
	ok("arm" in C.aim_parts(c, db, a3) and not "torso" in C.aim_parts(c, db, a3), "板甲碎、皮甲在:只裸手")
	ok(Aim.should_aim(c, db, U(c, "hero"), db.skills.strike, a3), "只有手臂裸露:也进瞄准")
	ok(Aim.goal(Aim.flags(c, db, a3)) == "arm", "模拟玩家打裸手")
	var d := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	C.set_status(d, db, [], U(d, "archer"), "exposed")
	ok(Aim.should_aim(d, db, U(d, "hero"), db.skills.strike, U(d, "archer")), "破绽中(甲还在):四肢也进镜")

func t_aim_rules() -> void:
	var s := bare_torso([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)], ["mage", Vector2i(7, 0)]])
	var a = U(s, "archer")
	a.max_hp = 20
	a.hp = 9
	var core := aim_act(s.duplicate(true), "hero", "strike", a.pos, "core")
	ok("心口!" in texts(core, "archer") and "处决!" in texts(core, "archer"), "心口热区:×%.1f,≤%d%% 处决" % [float(db.aim.hot_mult), roundi(float(db.aim.hot_execute_below) * 100)])
	var outer := aim_act(s.duplicate(true), "hero", "strike", a.pos, "outer")
	ok("要害!" in texts(outer, "archer") and not "心口!" in texts(outer, "archer"), "躯干外圈:现行要害(大、低收益)")
	var legacy: Dictionary = t.skill(s.duplicate(true), "hero", "strike", a.pos, "torso")
	ok("要害!" in texts(legacy, "archer") and not "心口!" in texts(legacy, "archer"), "不带 aim 的动作=现行要害(非瞄准)")
	var miss_s := s.duplicate(true)
	var miss := aim_act(miss_s, "hero", "strike", a.pos, "miss")
	ok("打空" in texts(miss, "archer") and not "要害!" in texts(miss, "archer") and not miss.ev.any(func(e): return e.t == "dmg"), "脱靶:打空,0伤")
	ok(not "敞门!" in texts(miss, "hero") and not C.has(miss_s, U(miss_s, "hero"), "opened"), "打空不再敞门")
	var s2 := s.duplicate(true)
	aim_act(s2, "hero", "strike", a.pos, "core")
	ok(not s2.has("aim"), "出手后清掉 s.aim")
	var b := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)], ["mage", Vector2i(7, 0)]])
	var a2 = U(b, "archer")
	a2.equip = ["helm", "leather"]
	C.break_gear(db, [], a2, "helm")
	var head := aim_act(b.duplicate(true), "hero", "strike", a2.pos, "head")
	ok("爆头!" in texts(head, "archer"), "裸头热区:爆头")
	var gl_s := b.duplicate(true)
	var gl := aim_act(gl_s, "hero", "strike", a2.pos, "glance")
	ok("擦过" in texts(gl, "archer") and not "要害!" in texts(gl, "archer") and not gl.ev.any(func(e): return e.t == "dmg"), "打在有甲的躯干:擦过,也打空")
	ok(not C.has(gl_s, U(gl_s, "hero"), "opened"), "擦过也不敞门")

func t_aim_limb() -> void:
	var s := bare_torso([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)], ["mage", Vector2i(7, 0)]])
	var a = U(s, "archer")
	C.set_status(s, db, [], a, "exposed")
	ok("leg" in Aim.flags(s, db, a).live, "破绽中:四肢可瞄")
	var r := aim_act(s, "hero", "strike", a.pos, "leg")
	ok(r.ev.any(func(e): return e.t == "bind" and e.part == "leg"), "瞄准打脚 → 脚失能")

func t_aim_magic() -> void:
	var s := bare_torso([["ally_spark", Vector2i(3, 6)], ["archer", Vector2i(3, 3)], ["mage", Vector2i(7, 0)]])
	var sp = s.units[0]
	ok(Aim.params_for(db, sp, db.skills.bolt).points == int(db.units.ally_spark.stats.control), "魔法瞄准用操控点数")
	var r := aim_act(s, sp.id, "bolt", Vector2i(3, 3), "core")
	ok("心口!" in texts(r, "archer"), "雷打裸露心口:热区加成(元素反应照旧)")

func t_aim_skill_curve() -> void:
	var fl := full()
	var rate := func(k, want):
		var n := 0
		for i in 300:
			if Aim.sim_zone(db, Aim.params(db, k), fl, want, i * 31 + 7) == want:
				n += 1
		return n / 300.0
	var c0: float = rate.call(0, "core")
	var c4: float = rate.call(4, "core")
	var h0: float = rate.call(0, "head")
	var h4: float = rate.call(4, "head")
	print("  aim curve core %.2f→%.2f head %.2f→%.2f" % [c0, c4, h0, h4])
	ok(c4 > c0 + 0.25 and h4 >= h0, "模拟玩家:技巧4 比 技巧0 更准(心口拉开,裸头本身容易)")
	ok(c0 > 0.2 and h4 > 0.9, "技巧0 也能打中心口;技巧4 几乎必中裸头")
	ok(Aim.sim_zone(db, Aim.params(db, 2), fl, "core", 99) == Aim.sim_zone(db, Aim.params(db, 2), fl, "core", 99), "同种子可重放")

func t_aim_view() -> void:
	var v := AimView.new()
	var got := []
	v.fired.connect(func(z): got.append(z))
	v.open(db, Aim.params(db, 2), full(), "test", [], 5)
	v._process(99.0)
	ok(got.size() == 1 and got[0] == "miss" and not v.visible, "超时一律打空,只发一次")
	v._process(1.0)
	v.fire()
	ok(got.size() == 1, "出手后不再重复")
	v.free()

func t_autoplay_aim() -> void:
	var s := bare_torso([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)], ["mage", Vector2i(7, 0)]])
	U(s, "archer").hp = 6
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var acts := Auto.unit_turn(s, "hero", rng)
	var sk: Array = acts.filter(func(a): return a.type == "skill")
	ok(not sk.is_empty() and sk[0].has("aim") and not sk[0].has("_roll"), "自动玩家:可打要害时带瞄准落点(执行时掷出)")

func t_triads() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["ally_healer", Vector2i(5, 5)], ["archer", Vector2i(3, 3)]])
	var h = U(s, "hero")
	ok(C.stat(db, h, "skill") == int(db.units.hero.stats.skill) and C.stat(db, h, "control") == int(db.units.hero.stats.control), "三维从模板读入")
	h.disabled["arm"] = true
	ok(C.stat(db, h, "skill") == int(db.units.hero.stats.skill) - 1, "手残:技巧-1(瞄准更难)")
	h.disabled.erase("arm")
	var hl = s.units[1]
	var f0: int = hl.focus
	C.hit(s, db, [], hl, 6)
	ok(hl.focus == f0, "精神4:挨打不掉专注(抗打断)")
	var f1: int = h.focus
	C.hit(s, db, [], h, 6)
	ok(h.focus == f1 - 1, "精神2:挨打照常掉专注")

func t_camp_manual_repair() -> void:
	var run := Run.new_run("hero", "normal", 7)
	var u: Dictionary = run.party[0]
	u.equip = ["leather", "helm", "plate"]
	u.broken = {"leather": true, "helm": true, "plate": true}
	u.hp = 5
	run.pending = {"type": "camp"}
	run.phase = "camp"
	var res := Rw.camp(run, "repair")
	ok(u.broken.size() == 1, "手工修理:只修 %d 件" % int(db.run.camp.repair_pieces))
	ok(res.fixed[u.id].all(func(e): return u.dented.has(e)), "修好的仍有凹痕(可被撬)")
	ok(u.hp == 5 and res.hp.is_empty() and res.patched, "这次营地不回血")

func t_shop_paid_repair() -> void:
	var run := Run.new_run("hero", "normal", 7)
	var u: Dictionary = run.party[0]
	u.equip = ["leather", "helm"]
	u.broken = {"leather": true, "helm": true}
	u.dented = {"plate": true}
	run.gold = 200
	var stock := Rw.shop_stock(run, "t")
	var reps: Array = []
	for k in stock.size():
		if stock[k].kind == "repair":
			reps.append(k)
	ok(reps.size() == 2 and reps.all(func(k): return int(stock[k].price) == int(db.run.shop.price.repair_each)), "商店按件部分修:每件单价")
	run.pending = {"type": "shop", "stock": stock}
	var i: int = reps[0]
	ok(Rw.buy(run, i) and not u.broken.has(stock[i].id) and u.dented.has(stock[i].id) and u.broken.size() == 1 and u.dented.has("plate"), "买一件只去破损,凹痕留下,别的凹痕不动")
	ok(not stock.any(func(x): return x.kind == "gem"), "一层商店不上架宝石")
	run.floor = 3
	ok(Rw.shop_stock(run, "t2").any(func(x): return x.kind == "gem"), "三层商店才卖宝石")

func t_sockets() -> void:
	var run := Run.new_run("hero", "normal", 7)
	var u: Dictionary = run.party[0]
	u.equip = ["plate", "cloak"]
	run.gems = ["rough", "rough", "rough"]
	run.gold = 100
	ok(not Rw.socket_insert(run, u.id, "cloak").ok, "没有孔的装备不能镶")
	var r1 := Rw.socket_insert(run, u.id, "plate")
	ok(r1.ok and r1.cost == int(db.run.socket.insert) and run.gold == 100 - r1.cost and run.gems.size() == 2, "镶嵌:扣钱扣宝石")
	u.broken["plate"] = true
	u.dented = {"plate": true}
	var cost := Rw.insert_price(u, "plate")
	ok(cost == int(db.run.socket.insert) + int(db.run.socket.repair_add) and cost < int(db.run.shop.price.repair_each), "破损时升级顺带修理,比商店修理便宜")
	var r2 := Rw.socket_insert(run, u.id, "plate")
	ok(r2.ok and r2.repaired and not u.broken.has("plate") and not u.dented.has("plate"), "升级顺带修好(含凹痕)")
	ok(not Rw.socket_insert(run, u.id, "plate").ok, "孔满了不能再镶")
	var r3 := Rw.socket_remove(run, u.id, "plate")
	ok(r3.ok and u.sockets.plate.size() == 1 and run.gems.size() == 2, "取下宝石回背包")
	var r2b := Run.new_run("hero", "normal", 7)
	var w: Dictionary = r2b.party[0]
	w.equip = ["plate"]
	w.broken = {"plate": true}
	r2b.gems = ["rough"]
	r2b.gold = 100
	r2b.pending = {"type": "shop", "stock": Rw.shop_stock(r2b, "t")}
	var ri: int = r2b.pending.stock.map(func(x): return x.kind).find("repair")
	Rw.socket_insert(r2b, w.id, "plate")
	ok(ri >= 0 and not Rw.buy(r2b, ri) and r2b.gold == 100 - Rw.insert_price(w, "plate") - int(db.run.socket.repair_add), "升级修好后商店修理按实时件数:没有破损就不能买")
