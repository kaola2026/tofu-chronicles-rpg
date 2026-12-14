## relic-cost-edge:遗物双刃代价数值 + 沙盒带入。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Mods = preload("res://core/mods.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const RB = preload("res://core/run_battle.gd")
const Rng = preload("res://core/rng.gd")
const Pace = preload("res://core/pace.gd")
const Sc = preload("res://view/screens.gd")
const D = preload("res://view/desc.gd")
const BoardView = preload("res://view/board_view.gd")

const NAMES := ["t_anvil_full_tax", "t_blood_hurt_heal", "t_volt_shared", "t_greedy_purse", "t_mend_ring", "t_relic_sandbox"]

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

func _mods(ids: Array, key: String = "hooks") -> Dictionary:
	return Mods.merge(db, ids, key) if not ids.is_empty() else {}

func _taken(relic: bool, full: bool) -> int:
	var s: Dictionary = t.arena([["hero", Vector2i(1, 3)], ["thug", Vector2i(4, 3)]])
	s.team_mods = {"player": _mods(["anvil"] if relic else []), "enemy": {}}
	var h = U(s, "hero")
	h.hp = h.max_hp if full else h.max_hp - 1
	var hp0: int = h.hp
	var ev := []
	C.hit(s, db, ev, h, 8, "torso")
	if relic and full:
		ok(ev.any(func(e): return e.t == "text" and str(e.s) == "满血承伤!"), "满血承伤有飘字")
	if relic and not full:
		ok(not ev.any(func(e): return e.t == "text" and str(e.s) == "满血承伤!"), "不满血不承伤加价")
	return hp0 - int(h.hp)

func _dealt(relic: bool, full: bool) -> int:
	var s: Dictionary = t.arena([["hero", Vector2i(2, 3)], ["thug", Vector2i(3, 3)]])
	s.team_mods = {"player": _mods(["anvil"] if relic else []), "enemy": {}}
	var h = U(s, "hero")
	var th = U(s, "thug")
	th.equip = ["robe"]
	h.hp = h.max_hp if full else h.max_hp - 3
	var hp0: int = th.hp
	var res: Dictionary = Rules.apply(s, {"type": "skill", "id": "hero", "skill": "strike", "target": th.pos})
	ok(res.ok, "铁砧重击打出")
	return hp0 - int(th.hp)

func t_anvil_full_tax() -> void:
	ok(int(db.relics.anvil.hooks.power_if_full_hp) == 2 and int(db.relics.anvil.hooks.taken_if_full) == 1, "铁砧:满血威力+2,承伤+1")
	ok(str(db.relics.anvil.cost) == "满血承伤+1", "铁砧短代价")
	var base := _taken(false, true)
	ok(_taken(true, true) == base + 1, "满血承伤比不带铁砧多 1(%d→%d)" % [base, base + 1])
	ok(_taken(true, false) == _taken(false, false), "不满血承伤不加")
	var plain := _dealt(false, true)
	ok(_dealt(true, true) == plain + 2, "满血威力仍 +2(%d→%d)" % [plain, plain + 2])
	ok(_dealt(true, false) == _dealt(false, false), "不满血没有铁砧威力")

## mercy=false 时拿掉治疗师招牌慈手(+1)。血契验收要的是治愈术本身的 5 点,
## 这样残血 ×0.5 才是 2.5 向下取整成 2,和四舍五入分开。圣袍另用 equip=[] 拿掉。
func _heal_to(hp: int, relic: bool, mercy: bool = false) -> Dictionary:
	var old := str(db.skill_trees.ally_healer.get("passive", ""))
	if not mercy:
		db.skill_trees.ally_healer.passive = ""
	var s: Dictionary = t.arena([["hero", Vector2i(2, 3)], ["ally_healer", Vector2i(3, 3)]])
	s.team_mods = {"player": _mods(["blood_pact"] if relic else []), "enemy": {}}
	var h = U(s, "hero")
	var healer = U(s, "ally_healer")
	healer.equip = []
	h.hp = hp
	var res: Dictionary = Rules.apply(s, {"type": "skill", "id": "ally_healer", "skill": "heal", "target": h.pos})
	db.skill_trees.ally_healer.passive = old
	ok(res.ok, "治愈打出")
	return {"hp": int(h.hp), "ev": res.ev}

