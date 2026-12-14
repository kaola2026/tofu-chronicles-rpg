## relic-dual-camp:四件营地/修理/资源双刃遗物。急修留凹、赊账开战破绽、焦油防火换湿、血税回血扣上限。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Pace = preload("res://core/pace.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const RB = preload("res://core/run_battle.gd")
const Bias = preload("res://core/relic_bias.gd")
const Sc = preload("res://view/screens.gd")
const D = preload("res://view/desc.gd")

const NAMES := ["t_pool", "t_rush_file", "t_credit_nail", "t_tar_pot", "t_blood_bag"]
const IDS := ["rush_file", "credit_nail", "tar_pot", "blood_bag"]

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

func _camp_id(run: Dictionary) -> int:
	for n in run.map.nodes:
		if n.type == "camp":
			return int(n.id)
	run.map.nodes[0].type = "camp"
	return int(run.map.nodes[0].id)

func _gear(run: Dictionary, ids: Array) -> void:
	for u in run.party:
		u.equip = ids.duplicate()
		u.broken = {}
		u.dented = {}
		u.dent_scar = {}

func _repair_at(stock: Array, eid: String) -> int:
	for i in stock.size():
		if stock[i].kind == "repair" and str(stock[i].id) == eid:
			return i
	return -1

func t_pool() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	var names := {}
	for id in db.relics.keys():
		if str(id).begins_with("_"):
			continue
		var nm := str(db.relics[id].name)
		ok(not names.has(nm), "遗物重名 " + nm)
		names[nm] = id
	var early := Run.new_run("hero", "normal", 2)
	ok(IDS.all(func(id): return not Pace.relic_ok(early, id)), "四件不进第1层")
	early.floor = 2
	ok(IDS.all(func(id): return not Pace.relic_ok(early, id)), "四件不进第2层")
	early.floor = 3
	ok(IDS.all(func(id): return Pace.relic_ok(early, id)), "第3层可出这四件")
	var w: Dictionary = Bias.weights(early)
	var floor1 := Run.new_run("hero", "normal", 3)
	ok(IDS.all(func(id): return id in w and not id in Pace.cfg().simple_relics and not id in Pace.filter_relic_weights(floor1, w)), "复杂池有,朴素池和第1层权重没有")
	ok(IDS.all(func(id): return id in Rw.relic_pool(early) and id in Pace.filter_relic_weights(early, w)), "第3层权重和遗物池都有")
	for id in IDS:
		ok(str(D.hooks_text(id)).begins_with("代价 " + str(db.relics[id].cost)), "%s 先写短代价" % db.relics[id].name)
		ok(not db.relics[id].has("foe_hooks") and not db.relics[id].get("event_only", false), "%s 代价在自己身上,且进随机池" % db.relics[id].name)
	ok(int(db.relics.rush_file.hooks.rush_file) == 1, "急修锉只修1件")
	ok(db.relics.credit_nail.hooks.repair_half and not db.relics.credit_nail.hooks.has("self_expose"), "赊账钉减半修理价,不是每场开战破绽")
	ok(db.relics.tar_pot.hooks.tar_pot, "焦油罐钩子开着")
	ok(int(db.relics.blood_bag.hooks.camp_sip) == 2 and int(db.relics.blood_bag.hooks.camp_tax) == 1, "血税袋回2扣1")

