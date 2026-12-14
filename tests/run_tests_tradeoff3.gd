## event-tradeoff-3:斥候买路 / 熔渣池 / 弃刃祭坛 / 湿雾岔路。每个选项都有代价,旧界面写明得失。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Ev = preload("res://core/events.gd")
const RB = preload("res://core/run_battle.gd")
const Sc = preload("res://view/screens.gd")
const Spawn = preload("res://core/spawn.gd")
const Aim = preload("res://core/aim.gd")

const NAMES := ["t_version_and_copy", "t_faults", "t_scout", "t_scout_dent", "t_slag", "t_slag_fire", "t_blade_smash", "t_blade_nick", "t_blade_empty", "t_fog", "t_fog_slow"]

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

func fresh() -> Dictionary:
	var r := Run.new_run("hero", "normal", 4)
	r.gold = 30
	return r

func open(run: Dictionary, id: String) -> Array:
	var plan := Ev.plan(run, id)
	run.pending = {"type": "event", "id": id, "plan": plan}
	run.phase = "event"
	return plan

func idx(plan: Array, text: String) -> int:
	for i in plan.size():
		if str(plan[i].text) == text:
			return i
	return -1

func line(run: Dictionary, i: int) -> String:
	return str(Sc.event(run)[2][i].text)

func battle(run: Dictionary) -> Dictionary:
	return RB.build(run, {"id": 80, "type": "battle"})

func floor_all(s: Dictionary) -> void:
	for y in int(s.h):
		for x in int(s.w):
			var tile: Dictionary = Board.tile(s, Vector2i(x, y))
			tile.type = "floor"
			tile.st = {}

func park(s: Dictionary) -> void:
	var i := 0
	for u in s.units:
		u.pos = Vector2i(i % int(s.w), 0)
		u.acted = false
		u.hp = maxi(int(u.hp), 8)
		i += 1

func foe(s: Dictionary):
	for u in s.units:
		if u.team == "enemy" and u.hp > 0:
			return u
	return null

func strip_weapons(run: Dictionary) -> void:
	for u in run.party:
		var keep := []
		for e in u.equip:
			if str(db.equipment[e].get("slot", "")) != "weapon":
				keep.append(e)
		u.equip = keep

func elite_map(run: Dictionary) -> void:
	run.map.nodes = [
		{"id": 0, "row": 0, "col": 0, "type": "battle", "next": [1]},
		{"id": 1, "row": 1, "col": 0, "type": "event", "next": [2]},
		{"id": 2, "row": 2, "col": 0, "type": "elite", "next": [3]},
		{"id": 3, "row": 3, "col": 0, "type": "boss", "next": []},
	]
	run.at = 1
	run.visited = [1]
	run.floor = 1
	run.seen_elite = false

func boss_map(run: Dictionary) -> void:
	run.map.nodes = [
		{"id": 0, "row": 0, "col": 0, "type": "event", "next": [1]},
		{"id": 1, "row": 1, "col": 0, "type": "boss", "next": []},
	]
	run.at = 0
	run.visited = [0]
	run.floor = 1
	run.seen_elite = false

func t_version_and_copy() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	for id in ["scout_bribe", "slag_pool", "blade_altar", "fog_fork", "gust_post", "rust_altar"]:
		ok(db.events.has(id), "事件表有 " + id)
	ok(db.events.scout_bribe.name == "斥候买路" and db.events.slag_pool.name == "熔渣池", "斥候和熔渣")
	ok(db.events.blade_altar.name == "弃刃祭坛" and db.events.fog_fork.name == "湿雾岔路", "祭坛和湿雾")
	var run := fresh()
	elite_map(run)
	for id in ["scout_bribe", "slag_pool", "blade_altar", "fog_fork"]:
		var plan := open(run, id)
		var view: Array = Sc.event(run)
		ok(view[0] == db.events[id].name, "旧界面标题 " + id)
		for i in plan.size():
			var shown := line(run, i)
			ok(plan[i].ops.size() > 0, "%s 选项有代价" % id)
			ok(not shown.contains("什么也不发生"), "%s 写明得失:%s" % [id, shown])
	var buy: Array = open(run, "scout_bribe")
	ok(line(run, idx(buy, "买通")).contains("本层商店×1.5") and not line(run, idx(buy, "买通")).contains("头裸"), "买通写加价,按钮不泄露弱点")

func t_faults() -> void:
	ok(Ev.fault_of(db, {"race": "treant", "equip": ["bark"], "broken": {}}) == "怕火", "树精怕火")
	ok(Ev.fault_of(db, {"race": "human", "equip": ["plate"], "broken": {}}) == "甲缝", "板甲是甲缝")
	ok(Ev.fault_of(db, {"race": "human", "equip": ["plate"], "broken": {"plate": true}}) == "头裸", "甲碎了改看头")
	ok(Ev.fault_of(db, {"race": "slime", "equip": [], "broken": {}}) == "导电", "史莱姆导电")

