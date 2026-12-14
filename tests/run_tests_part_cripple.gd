## dent-tell:没甲的头/手/脚被有效命中后暂时致残。头失败一次施法,手近战减半,脚不能冲刺。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const T = preload("res://core/targeting.gd")
const Binds = preload("res://core/binds.gd")
const Ranges = preload("res://core/ranges.gd")
const Fmt = preload("res://view/fmt.gd")

const NAMES := ["t_version", "t_armor_holds", "t_bare_and_open", "t_head_cast", "t_hand_half", "t_foot_dash", "t_countdown", "t_boss_minion", "t_shield_stays"]

var t: Object
var db: Dictionary

func run(main: Object) -> void:
	t = main
	db = Db()
	for n in NAMES:
		var before: int = t.fails
		db.config.difficulty = "normal"
		call(n)
		print(("PASS " if t.fails == before else "FAIL ") + n)
	db.config.difficulty = "normal"

func Db() -> Dictionary:
	return preload("res://core/db.gd").get_data()

func ok(c: bool, m: String) -> void:
	t.check(c, m)

func U(s, id):
	return Rules.unit(s, id)

func A(spec: Array) -> Dictionary:
	return t.arena(spec)

func _said(ev: Array, id: String, msg: String) -> bool:
	return ev.any(func(e): return e.get("t", "") == "text" and str(e.get("id", "")) == id and str(e.get("s", "")) == msg)

func _dmg(ev: Array, id: String) -> int:
	for e in ev:
		if str(e.get("t", "")) == "dmg" and str(e.get("id", "")) == id and not e.get("blocked", false):
			return int(e.n)
	return -1

func t_version() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	ok(int(db.config.cripple.rounds) == 2, "致残倒数默认 2")
	ok(Fmt.float_text(db, {"t": "text", "s": "头残!"}, false) == "头残!", "头残会飘字")
	ok(Fmt.float_text(db, {"t": "text", "s": "手残!"}, false) == "手残!", "手残会飘字")
	ok(Fmt.float_text(db, {"t": "text", "s": "脚残!"}, false) == "脚残!", "脚残会飘字")

func t_armor_holds() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["giant", Vector2i(1, 0)]])
	var g = U(s, "giant")
	var ev := []
	C.hit(s, db, ev, g, 8, "head")
	ok(C.armor(db, g, "head") > 0 and not C.crippled(s, g, "head") and not _said(ev, g.id, "头残!"), "盔还在:打头不残")
	C.expose(s, db, [], g)
	ev = []
	C.hit(s, db, ev, g, 8, "head")
	ok(g.broken.has("helm") and not C.crippled(s, g, "head") and not _said(ev, g.id, "头残!"), "打掉盔的这一下不残")
	g.hp = 80
	g.max_hp = 80
	var hp: int = g.hp
	ev = []
	C.hit(s, db, ev, g, 3, "head")
	ok(g.hp > 0 and g.hp == hp - _dmg(ev, g.id) and C.crippled(s, g, "head") and _said(ev, g.id, "头残!"), "盔掉了再打头才残,而且这一下不另加伤害")
	ok(Fmt.part_line(db, ev, g.id, true).contains("头残!"), "部位行能读到头残")

func t_bare_and_open() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["thug", Vector2i(2, 0)]])
	var th = U(s, "thug")
	th.hp = 80
	th.max_hp = 80
	ok(C.armor(db, th, "head") == 0 and not "head" in C.bare_parts(db, th), "无赖头上本来就没甲,也不算装备脱落")
	var ev := []
	C.hit(s, db, ev, th, 0, "head")
	ok(not C.crippled(s, th, "head"), "没打中不残")
	ev = []
	C.hit(s, db, ev, th, 4, "torso")
	ok(C.cripple_badges(s, th).is_empty(), "打躯干不残")
	ev = []
	C.hit(s, db, ev, th, 4, "head")
	ok(C.crippled(s, th, "head") and _said(ev, th.id, "头残!") and not th.disabled.has("head") and not Binds.bound(s, db, th, "head"), "无甲的头会残,但不是残疾也不是失能")
	ok(int(th.wounds.get("head", 0)) < int(db.config.wound.threshold), "一次命中还不到重伤残疾")

func t_head_cast() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(1, 0)]])
	var hero = U(s, "hero")
	var mage = U(s, "mage")
	mage.hp = 40
	mage.max_hp = 40
	var ev := []
	C.hit(s, db, ev, hero, 4, "head")
	ok(C.crippled(s, hero, "head") and C.cripple_badges(s, hero)[0] == "头残2", "头残徽章带倒数")
	ok(Rules.ready(s, hero, "bolt") and Rules.ready(s, hero, "strike"), "头残不把技能栏锁掉")
	ok(Binds.blocked_by(s, db, hero, db.skills.bolt) == "", "头残不是头部失能")
	var hp0: int = mage.hp
	var swung: Dictionary = t.skill(s, "hero", "strike", mage.pos)
	ok(swung.ok and mage.hp < hp0 and C.crippled(s, hero, "head"), "头残时近战还能打,头残还在")
	hero.acted = false
	var foc: int = hero.focus
	var hp1: int = mage.hp
	var failed: Dictionary = t.skill(s, "hero", "bolt", mage.pos)
	ok(failed.ok and _said(failed.ev, "hero", "头残!") and mage.hp == hp1 and hero.focus == foc, "下一次雷击失败,不扣专注")
	ok(not C.crippled(s, hero, "head") and hero.acted, "失败一次后头残消退,这一动算用过")
	hero.acted = false
	var again: Dictionary = t.skill(s, "hero", "bolt", mage.pos)
	ok(again.ok and mage.hp < hp1, "头残用掉之后雷击打得出去")

