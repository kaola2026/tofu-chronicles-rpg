## relic-dual-aim:四件瞄准/破绽/脱落双刃遗物。窗口换自露、热区换凹刃、追击换反咬、眼孔换头残。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Aim = preload("res://core/aim.gd")
const Db = preload("res://core/db.gd")
const Mods = preload("res://core/mods.gd")
const Pace = preload("res://core/pace.gd")
const Run = preload("res://core/run.gd")
const D = preload("res://view/desc.gd")

const NAMES := ["t_haste_sight", "t_edge_dent", "t_hunt_gap", "t_wide_pupil"]
const IDS := ["haste_sight", "edge_dent", "hunt_gap", "wide_pupil"]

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

func _mods(ids: Array) -> Dictionary:
	return {"player": Mods.merge(db, ids), "enemy": {}}

func _said(ev: Array, id: String, msg: String) -> bool:
	return ev.any(func(e): return e.get("t", "") == "text" and str(e.get("id", "")) == id and str(e.get("s", "")) == msg)

func _hunt_dmg(relic: String, exposed: bool) -> int:
	var battle: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	if relic != "":
		battle.team_mods = _mods([relic])
	var th = U(battle, "thug")
	if exposed:
		C.set_status(battle, db, [], th, "exposed")
	var hp0: int = th.hp
	var res: Dictionary = Rules.apply(battle, {"type": "skill", "id": "hero", "skill": "strike", "target": th.pos})
	ok(res.ok, "重击出手")
	return hp0 - int(th.hp)

func _reset(u: Dictionary, pos: Vector2i) -> void:
	u.acted = false
	u.moved = false
	u.cd = {}
	u.pos = pos

func t_haste_sight() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	var early := Run.new_run("hero", "normal", 2)
	ok(IDS.all(func(id): return not Pace.relic_ok(early, id)), "四件不进第1层简单池")
	early.floor = 3
	ok(IDS.all(func(id): return Pace.relic_ok(early, id)), "第3层可出这四件")
	for id in IDS:
		ok(str(D.hooks_text(id)).begins_with("代价 " + str(db.relics[id].cost)), "%s 先写短代价" % db.relics[id].name)
	var plain: Dictionary = A([["hero", Vector2i(2, 4)], ["archer", Vector2i(3, 4)]])
	var haste: Dictionary = A([["hero", Vector2i(2, 4)], ["archer", Vector2i(3, 4)]])
	haste.team_mods = _mods(["haste_sight"])
	var sk: Dictionary = db.skills.strike
	var p0: Dictionary = Aim.params_for(db, U(plain, "hero"), sk, plain)
	var p1: Dictionary = Aim.params_for(db, U(haste, "hero"), sk, haste)
	ok(is_equal_approx(float(p1.time) - float(p0.time), float(db.relics.haste_sight.hooks.aim_time)), "疾准:窗口多 0.4 秒")
	ok(is_equal_approx(float(p1.ease) / float(p0.ease), float(db.relics.haste_sight.hooks.aim_ease)), "疾准:准星跟手更快")
	var miss: Dictionary = Rules.apply(haste, {"type": "skill", "id": "hero", "skill": "strike", "target": U(haste, "archer").pos, "aim": "miss"})
	ok(miss.ok and _said(miss.ev, "hero", "打空露了!") and C.has(haste, U(haste, "hero"), "exposed"), "疾准:打空自己破绽")
	ok(not C.has(haste, U(haste, "hero"), "opened") and not miss.ev.any(func(e): return e.get("t", "") == "dmg"), "打空仍是 0 伤,不回到敞门")
	var glance_s: Dictionary = A([["hero", Vector2i(2, 4)], ["archer", Vector2i(3, 4)]])
	glance_s.team_mods = _mods(["haste_sight"])
	var glance: Dictionary = Rules.apply(glance_s, {"type": "skill", "id": "hero", "skill": "strike", "target": U(glance_s, "archer").pos, "aim": "glance"})
	ok(glance.ok and C.has(glance_s, U(glance_s, "hero"), "exposed"), "擦过同样自露破绽")
	var bare: Dictionary = Rules.apply(plain, {"type": "skill", "id": "hero", "skill": "strike", "target": U(plain, "archer").pos, "aim": "miss"})
	ok(bare.ok and not C.has(plain, U(plain, "hero"), "exposed"), "没疾准:打空不破绽")
	var hit_s: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	hit_s.team_mods = _mods(["haste_sight"])
	var landed: Dictionary = Rules.apply(hit_s, {"type": "skill", "id": "hero", "skill": "strike", "target": U(hit_s, "thug").pos})
	ok(landed.ok and not C.has(hit_s, U(hit_s, "hero"), "exposed"), "命中不让自己破绽")