func t_scout() -> void:
	var run := fresh()
	elite_map(run)
	var base := Rw.scaled_price(run, 8)
	var plan := open(run, "scout_bribe")
	var i := idx(plan, "买通")
	ok(plan[i].scout.kind == "精英" and plan[i].scout.fault == "头裸" and plan[i].scout.name == "无赖", "下一精英是头裸的无赖")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(str(D_result(run, res)).contains("下一精英弱点:头裸(无赖)"), "结果页写出弱点")
	ok(str(D_result(run, res)).contains("本层商店×1.5"), "结果页写出店价")
	ok(Rw.scaled_price(run, 8) == roundi(float(base) * 1.5), "本层商店加价 %d" % Rw.scaled_price(run, 8))
	battle(run)
	ok(Rw.scaled_price(run, 8) == roundi(float(base) * 1.5), "打一仗还是这一层,店价还在")
	var bare := fresh()
	boss_map(bare)
	var pb := open(bare, "scout_bribe")
	ok(pb[idx(pb, "买通")].scout.kind == "首领" and line(bare, idx(pb, "买通")).contains("首领"), "没有精英就看首领")
	var rb: Dictionary = Rw.choose_event(bare, idx(pb, "买通"))
	ok(str(D_result(bare, rb)).contains("下一首领弱点:") and str(D_result(bare, rb)).contains("无赖头目"), "首领写在结果里")
	Run.next_floor(run)
	ok(not run.has("shop_tax") and Rw.scaled_price(run, 8) == base, "下一层店价恢复")

func t_scout_dent() -> void:
	var run := fresh()
	elite_map(run)
	for u in run.party:
		u.equip = []
		u.broken = {}
		u.dented = {}
	run.party[0].equip = ["plate"]
	var plan := open(run, "scout_bribe")
	var i := idx(plan, "打发")
	ok(plan[i].dent.equip == "plate" and line(run, i).contains("板甲"), "打发写明凹哪件甲")
	Rw.choose_event(run, i)
	ok(run.party[0].dented.has("plate") and not run.party[0].broken.has("plate"), "甲凹了还能挡")
	ok(not run.has("shop_tax"), "打发不加价")
	var s := battle(run)
	var hero = Rules.unit(s, "hero")
	ok(C.armor(db, hero, "torso") > 0, "凹甲仍然护身")

func t_slag() -> void:
	var run := fresh()
	for u in run.party:
		u.equip = []
		u.broken = {}
		u.dented = {}
	run.party[0].equip = ["leather"]
	var plan := open(run, "slag_pool")
	var i := idx(plan, "镀缝")
	ok(plan[i].plate.equip == "leather" and line(run, i).contains("火抗") and line(run, i).contains("自燃"), "镀缝写明火抗和自燃")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].plated == "leather" and bool(run.boon.kindle), "镀上皮甲,记下自燃")
	ok(str(D_result(run, res)).contains("火抗") and str(D_result(run, res)).contains("自燃"), "结果页写火抗和自燃")
	var s := battle(run)
	ok(s.get("kindle", false) and not run.has("boon"), "进场会自燃,许诺用掉")
	floor_all(s)
	park(s)
	var hero = Rules.unit(s, "hero")
	hero.pos = Vector2i(2, 3)
	Board.tile(s, Vector2i(3, 3)).type = "grass"
	var ev: Array = []
	ok(C.kindle_tick(s, db, ev, hero) and C.has(s, hero, "burning"), "挨着草会自燃")
	ok(ev.any(func(e): return e.t == "text" and str(e.s) == "熔渣自燃"), "飘熔渣自燃")
	hero.st = {}
	floor_all(s)
	hero.pos = Vector2i(2, 3)
	Board.tile(s, hero.pos).type = "grass"
	ok(not C.kindle_tick(s, db, ev, hero), "只站在草上、旁边不是易燃物,不自燃")
	Board.tile(s, Vector2i(3, 3)).type = "wood"
	C.set_status(s, db, [], hero, "wet")
	ok(not C.kindle_tick(s, db, ev, hero), "湿身挨着木头不自燃")
	hero.st = {}
	var enemy = foe(s)
	enemy.pos = Vector2i(4, 3)
	Board.tile(s, Vector2i(4, 4)).type = "grass"
	ok(not C.kindle_tick(s, db, ev, enemy), "敌人不吃熔渣")
	hero.st = {}
	hero.pos = Vector2i(2, 3)
	Board.tile(s, hero.pos).type = "floor"
	Board.tile(s, Vector2i(3, 3)).type = "grass"
	var ended: Array = Rules.end_round(s)
	ok(ended.any(func(e): return e.t == "text" and str(e.s) == "熔渣自燃"), "回合结束挨着草也会自燃")
	hero.st = {}
	hero.hp = hero.max_hp
	floor_all(s)
	var plain := battle(fresh())
	floor_all(plain)
	park(plain)
	var h2 = Rules.unit(plain, "hero")
	h2.equip = ["leather"]
	h2.broken = {}
	h2.plated = ""
	hero.st = {}
	hero.hp = hero.max_hp
	h2.hp = h2.max_hp
	var ev1: Array = []
	var ev2: Array = []
	C.element_unit(s, db, ev1, hero, "fire", 8)
	C.element_unit(plain, db, ev2, h2, "fire", 8)
	var dp: int = int(hero.max_hp) - int(hero.hp)
	var du: int = int(h2.max_hp) - int(h2.hp)
	ok(ev1.any(func(e): return e.t == "text" and str(e.s) == "抗火") and dp * 3 < du, "镀层抗火,伤更低 %d<%d" % [dp, du])
	var s2 := battle(run)
	ok(not s2.get("kindle", false), "下一场不再自燃")
	var h3 = Rules.unit(s2, "hero")
	ok(str(h3.plated) == "leather" and "resist_fire" in C.tags(s2, db, h3), "火抗还在甲上")
	h3.broken.leather = true
	ok(not "resist_fire" in C.tags(s2, db, h3), "甲破了火抗也没了")