func t_hand_half() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["thug", Vector2i(1, 0)]])
	var hero = U(s, "hero")
	var th = U(s, "thug")
	th.hp = 40
	th.max_hp = 40
	var full: Dictionary = t.skill(s, "hero", "strike", th.pos)
	var n0 := _dmg(full.ev, th.id)
	th.hp = 40
	th.pos = Vector2i(1, 0)
	hero.pos = Vector2i(0, 0)
	hero.acted = false
	var pow0 := C.stat(db, hero, "power", s)
	var ev := []
	C.hit(s, db, ev, hero, 3, "arm")
	ok(_said(ev, "hero", "手残!") and C.crippled(s, hero, "arm") and not hero.disabled.has("arm"), "手残,力量残疾没写上")
	ok(C.stat(db, hero, "power", s) == pow0, "手残不改力量")
	var half: Dictionary = t.skill(s, "hero", "strike", th.pos)
	var n1 := _dmg(half.ev, th.id)
	ok(n0 > 1 and n1 >= 1 and n1 < n0, "手残近战减半 %d -> %d" % [n0, n1])

func t_foot_dash() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["thug", Vector2i(2, 0)]])
	var hero = U(s, "hero")
	var th = U(s, "thug")
	var mv := C.stat(db, hero, "move", s)
	ok(T.can_run(s, db, hero, db.skills.strike) and T.valid(s, db, hero, db.skills.strike, th.pos), "脚好可以助跑打到两格外")
	ok(th.pos in Ranges.skill_cells(s, hero, "strike", hero.pos), "脚好时威胁区含助跑")
	var ev := []
	C.hit(s, db, ev, hero, 3, "leg")
	ok(_said(ev, "hero", "脚残!") and C.crippled(s, hero, "leg") and C.stat(db, hero, "move", s) == mv, "脚残不扣移动力")
	ok(not T.can_run(s, db, hero, db.skills.strike) and not T.valid(s, db, hero, db.skills.strike, th.pos), "脚残不能助跑")
	ok(not th.pos in Ranges.skill_cells(s, hero, "strike", hero.pos), "脚残威胁区不再画出冲刺")
	th.pos = Vector2i(1, 0)
	ok(T.valid(s, db, hero, db.skills.strike, th.pos), "贴身重击还能打")
	hero.skills.append("lunge")
	th.pos = Vector2i(2, 0)
	ok(Rules.ready(s, hero, "lunge") and not T.valid(s, db, hero, db.skills.lunge, th.pos), "突刺还在栏里,但两格冲刺够不着")
	th.pos = Vector2i(1, 0)
	ok(T.valid(s, db, hero, db.skills.lunge, th.pos), "贴身突刺可以")
	var pos: Vector2i = hero.pos
	var lunged: Dictionary = t.skill(s, "hero", "lunge", th.pos)
	ok(lunged.ok and hero.pos == pos, "脚残突刺不冲出去")

func t_countdown() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["thug", Vector2i(1, 0)]])
	var th = U(s, "thug")
	C.hit(s, db, [], th, 3, "leg")
	ok(C.cripple_left(s, th, "leg") == 2 and C.cripple_badges(s, th)[0] == "脚残2", "打中显示 2")
	Rules.end_round(s)
	ok(C.crippled(s, th, "leg") and C.cripple_left(s, th, "leg") == 1 and C.cripple_badges(s, th)[0] == "脚残1", "回合结束减到 1")
	C.hit(s, db, [], th, 3, "leg")
	ok(C.cripple_left(s, th, "leg") == 2, "再打中重新数 2")
	Rules.end_round(s)
	Rules.end_round(s)
	ok(not C.crippled(s, th, "leg") and C.cripple_badges(s, th).is_empty(), "数完就好,不留残疾")
	ok(not th.disabled.has("leg"), "倒数结束不写成永久残疾")

func t_boss_minion() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["brigand", Vector2i(2, 0)], ["thug", Vector2i(2, 1)]])
	var boss = U(s, "brigand")
	var th = U(s, "thug")
	ok(db.units.brigand.boss and not db.units.thug.get("boss", false), "一个首领一个杂兵")
	var hp: int = boss.hp
	var ev := []
	C.hit(s, db, ev, boss, 4, "head")
	var n := _dmg(ev, boss.id)
	ok(n > 0 and boss.hp == hp - n and boss.hp > hp / 2 and C.crippled(s, boss, "head"), "首领同规则致残,这一下打不死")
	ok(not boss.disabled.has("head"), "首领不会被一次命中写成永久头残")
	ev = []
	C.hit(s, db, ev, th, 3, "arm")
	ok(th.hp > 0 and C.crippled(s, th, "arm") and _said(ev, th.id, "手残!"), "杂兵手也会残")

func t_shield_stays() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["thug", Vector2i(1, 0)]])
	var th = U(s, "thug")
	th.equip.append("shield")
	th.facing = Vector2i(-1, 0)
	C.hit(s, db, [], th, 3, "arm")
	ok(C.crippled(s, th, "arm") and C.has_shield(db, th), "手残了盾还在手上")
	var blocked: Dictionary = t.skill(s, "hero", "strike", th.pos)
	ok(blocked.ok and blocked.ev.any(func(e): return e.get("s", "") == "盾挡!"), "手残不取消盾挡")