func t_blood_hurt_heal() -> void:
	ok(is_equal_approx(float(db.relics.blood_pact.hooks.hurt_heal_mult), 0.5), "血契治疗×0.5")
	ok(int(db.relics.blood_pact.hooks.power_if_hurt_melee) == 2, "血契残血近战仍 +2")
	var hurt: Dictionary = _heal_to(12, true)
	var raw: Dictionary = _heal_to(12, false)
	ok(int(raw.hp) - 12 == 5, "无血契残血治疗 5")
	ok(int(hurt.hp) - 12 == 2, "血契残血治疗向下取整为 2")
	ok(hurt.ev.any(func(e): return e.t == "text" and str(e.s) == "残血减疗"), "残血减疗飘字")
	var fine: Dictionary = _heal_to(16, true)
	ok(int(fine.hp) - 16 == 5, "半血以上血契不减疗")
	var mercy_raw: Dictionary = _heal_to(12, false, true)
	var mercy_hurt: Dictionary = _heal_to(12, true, true)
	ok(int(mercy_raw.hp) - 12 == 6, "慈手 +1 算进治疗基数")
	ok(int(mercy_hurt.hp) - 12 == 3, "基数含慈手后再减半为 3")
	var run := Run.new_run("hero", "normal", 9)
	run.relics = ["blood_pact"]
	var u: Dictionary = run.party[0]
	u.hp = 12
	run.gold = 100
	var stock := Rw.shop_stock(run, "bh")
	run.pending = {"type": "shop", "stock": stock}
	var i := -1
	for k in stock.size():
		if stock[k].kind == "heal":
			i = k
	var expect := floori(float(ceili(float(u.max_hp) * float(db.run.shop.heal_ratio))) * 0.5)
	var hp0: int = u.hp
	ok(i >= 0 and Rw.buy(run, i) and int(u.hp) - hp0 == expect, "商店治疗残血也减半(+%d)" % expect)
	ok(str(Sc.shop(run)).contains("残血减半") and str(Sc.shop(run)).contains("血契"), "商店写出血契代价")

func _strike(attacker: String, helm_on: String, player_relics: Array, foe: bool) -> int:
	var s: Dictionary = t.arena([["hero", Vector2i(2, 3)], ["thug", Vector2i(3, 3)]])
	s.team_mods = {"player": _mods(player_relics), "enemy": _mods(player_relics if foe else [], "foe_hooks")}
	if helm_on != "":
		U(s, helm_on).equip.append("helm")
	var tgt = U(s, "thug" if attacker == "hero" else "hero")
	var hp0: int = tgt.hp
	var res: Dictionary = Rules.apply(s, {"type": "skill", "id": attacker, "skill": "strike", "target": tgt.pos})
	ok(res.ok, attacker + " 重击打出")
	return hp0 - int(tgt.hp)

func t_volt_shared() -> void:
	ok(int(db.relics.volt_core.hooks.power_vs_conductive) == 2, "伏特核我方 +2")
	ok(int(db.relics.volt_core.foe_hooks.power_vs_conductive) == 2, "伏特核敌方同样 +2")
	var bare := _strike("hero", "thug", [], false)
	var buff := _strike("hero", "thug", ["volt_core"], false)
	ok(buff == bare + 2, "我方打导电目标 +2(%d→%d)" % [bare, bare + 2])
	var eat := _strike("thug", "hero", [], false)
	var shared := _strike("thug", "hero", ["volt_core"], true)
	ok(shared == eat + 2, "敌方打我方导电装备也 +2(%d→%d)" % [eat, eat + 2])
	var plain := _strike("thug", "", [], false)
	var still := _strike("thug", "", ["volt_core"], true)
	ok(still == plain, "不导电时敌方不加伤")
	var run := Run.new_run("hero", "normal", 6)
	run.relics = ["volt_core"]
	var b: Dictionary = Rw.enter(run, Run.available(run)[0])
	ok(int(b.team_mods.player.get("power_vs_conductive", 0)) == 2 and int(b.team_mods.enemy.get("power_vs_conductive", 0)) == 2, "开战敌我都写入导电威力")

