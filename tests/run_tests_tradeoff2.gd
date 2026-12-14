## event-tradeoff-2:四个取舍文字事件。每个选项都有代价,旧界面写明得失,下场战斗走原结算。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Ev = preload("res://core/events.gd")
const RB = preload("res://core/run_battle.gd")
const Body = preload("res://core/body.gd")
const D = preload("res://view/desc.gd")
const Sc = preload("res://view/screens.gd")
const Spawn = preload("res://core/spawn.gd")
const Bias = preload("res://core/relic_bias.gd")

const NAMES := ["t_version_and_copy", "t_gust_wind", "t_gust_light", "t_mason_walls", "t_mason_break", "t_beggar", "t_stump", "t_wood"]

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

func dmg_on(res: Dictionary, id: String) -> Dictionary:
	for e in res.ev:
		if str(e.get("t", "")) == "dmg" and str(e.get("id", "")) == id:
			return e
	return {}

func foe(s: Dictionary):
	for u in s.units:
		if u.team == "enemy" and u.hp > 0:
			return u
	return null

func t_version_and_copy() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	for id in ["altar", "merchant", "spring", "junk", "knight", "gust_post", "mason_bet", "beggar_scrap", "thunder_stump"]:
		ok(db.events.has(id), "事件表有 " + id)
	ok(db.events.gust_post.name == "风口驿站" and db.events.mason_bet.name == "石匠赌约", "驿站和石匠")
	ok(db.events.beggar_scrap.name == "拾甲乞丐" and db.events.thunder_stump.name == "雷树残骸", "乞丐和雷树")
	var run := fresh()
	for id in ["gust_post", "mason_bet", "beggar_scrap", "thunder_stump"]:
		var plan := open(run, id)
		var view: Array = Sc.event(run)
		ok(view[0] == db.events[id].name, "旧界面标题 " + id)
		for i in plan.size():
			var shown := line(run, i)
			ok(plan[i].ops.size() > 0, "%s 选项有代价" % id)
			ok(not shown.contains("什么也不发生"), "%s 写明得失:%s" % [id, shown])
	run.gold = 0
	var poor := open(run, "gust_post")
	ok(poor[idx(poor, "付金买风")].off and not poor[idx(poor, "白住")].off, "金币不够不能买风,白住仍可选")

func t_gust_wind() -> void:
	var run := fresh()
	var plan := open(run, "gust_post")
	var i := idx(plan, "付金买风")
	ok(line(run, i).contains("金币-16") and line(run, i).contains("下场风推2次"), "买风写明金币和次数")
	var g0: int = run.gold
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.gold == g0 - 16 and int(run.boon.wind) == 2, "付16金,记下2次风推")
	ok(str(D.result(run, res)).contains("下场风推2次"), "结果页写风推")
	var s := battle(run)
	ok(int(s.wind_left) == 2 and not run.has("boon"), "进场拿到次数,许诺用掉")
	floor_all(s)
	park(s)
	var hero = Rules.unit(s, "hero")
	var enemy = foe(s)
	ok(enemy != null, "场上有敌人")
	enemy.equip = []
	enemy.broken = {}
	enemy.mass_mod = 500
	enemy.hp = 40
	enemy.max_hp = 40
	hero.pos = Vector2i(2, 3)
	hero.acted = false
	enemy.pos = Vector2i(3, 3)
	var r1: Dictionary = Rules.apply(s, {"type": "skill", "id": "hero", "skill": "strike", "target": enemy.pos})
	ok(r1.ok and enemy.pos == Vector2i(4, 3), "风推把原本推不动的人推出1格 %s" % enemy.pos)
	ok(int(s.wind_left) == 1 and r1.ev.any(func(e): return e.t == "text" and e.s == "顺风!"), "消耗1次并提示顺风")
	enemy.pos = Vector2i(3, 3)
	enemy.hp = 40
	hero.acted = false
	Rules.apply(s, {"type": "skill", "id": "hero", "skill": "strike", "target": enemy.pos})
	ok(enemy.pos == Vector2i(4, 3) and int(s.wind_left) == 0, "第二次用完")
	enemy.pos = Vector2i(3, 3)
	enemy.hp = 40
	hero.acted = false
	var r3: Dictionary = Rules.apply(s, {"type": "skill", "id": "hero", "skill": "strike", "target": enemy.pos})
	ok(enemy.pos == Vector2i(3, 3), "次数用完,重的人不动 %s" % enemy.pos)
	ok(not r3.ev.any(func(e): return e.t == "text" and str(e.get("s", "")) == "顺风!"), "不再顺风")
	var s2 := battle(run)
	ok(int(s2.get("wind_left", 0)) == 0, "再下一场没有剩余风推")

