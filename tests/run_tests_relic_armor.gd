## relic-dual-armor:四件装备/护甲/部位双刃遗物。裂甲换裸露、铆钉换修理、甲缝换减伤、弃盔换冲刺。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Aim = preload("res://core/aim.gd")
const Db = preload("res://core/db.gd")
const Mods = preload("res://core/mods.gd")
const Pace = preload("res://core/pace.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const RB = preload("res://core/run_battle.gd")
const Ranges = preload("res://core/ranges.gd")
const Sc = preload("res://view/screens.gd")
const D = preload("res://view/desc.gd")

const NAMES := ["t_crack_back", "t_stud_mail", "t_thin_seam", "t_bare_rush"]
const IDS := ["crack_back", "stud_mail", "thin_seam", "bare_rush"]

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

func _dmg(ev: Array, id: String) -> Dictionary:
	for e in ev:
		if str(e.get("t", "")) == "dmg" and str(e.get("id", "")) == id:
			return e
	return {}

func _reset(u: Dictionary, pos: Vector2i) -> void:
	u.acted = false
	u.moved = false
	u.cd = {}
	u.pos = pos

func _pool() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	var early := Run.new_run("hero", "normal", 2)
	ok(IDS.all(func(id): return not Pace.relic_ok(early, id)), "四件不进第1层简单池")
	early.floor = 3
	ok(IDS.all(func(id): return Pace.relic_ok(early, id)), "第3层可出这四件")
	for id in IDS:
		ok(str(D.hooks_text(id)).begins_with("代价 " + str(db.relics[id].cost)), "%s 先写短代价" % db.relics[id].name)
		ok(not db.relics[id].has("foe_hooks"), "%s 代价在自己身上" % db.relics[id].name)

func t_crack_back() -> void:
	_pool()
	ok(db.relics.crack_back.hooks.crack_back, "裂甲反震:钩子开着")
	var layered: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	layered.team_mods = _mods(["crack_back"])
	var h = U(layered, "hero")
	h.equip = ["oiled", "plate"]
	h.broken = {}
	h.dented = {}
	var hit: Dictionary = Rules.apply(layered, {"type": "skill", "id": "thug", "skill": "strike", "target": h.pos})
	ok(hit.ok and h.broken.has("plate") and h.broken.has("oiled"), "一层外甲一层里甲一起脱落")
	ok("torso" in C.bare_parts(db, h) and C.armor(db, h, "torso") == 0, "躯干直接裸露,甲不再挡")
	ok(C.has(layered, U(layered, "thug"), "exposed") and _said(hit.ev, "thug", "反震!") and _said(hit.ev, "hero", "甲落了!"), "攻击者进入破绽")
	var plain: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	var hp = U(plain, "hero")
	hp.equip = ["oiled", "plate"]
	hp.broken = {}
	hp.dented = {}
	var dent: Dictionary = Rules.apply(plain, {"type": "skill", "id": "thug", "skill": "strike", "target": hp.pos})
	ok(dent.ok and hp.dented.has("plate") and not hp.broken.has("plate") and not hp.broken.has("oiled"), "没遗物:只凹外层,里层还在")
	ok(not "torso" in C.bare_parts(db, hp) and C.armor(db, hp, "torso") > 0 and not C.has(plain, U(plain, "thug"), "exposed"), "没遗物:不裸露,攻击者不破绽")
	var one: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	one.team_mods = _mods(["crack_back"])
	var ho = U(one, "hero")
	ho.equip = ["leather"]
	ho.broken = {}
	ho.dented = {}
	var shed: Dictionary = Rules.apply(one, {"type": "skill", "id": "thug", "skill": "strike", "target": ho.pos})
	ok(shed.ok and ho.broken.has("leather") and "torso" in C.bare_parts(db, ho), "单层皮甲被打中也直接脱落")
	var seam: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	seam.team_mods = _mods(["crack_back"])
	var hs = U(seam, "hero")
	hs.equip = ["plate"]
	hs.broken = {}
	hs.dented = {}
	var poked: Dictionary = Rules.apply(seam, {"type": "skill", "id": "thug", "skill": "strike", "target": hs.pos, "aim": "seam"})
	ok(poked.ok and not hs.broken.has("plate") and not C.has(seam, U(seam, "thug"), "exposed"), "从甲缝打进去不拆甲,也不反震")
	ok(not _said(poked.ev, "hero", "甲落了!"), "缝击不喊甲落了")
	var bolt: Dictionary = A([["hero", Vector2i(3, 4)], ["mage", Vector2i(0, 4)]])
	bolt.team_mods = _mods(["crack_back"])
	var hb = U(bolt, "hero")
	hb.equip = ["plate"]
	hb.broken = {}
	hb.dented = {}
	var caster = U(bolt, "mage")
	caster.skills = caster.skills.duplicate()
	caster.skills.append("bolt")
	var magic: Dictionary = Rules.apply(bolt, {"type": "skill", "id": "mage", "skill": "bolt", "target": hb.pos})
	ok(magic.ok and not hb.broken.has("plate") and not _said(magic.ev, "mage", "反震!"), "雷不走裂甲反震")

func t_stud_mail() -> void:
	ok(db.relics.stud_mail.hooks.stud_guard and int(db.relics.stud_mail.hooks.stud_tax) == 1, "铆钉加固:第一下不凹,修理按1倍再看凹痕")
	var held: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	held.team_mods = _mods(["stud_mail"])
	var h = U(held, "hero")
	var th = U(held, "thug")
	h.equip = ["plate"]
	h.broken = {}
	h.dented = {}
	h.dent_scar = {}
	var first: Dictionary = Rules.apply(held, {"type": "skill", "id": "thug", "skill": "strike", "target": h.pos})
	ok(first.ok and not h.dented.has("plate") and not h.broken.has("plate") and not h.dent_scar.get("plate", false) and _said(first.ev, "hero", "铆钉扛住!"), "第一下物理不留凹")
	_reset(h, Vector2i(2, 4))
	_reset(th, Vector2i(3, 4))
	var second: Dictionary = Rules.apply(held, {"type": "skill", "id": "thug", "skill": "strike", "target": h.pos})
	ok(second.ok and h.dented.has("plate") and not h.broken.has("plate") and h.dent_scar.get("plate", false), "第二下才凹,并记下这件凹过")
	C.set_status(held, db, [], h, "exposed")
	_reset(h, Vector2i(2, 4))
	_reset(th, Vector2i(3, 4))
	var third: Dictionary = Rules.apply(held, {"type": "skill", "id": "thug", "skill": "strike", "target": h.pos, "part": "torso"})
	ok(third.ok and h.broken.has("plate") and not h.dented.has("plate") and h.dent_scar.get("plate", false), "破掉之后凹过的记录还在")
	var bare: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	var hb = U(bare, "hero")
	hb.equip = ["plate"]
	hb.dented = {}
	hb.dent_scar = {}
	var bare_hit: Dictionary = Rules.apply(bare, {"type": "skill", "id": "thug", "skill": "strike", "target": hb.pos})
	ok(bare_hit.ok and hb.dented.has("plate") and not _said(bare_hit.ev, "hero", "铆钉扛住!"), "没铆钉:第一下就凹")
	var each := int(db.run.shop.price.repair_each)
	var run := Run.new_run("hero", "normal", 6)
	run.relics = ["stud_mail"]
	var u: Dictionary = run.party[0]
	u.equip = ["leather"]
	u.broken = {"leather": true}
	u.dented = {}
	u.dent_scar = {}
	u.hp = 5
	run.gold = 40
	run.pending = {"type": "camp"}
	run.phase = "camp"
	var camp_text := str(Sc.camp(run)[1]) + str(Sc.camp(run)[2])
	ok(camp_text.contains("铆钉加固") and camp_text.contains("%d金/件" % each) and camp_text.contains("%d金/件" % (each * 2)), "营地写明原价和凹过的双倍")
	var res: Dictionary = Rw.camp(run, "repair")
	ok(not u.broken.has("leather") and u.dented.has("leather") and u.dent_scar.get("leather", false) and C.armor(db, u, "torso") == 2, "没凹过:按修理价修回,仍是凹的")
	ok(run.gold == 40 - each and u.hp == 5 and str(D.result(run, res)).contains("金币"), "扣一次修理价,这次不回血")
	u.broken = {"leather": true}
	run.pending = {"type": "camp"}
	run.phase = "camp"
	Rw.camp(run, "repair")
	ok(not u.broken.has("leather") and u.dented.has("leather") and run.gold == 40 - each * 3, "已经凹过:再修按双倍")
	var poor := Run.new_run("hero", "normal", 7)
	poor.relics = ["stud_mail"]
	poor.party[0].equip = ["leather"]
	poor.party[0].broken = {"leather": true}
	poor.party[0].dent_scar = {"leather": true}
	poor.gold = each
	Rw.camp(poor, "repair")
	ok(poor.party[0].broken.has("leather") and poor.gold == each, "双倍不够就不修")
	var free := Run.new_run("hero", "normal", 8)
	free.party[0].equip = ["leather"]
	free.party[0].broken = {"leather": true}
	free.party[0].dented = {}
	free.gold = 3
	Rw.camp(free, "repair")
	ok(not free.party[0].broken.has("leather") and free.party[0].dented.has("leather") and free.gold == 3, "没铆钉:营地修理仍免费")
	var keep := Run.new_run("hero", "normal", 9)
	keep.floor = 3
	keep.relics = ["stud_mail"]
	var battle: Dictionary = RB.build(keep, {"id": 4, "type": "battle", "row": 1})
	var bh = U(battle, "hero")
	bh.dent_scar = {"leather": true}
	bh.broken = {"leather": true}
	battle.over = "win"
	RB.finish(keep, battle)
	ok(keep.party[0].get("dent_scar", {}).get("leather", false) and keep.party[0].broken.has("leather"), "凹过和破损都留到战后")

func t_thin_seam() -> void:
	ok(is_equal_approx(float(db.relics.thin_seam.hooks.seam_scale), 1.8) and int(db.relics.thin_seam.hooks.armor_pad) == 1, "薄刃缝:甲缝×1.8,减伤+1")
	var plain: Dictionary = A([["hero", Vector2i(2, 4)], ["archer", Vector2i(5, 4)]])
	var thin: Dictionary = A([["hero", Vector2i(2, 4)], ["archer", Vector2i(5, 4)]])
	thin.team_mods = _mods(["thin_seam"])
	var fl0: Dictionary = Aim.flags(plain, db, U(plain, "hero"))
	var fl: Dictionary = Aim.flags(thin, db, U(thin, "hero"))
	ok(not fl0.gaps.get("seam", false), "皮甲原本没有甲缝")
	ok(fl.gaps.get("seam", false) and is_equal_approx(float(fl.seam), 1.8), "薄刃缝把一体皮甲也裂开,倍率来自数据")
	var p0: Dictionary = Aim.params_for(db, U(plain, "hero"), db.skills.strike, plain)
	var r0: Rect2 = Aim.rect(db, "seam", p0, "thrust")
	var spr := p0.duplicate()
	spr.seam = float(fl.seam)
	var r1: Rect2 = Aim.rect(db, "seam", spr, "thrust")
	ok(r1.size.x > r0.size.x and r1.size.y > r0.size.y, "甲缝矩形更大")
	ok(Aim.rect(db, "core", spr, "thrust") == Aim.rect(db, "core", p0, "thrust"), "心口不跟着变大")
	ok(Aim.rect(db, "eye", spr, "thrust") == Aim.rect(db, "eye", p0, "thrust"), "眼孔不跟着变大")
	var pt := Vector2(r0.end.x + (r1.end.x - r0.end.x) * 0.5, r0.get_center().y)
	ok(Aim.zone_at(db, pt, p0, fl0, "thrust") != "seam" and Aim.zone_at(db, pt, p0, fl, "thrust") == "seam", "原先戳不进的点,裂开后算甲缝")
	var foe = U(thin, "archer")
	foe.equip = ["plate"]
	foe.broken = {}
	var foe_fl: Dictionary = Aim.flags(thin, db, foe)
	ok(is_equal_approx(float(foe_fl.get("seam", 1.0)), 1.0) and Aim.zone_at(db, pt, p0, foe_fl, "thrust") != "seam", "敌人的甲缝不放大")
	var soft: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	soft.team_mods = _mods(["thin_seam"])
	var hs = U(soft, "hero")
	hs.equip = ["silk_mail"]
	hs.broken = {}
	hs.dented = {}
	var thick: Dictionary = Rules.apply(soft, {"type": "skill", "id": "thug", "skill": "strike", "target": hs.pos})
	var thick_d: Dictionary = _dmg(thick.ev, "hero")
	var base: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	var hb = U(base, "hero")
	hb.equip = ["silk_mail"]
	hb.broken = {}
	hb.dented = {}
	var base_hit: Dictionary = Rules.apply(base, {"type": "skill", "id": "thug", "skill": "strike", "target": hb.pos})
	var base_d: Dictionary = _dmg(base_hit.ev, "hero")
	ok(int(thick_d.get("armor", 0)) == int(base_d.get("armor", 0)) + 1 and int(base_d.n) - int(thick_d.n) == 1, "甲还在时物理少受1点")
	ok(_said(thick.ev, "hero", "缝甲更厚!") and not _said(base_hit.ev, "hero", "缝甲更厚!"), "缝甲更厚飘字")
	var hole: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	hole.team_mods = _mods(["thin_seam"])
	var hh = U(hole, "hero")
	hh.equip = ["silk_mail"]
	hh.broken = {}
	hh.dented = {}
	var seam_hit: Dictionary = Rules.apply(hole, {"type": "skill", "id": "thug", "skill": "strike", "target": hh.pos, "aim": "seam"})
	var seam_d: Dictionary = _dmg(seam_hit.ev, "hero")
	ok(int(seam_d.get("armor", -1)) == 0 and int(seam_d.n) > int(thick_d.n) and _said(seam_hit.ev, "hero", "甲缝!"), "甲缝绕过加厚的甲,打成热区")
	ok(not _said(seam_hit.ev, "hero", "缝甲更厚!"), "从缝里打不吃那一点减伤")
	var shut: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	var hc = U(shut, "hero")
	hc.equip = ["silk_mail"]
	hc.broken = {}
	var closed: Dictionary = Rules.apply(shut, {"type": "skill", "id": "thug", "skill": "strike", "target": hc.pos, "aim": "seam"})
	ok(not _said(closed.ev, "hero", "甲缝!") and int(_dmg(closed.ev, "hero").get("armor", 0)) > 0, "没薄刃缝:丝甲没有缝,瞄准缝仍算甲")

func t_bare_rush() -> void:
	ok(int(db.relics.bare_rush.hooks.bare_lunge) == 1 and db.relics.bare_rush.hooks.bare_head, "弃盔冲锋:冲刺+1,无盔头脆")
	var far := Vector2i(3, 4)
	var open: Dictionary = _rush(true, "none")
	ok(open.cells.has(far) and open.res.ok and _said(open.res.ev, "hero", "弃盔冲!"), "无盔冲刺打到第3格")
	ok(int(_dmg(open.res.ev, "thug").get("n", 0)) > 0, "多出来的那格真的打中")
	var shut: Dictionary = _rush(false, "none")
	ok(not shut.cells.has(far) and not shut.res.ok and not _said(shut.res.ev, "hero", "弃盔冲!"), "没遗物:冲刺仍是2格")
	var helmed: Dictionary = _rush(true, "helm")
	ok(not helmed.cells.has(far) and not helmed.res.ok, "铁盔还在:没有额外那一格")
	var cracked: Dictionary = _rush(true, "helm_broken")
	ok(cracked.cells.has(far) and cracked.res.ok and _said(cracked.res.ev, "hero", "弃盔冲!"), "铁盔破了,头又算没甲")
	var bark: Dictionary = _rush(true, "bark")
	ok(not bark.cells.has(far) and not bark.res.ok, "树皮护着头,也不冲更远")
	var frail: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	frail.team_mods = _mods(["bare_rush"])
	var hero = U(frail, "hero")
	hero.equip = ["leather"]
	hero.broken = {}
	C.set_status(frail, db, [], hero, "exposed")
	var ctrl0: int = C.stat(db, hero, "control", frail)
	var head: Dictionary = Rules.apply(frail, {"type": "skill", "id": "thug", "skill": "strike", "target": hero.pos, "part": "head"})
	ok(head.ok and int(hero.wounds.get("head", 0)) >= int(db.config.wound.threshold) and hero.disabled.has("head"), "无盔:头一次重击就残疾")
	ok(_said(head.ev, "hero", "弃盔头脆!") and C.stat(db, hero, "control", frail) == ctrl0 - 1, "头残,操控少1")
	var safe: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	safe.team_mods = _mods(["bare_rush"])
	var hs = U(safe, "hero")
	hs.equip = ["leather", "helm"]
	hs.broken = {}
	C.set_status(safe, db, [], hs, "exposed")
	var covered: Dictionary = Rules.apply(safe, {"type": "skill", "id": "thug", "skill": "strike", "target": hs.pos, "part": "head"})
	ok(covered.ok and not hs.disabled.has("head") and int(hs.wounds.get("head", 0)) < int(db.config.wound.threshold) and not _said(covered.ev, "hero", "弃盔头脆!"), "头盔还在:一次重击不致残")
	var foe_s: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	foe_s.team_mods = _mods(["bare_rush"])
	var th = U(foe_s, "thug")
	th.equip = ["robe"]
	th.broken = {}
	C.set_status(foe_s, db, [], th, "exposed")
	ok(Rules.apply(foe_s, {"type": "skill", "id": "hero", "skill": "strike", "target": th.pos, "part": "head"}).ok, "打敌人的头")
	ok(int(th.wounds.get("head", 0)) < int(db.config.wound.threshold) and not th.disabled.has("head"), "代价在自己没盔的头上")

func _rush(relic: bool, head: String) -> Dictionary:
	var s: Dictionary = A([["hero", Vector2i(0, 4)], ["thug", Vector2i(3, 4)]])
	if relic:
		s.team_mods = _mods(["bare_rush"])
	var h = U(s, "hero")
	h.skills = h.skills.duplicate()
	h.skills.append("lunge")
	h.broken = {}
	h.dented = {}
	match head:
		"helm":
			h.equip = ["leather", "helm"]
		"helm_broken":
			h.equip = ["leather", "helm"]
			h.broken = {"helm": true}
		"bark":
			h.equip = ["bark"]
		_:
			h.equip = ["leather"]
	var cells: Array = Ranges.skill_cells(s, h, "lunge", h.pos)
	var res: Dictionary = Rules.apply(s, {"type": "skill", "id": "hero", "skill": "lunge", "target": U(s, "thug").pos})
	return {"cells": cells, "res": res, "h": h}
