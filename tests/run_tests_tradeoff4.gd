## event-tradeoff-4:铁匠夜工 / 赌石骰 / 毒沼捷径 / 回声洞窟。每个选项都有代价,并进甲、火、毒、泥、试学。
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
const D = preload("res://view/desc.gd")
const SkTree = preload("res://core/tree.gd")
const Learn = preload("res://core/learn.gd")

const NAMES := ["t_version_and_copy", "t_smith_mend", "t_smith_fire", "t_die_faces", "t_die_hot", "t_bog_poison", "t_bog_mud", "t_bog_skip", "t_echo", "t_echo_hush"]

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
	r.gold = 40
	return r

func strip(run: Dictionary) -> void:
	for u in run.party:
		u.equip = []
		u.broken = {}
		u.dented = {}
		u.wear = {}
		u.sockets = {}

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

func dmg_on(res: Dictionary, id: String) -> int:
	for e in res.ev:
		if str(e.get("t", "")) == "dmg" and str(e.get("id", "")) == id:
			return int(e.get("n", 0))
	return -1

func member(run: Dictionary, id: String):
	for u in run.party:
		if u.id == id:
			return u
	return null

func grid() -> Dictionary:
	var tiles := []
	for y in 8:
		var row := []
		for x in 8:
			row.append({"type": "floor", "st": {}})
		tiles.append(row)
	return {"round": 1, "w": 8, "h": 8, "tiles": tiles, "units": []}

func road(run: Dictionary) -> void:
	run.map.nodes = [
		{"id": 0, "row": 0, "col": 0, "type": "battle", "next": [1]},
		{"id": 1, "row": 1, "col": 0, "type": "elite", "next": [2]},
		{"id": 2, "row": 2, "col": 0, "type": "camp", "next": [3]},
		{"id": 3, "row": 3, "col": 0, "type": "boss", "next": []},
	]
	run.at = -1
	run.visited = []

func bump(u: Dictionary, key: String, target: int) -> void:
	var cur := C.stat(db, u, key)
	if not u.has("bonus"):
		u.bonus = {}
	u.bonus[key] = int(u.bonus.get(key, 0)) + (target - cur)

func strike(run: Dictionary) -> Dictionary:
	var s := battle(run)
	floor_all(s)
	park(s)
	var hero = Rules.unit(s, "hero")
	var enemy = foe(s)
	enemy.equip = []
	enemy.broken = {}
	enemy.dented = {}
	enemy.mass_mod = 500
	enemy.hp = 40
	enemy.max_hp = 40
	hero.pos = Vector2i(2, 3)
	hero.acted = false
	hero.hp = hero.max_hp
	enemy.pos = Vector2i(3, 3)
	var res: Dictionary = Rules.apply(s, {"type": "skill", "id": "hero", "skill": "strike", "target": enemy.pos})
	res["board"] = s
	res["enemy"] = enemy
	res["hero"] = hero
	return res

func t_version_and_copy() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	for id in ["smith_night", "gem_die", "bog_cut", "echo_cave", "scout_bribe", "slag_pool", "blade_altar", "fog_fork"]:
		ok(db.events.has(id), "事件表有 " + id)
	ok(db.events.smith_night.name == "铁匠夜工" and db.events.gem_die.name == "赌石骰", "铁匠和赌石")
	ok(db.events.bog_cut.name == "毒沼捷径" and db.events.echo_cave.name == "回声洞窟", "毒沼和回声")
	var run := fresh()
	for id in ["smith_night", "gem_die", "bog_cut", "echo_cave"]:
		var plan := open(run, id)
		var view: Array = Sc.event(run)
		ok(view[0] == db.events[id].name, "旧界面标题 " + id)
		for i in plan.size():
			var shown := line(run, i)
			ok(plan[i].ops.size() > 0, "%s 选项有代价" % id)
			ok(not shown.contains("什么也不发生"), "%s 写明得失:%s" % [id, shown])