func t_edge_dent() -> void:
	var plain: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	var held: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	held.team_mods = _mods(["edge_dent"])
	var p0: Dictionary = Aim.params_for(db, U(plain, "hero"), db.skills.strike, plain)
	var p1: Dictionary = Aim.params_for(db, U(held, "hero"), db.skills.strike, held)
	ok(is_equal_approx(float(p1.hot) - float(p0.hot), float(db.relics.edge_dent.hooks.hot_extra)), "凹锋:热区放大来自数据")
	var sight: Dictionary = A([["hero", Vector2i(0, 0)], ["archer", Vector2i(5, 4)]])
	var bare = U(sight, "archer")
	C.break_gear(db, [], bare, "leather")
	var fl: Dictionary = Aim.flags(sight, db, bare)
	ok("torso" in fl.live, "皮甲脱落后躯干可瞄")
	var r0: Rect2 = Aim.rect(db, "core", p0, "smash")
	var r1: Rect2 = Aim.rect(db, "core", p1, "smash")
	ok(r1.size.x > r0.size.x and r1.size.y > r0.size.y, "处决心口比原来大")
	var pt := Vector2(r0.end.x + (r1.end.x - r0.end.x) * 0.5, r0.get_center().y)
	ok(Aim.zone_at(db, pt, p0, fl, "smash") != "core" and Aim.zone_at(db, pt, p1, fl, "smash") == "core", "原先打不中心口的点,放大后算心口")
	var h = U(held, "hero")
	h.equip = ["leather", "rapier", "shield"]
	h.dented = {}
	h.broken = {}
	var whiff: Dictionary = Rules.apply(held, {"type": "skill", "id": "hero", "skill": "strike", "target": U(held, "thug").pos, "aim": "miss"})
	ok(whiff.ok and h.dented.is_empty() and h.broken.is_empty(), "打空不凹武器")
	_reset(h, Vector2i(2, 4))
	_reset(U(held, "thug"), Vector2i(3, 4))
	var first: Dictionary = Rules.apply(held, {"type": "skill", "id": "hero", "skill": "strike", "target": U(held, "thug").pos})
	ok(first.ok and h.dented.has("rapier") and not h.broken.has("rapier") and not h.dented.has("shield") and _said(first.ev, "hero", "刃凹了!"), "命中凹的是武器,盾不动")
	_reset(h, Vector2i(2, 4))
	_reset(U(held, "thug"), Vector2i(3, 4))
	var second: Dictionary = Rules.apply(held, {"type": "skill", "id": "hero", "skill": "strike", "target": U(held, "thug").pos})
	ok(second.ok and h.broken.has("rapier") and not h.dented.has("rapier") and _said(second.ev, "hero", "刃凹裂了!"), "再中一击,细剑裂开脱落")
	var bash_s: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	bash_s.team_mods = _mods(["edge_dent"])
	var hb = U(bash_s, "hero")
	hb.equip = ["leather", "rapier", "shield"]
	hb.skills = hb.skills.duplicate()
	hb.skills.append("shield_bash")
	hb.dented = {}
	hb.broken = {}
	var bash: Dictionary = Rules.apply(bash_s, {"type": "skill", "id": "hero", "skill": "shield_bash", "target": U(bash_s, "thug").pos})
	ok(bash.ok and hb.dented.has("shield") and not hb.dented.has("rapier") and not hb.broken.has("shield"), "盾撞凹的是盾")
	var none: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	var hn = U(none, "hero")
	hn.equip = ["leather", "rapier"]
	hn.dented = {}
	ok(Rules.apply(none, {"type": "skill", "id": "hero", "skill": "strike", "target": U(none, "thug").pos}).ok and hn.dented.is_empty(), "没凹锋:命中不凹自己的剑")

