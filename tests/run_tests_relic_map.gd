## relic-dual-map:四件地图/路线双刃遗物。雾探揭类型换危险加耗,捷径钉跳格换泥湿,店铃标价换提前精英,岔路饵多岔换水洼或火。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Mods = preload("res://core/mods.gd")
const Pace = preload("res://core/pace.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const D = preload("res://view/desc.gd")
const Sc = preload("res://view/screens.gd")
const MapView = preload("res://view/map_view.gd")

const NAMES := ["t_mist_sight", "t_shortcut_nail", "t_shop_bell", "t_fork_bait"]
const IDS := ["mist_sight", "shortcut_nail", "shop_bell", "fork_bait"]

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

func _tile_text(ev: Array, msg: String) -> bool:
	return ev.any(func(e): return str(e.get("t", "")) == "tile_text" and str(e.get("s", "")) == msg)

func _pool() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	var early := Run.new_run("hero", "normal", 2)
	ok(IDS.all(func(id): return not Pace.relic_ok(early, id)), "四件不进第1层简单池")
	early.floor = 2
	ok(IDS.all(func(id): return not Pace.relic_ok(early, id)), "四件不在第2层")
	early.floor = 3
	ok(IDS.all(func(id): return Pace.relic_ok(early, id)), "第3层可出这四件")
	var pool: Array = Rw.relic_pool(early)
	ok(IDS.all(func(id): return id in pool and not id in Pace.cfg().simple_relics), "四件进复杂池,不进朴素池")
	for id in IDS:
		ok(str(D.hooks_text(id)).begins_with("代价 " + str(db.relics[id].cost)), "%s 先写短代价" % db.relics[id].name)
		ok(not db.relics[id].has("foe_hooks") and not db.relics[id].get("event_only", false), "%s 代价在自己身上" % db.relics[id].name)
		ok(not str(D.hooks_text(id)).contains(id + "="), "%s 钩子写成中文" % db.relics[id].name)

func _road(run: Dictionary) -> void:
	run.map = {"rows": 3, "cols": 2, "nodes": [
		{"id": 0, "row": 0, "col": 0, "type": "battle", "next": [1, 2]},
		{"id": 1, "row": 1, "col": 0, "type": "shop", "next": [3]},
		{"id": 2, "row": 1, "col": 1, "type": "elite", "next": [3]},
		{"id": 3, "row": 2, "col": 0, "type": "boss", "next": []},
		{"id": 4, "row": 1, "col": 1, "type": "event", "next": [3]},
	]}
	run.at = -1
	run.visited = []
	run.phase = "map"

func t_mist_sight() -> void:
	_pool()
	var run := Run.new_run("hero", "normal", 5)
	_road(run)
	var mv: Node2D = MapView.new()
	mv.run = run
	ok(Run.face_type(run, run.map.nodes[0]) == "battle", "全图可见:开局就看清是战")
	ok(Run.face_type(run, run.map.nodes[1]) == "shop", "更远的店也露着")
	ok(Run.face_type(run, run.map.nodes[3]) == "boss", "首领露着")
	ok(Run.face_type(run, run.map.nodes[4]) == "event", "不挨着的事件也露着")
	ok(mv._icon(run.map.nodes[0])[0] == "战" and mv._icon(run.map.nodes[3])[0] == "王", "地图用真实图标不是迷")
	run.relics = ["mist_sight"]
	ok(Run.face_type(run, run.map.nodes[0]) == "battle", "有雾探时类型仍真实(揭雾已无意义)")
	run.at = 0
	run.visited = [0]
	ok(Run.face_type(run, run.map.nodes[1]) == "shop" and Run.face_type(run, run.map.nodes[2]) == "elite", "店和精英仍可见")
	ok(Run.shop_mark(run, run.map.nodes[1]) == "", "只有雾探时店上不标价(要店铃)")
	var s := A([["hero", Vector2i(0, 0)], ["thug", Vector2i(6, 6)]])
	s.team_mods = _mods(["mist_sight"])
	var hero = U(s, "hero")
	var foe = U(s, "thug")
	Board.tile(s, Vector2i(1, 0)).type = "puddle"
	Board.tile(s, Vector2i(2, 0)).type = "mud"
	Board.tile(s, Vector2i(3, 0)).type = "ice"
	Board.tile(s, Vector2i(4, 0)).type = "snow"
	Board.tile(s, Vector2i(1, 1)).st["fire"] = 9
	ok(Board.cost(s, db, Vector2i(1, 0)) == 1 and Rules.step_cost(s, hero, Vector2i(1, 0)) == 2, "水洼本身仍是1,雾探走进去多耗1")
	ok(Rules.step_cost(s, hero, Vector2i(2, 0)) == 3 and Rules.step_cost(s, foe, Vector2i(1, 0)) == 1, "泥多耗到3,敌人不吃这个代价")
	ok(Rules.step_cost(s, hero, Vector2i(3, 0)) == 1 and Rules.step_cost(s, hero, Vector2i(4, 0)) == 2, "冰和雪不是危险格")
	ok(Rules.step_cost(s, hero, Vector2i(1, 1)) == 2 and Rules.step_cost(s, hero, Vector2i(0, 1)) == 1, "火焰地板多耗,干地不加")
	ok(not Rules.move_path_ok(s, hero, [Vector2i(1, 0), Vector2i(2, 0)]), "连续危险格走不动,得绕")
	ok(Rules.move_path_ok(s, hero, [Vector2i(0, 1), Vector2i(0, 2)]), "干路照走")
	var plain := A([["hero", Vector2i(0, 0)]])
	Board.tile(plain, Vector2i(1, 0)).type = "puddle"
	Board.tile(plain, Vector2i(2, 0)).type = "mud"
	ok(Rules.move_path_ok(plain, U(plain, "hero"), [Vector2i(1, 0), Vector2i(2, 0)]), "没雾探:水洼加泥仍走得动")
	ok(Rules.move_hint(s, hero).contains("危险格多耗1"), "选路前就写明危险多耗")
	mv.free()

func t_shortcut_nail() -> void:
	var s := A([["hero", Vector2i(0, 4)]])
	s.team_mods = _mods(["shortcut_nail"])
	var hero = U(s, "hero")
	var hp0: int = hero.hp
	Board.tile(s, Vector2i(1, 4)).st["fire"] = 9
	Board.tile(s, Vector2i(3, 4)).st["fire"] = 9
	ok(Vector2i(2, 4) in Rules.route_steps(s, hero, []), "选路时能跳过着火的那一格")
	ok(not Rules.move_path_ok(s, hero, [Vector2i(2, 4), Vector2i(4, 4)]), "一条路不能连跳两次")
	var res: Dictionary = Rules.apply(s, {"type": "move", "id": "hero", "path": [Vector2i(2, 4)]})
	var walked: Array = []
	for e in res.ev:
		if str(e.get("t", "")) == "move":
			walked = e.path
	ok(res.ok and hero.pos == Vector2i(2, 4) and walked == [Vector2i(2, 4)], "人落在火的对面,没踩火")
	ok(hero.hp == hp0 and not C.has(s, hero, "burning"), "跳过火焰不受伤")
	ok(Board.tile(s, Vector2i(1, 4)).st.has("fire") and Board.tile(s, Vector2i(1, 4)).type == "floor", "被跳过的火还在")
	ok(Board.tile(s, Vector2i(2, 4)).type == "mud" and C.has(s, hero, "wet") and _tile_text(res.ev, "落成泥!"), "落地变泥并且湿身")
	ok(bool(hero.get("nail_used", false)), "这一回合已经用过跳")
	hero.spent_move = 0
	ok(not Rules.move_path_ok(s, hero, [Vector2i(4, 4)]), "同一回合不能再跳")
	Board.tile(s, Vector2i(1, 4)).st.erase("fire")
	Board.tile(s, Vector2i(3, 4)).st.erase("fire")
	Rules.end_round(s)
	ok(not hero.get("nail_used", false), "回合结束可以再跳")
	Board.tile(s, Vector2i(3, 4)).st["fire"] = 9
	ok(Rules.move_path_ok(s, hero, [Vector2i(4, 4)]), "下一回合跳过新的火")
	var bare := A([["hero", Vector2i(0, 4)]])
	Board.tile(bare, Vector2i(1, 4)).st["fire"] = 9
	ok(not Rules.move_path_ok(bare, U(bare, "hero"), [Vector2i(2, 4)]), "没钉子不能跨格")
	ok(not Vector2i(2, 4) in Rules.route_steps(bare, U(bare, "hero"), []), "没钉子时下一步不含那一跳")
	var dry := A([["hero", Vector2i(0, 4)]])
	dry.team_mods = _mods(["shortcut_nail"])
	ok(not Rules.move_path_ok(dry, U(dry, "hero"), [Vector2i(2, 4)]), "干地不能拿来跳")
	ok(Rules.move_hint(s, hero).contains("落地变泥") or Rules.move_hint(dry, U(dry, "hero")).contains("落地变泥"), "选路前写明落地变泥")

func t_shop_bell() -> void:
	var each := int(db.run.shop.price.repair_each)
	var step := int(db.run.socket.repair_add)
	var run := Run.new_run("hero", "normal", 8)
	run.relics = ["shop_bell"]
	var u: Dictionary = run.party[0]
	u.broken = {"leather": true}
	if not u.equip.has("leather"):
		u.equip.append("leather")
	run.gold = 80
	var stock: Array = Rw.shop_stock(run, "bell")
	run.pending = {"type": "shop", "stock": stock}
	run.phase = "shop"
	var reps: Array = stock.filter(func(it): return it.kind == "repair")
	ok(not reps.is_empty() and reps.all(func(it): return int(it.price) == each - step), "修理少收一档")
	ok(stock.filter(func(it): return it.kind == "equip").all(func(it): return int(it.price) == int(db.run.shop.price.equip)), "装备价不降")
	ok(stock.filter(func(it): return it.kind == "heal").all(func(it): return int(it.price) == int(db.run.shop.price.heal)), "治疗价不降")
	var line := Rw.bell_line(run)
	ok(line.contains("装备%d金" % int(db.run.shop.price.equip)) and line.contains("修理%d金" % (each - step)) and line.contains("治疗%d金" % int(db.run.shop.price.heal)), "价目写全")
	var shop := str(Sc.shop(run))
	ok(shop.contains("店铃") and shop.contains("价目") and shop.contains("店铃少一档") and shop.contains("岔路上提前出精英"), "商店上能看见利和弊")
	var fork := Run.new_run("hero", "normal", 9)
	fork.map = {"rows": 3, "cols": 2, "nodes": [
		{"id": 0, "row": 0, "col": 0, "type": "battle", "next": [1, 2]},
		{"id": 1, "row": 1, "col": 0, "type": "battle", "next": [3]},
		{"id": 2, "row": 1, "col": 1, "type": "camp", "next": [3]},
		{"id": 3, "row": 2, "col": 0, "type": "boss", "next": []},
	]}
	fork.at = -1
	fork.visited = []
	fork.phase = "shop"
	fork.gold = 40
	fork.pending = {"type": "shop", "stock": [{"kind": "relic", "id": "shop_bell", "price": 10}]}
	ok(Rw.buy(fork, 0) and fork.map.nodes[1].type == "elite" and fork.map.nodes[0].type == "battle" and fork.map.nodes[2].type == "camp", "买下店铃后,岔路上的战斗变成精英")
	ok(Run.pull_early_elite(fork) < 0, "已经有提前的精英就不再改第二条")
	var early := 0
	var plain := 0
	var row0 := 0
	for seed in 50:
		var held := Run.new_run("hero", "normal", seed)
		held.relics = ["shop_bell"]
		held.map = Run.gen_map(db, held)
		for n in held.map.nodes:
			if int(n.row) == 0 and str(n.type) == "elite":
				row0 += 1
			if int(n.row) == 1 and str(n.type) == "elite":
				early += 1
			if int(n.row) > 0:
				for nx in n.next:
					if int(held.map.nodes[nx].row) != int(n.row) + 1 and str(held.map.nodes[nx].type) != "boss":
						ok(false, "店铃不把路跳行")
		var bare := Run.new_run("hero", "normal", seed)
		for n2 in bare.map.nodes:
			if int(n2.row) < 2 and str(n2.type) == "elite":
				plain += 1
	ok(row0 == 0 and plain == 0 and early > 0, "没铃时前两行无精英,有铃时第1行能出精英")
	var see := Run.new_run("hero", "normal", 4)
	_road(see)
	see.at = 0
	see.visited = [0]
	see.relics = ["shop_bell"]
	ok(Run.face_type(see, see.map.nodes[1]) == "shop", "全图可见:店不是迷雾")
	ok(Run.shop_mark(see, see.map.nodes[1]) == "修%d" % (each - step), "有店铃就标出修理价")
	see.relics.append("mist_sight")
	ok(Run.shop_mark(see, see.map.nodes[1]) == "修%d" % (each - step), "加雾探标价不变")

func _fork_chart(fire: bool) -> Dictionary:
	if fire:
		return {"rows": 3, "cols": 2, "nodes": [
			{"id": 0, "row": 1, "col": 0, "type": "battle", "next": [3]},
			{"id": 1, "row": 0, "col": 0, "type": "event", "next": [0]},
			{"id": 2, "row": 1, "col": 1, "type": "battle", "next": [3]},
			{"id": 3, "row": 2, "col": 0, "type": "boss", "next": []},
		]}
	return {"rows": 3, "cols": 2, "nodes": [
		{"id": 0, "row": 0, "col": 0, "type": "event", "next": [1]},
		{"id": 1, "row": 1, "col": 0, "type": "battle", "next": [3]},
		{"id": 2, "row": 1, "col": 1, "type": "shop", "next": [3]},
		{"id": 3, "row": 2, "col": 0, "type": "boss", "next": []},
	]}

func _puddles(s: Dictionary) -> int:
	var n := 0
	for y in s.h:
		for x in s.w:
			if str(s.tiles[y][x].type) == "puddle":
				n += 1
	return n

func _fires(s: Dictionary) -> int:
	var n := 0
	for y in s.h:
		for x in s.w:
			if s.tiles[y][x].st.has("fire"):
				n += 1
	return n

func t_fork_bait() -> void:
	var run := Run.new_run("hero", "normal", 6)
	run.relics = ["fork_bait"]
	run.map = _fork_chart(false)
	run.at = 0
	run.visited = [0]
	run.phase = "map"
	Run.spread_forks(run)
	var ev: Dictionary = run.map.nodes[0]
	ok(int(ev.bait_to) == 2 and 2 in ev.next and str(ev.bait_kind) == "puddle", "事件多一条岔,偶数节点带水洼")
	ok(int(run.map.nodes[2].row) == int(ev.row) + 1, "岔只接到下一行")
	var shop: Dictionary = Rw.enter(run, 2)
	ok(str(run.phase) == "shop" and str(run.get("lane", "")) == "puddle" and str(shop.get("type", "")) == "shop", "先走进店,水洼还留着")
	var battle: Dictionary = Rw.enter(run, 1)
	ok(_puddles(battle) >= 1 and not run.has("lane"), "下一战铺上导电水洼,然后用掉")
	ok(battle.tiles.any(func(row): return row.any(func(tile): return str(tile.type) == "puddle" and "wet" in db.tiles.puddle.tags)), "水洼仍是湿的,雷能顺着走")
	var hot := Run.new_run("hero", "normal", 6)
	hot.relics = ["fork_bait"]
	hot.map = _fork_chart(true)
	hot.at = 1
	hot.visited = [1]
	hot.phase = "map"
	Run.spread_forks(hot)
	ok(str(hot.map.nodes[1].bait_kind) == "fire" and int(hot.map.nodes[1].bait_to) == 2, "奇数事件的岔带火")
	var flame: Dictionary = Rw.enter(hot, 2)
	ok(str(hot.phase) == "battle" and _fires(flame) >= 1 and not hot.has("lane"), "直接走进岔路,战场上有火焰地板")
	var forks := 0
	for seed in 40:
		var held := Run.new_run("hero", "normal", seed)
		held.relics = ["fork_bait"]
		held.map = Run.gen_map(db, held)
		for n in held.map.nodes:
			if not n.has("bait_to"):
				continue
			forks += 1
			var dest: Dictionary = held.map.nodes[int(n.bait_to)]
			ok(str(n.type) == "event" and int(dest.row) == int(n.row) + 1 and int(n.bait_to) in n.next, "生成的岔接在事件下一行")
			ok(str(n.bait_kind) == "puddle" or str(n.bait_kind) == "fire", "岔上不是水洼就是火")
	ok(forks > 0, "第3层之前的图上,事件也会多出岔")
	var bare := Run.new_run("hero", "normal", 3)
	ok(bare.map.nodes.all(func(n): return not n.has("bait_to")), "没饵的图不多岔")