func t_rush_file() -> void:
	var run := Run.new_run("hero", "normal", 4)
	run.relics = ["rush_file"]
	var u: Dictionary = run.party[0]
	u.equip = ["leather", "helm", "plate"]
	u.broken = {"leather": true, "helm": true, "plate": true}
	u.dented = {}
	u.dent_scar = {}
	u.hp = 5
	run.pending = {"type": "camp"}
	run.phase = "camp"
	var camp_text := str(Sc.camp(run))
	ok(camp_text.contains("急修锉") and camp_text.contains("必留凹") and camp_text.contains("修完必留凹"), "营地写明免费修且必留凹")
	var res: Dictionary = Rw.camp(run, "rest")
	ok(res.get("rushed", false) and res.fixed[u.id] == ["leather"], "休息顺手只修第一件")
	ok(not u.broken.has("leather") and u.broken.has("helm") and u.broken.has("plate"), "另外两件还破着")
	ok(u.dented.has("leather") and u.dent_scar.get("leather", false) and C.armor(db, u, "torso") == 2, "修好的皮甲重新护身,但是凹的")
	ok(u.hp > 5, "休息照样回血")
	ok(str(D.result(run, res)).contains("急修锉") and str(D.result(run, res)).contains("凹痕还在"), "结果写明凹痕还在")
	var ev := []
	ok(C.pry(db, ev, u, "torso") == "leather" and u.broken.has("leather") and C.armor(db, u, "torso") == 0, "留下的凹能被撬,甲不再护身")
	var bare := Run.new_run("hero", "normal", 5)
	bare.party[0].equip = ["leather"]
	bare.party[0].broken = {"leather": true}
	bare.party[0].hp = 5
	Rw.camp(bare, "rest")
	ok(bare.party[0].broken.has("leather") and bare.party[0].hp > 5, "没锉:休息不修甲")
	var capped := Run.new_run("hero", "normal", 6)
	capped.relics = ["rush_file"]
	var cu: Dictionary = capped.party[0]
	cu.equip = ["leather", "helm", "plate"]
	cu.broken = {"leather": true, "helm": true, "plate": true}
	cu.hp = 5
	var fixed: Dictionary = Rw.camp(capped, "repair")
	ok(not fixed.get("rushed", false) and cu.broken.size() == 1 and cu.hp == 5, "选修理仍是原来的件数,这次不回血")
	var stud := Run.new_run("hero", "normal", 7)
	stud.relics = ["rush_file", "stud_mail"]
	stud.gold = 0
	stud.party[0].equip = ["leather"]
	stud.party[0].broken = {"leather": true}
	stud.party[0].dented = {}
	stud.party[0].hp = 4
	Rw.camp(stud, "rest")
	ok(not stud.party[0].broken.has("leather") and stud.party[0].dented.has("leather") and stud.gold == 0, "急修不吃铆钉的修理费,凹痕还在")

func t_credit_nail() -> void:
	var each := int(db.run.shop.price.repair_each)
	var run := Run.new_run("hero", "normal", 8)
	run.relics = ["credit_nail"]
	var u: Dictionary = run.party[0]
	u.equip = ["leather", "helm"]
	u.broken = {"leather": true, "helm": true}
	u.dented = {}
	run.gold = 100
	var stock := Rw.shop_stock(run, "nail")
	run.pending = {"type": "shop", "stock": stock}
	run.phase = "shop"
	var reps: Array = stock.filter(func(it): return it.kind == "repair")
	ok(reps.size() == 2 and reps.all(func(it): return int(it.price) == floori(float(each) * 0.5)), "修理价减半")
	ok(stock.filter(func(it): return it.kind == "equip").all(func(it): return int(it.price) == int(db.run.shop.price.equip)), "装备价不减")
	ok(stock.filter(func(it): return it.kind == "heal").all(func(it): return int(it.price) == int(db.run.shop.price.heal)), "治疗价不减")
	var shop_text := str(Sc.shop(run))
	ok(shop_text.contains("赊账钉") and shop_text.contains("赊账下场破绽") and shop_text.contains("%d金" % floori(float(each) * 0.5)), "价签写明赊账和半价")
	var hi := -1
	for i in stock.size():
		if stock[i].kind == "heal":
			hi = i
	ok(hi >= 0 and Rw.buy(run, hi) and not run.has("mark"), "买治疗不欠破绽")
	var plain := Run.new_run("hero", "normal", 9)
	plain.party[0].equip = ["leather"]
	plain.party[0].broken = {"leather": true}
	plain.gold = 100
	var pst: Array = Rw.shop_stock(plain, "plain")
	ok(_repair_at(pst, "leather") >= 0 and int(pst[_repair_at(pst, "leather")].price) == each, "没钉:修理仍是原价")
	var li := _repair_at(stock, "leather")
	var hi2 := _repair_at(stock, "helm")
	var g0: int = run.gold
	ok(li >= 0 and Rw.buy(run, li) and not u.broken.has("leather") and u.dented.has("leather"), "半价买下皮甲,凹痕留下")
	ok(run.gold == g0 - floori(float(each) * 0.5), "只扣半价")
	ok(str(Sc.mend_result(run, stock[li], g0)).contains("下场开战破绽"), "买完写明下场破绽")
	ok(Rw.buy(run, hi2) and run.mark.expose == ["hero"], "两件都算在同一个人身上,只记一次")
	run.floor = 3
	var battle: Dictionary = RB.build(run, {"id": 3, "type": "battle", "row": 1})
	var bh = U(battle, "hero")
	ok(C.has(battle, bh, "exposed") and "torso" in C.aim_parts(battle, db, bh), "下一场开战破绽,甲还在也能被瞄准")
	ok(battle.units.filter(func(v): return v.team == "enemy").all(func(v): return not C.has(battle, v, "exposed")), "敌人不开战破绽")
	ok(not run.has("mark") or not "hero" in run.get("mark", {}).get("expose", []), "这场用掉欠的破绽")
	var again: Dictionary = RB.build(run, {"id": 4, "type": "battle", "row": 1})
	ok(not C.has(again, U(again, "hero"), "exposed"), "没再买修理,下一场不破绽")
	var both := Run.new_run("hero", "normal", 10)
	both.relics = ["credit_nail", "greedy_purse"]
	both.party[0].broken = {"leather": true}
	both.party[0].equip = ["leather"]
	var bst: Array = Rw.shop_stock(both, "both")
	var half := floori(float(roundi(float(each) * 1.5)) * 0.5)
	ok(int(bst[_repair_at(bst, "leather")].price) == half, "贪金袋先加价,赊账钉再把修理减半")
	ok(bst.filter(func(it): return it.kind == "equip").all(func(it): return int(it.price) == roundi(float(db.run.shop.price.equip) * 1.5)), "装备仍只吃店价倍率")