func t_hunt_gap() -> void:
	ok(int(db.relics.hunt_gap.hooks.hunt_bonus) == 2 and int(db.relics.hunt_gap.hooks.riposte_bonus) == 3 and db.relics.hunt_gap.hooks.late_riposte, "追隙:破绽+2,反咬+3")
	var plain: int = _hunt_dmg("", false)
	var shut: int = _hunt_dmg("hunt_gap", false)
	var open: int = _hunt_dmg("hunt_gap", true)
	ok(shut == plain, "没破绽时伤害不变 %d" % shut)
	ok(open - plain == int(db.relics.hunt_gap.hooks.hunt_bonus), "破绽追击多 %d,实际差 %d" % [int(db.relics.hunt_gap.hooks.hunt_bonus), open - plain])
	var tagged: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	tagged.team_mods = _mods(["hunt_gap"])
	C.set_status(tagged, db, [], U(tagged, "thug"), "exposed")
	var hit: Dictionary = Rules.apply(tagged, {"type": "skill", "id": "hero", "skill": "strike", "target": U(tagged, "thug").pos})
	ok(_said(hit.ev, "hero", "追隙!"), "追隙飘字")
	var lapse: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	lapse.team_mods = _mods(["hunt_gap"])
	C.set_status(lapse, db, [], U(lapse, "thug"), "exposed")
	var e1: Array = Rules.end_round(lapse)
	ok(C.has(lapse, U(lapse, "thug"), "exposed") and not C.has(lapse, U(lapse, "thug"), "riposte"), "下一回合破绽还在,还没反咬")
	var e2: Array = Rules.end_round(lapse)
	ok(not C.has(lapse, U(lapse, "thug"), "exposed") and C.has(lapse, U(lapse, "thug"), "riposte") and _said(e2, "thug", "破绽过了!"), "破绽超时,敌人反咬")
	ok(not e1.any(func(e): return str(e.get("s", "")) == "破绽过了!"), "没超时不出反咬")
	var self_open: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	self_open.team_mods = _mods(["hunt_gap"])
	C.set_status(self_open, db, [], U(self_open, "hero"), "exposed")
	Rules.end_round(self_open)
	Rules.end_round(self_open)
	ok(not C.has(self_open, U(self_open, "hero"), "riposte") and not C.has(self_open, U(self_open, "thug"), "riposte"), "自己的破绽超时不反咬")
	var dead: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	dead.team_mods = _mods(["hunt_gap"])
	U(dead, "thug").hp = 1
	C.set_status(dead, db, [], U(dead, "thug"), "exposed")
	ok(Rules.apply(dead, {"type": "skill", "id": "hero", "skill": "strike", "target": U(dead, "thug").pos}).ok and U(dead, "thug").hp <= 0, "窗口里打死")
	var gone: Array = Rules.end_round(dead)
	gone += Rules.end_round(dead)
	ok(not gone.any(func(e): return str(e.get("s", "")) == "破绽过了!"), "人没了,不再反咬")
	var base: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	var hp0: int = U(base, "hero").hp
	ok(Rules.apply(base, {"type": "skill", "id": "thug", "skill": "strike", "target": U(base, "hero").pos}).ok, "无赖普通反击")
	var base_dmg: int = hp0 - int(U(base, "hero").hp)
	var back: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	back.team_mods = _mods(["hunt_gap"])
	C.set_status(back, db, [], U(back, "thug"), "riposte")
	var hp1: int = U(back, "hero").hp
	var bite: Dictionary = Rules.apply(back, {"type": "skill", "id": "thug", "skill": "strike", "target": U(back, "hero").pos})
	var bite_dmg: int = hp1 - int(U(back, "hero").hp)
	ok(bite.ok and bite_dmg - base_dmg == int(db.relics.hunt_gap.hooks.riposte_bonus), "反咬比普通反击多 %d" % int(db.relics.hunt_gap.hooks.riposte_bonus))
	ok(_said(bite.ev, "thug", "反咬!") and C.has(back, U(back, "hero"), "exposed") and not C.has(back, U(back, "thug"), "riposte"), "反咬把破绽甩回来,并用掉这次")
	var quiet: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	C.set_status(quiet, db, [], U(quiet, "thug"), "exposed")
	Rules.end_round(quiet)
	Rules.end_round(quiet)
	ok(not C.has(quiet, U(quiet, "thug"), "riposte"), "没追隙:破绽超时只是过去")