func t_gust_light() -> void:
	var run := fresh()
	var plan := open(run, "gust_post")
	var i := idx(plan, "白住")
	ok(line(run, i).contains("更易被推"), "白住写明会被推")
	ok(run.gold == 30, "白住不收钱")
	Rw.choose_event(run, i)
	ok(run.gold == 30 and int(run.boon.light) == 36, "记下变轻")
	var lit := battle(run)
	var plain := battle(fresh())
	ok(lit.units.filter(func(u): return u.team == "player").all(func(u): return int(u.mass_mod) == -36), "我方全体变轻")
	ok(lit.units.filter(func(u): return u.team == "enemy").all(func(u): return int(u.mass_mod) == 0), "敌人不变轻")
	floor_all(lit)
	floor_all(plain)
	park(lit)
	park(plain)
	var g1 = Spawn.spawn(lit, db, "giant", Vector2i(0, 3))
	var g2 = Spawn.spawn(plain, db, "giant", Vector2i(0, 3))
	var h1 = Rules.unit(lit, "hero")
	var h2 = Rules.unit(plain, "hero")
	h1.pos = Vector2i(1, 3)
	h2.pos = Vector2i(1, 3)
	h1.hp = h1.max_hp
	h2.hp = h2.max_hp
	var wn := Body.weight(db, h2)
	var wl := Body.weight(db, h1)
	var impulse := Body.weight(db, g1)
	var cap := int(db.config.physics.knock_max)
	var cells_n := mini(impulse / maxi(wn, 1), cap)
	var cells_l := mini(impulse / maxi(wl, 1), cap)
	ok(wl < wn and cells_l > cells_n, "更轻,同样冲量推得更远 %d>%d" % [cells_l, cells_n])
	var wall := Vector2i(1 + cells_n + 1, 3)
	Board.tile(lit, wall).type = "wall"
	Board.tile(plain, wall).type = "wall"
	var rl: Dictionary = Rules.apply(lit, {"type": "skill", "id": g1.id, "skill": "strike", "target": h1.pos})
	var rn: Dictionary = Rules.apply(plain, {"type": "skill", "id": g2.id, "skill": "strike", "target": h2.pos})
	ok(rl.ok and rn.ok, "巨人重击两侧")
	ok(not C.has(plain, h2, "exposed"), "正常体重停在墙前,没有破绽")
	ok(C.has(lit, h1, "exposed"), "变轻多推一格,撞墙破绽")
	ok(Board.tile(lit, wall).type == "dirt", "撞碎土墙")
	ok(Board.tile(plain, wall).type == "wall", "正常体重没碰到那道墙")

func t_mason_walls() -> void:
	var run := fresh()
	var caps := {}
	for u in run.party:
		caps[u.id] = int(u.max_hp)
	var plan := open(run, "mason_bet")
	var i := idx(plan, "出力砌墙")
	ok(line(run, i).contains("上限-1") and line(run, i).contains("土墙×2"), "砌墙写明上限和土墙")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(str(D.result(run, res)).contains("土墙×2"), "结果页写土墙")
	for u in run.party:
		ok(int(u.max_hp) == int(caps[u.id]) - 1, "%s 上限-1" % u.name)
	var s := battle(run)
	ok(s.get("boon_walls", []).size() == 2 and not run.has("boon"), "开局两道土墙,许诺用掉")
	for c in s.boon_walls:
		ok(Board.tile(s, c).type == "wall", "土墙格 %s" % c)
	park(s)
	var wall: Vector2i = s.boon_walls[0]
	var hero = Rules.unit(s, "hero")
	hero.pos = Vector2i(wall.x, wall.y + 1)
	hero.hp = hero.max_hp
	hero.acted = false
	var g = Spawn.spawn(s, db, "giant", Vector2i(wall.x, wall.y + 2))
	var hit: Dictionary = Rules.apply(s, {"type": "skill", "id": g.id, "skill": "strike", "target": hero.pos})
	ok(hit.ok, "把人推向开局土墙")
	ok(C.has(s, hero, "exposed"), "撞墙破绽")
	ok(Board.tile(s, wall).type == "dirt", "土墙碎成土")
	var s2 := battle(run)
	ok(s2.get("boon_walls", []).is_empty(), "下一场不再白送土墙")

