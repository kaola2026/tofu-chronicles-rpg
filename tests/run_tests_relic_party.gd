## relic-dual-aim:四件队伍/成长/治疗双刃遗物。击杀付甲、营地半价修完、经验让给替补、治疗带湿。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Mods = preload("res://core/mods.gd")
const Pace = preload("res://core/pace.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const RB = preload("res://core/run_battle.gd")
const Xp = preload("res://core/xp.gd")
const Sc = preload("res://view/screens.gd")
const D = preload("res://view/desc.gd")

const NAMES := ["t_blood_nail", "t_thrift_scale", "t_bench_book", "t_tide_cloth"]
const IDS := ["blood_nail", "thrift_scale", "bench_book", "tide_cloth"]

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

func _bench_id(run: Dictionary) -> String:
	for u in run.party:
		if u.id != "hero":
			return str(u.id)
	return ""

func _dealt(relic: bool, exposed: bool) -> Dictionary:
	var s: Dictionary = A([["hero", Vector2i(0, 3)], ["thug", Vector2i(1, 3)]])
	if relic:
		s.team_mods = _mods(["bench_book"])
	var th = U(s, "thug")
	if exposed:
		C.set_status(s, db, [], th, "exposed")
	var hp0: int = th.hp
	var res: Dictionary = Rules.apply(s, {"type": "skill", "id": "hero", "skill": "strike", "target": th.pos})
	return {"ok": res.ok, "dmg": hp0 - int(th.hp), "ev": res.ev}

func _kill(gear: String) -> Dictionary:
	var s: Dictionary = A([["hero", Vector2i(0, 4)], ["thug", Vector2i(1, 4)]])
	s.team_mods = _mods(["blood_nail"])
	var h = U(s, "hero")
	var th = U(s, "thug")
	h.hp = h.max_hp if gear == "none" else 20
	th.hp = 1
	if gear == "none":
		h.equip = []
		h.dented = {}
		h.broken = {}
	elif gear == "worn":
		h.equip = ["leather"]
		h.dented = {"leather": true}
		h.broken = {}
	else:
		h.equip = ["leather"]
		h.dented = {}
		h.broken = {}
	var res: Dictionary = Rules.apply(s, {"type": "skill", "id": "hero", "skill": "strike", "target": th.pos})
	return {"ok": res.ok, "dead": th.hp <= 0, "h": h, "ev": res.ev}

func t_blood_nail() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	var early := Run.new_run("hero", "normal", 2)
	ok(IDS.all(func(id): return not Pace.relic_ok(early, id)), "四件不进第1层简单池")
	early.floor = 3
	ok(IDS.all(func(id): return Pace.relic_ok(early, id)), "第3层可出这四件")
	ok(int(db.relics.blood_nail.hooks.kill_heal) == 3 and db.relics.blood_nail.hooks.kill_pay and int(db.relics.blood_nail.hooks.kill_cap) == 1, "血锈钉:回3并付甲")
	var plain := A([["hero", Vector2i(0, 4)], ["thug", Vector2i(1, 4)]])
	U(plain, "hero").hp = 20
	U(plain, "thug").hp = 1
	ok(Rules.apply(plain, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(1, 4)}).ok and U(plain, "thug").hp <= 0, "没钉也能打死残血")
	ok(U(plain, "hero").hp == 20 and not U(plain, "hero").dented.has("leather"), "没钉:不回血也不凹自己的甲")
	var dented: Dictionary = _kill("fresh")
	ok(dented.ok and dented.dead and int(dented.h.hp) == 23 and dented.h.dented.has("leather") and not dented.h.broken.has("leather"), "血锈钉:回复3,皮甲变凹痕")
	ok(dented.ev.any(func(e): return e.t == "text" and e.id == "hero" and str(e.s) == "血锈凹甲!"), "血锈凹甲飘字")
	var cracked: Dictionary = _kill("worn")
	ok(cracked.dead and cracked.h.broken.has("leather") and not cracked.h.dented.has("leather"), "已凹的甲再付一次就裂开")
	ok(cracked.ev.any(func(e): return e.t == "text" and e.id == "hero" and str(e.s) == "血锈裂甲!"), "血锈裂甲飘字")
	ok("torso" in C.bare_parts(db, cracked.h), "裂开后躯干裸露")
	var bare: Dictionary = _kill("none")
	ok(bare.dead and int(bare.h.max_hp) == int(bare.h.base_hp) and int(bare.h.max_hp) == int(U(A([["hero", Vector2i(0, 0)]]), "hero").max_hp) - 1, "没有甲:上限和基地血量一起-1")
	ok(int(bare.h.hp) == int(bare.h.max_hp) and bare.ev.any(func(e): return e.t == "text" and str(e.s) == "上限磨损!"), "满血击杀后上限磨损,血量跟着卡住")