func t_tar_pot() -> void:
	var dry := A([["hero", Vector2i(1, 1)], ["mage", Vector2i(4, 1)]])
	var wet := A([["hero", Vector2i(1, 1)], ["mage", Vector2i(4, 1)]])
	var hd = U(dry, "hero")
	var hw = U(wet, "hero")
	hd.equip = ["leather"]
	hw.equip = ["leather"]
	hd.broken = {}
	hw.broken = {}
	hw.plated = "leather"
	var hd0: int = hd.hp
	var hw0: int = hw.hp
	var ev_dry := []
	var ev_wet := []
	C.element_unit(dry, db, ev_dry, hd, "fire", 8)
	C.element_unit(wet, db, ev_wet, hw, "fire", 8)
	ok(hw0 - hw.hp < hd0 - hd.hp and ev_wet.any(func(e): return str(e.get("s", "")) == "抗火"), "防火层让火伤变小")
	ok(not ev_dry.any(func(e): return str(e.get("s", "")) == "抗火"), "没涂火抗")
	hw.broken = {"leather": true}
	ok(not "resist_fire" in C.tags(wet, db, hw), "甲破了防火也没了")
	var run := Run.new_run("hero", "normal", 11)
	run.relics = ["tar_pot"]
	run.floor = 3
	_gear(run, ["leather"])
	run.party[0].equip = ["leather", "plate"]
	var res: Dictionary = Rw.camp(run, "rest")
	ok(str(run.party[0].plated) == "plate" and res.plate.equip == "plate", "涂在最重的那件甲上")
	ok(res.wet == ["hero"] and run.mark.wet == ["hero"], "只让涂过的人下场湿身")
	ok(str(D.result(run, res)).contains("镀上火抗") and str(D.result(run, res)).contains("下场湿身"), "结果写明防火和湿身")
	var battle: Dictionary = RB.build(run, {"id": 5, "type": "battle", "row": 1})
	var bh = U(battle, "hero")
	ok(C.has(battle, bh, "wet") and str(bh.plated) == "plate" and "resist_fire" in C.tags(battle, db, bh), "进场湿身,防火还在甲上")
	ok(battle.units.filter(func(v): return v.team == "player" and v.id != "hero").all(func(v): return not C.has(battle, v, "wet")), "没涂的队友不湿")
	ok(not run.has("mark") or not "hero" in run.get("mark", {}).get("wet", []), "湿身只用一场")
	var soft := Run.new_run("hero", "normal", 16)
	soft.relics = ["tar_pot"]
	soft.floor = 3
	_gear(soft, ["leather"])
	Rw.camp(soft, "rest")
	var sb: Dictionary = RB.build(soft, {"id": 7, "type": "battle", "row": 1})
	var sh = U(sb, "hero")
	ok(C.has(sb, sh, "wet") and str(sh.plated) == "leather" and not "conductive" in C.tags(sb, db, sh), "皮甲也能涂,湿身不是因为铁甲")
	var bolt := []
	C.element_unit(sb, db, bolt, sh, "lightning", 4)
	ok(C.has(sb, sh, "shocked") and C.has(sb, sh, "exposed"), "湿身挨雷:触电并破绽")
	var plain := A([["hero", Vector2i(1, 1)], ["mage", Vector2i(4, 1)]])
	var hp = U(plain, "hero")
	hp.equip = ["leather"]
	hp.broken = {}
	var quiet := []
	C.element_unit(plain, db, quiet, hp, "lightning", 4)
	ok(not C.has(plain, hp, "shocked") and not C.has(plain, hp, "exposed"), "干燥皮甲挨雷不因此触电破绽")
	var next: Dictionary = RB.build(run, {"id": 6, "type": "battle", "row": 1})
	ok(not C.has(next, U(next, "hero"), "wet") and str(U(next, "hero").plated) == "plate", "下一场不再湿,防火还在")
	run.erase("mark")
	Rw.camp(run, "mend")
	ok(str(run.party[0].plated) == "plate" and not run.has("mark"), "已经涂过的甲不再涂,也不再湿")
	var none := Run.new_run("hero", "normal", 12)
	none.relics = ["tar_pot"]
	for u in none.party:
		u.equip = []
		u.broken = {}
	Rw.camp(none, "rest")
	ok(str(none.party[0].get("plated", "")) == "" and not none.has("mark"), "没有甲就不涂,也不湿")