func t_mason_break() -> void:
	var run := fresh()
	for u in run.party:
		u.equip = []
		u.broken = {}
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "mason_bet")
	var i := idx(plan, "认输练手")
	ok(plan[i].broke.uid == "hero" and plan[i].broke.equip == "plate", "砸之前写明是谁的板甲")
	ok(line(run, i).contains("板甲") and (line(run, i).contains("经验") or line(run, i).contains("+14")), "btn shows plate+xp")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.gold == g0 and run.party[0].broken.has("plate") and int(run.party[0].xp) >= 14, "gold flat, plate broken, xp+14")
	ok(str(D.result(run, res)).contains("板甲"), "结果页写碎甲")
	var s := battle(run)
	var hero = Rules.unit(s, "hero")
	ok(hero.broken.has("plate") and C.armor(db, hero, "torso") == 0, "进场躯干没有甲")
	ok("torso" in C.bare_parts(db, hero), "碎甲后躯干裸露")
	floor_all(s)
	park(s)
	hero.pos = Vector2i(1, 3)
	hero.hp = hero.max_hp
	var g = Spawn.spawn(s, db, "giant", Vector2i(0, 3))
	var naked: Dictionary = Rules.apply(s, {"type": "skill", "id": g.id, "skill": "strike", "target": hero.pos})
	var bare: Dictionary = dmg_on(naked, "hero")
	ok(int(bare.get("armor", -1)) == 0, "这一下甲量是0")
	var twin := fresh()
	twin.party[0].equip = ["plate"]
	twin.party[0].broken = {}
	var s2 := battle(twin)
	floor_all(s2)
	park(s2)
	var h2 = Rules.unit(s2, "hero")
	h2.pos = Vector2i(1, 3)
	h2.hp = h2.max_hp
	var g2 = Spawn.spawn(s2, db, "giant", Vector2i(0, 3))
	var clad: Dictionary = Rules.apply(s2, {"type": "skill", "id": g2.id, "skill": "strike", "target": h2.pos})
	var held: Dictionary = dmg_on(clad, "hero")
	ok(int(held.get("armor", 0)) > 0 and int(bare.n) > int(held.n), "有甲挡得住,碎了吃更多 %s vs %s" % [bare.get("n"), held.get("n")])
	var empty := fresh()
	for u in empty.party:
		u.equip = []
		u.broken = {}
	var none := open(empty, "mason_bet")
	var j := idx(none, "认输练手")
	ok(none[j].off and not Rw.can_choose(empty, j), "没有甲就不能认输")

func t_beggar() -> void:
	var run := fresh()
	for u in run.party:
		u.equip = []
		u.broken = {}
		u.hp = u.max_hp
	run.party[0].hp = 1
	var plan := open(run, "beggar_scrap")
	var i := idx(plan, "捡起破甲")
	ok(plan[i].equip.uid == "hero" and plan[i].equip.id == "battered" and int(plan[i].wear) == 1, "破甲给最虚的人,耐久1")
	ok(line(run, i).contains("破甲") and line(run, i).contains("耐久1"), "按钮写破甲和耐久")
	Rw.choose_event(run, i)
	ok("battered" in run.party[0].equip and int(run.party[0].wear.battered) == 1, "拿到耐久1的破甲")
	run.party[0].hp = run.party[0].max_hp
	var s := battle(run)
	var hero = Rules.unit(s, "hero")
	ok(C.outer_gear(db, hero, "torso") == "battered" and int(hero.wear.battered) == 1, "破甲穿在最外层")
	floor_all(s)
	park(s)
	hero.pos = Vector2i(1, 3)
	hero.hp = hero.max_hp
	var g = Spawn.spawn(s, db, "giant", Vector2i(0, 3))
	var arm0 := C.armor(db, hero, "torso")
	var first: Dictionary = Rules.apply(s, {"type": "skill", "id": g.id, "skill": "strike", "target": hero.pos})
	var d1: Dictionary = dmg_on(first, "hero")
	ok(first.ok and int(d1.armor) == arm0 and arm0 > 0, "第一下破甲还在挡")
	ok(hero.broken.has("battered") and not hero.get("wear", {}).has("battered"), "耐久耗尽,破甲碎裂")
	ok("torso" in C.bare_parts(db, hero), "碎后躯干裸露")
	hero.pos = Vector2i(1, 3)
	hero.hp = hero.max_hp
	g.pos = Vector2i(0, 3)
	g.acted = false
	var second: Dictionary = Rules.apply(s, {"type": "skill", "id": g.id, "skill": "strike", "target": hero.pos})
	var d2: Dictionary = dmg_on(second, "hero")
	ok(int(d2.armor) == 0 and int(d2.n) > int(d1.n), "第二下不再有甲,伤害更高")
	var run2 := fresh()
	run2.gold = 20
	var p2 := open(run2, "beggar_scrap")
	var j := idx(p2, "拒绝")
	ok(line(run2, j).contains("金币-12"), "拒绝写明被偷金币")
	Rw.choose_event(run2, j)
	ok(run2.gold == 8 and run2.party[0].equip.find("battered") < 0, "被偷12金,没拿到甲")
	var run3 := fresh()
	run3.gold = 5
	var p3 := open(run3, "beggar_scrap")
	ok(p3[idx(p3, "拒绝")].off, "钱不够被偷时这个选项不可选")