func t_thrift_scale() -> void:
	ok(db.relics.thrift_scale.hooks.camp_repair_half and is_equal_approx(float(db.relics.thrift_scale.hooks.shop_price_mult), 1.5), "俭修秤:半价修,店价×1.5")
	var each := int(db.run.shop.price.repair_each)
	var run := Run.new_run("hero", "normal", 4)
	run.relics = ["thrift_scale"]
	ok(Rw.camp_repair_piece_price(run) == floori(float(each) * 0.5), "营地每件是商店修理价的一半")
	ok(Rw.scaled_price(run, int(db.run.shop.price.equip)) == roundi(float(db.run.shop.price.equip) * 1.5), "装备标价×1.5")
	ok(Rw.piece_mend_price(run) == roundi(float(each) * 1.5), "商店按件修也吃涨价")
	var u: Dictionary = run.party[0]
	u.equip = ["leather", "helm", "plate"]
	u.broken = {"leather": true, "helm": true, "plate": true}
	u.dented = {"leather": true}
	u.hp = 5
	run.gold = 100
	run.pending = {"type": "camp"}
	run.phase = "camp"
	var camp_text := str(Sc.camp(run)[1]) + str(Sc.camp(run)[2])
	ok(camp_text.contains("半价") and camp_text.contains("俭修秤"), "营地写明半价和遗物名")
	var res: Dictionary = Rw.camp(run, "repair")
	ok(u.broken.is_empty() and not u.dented.has("leather") and not u.dented.has("helm") and not u.dented.has("plate"), "三件都修到完好,凹痕敲平")
	ok(run.gold == 100 - 3 * floori(float(each) * 0.5) and u.hp == 5, "按半价扣金,这次不回血")
	ok(res.get("clean", false) and str(D.result(run, res)).contains("凹痕敲平") and str(D.result(run, res)).contains("金币"), "结果写明敲平和金币")
	var poor := Run.new_run("hero", "normal", 4)
	poor.relics = ["thrift_scale"]
	var p: Dictionary = poor.party[0]
	p.equip = ["leather", "helm", "plate"]
	p.broken = {"leather": true, "helm": true, "plate": true}
	p.dented = {}
	poor.gold = 6
	Rw.camp(poor, "repair")
	ok(not p.broken.has("leather") and p.broken.has("helm") and p.broken.has("plate") and poor.gold == 2, "金币只够一件:修第一件,剩下仍破")
	var broke := Run.new_run("hero", "normal", 4)
	broke.relics = ["thrift_scale"]
	broke.party[0].equip = ["leather"]
	broke.party[0].broken = {"leather": true}
	broke.gold = 0
	Rw.camp(broke, "repair")
	ok(broke.party[0].broken.has("leather") and broke.gold == 0, "没钱就一件也不修")