func t_slag_fire() -> void:
	var run := fresh()
	for u in run.party:
		u.equip = []
		u.broken = {}
	var plan := open(run, "slag_pool")
	ok(plan[idx(plan, "镀缝")].off, "没有甲不能镀")
	var i := idx(plan, "冲开")
	ok(not plan[i].off and line(run, i).contains("火焰地板"), "冲开仍可走,写下火焰")
	Rw.choose_event(run, i)
	var s := battle(run)
	var nfire := 0
	for y in range(2, int(s.h) - 2):
		for x in int(s.w):
			if s.tiles[y][x].st.has("fire"):
				nfire += 1
	ok(nfire == 3, "前方三格火焰地板 %d" % nfire)

func t_blade_smash() -> void:
	var run := fresh()
	strip_weapons(run)
	run.party[0].equip.append("rapier")
	var before := C.stat(db, run.party[0], "skill")
	var plan := open(run, "blade_altar")
	var i := idx(plan, "砸刃")
	ok(plan[i].smashed.equip == "rapier" and line(run, i).contains("细剑") and line(run, i).contains("破绽窗口"), "砸刃写明武器和窗口")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].broken.has("rapier") and C.stat(db, run.party[0], "skill") == before - 1, "细剑砸了,技巧回去")
	ok(is_equal_approx(float(run.boon.exec), 0.5), "记下 0.5 秒")
	ok(str(D_result(run, res)).contains("破绽窗口"), "结果页写窗口")
	run.seen_elite = true
	var s := battle(run)
	ok(is_equal_approx(float(s.exec_extra), 0.5) and not run.has("boon"), "进场拿到加时")
	var hero = Rules.unit(s, "hero")
	var bare := Aim.params_for(db, hero, db.skills.strike, {})
	var long := Aim.params_for(db, hero, db.skills.strike, s)
	ok(is_equal_approx(float(long.time), float(bare.time) + 0.5), "玩家破绽窗口 +0.5")
	var enemy = foe(s)
	enemy.equip = ["leather"]
	enemy.broken = {}
	enemy.st = {}
	C.set_status(s, db, [], enemy, "exposed")
	ok(Aim.should_aim(s, db, hero, db.skills.strike, enemy), "破绽才会进这扇窗口")
	var foe_t := Aim.params_for(db, enemy, db.skills.strike, s)
	var foe_0 := Aim.params_for(db, enemy, db.skills.strike, {})
	ok(is_equal_approx(float(foe_t.time), float(foe_0.time)), "敌人窗口不加")
	var s2 := battle(run)
	ok(float(s2.get("exec_extra", 0.0)) == 0.0, "下一场窗口恢复")