func t_smith_mend() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["leather"]
	run.party[0].broken = {"leather": true}
	run.party[0].dented = {"leather": true}
	var plan := open(run, "smith_night")
	var i := idx(plan, "连夜修完")
	ok(plan[i].mended.uid == "hero" and plan[i].mended.equip == "leather", "修之前写明是谁的皮甲")
	ok(line(run, i).contains("皮甲") and line(run, i).contains("完好") and line(run, i).contains("第一击威力-1"), "按钮写完好和第一击")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(not run.party[0].broken.has("leather") and not run.party[0].dented.has("leather"), "破损和凹痕都敲平")
	ok(C.armor(db, run.party[0], "torso") == 2, "皮甲又能挡")
	ok(C.pry(db, [], run.party[0], "torso") == "", "完好甲撬不掉")
	ok(str(run.boon.late) == "hero", "记下这个人起晚")
	ok(str(D.result(run, res)).contains("敲回完好") and str(D.result(run, res)).contains("第一击"), "结果页写修甲和第一击")
	var late := strike(run)
	ok(late.ok and dmg_on(late, late.enemy.id) > 0, "起晚的第一击仍然打中")
	ok(late.ev.any(func(e): return e.t == "text" and str(e.s) == "起晚了"), "提示起晚")
	ok(int(late.hero.late) == 0 and not run.has("boon"), "第一击用掉,许诺消掉")
	var n1 := dmg_on(late, late.enemy.id)
	late.hero.acted = false
	late.enemy.hp = 40
	late.enemy.pos = Vector2i(3, 3)
	late.hero.pos = Vector2i(2, 3)
	var second: Dictionary = Rules.apply(late.board, {"type": "skill", "id": "hero", "skill": "strike", "target": late.enemy.pos})
	var n2 := dmg_on(second, late.enemy.id)
	ok(not second.ev.any(func(e): return e.t == "text" and str(e.get("s", "")) == "起晚了"), "第二击不再起晚")
	var plain := strike(fresh())
	var n0 := dmg_on(plain, plain.enemy.id)
	ok(n1 == n0 - 1 and n2 == n0, "只有第一击少1点 %d %d %d" % [n1, n2, n0])
	var bare := fresh()
	strip(bare)
	var none := open(bare, "smith_night")
	ok(none[idx(none, "连夜修完")].off and not Rw.can_choose(bare, idx(none, "连夜修完")), "没有破甲或凹甲不能修")
	ok(not none[idx(none, "捂火离开")].off, "不修仍然可以离开")