func t_bench_book() -> void:
	ok(is_equal_approx(float(db.relics.bench_book.hooks.bench_xp), 0.5) and int(db.relics.bench_book.hooks.dealt_cut) == 1 and db.relics.bench_book.hooks.open_full, "候补簿:一半经验,伤害-1,破绽不减")
	var plain: Dictionary = _dealt(false, false)
	var soft: Dictionary = _dealt(true, false)
	ok(plain.ok and soft.ok and plain.dmg > 0 and soft.dmg == plain.dmg - 1, "上场伤害少1(%d→%d)" % [plain.dmg, soft.dmg])
	ok(soft.ev.any(func(e): return e.t == "text" and str(e.s) == "候补手软!"), "候补手软飘字")
	var open_plain: Dictionary = _dealt(false, true)
	var open_soft: Dictionary = _dealt(true, true)
	ok(open_plain.dmg == open_soft.dmg and open_soft.dmg > 0, "破绽上伤害不减(%d)" % open_soft.dmg)
	ok(not open_soft.ev.any(func(e): return e.t == "text" and str(e.s) == "候补手软!"), "打破绽不喊候补手软")
	var run := Run.new_run("hero", "normal", 1)
	var bid := _bench_id(run)
	ok(run.party.size() >= 2 and bid != "", "开局有未上场替补")
	run.relics = ["bench_book"]
	var s: Dictionary = RB.build(run, {"id": 1, "type": "battle", "row": 0})
	ok(s.units.filter(func(u): return u.team == "player").size() == 1, "第1层只上场一人")
	s.kills = [{"id": "x", "team": "enemy", "xp": 10, "by": ["hero"]}]
	s.over = "win"
	var out: Dictionary = RB.finish(run, s)
	ok(int(out.xp.hero) == 5 and int(out.xp[bid]) == 10, "上场者10经验分走一半,替补保底5再收下这5")
	var full := Run.new_run("hero", "normal", 1)
	full.floor = 2
	full.relics = ["bench_book"]
	var s2: Dictionary = RB.build(full, {"id": 2, "type": "battle", "row": 0})
	ok(s2.units.filter(func(u): return u.team == "player").size() == full.party.size(), "全员上场就没有替补")
	s2.kills = [{"id": "y", "team": "enemy", "xp": 10, "by": ["hero"]}]
	s2.over = "win"
	var out2: Dictionary = RB.finish(full, s2)
	ok(int(out2.xp.hero) == 10 and int(out2.xp[_bench_id(full)]) == 5, "没有替补时经验不挪")
	var party := [{"id": "a", "hp": 8}, {"id": "b", "hp": 8}, {"id": "c", "hp": 0}]
	var xp := {"a": 9, "b": 4, "c": 4}
	Xp.bias_bench(party, xp, ["a"], 0.5)
	ok(int(xp.a) == 5 and int(xp.b) == 8 and int(xp.c) == 4, "只分给活着的替补,倒下的不拿")

func t_tide_cloth() -> void:
	ok(int(db.relics.tide_cloth.hooks.heal_bonus) == 2 and db.relics.tide_cloth.hooks.heal_wet, "潮巾:治疗+2并湿身")
	var old := str(db.skill_trees.ally_healer.get("passive", ""))
	db.skill_trees.ally_healer.passive = ""
	var dry := A([["hero", Vector2i(0, 3)], ["ally_healer", Vector2i(1, 3)], ["mage", Vector2i(3, 3)]])
	U(dry, "ally_healer").equip = []
	U(dry, "hero").hp = 12
	ok(Rules.apply(dry, {"type": "skill", "id": "ally_healer", "skill": "heal", "target": U(dry, "hero").pos}).ok, "没巾也能治疗")
	ok(int(U(dry, "hero").hp) == 17 and not C.has(dry, U(dry, "hero"), "wet"), "没巾:治愈5,不湿身")
	var wet := A([["hero", Vector2i(0, 3)], ["ally_healer", Vector2i(1, 3)], ["mage", Vector2i(3, 3)]])
	wet.team_mods = _mods(["tide_cloth"])
	U(wet, "ally_healer").equip = []
	U(wet, "hero").hp = 12
	var healed: Dictionary = Rules.apply(wet, {"type": "skill", "id": "ally_healer", "skill": "heal", "target": U(wet, "hero").pos})
	ok(int(U(wet, "hero").hp) == 19 and C.has(wet, U(wet, "hero"), "wet"), "潮巾:治疗7并湿身")
	ok(healed.ev.any(func(e): return e.t == "text" and e.id == "hero" and str(e.s) == "潮疗!"), "潮疗飘字")
	db.skill_trees.ally_healer.passive = old
	U(wet, "mage").skills.append("bolt")
	var bt: Dictionary = Rules.apply(wet, {"type": "skill", "id": "mage", "skill": "bolt", "target": U(wet, "hero").pos})
	ok(C.has(wet, U(wet, "hero"), "shocked") and C.has(wet, U(wet, "hero"), "exposed") and bt.ev.any(func(e): return e.t == "text" and str(e.s) == "触电!(水被电离)"), "湿身再吃雷:触电并破绽")
	var chill := A([["hero", Vector2i(0, 5)], ["ally_healer", Vector2i(1, 5)], ["mage", Vector2i(3, 5)]])
	chill.team_mods = _mods(["tide_cloth"])
	U(chill, "ally_healer").equip = []
	U(chill, "hero").hp = 12
	Rules.apply(chill, {"type": "skill", "id": "ally_healer", "skill": "heal", "target": U(chill, "hero").pos})
	U(chill, "mage").skills.append("freeze")
	var fr: Dictionary = Rules.apply(chill, {"type": "skill", "id": "mage", "skill": "freeze", "target": U(chill, "hero").pos})
	ok(C.has(chill, U(chill, "hero"), "frozen") and fr.ev.any(func(e): return e.t == "text" and str(e.s) == "冻结"), "湿身再吃冰:直接冻结")