func _battle_gold(seed: int, relics: Array) -> int:
	var run := Run.new_run("hero", "normal", seed)
	run.relics = relics.duplicate()
	var id: int = int(Run.available(run)[0])
	var b: Dictionary = Rw.enter(run, id)
	b.over = "win"
	return int(RB.finish(run, b).gold)

func _chest_gold(seed: int, relics: Array) -> int:
	var run := Run.new_run("hero", "normal", seed)
	run.relics = relics.duplicate()
	var id: int = int(Run.available(run)[0])
	run.map.nodes[id].type = "chest"
	var before: int = int(run.gold)
	Rw.enter(run, id)
	return int(run.gold) - before

func t_greedy_purse() -> void:
	ok(is_equal_approx(float(db.relics.greedy_purse.hooks.gold_gain_mult), 1.5), "贪金袋金币×1.5")
	ok(is_equal_approx(float(db.relics.greedy_purse.hooks.shop_price_mult), 1.5), "贪金袋店价×1.5")
	ok(Pace.relic_ok(Run.new_run("hero", "normal", 2), "greedy_purse"), "贪金袋进第1层简单池")
	var seed := 11
	var peek := Run.new_run("hero", "normal", seed)
	var id: int = int(Run.available(peek)[0])
	ok(peek.map.nodes[id].type == "battle", "测金币用的首行是战斗")
	var g: Array = db.run.gold.battle
	var roll: int = Rng.make(seed, "gold%d_%d" % [peek.floor, id]).randi_range(int(g[0]), int(g[1]))
	var mult := Run.gold_mult(peek)
	ok(_battle_gold(seed, []) == roundi(float(roll) * mult), "无袋战斗金币按层倍率")
	ok(_battle_gold(seed, ["greedy_purse"]) == roundi(float(roll) * mult * 1.5), "贪金袋战斗金币×1.5")
	var cg: Array = db.run.gold.chest
	var tag := "%d_%d" % [peek.floor, id]
	var croll: int = Rng.make(seed, "chest" + tag).randi_range(int(cg[0]), int(cg[1]))
	ok(_chest_gold(seed, []) == roundi(float(croll) * mult), "无袋宝箱金币")
	ok(_chest_gold(seed, ["greedy_purse"]) == roundi(float(croll) * mult * 1.5), "贪金袋宝箱金币×1.5")
	var run := Run.new_run("hero", "normal", 8)
	run.relics = ["greedy_purse"]
	var stock := Rw.shop_stock(run, "gp")
	run.pending = {"type": "shop", "stock": stock}
	var heal_price := -1
	var equip_price := -1
	for it in stock:
		if it.kind == "heal":
			heal_price = int(it.price)
		if it.kind == "equip" and equip_price < 0:
			equip_price = int(it.price)
	ok(heal_price == roundi(float(db.run.shop.price.heal) * 1.5), "治疗标价×1.5 → %d" % heal_price)
	ok(equip_price == roundi(float(db.run.shop.price.equip) * 1.5), "装备标价×1.5 → %d" % equip_price)
	ok(str(Sc.shop(run)).contains("贪金袋") and str(Sc.shop(run)).contains("店价×1.5"), "商店抬头写店价代价")