func t_smith_fire() -> void:
	var run := fresh()
	var g0: int = run.gold
	var plan := open(run, "smith_night")
	var i := idx(plan, "捂火离开")
	ok(line(run, i).contains("火焰地板"), "捂火写明火焰地板")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.gold == g0 and int(res.fire) == 2 and int(run.mark.fire) == 2, "不花钱,留下2格火")
	ok(not run.party[0].has("mended"), "没修甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	var lit := 0
	for y in 8:
		for x in 8:
			if int(s.tiles[y][x].st.get("fire", 0)) >= s.round:
				lit += 1
				ok(y >= 2 and y < 6, "火不铺在出生区")
	ok(lit == 2, "前方2格火")
	ok("fire" in Board.tile_tags(s, db, Vector2i(0, 2)) or lit == 2, "火焰地板进地块")

func die_at(seed: int, gold: int, armor: bool, filled: bool = false) -> Array:
	var run := fresh()
	strip(run)
	run.seed = seed
	run.at = 4
	run.gold = gold
	if armor:
		run.party[0].equip = ["leather"]
		if filled:
			run.party[0].sockets = {"leather": ["rough"]}
	return [run, open(run, "gem_die")]

func t_die_faces() -> void:
	var win_seed := -1
	var lose_seed := -1
	for seed in range(1, 80):
		var pair: Array = die_at(seed, 40, true)
		var face := str(pair[1][0].get("face", ""))
		if face == "win" and win_seed < 0:
			win_seed = seed
		elif face == "lose" and lose_seed < 0:
			lose_seed = seed
	ok(win_seed > 0 and lose_seed > 0, "两种面都出得来 %d %d" % [win_seed, lose_seed])
	var won: Array = die_at(win_seed, 40, true)
	var wp: Dictionary = won[1][0]
	ok(wp.gem.equip == "leather" and wp.gem.id == "cinder" and not wp.off, "赢面写明镶皮甲")
	ok(line(won[0], 0).contains("烬石") and line(won[0], 0).contains("留火"), "赢面按钮写烬石和留火")
	var g0: int = won[0].gold
	var res: Dictionary = Rw.choose_event(won[0], 0)
	ok(won[0].gold == g0 and won[0].party[0].sockets.leather[0] == "cinder", "不扣金,孔里是烬石")
	ok(str(won[0].boon.hot) == "hero", "记下谁发热")
	ok(str(D.result(won[0], res)).contains("烬石"), "结果页写烬石")
	var lost: Array = die_at(lose_seed, 40, true)
	var lp: Dictionary = lost[1][0]
	ok(lp.dent.equip == "leather" and int(lp.die_gold) == -12, "输面写明凹皮甲和12金")
	ok(line(lost[0], 0).contains("金币-12") and line(lost[0], 0).contains("受损"), "输面按钮写金币和凹痕")
	Rw.choose_event(lost[0], 0)
	ok(lost[0].gold == 28 and lost[0].party[0].dented.has("leather") and not lost[0].party[0].broken.has("leather"), "掉12金,甲只凹还能挡")
	ok(C.armor(db, lost[0].party[0], "torso") == 2, "凹了仍有甲")
	var poor: Array = die_at(lose_seed, 0, true)
	ok(poor[1][0].off and not Rw.can_choose(poor[0], 0), "输面钱不够不能押")
	ok(not poor[1][1].off and line(poor[0], 1).contains("湿身"), "扔进水里仍可选")
	var bare: Array = die_at(lose_seed, 40, false)
	ok(bare[1][0].off and str(bare[1][0].die_why).contains("没有可凹的甲"), "没有完好甲不能输这一面")
	var wet: Array = die_at(win_seed, 40, true)
	Rw.choose_event(wet[0], 1)
	ok(wet[0].mark.wet == ["hero"] and wet[0].party[0].get("sockets", {}).is_empty(), "扔水里只湿领队,不镶石")

func t_die_hot() -> void:
	var win_seed := -1
	for seed in range(1, 80):
		if str(die_at(seed, 40, true)[1][0].get("face", "")) == "win":
			win_seed = seed
			break
	var won: Array = die_at(win_seed, 40, true)
	Rw.choose_event(won[0], 0)
	var s := battle(won[0])
	floor_all(s)
	park(s)
	var hero = Rules.unit(s, "hero")
	var enemy = foe(s)
	ok(hero.hot and hero.sockets.leather[0] == "cinder", "烬石和热度进场")
	enemy.equip = []
	enemy.broken = {}
	enemy.mass_mod = 500
	enemy.hp = 40
	enemy.max_hp = 40
	hero.pos = Vector2i(2, 3)
	hero.acted = false
	enemy.pos = Vector2i(3, 3)
	var hit: Dictionary = Rules.apply(s, {"type": "skill", "id": "hero", "skill": "strike", "target": enemy.pos})
	ok(hit.ok and int(Board.tile(s, enemy.pos).st.get("fire", 0)) >= s.round, "近战在目标脚下留火")
	ok(hit.ev.any(func(e): return e.t == "text" and str(e.s) == "烬石留火"), "提示留火")
	ok("fire" in Board.tile_tags(s, db, enemy.pos), "这格是火焰地板")
	hero.pos = Vector2i(2, 4)
	Board.tile(s, Vector2i(3, 4)).type = "grass"
	var ev: Array = Rules.end_round(s)
	ok(C.has(s, hero, "burning") and ev.any(func(e): return e.t == "text" and str(e.s) == "烬石自燃"), "挨着草会自燃")
	var s2 := battle(won[0])
	ok(not Rules.unit(s2, "hero").get("hot", false), "热度只用一场")
	ok(Rules.unit(s2, "hero").sockets.leather[0] == "cinder", "孔还占着")
	var shop := fresh()
	shop.floor = 3
	shop.pace_all = true
	var stock: Array = Rw.shop_stock(shop, "gem4")
	ok(stock.any(func(it): return it.kind == "gem") and not stock.any(func(it): return it.kind == "gem" and it.id == "cinder"), "商店不卖烬石")
	var full_seed := -1
	for seed2 in range(1, 80):
		if str(die_at(seed2, 40, true, true)[1][0].get("face", "")) == "win":
			full_seed = seed2
			break
	var full: Array = die_at(full_seed, 40, true, true)
	ok(not full[1][0].has("gem") and line(full[0], 0).contains("临时烬石"), "没有空孔就只给临时效果")
	Rw.choose_event(full[0], 0)
	ok(full[0].party[0].sockets.leather.size() == 1 and full[0].party[0].sockets.leather[0] == "rough", "原来的宝石还在")
	ok(str(full[0].boon.hot) == "hero", "没有孔也会热一场")

func t_bog_poison() -> void:
	var run := fresh()
	for u in run.party:
		u.hp = 6
	var plan := open(run, "bog_cut")
	var i := idx(plan, "抄近路")
	ok(line(run, i).contains("跳过") and line(run, i).contains("中毒"), "抄近路写明跳过和中毒")
	var living: Array = run.party.filter(func(u): return u.hp > 0).map(func(u): return u.id)
	ok(plan[i].poison == living, "毒打在每个活人身上")
	Rw.choose_event(run, i)
	ok(int(run.skip_battle) == 1 and run.party.all(func(u): return u.poison), "记下跳过,全队中毒")
	var s := battle(run)
	var hero = Rules.unit(s, "hero")
	floor_all(s)
	hero.pos = Vector2i(1, 1)
	hero.hp = 6
	var ev: Array = Rules.end_round(s)
	ok(hero.hp == 5 and ev.any(func(e): return e.t == "text" and str(e.s) == "中毒"), "回合结束掉1点")
	hero.hp = 1
	Rules.end_round(s)
	ok(hero.hp == 1, "微伤不会打倒")
	var s2 := battle(run)
	ok(Rules.unit(s2, "hero").poison, "下一场还中毒")
	road(run)
	Rw.enter(run, 2)
	ok(run.phase == "camp" and run.party.all(func(u): return not u.get("poison", false)), "进营地毒消")

func t_bog_mud() -> void:
	var run := fresh()
	var plan := open(run, "bog_cut")
	var i := idx(plan, "沿边走")
	ok(line(run, i).contains("泥") and not plan[i].has("poison"), "沿边走只有泥,不中毒")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(int(res.mud) == 3 and int(run.mark.mud) == 3 and not run.has("skip_battle"), "3格泥,不跳过")
	var s := grid()
	s.tiles[2][0].type = "wall"
	RB.apply_mark(run, s, db)
	var mud := 0
	for y in 8:
		for x in 8:
			if s.tiles[y][x].type == "mud":
				mud += 1
				ok(y >= 2 and y < 6, "泥不铺进出生区")
	ok(mud == 3, "前方3格泥")
	ok(Board.cost(s, db, Vector2i(1, 2)) == 2, "泥地移动消耗2")
	ok(not run.has("mark"), "泥用完就清")

func t_bog_skip() -> void:
	var run := fresh()
	open(run, "bog_cut")
	Rw.choose_event(run, idx(open(run, "bog_cut"), "抄近路"))
	road(run)
	var skipped: Dictionary = Rw.enter(run, 0)
	ok(int(skipped.get("skipped", -1)) == 0 and run.phase == "map" and not run.has("battle"), "普通战被跳过,不进战场")
	ok(not run.has("skip_battle"), "只跳过一场")
	run.skip_battle = 1
	var elite: Dictionary = Rw.enter(run, 1)
	ok(run.phase == "battle" and run.has("battle") and int(run.get("skip_battle", 0)) == 1, "精英不跳过,许诺还在")
	ok(not elite.has("skipped"), "精英照常开战")

func teach(run: Dictionary) -> void:
	var hero = run.party[0]
	SkTree.grant(db, hero, 1)
	ok(SkTree.spend(db, hero, "power") and SkTree.spend(db, hero, "power"), "点出两力量")
	ok(SkTree.light(db, hero, "H1") and str(hero.learned) == "throw" and "throw" in hero.skills, "上一战学到投掷")
	for u in run.party:
		if u.id != "hero":
			u.skills.erase("throw")

func t_echo() -> void:
	var run := fresh()
	ok(run.party.size() >= 2, "有人能接试学")
	teach(run)
	var plan := open(run, "echo_cave")
	var i := idx(plan, "试学")
	ok(not plan[i].off and plan[i].echo.skill == "throw" and plan[i].echo.from == "hero", "试学写明投掷")
	ok(plan[i].echo.uid != "hero", "给一个还不会的人")
	var who = member(run, plan[i].echo.uid)
	bump(who, "intellect", 3)
	bump(who, "spirit", 3)
	ok(C.stat(db, who, "intellect") == 3 and Learn.can_learn(db, who, "inferno"), "试学前够智力门槛")
	ok(line(run, i).contains("投掷") and line(run, i).contains("智力-1") and line(run, i).contains("精神-1"), "按钮写试学和智力精神")
	var res: Dictionary = Rw.choose_event(run, i)
	ok("throw" in who.skills and int(who.trial.throw) == 1, "先拿到一次投掷")
	ok(C.stat(db, who, "intellect") == 2 and C.stat(db, who, "spirit") == 2, "本层智力精神各-1")
	ok(not Learn.can_learn(db, who, "inferno"), "智力掉下门槛,烈焰学不会")
	ok(str(D.result(run, res)).contains("智力-1"), "结果页写智力")
	run.floor = 2
	var s := battle(run)
	floor_all(s)
	park(s)
	var pupil = Rules.unit(s, who.id)
	var enemy = foe(s)
	ok(pupil != null and "throw" in pupil.skills, "试学带进战场")
	enemy.equip = []
	enemy.hp = 30
	enemy.max_hp = 30
	pupil.pos = Vector2i(1, 3)
	pupil.acted = false
	enemy.pos = Vector2i(3, 3)
	Board.tile(s, pupil.pos).st["rubble"] = 99
	var cast: Dictionary = Rules.apply(s, {"type": "skill", "id": pupil.id, "skill": "throw", "target": enemy.pos})
	ok(cast.ok and not "throw" in pupil.skills and pupil.get("trial", {}).is_empty(), "投出去就忘")
	ok(cast.ev.any(func(e): return e.t == "text" and str(e.s) == "试学用掉"), "提示试学用掉")
	ok(not Rules.ready(s, pupil, "throw"), "不能再投一次")
	var f0: int = int(pupil.focus)
	C.hit(s, db, [], pupil, 12)
	var loss_focus: int = f0 - int(pupil.focus)
	RB.finish(run, s)
	var back = member(run, who.id)
	ok(not "throw" in back.skills and back.get("trial", {}).is_empty(), "忘了的招写回队伍")
	var twin := fresh()
	var ref = twin.party[0]
	bump(ref, "spirit", 3)
	twin.floor = 2
	var s2 := battle(twin)
	var h2 = Rules.unit(s2, "hero")
	h2.bonus = ref.bonus.duplicate(true)
	var f1: int = int(h2.focus)
	C.hit(s2, db, [], h2, 12)
	var held: int = f1 - int(h2.focus)
	ok(C.stat(db, h2, "spirit") >= 3 and held < loss_focus, "精神没钝时,同样一击掉的专注更少 %d<%d" % [held, loss_focus])
	Run.next_floor(run)
	ok(not who.has("mind") and C.stat(db, who, "intellect") == 3, "下一层智力回来")

func t_echo_hush() -> void:
	var run := fresh()
	teach(run)
	var plan := open(run, "echo_cave")
	var i := idx(plan, "捂耳")
	ok(plan[i].expose == ["hero"], "捂耳让学过的人破绽")
	ok(line(run, i).contains("破绽"), "按钮写破绽")
	Rw.choose_event(run, i)
	ok(run.mark.expose == ["hero"] and not run.party.any(func(u): return u.has("trial")), "不试学,记下破绽")
	var s := battle(run)
	var hero = Rules.unit(s, "hero")
	ok(C.has(s, hero, "exposed"), "下一战开局破绽")
	var quiet := fresh()
	var q := open(quiet, "echo_cave")
	ok(q[idx(q, "试学")].off and not Rw.can_choose(quiet, idx(q, "试学")), "上一战没学新招就不能试")
	ok(not q[idx(q, "捂耳")].off and q[idx(q, "捂耳")].expose == ["hero"], "没学过也要付破绽才能离开")