func t_blade_nick() -> void:
	var run := fresh()
	strip_weapons(run)
	run.party[0].equip.append("rapier")
	run.party[0].broken = {}
	var plan := open(run, "blade_altar")
	var i := idx(plan, "留刃")
	ok(plan[i].nicked.equip == "rapier" and line(run, i).contains("耐久1"), "留刃写明耐久")
	Rw.choose_event(run, i)
	ok(int(run.party[0].wear.rapier) == 1 and not run.party[0].broken.has("rapier"), "还在手上,耐久 1")
	run.seen_elite = true
	var s := battle(run)
	floor_all(s)
	park(s)
	var hero = Rules.unit(s, "hero")
	var enemy = foe(s)
	hero.pos = Vector2i(2, 3)
	enemy.pos = Vector2i(3, 3)
	hero.acted = false
	hero.hp = hero.max_hp
	enemy.hp = 40
	var with_blade := C.stat(db, hero, "skill")
	var hit: Dictionary = Rules.apply(s, {"type": "skill", "id": "hero", "skill": "strike", "target": enemy.pos})
	ok(hit.ok and hero.broken.has("rapier"), "砍完刃崩")
	ok(hit.ev.any(func(e): return e.t == "text" and str(e.s) == "刃崩"), "飘刃崩")
	ok(C.stat(db, hero, "skill") == with_blade - 1, "断刃不再加技巧")
	hero.acted = false
	enemy.hp = 40
	var again: Dictionary = Rules.apply(s, {"type": "skill", "id": "hero", "skill": "strike", "target": enemy.pos})
	ok(again.ok and not again.ev.any(func(e): return e.t == "text" and str(e.s) == "刃崩"), "已经断了,不再崩一次")

func t_blade_empty() -> void:
	var run := fresh()
	strip_weapons(run)
	for u in run.party:
		u.hp = maxi(int(u.hp), 1)
	var plan := open(run, "blade_altar")
	ok(plan[idx(plan, "砸刃")].off, "没有武器不能砸")
	var i := idx(plan, "留刃")
	ok(not plan[i].off and plan[i].nick_bare and line(run, i).contains("没有武器") and line(run, i).contains("破绽"), "没武器改成破绽")
	Rw.choose_event(run, i)
	run.seen_elite = true
	var s := battle(run)
	var hero = Rules.unit(s, "hero")
	ok(C.has(s, hero, "exposed") and float(s.get("exec_extra", 0)) == 0.0, "领队开局破绽,没有加时")

func t_fog() -> void:
	var run := fresh()
	for u in run.party:
		u.hp = maxi(int(u.hp), 8)
	var plan := open(run, "fog_fork")
	var i := idx(plan, "钻雾")
	ok(line(run, i).contains("全队下场湿身") and line(run, i).contains("下场敌人也湿"), "钻雾写明两边都湿")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(str(D_result(run, res)).contains("下场敌人也湿"), "结果页写敌方湿")
	run.seen_elite = true
	var s := battle(run)
	ok(not run.has("boon"), "湿雾许诺用掉")
	ok(s.units.filter(func(u): return u.team == "player").all(func(u): return C.has(s, u, "wet")), "我方开场全湿")
	ok(s.units.filter(func(u): return u.team == "enemy").all(func(u): return C.has(s, u, "wet")), "敌人开场也湿")
	var hero = Rules.unit(s, "hero")
	var enemy = foe(s)
	hero.hp = hero.max_hp
	enemy.hp = enemy.max_hp
	var ev: Array = []
	C.element_unit(s, db, ev, enemy, "lightning", 4)
	ok(C.has(s, enemy, "exposed"), "湿敌人挨雷破绽")
	var ev2: Array = []
	C.element_unit(s, db, ev2, hero, "lightning", 4)
	ok(C.has(s, hero, "exposed"), "自己湿着挨雷也会破绽")
	var s2 := battle(run)
	ok(not s2.units.any(func(u): return C.has(s2, u, "wet")), "下一场双方都不湿")

func t_fog_slow() -> void:
	var run := fresh()
	for u in run.party:
		u.equip = ["plate", "iron", "helm"]
		u.broken = {}
		u.hp = maxi(int(u.hp), 8)
	run.party[0].equip = []
	var plan := open(run, "fog_fork")
	var i := idx(plan, "绕开")
	ok(plan[i].slow == run.party[0].id and line(run, i).contains("金币-14") and line(run, i).contains("失速"), "绕开罚最轻的人")
	var before := C.stat(db, run.party[0], "move")
	var g0: int = run.gold
	Rw.choose_event(run, i)
	ok(run.gold == g0 - 14 and run.party[0].slow == true, "付 14 金并失速")
	ok(C.stat(db, run.party[0], "move") == before - 1, "移动 -1")
	for u in run.party:
		if u.id != run.party[0].id:
			ok(not u.get("slow", false), "重的人不失速")
	run.seen_elite = true
	var s := battle(run)
	var hero = Rules.unit(s, "hero")
	ok(hero.slow == true and C.stat(db, hero, "move") == before - 1, "失速带进战斗")
	var poor := fresh()
	poor.gold = 0
	var pp := open(poor, "fog_fork")
	ok(pp[idx(pp, "绕开")].off and not pp[idx(pp, "钻雾")].off, "钱不够不能绕,钻雾仍可走")

func D_result(run: Dictionary, res: Dictionary) -> String:
	return str(load("res://view/desc.gd").result(run, res))