func t_mend_ring() -> void:
	ok(int(db.relics.mend_ring.hooks.repair_bonus) == 1, "勤修戒多修 1 件")
	ok(is_equal_approx(float(db.relics.mend_ring.hooks.camp_heal_mult), 0.5), "勤修戒休息×0.5")
	ok(Pace.relic_ok(Run.new_run("hero", "normal", 2), "mend_ring"), "勤修戒进第1层简单池")
	var run := Run.new_run("hero", "normal", 7)
	var u: Dictionary = run.party[0]
	u.hp = 13
	ok(Rw.camp_heal_gain(run, u) == mini(ceili(float(u.max_hp) * 0.5), u.max_hp - u.hp), "无戒休息按 50%")
	run.relics = ["mend_ring"]
	var halved := Rw.camp_heal_gain(run, u)
	ok(halved == ceili(float(u.max_hp) * 0.25), "不满血但不残血:休息减半为 %d" % halved)
	var camp: Array = Sc.camp(run)
	ok(str(camp[2][0].text).contains("%s+%d" % [u.name, halved]), "休息按钮写减半后的数字")
	ok(str(camp[1]).contains("勤修戒") and str(camp[1]).contains("休息回血减半"), "营地写勤修代价")
	u.hp = 12
	run.relics = ["mend_ring", "blood_pact"]
	ok(Rw.camp_heal_gain(run, u) == floori(float(ceili(float(u.max_hp) * 0.25)) * 0.5), "残血再吃血契,休息再减半")
	var run2 := Run.new_run("hero", "normal", 7)
	var u2: Dictionary = run2.party[0]
	u2.equip = ["leather", "helm", "plate"]
	u2.broken = {"leather": true, "helm": true, "plate": true}
	run2.relics = ["mend_ring"]
	run2.pending = {"type": "camp"}
	run2.phase = "camp"
	var shown: Array = Sc.camp(run2)
	ok(str(shown[2][2].text).contains("修好3/3"), "修理按钮写 3 件")
	var res: Dictionary = Rw.camp(run2, "repair")
	ok(u2.broken.is_empty() and res.fixed[u2.id].size() == 3, "勤修戒三件都修好")
	ok(res.fixed[u2.id].all(func(e): return u2.dented.has(e)), "修好的仍有凹痕")

func t_relic_sandbox() -> void:
	ok(str(db.config.version) == "dent-tell", "版本是 dent-tell")
	ok(BoardView.FLOAT_W >= 160, "承伤飘字够宽")
	var kit: Array = db.run.debug.relic_sandbox_kit
	ok(kit == ["anvil", "blood_pact", "volt_core", "greedy_purse", "mend_ring"], "沙盒套就是这五件")
	var run := Run.new_run("hero", "normal", 4)
	var got: Array = Run.apply_relic_kit(run, "relic_sandbox_kit")
	ok(got == kit and run.relics == kit, "一键带入且顺序一致")
	ok(Run.apply_relic_kit(run, "relic_sandbox_kit").is_empty() and run.relics.size() == kit.size(), "再带一次不重复")
	var st := Sc.status(run)
	for id in kit:
		ok(st.contains(db.relics[id].name) and st.contains(str(db.relics[id].cost)), "抬头有 %s 的代价" % db.relics[id].name)
	ok(st.contains("\n代价 "), "抬头有代价行")
	var start: Array = Sc.start("hero", "normal")
	ok(start[2].any(func(o): return str(o.get("key", "")) == "relic_sandbox"), "开局有遗物沙盒按钮")
	ok(str(start[1]).contains(str(db.run.debug.relic_sandbox_hint)), "开局有一句代价提示")
	ok(str(start[1]).contains("dent-tell"), "开局写出版本")
	ok(D.hooks_text("anvil").begins_with("代价 满血承伤+1"), "背包先写铁砧代价")
	ok(D.hooks_text("volt_core").contains("敌方同样"), "背包写明敌我也导电")
	ok(D.hooks_text("greedy_purse").contains("商店标价×1.5") and D.hooks_text("mend_ring").contains("营地手工修理+1件"), "两件经济遗物钩子可读")