func t_wide_pupil() -> void:
	var plain: Dictionary = A([["hero", Vector2i(2, 4)], ["archer", Vector2i(5, 4)]])
	var wide: Dictionary = A([["hero", Vector2i(2, 4)], ["archer", Vector2i(5, 4)]])
	wide.team_mods = _mods(["wide_pupil"])
	var helm = U(wide, "archer")
	helm.equip = ["helm", "leather"]
	helm.broken = {}
	helm.dented = {}
	var fl: Dictionary = Aim.flags(wide, db, helm)
	ok(fl.gaps.get("eye", false), "铁盔开着眼孔")
	var p0: Dictionary = Aim.params_for(db, U(plain, "hero"), db.skills.strike, plain)
	var p1: Dictionary = Aim.params_for(db, U(wide, "hero"), db.skills.strike, wide)
	var foe_pr: Dictionary = Aim.params_for(db, helm, db.skills.shoot, wide)
	ok(is_equal_approx(float(p1.get("eye", 1.0)), float(db.relics.wide_pupil.hooks.eye_scale)), "宽瞳:眼孔倍率来自数据")
	ok(float(foe_pr.get("eye", 1.0)) == 1.0, "敌人不因此更好瞄眼孔")
	var r0: Rect2 = Aim.rect(db, "eye", p0, "thrust")
	var r1: Rect2 = Aim.rect(db, "eye", p1, "thrust")
	ok(r1.size.x > r0.size.x and r1.size.y > r0.size.y, "眼孔矩形更大")
	var pt := Vector2(r0.end.x + (r1.end.x - r0.end.x) * 0.5, r0.get_center().y)
	ok(Aim.zone_at(db, pt, p0, fl, "thrust") != "eye" and Aim.zone_at(db, pt, p1, fl, "thrust") == "eye", "盔沿外的点,宽瞳后算眼孔")
	ok(Aim.zone_at(db, pt, foe_pr, fl, "thrust") != "eye", "同一点敌人仍扎不进眼孔")
	var frail: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	frail.team_mods = _mods(["wide_pupil"])
	C.set_status(frail, db, [], U(frail, "hero"), "exposed")
	var hero = U(frail, "hero")
	var ctrl0: int = C.stat(db, hero, "control", frail)
	var head: Dictionary = Rules.apply(frail, {"type": "skill", "id": "thug", "skill": "strike", "target": hero.pos, "part": "head"})
	ok(head.ok and int(hero.wounds.get("head", 0)) >= int(db.config.wound.threshold) and hero.disabled.has("head"), "自己的头一次重击就残疾")
	ok(_said(head.ev, "hero", "头更脆!") and C.stat(db, hero, "control", frail) == ctrl0 - 1, "头残,操控少 1")
	var tough: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	C.set_status(tough, db, [], U(tough, "hero"), "exposed")
	var ht = U(tough, "hero")
	ok(Rules.apply(tough, {"type": "skill", "id": "thug", "skill": "strike", "target": ht.pos, "part": "head"}).ok, "没宽瞳也能打头")
	ok(int(ht.wounds.get("head", 0)) == 1 and not ht.disabled.has("head"), "没宽瞳:一次重击还不残")
	var foe_s: Dictionary = A([["hero", Vector2i(2, 4)], ["archer", Vector2i(3, 4)]])
	foe_s.team_mods = _mods(["wide_pupil"])
	C.set_status(foe_s, db, [], U(foe_s, "archer"), "exposed")
	var ar = U(foe_s, "archer")
	ok(Rules.apply(foe_s, {"type": "skill", "id": "hero", "skill": "strike", "target": ar.pos, "part": "head"}).ok, "打敌人的头")
	ok(int(ar.wounds.get("head", 0)) == 1 and not ar.disabled.has("head"), "代价在自己头上,不是把敌人打残")