func t_stump() -> void:
	var run := fresh()
	for u in run.party:
		u.hp = 4
	run.party[0].hp = run.party[0].max_hp
	var plan := open(run, "thunder_stump")
	var i := idx(plan, "碰触")
	ok(line(run, i).contains("导电木") and line(run, i).contains("下场全队湿"), "碰触写明遗物和湿")
	var res: Dictionary = Rw.choose_event(run, i)
	ok("sapwood" in run.relics and bool(run.boon.get("wet", false)), "拿到导电木,下场湿")
	ok(str(D.result(run, res)).contains("下场全队湿"), "结果页写湿")
	ok(not Bias.weights(fresh()).has("sapwood") and not "sapwood" in Rw.relic_pool(fresh()), "导电木不进随机池")
	var s := battle(run)
	ok(s.team_mods.player.get("wood_conducts", false), "导电木钩子进场")
	ok(s.units.filter(func(u): return u.team == "player").all(func(u): return C.has(s, u, "wet")), "我方开场全湿")
	ok(not s.units.filter(func(u): return u.team == "enemy").any(func(u): return C.has(s, u, "wet")), "敌人不湿")
	var hero = Rules.unit(s, "hero")
	hero.hp = hero.max_hp
	var ev: Array = []
	C.element_unit(s, db, ev, hero, "lightning", 4)
	ok(C.has(s, hero, "exposed"), "湿身挨雷破绽")
	ok(ev.any(func(e): return e.t == "text" and "触电" in str(e.s)), "有触电提示")
	var s2 := battle(run)
	ok(not s2.units.filter(func(u): return u.team == "player").any(func(u): return C.has(s2, u, "wet")), "湿只用一场")
	var owned := fresh()
	owned.relics = ["sapwood"]
	var again := open(owned, "thunder_stump")
	ok(again[idx(again, "碰触")].off, "已经拿过就不能再碰")
	var run2 := fresh()
	for u in run2.party:
		u.hp = 3
	run2.party[0].hp = run2.party[0].max_hp
	var before := C.stat(db, run2.party[0], "move")
	var p2 := open(run2, "thunder_stump")
	var j := idx(p2, "绕开练步")
	ok(p2[j].disable.uid == "hero" and p2[j].disable.part == "leg", "绕开写明扭的是谁的脚")
	ok((line(run2, j).contains("经验") or line(run2, j).contains("+10")) and line(run2, j).contains("脚残疾"), "bypass shows xp+disable")
	var g0: int = run2.gold
	var res2: Dictionary = Rw.choose_event(run2, j)
	ok(run2.gold == g0 and run2.party[0].disabled.leg == true and int(run2.party[0].xp) >= 10, "gold flat, leg disable, xp+10")
	ok(C.stat(db, run2.party[0], "move") == before - 1, "移动-1")
	ok(str(D.result(run2, res2)).contains("脚残疾"), "结果页写残疾")
	var sb := battle(run2)
	var hb = Rules.unit(sb, "hero")
	ok(hb.disabled.has("leg") and C.stat(db, hb, "move") == before - 1, "残疾带进战斗")

func t_wood() -> void:
	var run := fresh()
	run.relics.append("sapwood")
	var s := battle(run)
	var hero = Rules.unit(s, "hero")
	hero.equip = ["shield"]
	hero.broken = {}
	hero.st = {}
	ok("conductive" in C.tags(s, db, hero) and C.metal_on(db, hero, "torso", s), "木盾在导电木下引雷")
	var ev: Array = []
	C.element_unit(s, db, ev, hero, "lightning", 4)
	ok(C.has(s, hero, "exposed"), "干木盾挨雷破绽")
	ok(ev.any(func(e): return "导电" in str(e.get("s", ""))), "导电触电")
	var plain := battle(fresh())
	var h2 = Rules.unit(plain, "hero")
	h2.equip = ["shield"]
	h2.broken = {}
	h2.st = {}
	ok(not "conductive" in C.tags(plain, db, h2) and not C.metal_on(db, h2, "torso", plain), "没有导电木时木盾不引雷")
	var ev2: Array = []
	C.element_unit(plain, db, ev2, h2, "lightning", 4)
	ok(not C.has(plain, h2, "exposed"), "干木盾本身挨雷不破绽")