func t_blood_bag() -> void:
	var run := Run.new_run("hero", "normal", 13)
	ok(run.party.size() >= 2, "开局有队友,好验死人")
	run.relics = ["blood_bag"]
	var hero: Dictionary = run.party[0]
	var mate: Dictionary = run.party[1]
	var origin: int = int(hero.base_hp)
	var mx: int = int(hero.max_hp)
	hero.hp = 8
	hero.poison = true
	var mate_base: int = int(mate.base_hp)
	var mate_max: int = int(mate.max_hp)
	mate.hp = 0
	var cid := _camp_id(run)
	Rw.enter(run, cid)
	ok(run.phase == "camp" and not hero.get("poison", false), "进营地,毒消")
	ok(hero.hp == 10 and hero.max_hp == mx - 1 and hero.base_hp == origin - 1, "受伤的人回2点,上限和基地血量-1")
	ok(mate.hp == 0 and mate.base_hp == mate_base and mate.max_hp == mate_max, "倒地的人不抽税也不回血")
	var camp_text := str(Sc.camp(run))
	ok(camp_text.contains("血税袋") and camp_text.contains("永久上限-1"), "营地写明已经抽了上限")
	hero.max_hp -= 3
	hero.wounds = {"arm": 1}
	Rw.camp(run, "mend")
	ok(hero.wounds.is_empty() and hero.max_hp == hero.base_hp and hero.base_hp == origin - 1, "疗伤补不回被抽掉的那一点")
	var full := Run.new_run("hero", "normal", 14)
	full.relics = ["blood_bag"]
	var fh: Dictionary = full.party[0]
	var fmx: int = int(fh.max_hp)
	ok(fh.hp == fmx, "满血进营地")
	Rw.enter(full, _camp_id(full))
	ok(fh.max_hp == fmx - 1 and fh.base_hp == fmx - 1 and fh.hp == fh.max_hp, "满血没有缺口可回,仍然永久少一点")
	var b1: int = int(fh.base_hp)
	Rw.enter(full, _camp_id(full))
	ok(fh.base_hp == b1 - 1 and fh.max_hp == b1 - 1, "再进一次营地再少一点")
	var clean := Run.new_run("hero", "normal", 15)
	var ch: Dictionary = clean.party[0]
	var cb: int = int(ch.base_hp)
	ch.hp = 8
	Rw.enter(clean, _camp_id(clean))
	ok(ch.hp == 8 and ch.base_hp == cb, "没袋子:进营地不回血也不扣上限")
