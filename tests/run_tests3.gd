## 第三批:一局结构(节点图/队伍延续/经验/死亡/蛋/遗物/商店/事件/招募/孵化/解锁/多单位撤回/Boss)。由 run_tests.gd 调用。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Spawn = preload("res://core/spawn.gd")
const AI = preload("res://core/ai.gd")
const Run = preload("res://core/run.gd")
const RB = preload("res://core/run_battle.gd")
const Rw = preload("res://core/rewards.gd")
const Xp = preload("res://core/xp.gd")
const Mods = preload("res://core/mods.gd")
const Unlock = preload("res://core/unlock.gd")
const Sc = preload("res://view/screens.gd")

const NAMES := ["t_map", "t_map_flow", "t_persist", "t_xp", "t_death", "t_egg", "t_egg_ai", "t_relic_chain",
	"t_relic_ram", "t_relic_flint", "t_relic_frost", "t_relic_nest", "t_relic_mud", "t_relic_build", "t_elite_relic", "t_battle_relic", "t_boss_relic",
	"t_shop", "t_shop_match", "t_chest_match", "t_drop_match", "t_event", "t_chest_camp", "t_recruit", "t_hatch_unlock", "t_multi_undo", "t_golem", "t_bogking"]

var t: Object
var db: Dictionary

func run(main: Object) -> void:
	t = main
	db = Db.get_data()
	Unlock.path = "user://test_progress.json"
	if FileAccess.file_exists(Unlock.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Unlock.path))
	for n in NAMES:
		var before: int = t.fails
		call(n)
		print(("PASS " if t.fails == before else "FAIL ") + n)
	db.config.difficulty = "normal"

func ok(c: bool, m: String) -> void:
	t.check(c, m)

func U(s, id):
	return Rules.unit(s, id)

func mods(s, relics: Array) -> void:
	s.team_mods = {"player": Mods.merge(db, relics)}

func t_map():
	var types := {}
	var branch := false
	for seed in range(1, 31):
		var r := Run.new_run("hero", "normal", seed)
		var ns: Array = r.map.nodes
		ok(ns[-1].type == "boss" and ns[-1].next.is_empty(), "最后是 Boss")
		for n in ns:
			types[n.type] = true
			if n.type != "boss":
				ok(not n.next.is_empty(), "节点都有出路")
				for x in n.next:
					ok(ns[x].row == n.row + 1, "边只连下一行")
			if n.next.size() >= 2:
				branch = true
			if n.row == 0:
				ok(n.type == "battle", "首行是战斗")
			if n.row == int(db.run.map.rows) - 1:
				ok(n.type == "camp", "Boss 前是营地")
			if n.row < int(db.run.map.no_elite_before):
				ok(n.type != "elite", "前两行无精英")
		ok(r.theme == "outskirts", "第1层是郊外")
		ok(ns.any(func(n): return n.type == "shop"), "每张图至少一个商店")
		if int(db.run.floors[0].map.get("min_shop", 0)) >= 2 and r.floor == 1:
			ok(ns.filter(func(n): return n.type == "shop").size() >= 2, "一层至少两家店")
		if int(db.run.floors[0].map.get("min_chest", 0)) >= 1 and r.floor == 1:
			ok(ns.filter(func(n): return n.type == "chest").size() >= 1, "一层至少一只宝箱")
		if int(db.run.floors[0].map.get("min_event", 0)) >= 1 and r.floor == 1:
			ok(ns.filter(func(n): return n.type == "event").size() >= 1, "一层至少一个事件")
		if bool(db.run.floors[0].map.get("chest_per_path", false)) and r.floor == 1:
			var by_id := {}
			for n2 in ns:
				by_id[n2.id] = n2
			for start in ns:
				if int(start.row) != 0:
					continue
				var stack: Array = [start.id]
				var seen := {}
				var path: Array = []
				while not stack.is_empty():
					var id: int = stack.pop_back()
					if seen.has(id):
						continue
					seen[id] = true
					var nn: Dictionary = by_id[id]
					path.append(nn)
					for nxt in nn.next:
						if by_id.has(nxt):
							stack.append(nxt)
				ok(path.any(func(n3): return n3.type == "chest"), "一层每条路有宝箱")
				if bool(db.run.floors[0].map.get("shop_per_path", false)):
					ok(path.any(func(n3): return n3.type == "shop"), "一层每条路有店")
				if bool(db.run.floors[0].map.get("event_per_path", false)):
					ok(path.any(func(n3): return n3.type == "event"), "一层每条路有事件")
		var elites: Array = ns.filter(func(n): return n.type == "elite")
		ok(elites.size() <= int(db.run.floors[0].map.get("max_elite", 99)), "第1层精英不超过上限")
		ok(r.party.size() == 1 + int(db.run.start_companions) and db.units[r.party[1].tpl].get("companion", false), "开局随行者来自 companion")
	ok(branch, "有分叉路线")
	for k in ["battle", "elite", "shop", "chest", "event", "camp", "boss"]:
		ok(types.has(k), "出现节点类型 " + k)
	ok(Run.new_run("hero", "normal", 7).map == Run.new_run("hero", "normal", 7).map, "同种子同地图")
	var th := {}
	for seed in 20:
		th[Run.new_run("hero", "normal", seed).theme] = true
	ok(th.size() == 1 and th.has("outskirts"), "第1层只有郊外")
	var th2 := {}
	for seed in 20:
		var q := Run.new_run("hero", "normal", seed)
		Run.next_floor(q)
		th2[q.theme] = true
	ok(th2.size() == 2 and th2.has("ruins") and th2.has("wetland"), "第2层废墟/湿地都会出现")
	if bool(db.run.floors[1].get("map", {}).get("shop_per_path", false)):
		for seed in range(1, 21):
			var q2 := Run.new_run("hero", "normal", seed)
			Run.next_floor(q2)
			var ns2: Array = q2.map.nodes
			ok(ns2.any(func(n): return n.type == "shop"), "二层至少一家店")
			var by2 := {}
			for n2 in ns2:
				by2[n2.id] = n2
			for start in ns2:
				if int(start.row) != 0:
					continue
				var stack2: Array = [start.id]
				var seen2 := {}
				var path2: Array = []
				while not stack2.is_empty():
					var id2: int = stack2.pop_back()
					if seen2.has(id2):
						continue
					seen2[id2] = true
					var nn2: Dictionary = by2[id2]
					path2.append(nn2)
					for nxt2 in nn2.next:
						if by2.has(nxt2):
							stack2.append(nxt2)
				ok(path2.any(func(n3): return n3.type == "shop"), "二层每条路有店")
				if bool(db.run.floors[1].get("map", {}).get("chest_per_path", false)):
					ok(path2.any(func(n3): return n3.type == "chest"), "二层每条路有宝箱")
				if bool(db.run.floors[1].get("map", {}).get("event_per_path", false)):
					ok(path2.any(func(n3): return n3.type == "event"), "二层每条路有事件")
		if int(db.run.floors[1].get("map", {}).get("min_chest", 0)) >= 1:
			for seed in range(1, 21):
				var qc := Run.new_run("hero", "normal", seed)
				Run.next_floor(qc)
				ok(qc.map.nodes.filter(func(n): return n.type == "chest").size() >= 1, "二层至少一只宝箱")
		if int(db.run.floors[1].get("map", {}).get("min_event", 0)) >= 1:
			for seed in range(1, 21):
				var qe := Run.new_run("hero", "normal", seed)
				Run.next_floor(qe)
				ok(qe.map.nodes.filter(func(n): return n.type == "event").size() >= 1, "二层至少一个事件")
	if bool(db.run.floors[2].get("map", {}).get("shop_per_path", false)):
		for seed in range(1, 21):
			var q3 := Run.new_run("hero", "normal", seed)
			Run.next_floor(q3)
			Run.next_floor(q3)
			var ns3: Array = q3.map.nodes
			ok(ns3.any(func(n): return n.type == "shop"), "三层至少一家店")
			var by3 := {}
			for n3 in ns3:
				by3[n3.id] = n3
			for start3 in ns3:
				if int(start3.row) != 0:
					continue
				var stack3: Array = [start3.id]
				var seen3 := {}
				var path3: Array = []
				while not stack3.is_empty():
					var id3: int = stack3.pop_back()
					if seen3.has(id3):
						continue
					seen3[id3] = true
					var nn3: Dictionary = by3[id3]
					path3.append(nn3)
					for nxt3 in nn3.next:
						if by3.has(nxt3):
							stack3.append(nxt3)
				ok(path3.any(func(n4): return n4.type == "shop"), "三层每条路有店")
				if bool(db.run.floors[2].get("map", {}).get("chest_per_path", false)):
					ok(path3.any(func(n4): return n4.type == "chest"), "三层每条路有宝箱")
				if bool(db.run.floors[2].get("map", {}).get("event_per_path", false)):
					ok(path3.any(func(n4): return n4.type == "event"), "三层每条路有事件")
		if int(db.run.floors[2].get("map", {}).get("min_chest", 0)) >= 1:
			for seed in range(1, 21):
				var qc3 := Run.new_run("hero", "normal", seed)
				Run.next_floor(qc3)
				Run.next_floor(qc3)
				ok(qc3.map.nodes.filter(func(n): return n.type == "chest").size() >= 1, "三层至少一只宝箱")
		if int(db.run.floors[2].get("map", {}).get("min_event", 0)) >= 1:
			for seed in range(1, 21):
				var qe3 := Run.new_run("hero", "normal", seed)
				Run.next_floor(qe3)
				Run.next_floor(qe3)
				ok(qe3.map.nodes.filter(func(n): return n.type == "event").size() >= 1, "三层至少一个事件")

func t_map_flow():
	var r := Run.new_run("hero", "normal", 3)
	var first := Run.available(r)
	ok(not first.is_empty() and first.all(func(i): return Run.node(r, i).row == 0), "开局可选首行")
	var s: Dictionary = Rw.enter(r, first[0])
	ok(r.phase == "battle" and s.units.filter(func(u): return u.team == "player").size() == 1, "开局前几场只上主角")
	ok(s.get("pace") == "early", "开局是简化战场")
	ok(Run.available(r).is_empty(), "战斗中不能走图")
	for u in s.units:
		if u.team == "enemy":
			u.hp = 0
	s.over = "win"
	var g0: int = r.gold
	RB.finish(r, s)
	ok(r.phase == "map" and r.gold > g0, "战后回地图并得金币")
	ok(Run.available(r) == Run.node(r, first[0]).next, "只能走相连节点")

func _battle(seed := 3, diff := "normal") -> Array:
	var r := Run.new_run("hero", diff, seed)
	var s: Dictionary = Rw.enter(r, Run.available(r)[0])
	return [r, s]

func t_persist():
	var rs := _battle()
	var r: Dictionary = rs[0]
	var s: Dictionary = rs[1]
	var h = U(s, "hero")
	h.hp -= 5
	h.wounds = {"arm": 1}
	s.over = "win"
	RB.finish(r, s)
	ok(r.party[0].hp == r.party[0].max_hp - 5 and r.party[0].wounds.has("arm"), "HP/重伤延续到下一场")
	# 战场单位常无 wear/trial 键;旧写法 get 得 null 再写回 party,下局 nick_weapon 崩。
	ok(not r.party[0].has("wear") or typeof(r.party[0].wear) == TYPE_DICTIONARY, "战后 wear 不是 null")
	ok(not r.party[0].has("trial") or typeof(r.party[0].trial) == TYPE_DICTIONARY, "战后 trial 不是 null")
	# nick_weapon:wear 键在却是 null 时不崩,并擦掉脏键。
	var rs_n := _battle(4)
	var sn: Dictionary = rs_n[1]
	var un = U(sn, "hero")
	un.wear = null
	C.nick_weapon(sn, db, [], un)
	ok(not un.has("wear"), "nick_weapon 擦掉 null wear")
	# 战场缺 wear 键时 finish 不得覆盖队伍上已有的耐久表。
	var rs2 := _battle(5)
	var r2: Dictionary = rs2[0]
	var s2: Dictionary = rs2[1]
	r2.party[0].wear = {"rapier": 2}
	var h2 = U(s2, "hero")
	if h2.has("wear"):
		h2.erase("wear")
	s2.over = "win"
	RB.finish(r2, s2)
	ok(r2.party[0].has("wear") and typeof(r2.party[0].wear) == TYPE_DICTIONARY and int(r2.party[0].wear.get("rapier", 0)) == 2, "战场缺 wear 键时保留队伍原 wear")
	# 战场 wear=null 写回时从队伍擦掉,不留 null 键。
	var rs3 := _battle(6)
	var r3: Dictionary = rs3[0]
	var s3: Dictionary = rs3[1]
	U(s3, "hero").wear = null
	r3.party[0].wear = {"rapier": 1}
	s3.over = "win"
	RB.finish(r3, s3)
	ok(not r3.party[0].has("wear"), "战场 wear=null 写回时从队伍擦掉")
	# 战后 egg=null 擦键后,胜利抬头 member_line/status 不得因缺 egg 崩。
	var rs4 := _battle(7)
	var r4: Dictionary = rs4[0]
	var s4: Dictionary = rs4[1]
	s4.over = "win"
	RB.finish(r4, s4)
	ok(not r4.party[0].has("egg"), "战场 egg=null 写回时从队伍擦掉")
	var line4 := Sc.member_line(r4.party[0], r4)
	ok(not "持蛋" in line4, "缺 egg 键时 member_line 不崩且不写持蛋")
	ok(Sc.status(r4).contains(line4), "胜利 status 能拼队员行")
	r4.party[0].egg = {"tpl": "golem_juv", "floor": 1}
	ok("持蛋" in Sc.member_line(r4.party[0], r4), "有蛋仍写持蛋")
	r4.relics.append("nest")
	ok(Sc.status(r4).contains("持蛋"), "巢之护符+持蛋时 status 不崩")

func t_xp():
	var party := [{"id": "a"}, {"id": "b"}]
	var x := Xp.award(db, party, [{"team": "enemy", "xp": 10, "by": ["a"]}, {"team": "enemy", "xp": 4, "by": ["a"]}])
	ok(x.a == 14 and x.b == 7, "参与击杀拿全额,未参与保底一半 %s" % x)
	var r := Run.new_run("hero", "normal", 1)
	var u: Dictionary = r.party[0]
	var hp0: int = u.max_hp
	var ups := Xp.gain(db, u, int(db.run.xp.levels[2]))
	ok(ups == 2 and u.level == 3 and u.max_hp == hp0 + 6 and int(u.tree.points) == 4 and int(u.bonus.get("power", 0)) == 0, "升级加生命和属性点,不再白送力量")
	Xp.gain(db, u, 9999)
	ok(u.level == int(db.run.xp.cap), "等级上限")

func t_death():
	for d in ["easy", "normal", "hard"]:
		var rs := _battle(3, d)
		var r: Dictionary = rs[0]
		var s: Dictionary = rs[1]
		var mx: int = r.party[0].max_hp
		var n0: int = r.party.size()
		U(s, "hero").hp = 0
		s.over = "win"
		RB.finish(r, s)
		match d:
			"easy":
				ok(r.party[0].hp > 0 and r.party[0].max_hp == mx, "简单:倒下复活")
			"normal":
				ok(r.party[0].hp > 0 and r.party[0].max_hp == mx - int(db.config.wound.cap_loss), "普通:复活但扣上限")
			"hard":
				ok(r.party.size() == n0 - 1 and not r.party.any(func(u): return u.id == "hero"), "困难:永久死亡")
	var rs := _battle()
	for u in rs[1].units:
		if u.team == "player":
			u.hp = 0
	rs[1].over = "lose"
	RB.finish(rs[0], rs[1])
	ok(rs[0].phase == "lost", "全灭 = 本局失败")

func t_egg():
	var s: Dictionary = t.arena([["hero", Vector2i(6, 3)], ["giant", Vector2i(5, 3)], ["ally_tree", Vector2i(2, 2)]])
	var h = U(s, "hero")
	h.egg = "golem_juv"
	var ev := []
	s.actor = "giant"
	C.knock(s, db, ev, h, Vector2i(1, 0), 999)
	s.actor = ""
	ok(h.egg == null and s.ground_eggs.has(h.pos), "持蛋者撞墙:蛋掉在原地")
	var al = U(s, "ally_tree")
	h.pos = Vector2i(0, 0)
	al.pos = h.pos + Vector2i(0, 1)
	var c: Vector2i = s.ground_eggs.keys()[0]
	al.pos = c + Vector2i(-1, 0)
	Rules.apply(s, {"type": "move", "id": "ally_tree", "to": c})
	ok(al.egg == "golem_juv" and s.ground_eggs.is_empty(), "我方踩上拾取")
	db.run.egg.on_slam = "break"
	var s2: Dictionary = t.arena([["hero", Vector2i(7, 3)]])
	U(s2, "hero").egg = "x"
	C.knock(s2, db, [], U(s2, "hero"), Vector2i(1, 0), 999)
	ok(U(s2, "hero").egg == null and not s2.has("ground_eggs"), "break 模式:蛋碎")
	db.run.egg.on_slam = "drop"

func t_egg_ai():
	var s: Dictionary = t.arena([["hero", Vector2i(3, 0)], ["ally_tree", Vector2i(3, 7)], ["slime", Vector2i(3, 3)]])
	var foes := [U(s, "hero"), U(s, "ally_tree")]
	ok(AI.pick_target(s, db, U(s, "slime"), foes).id == "hero", "无蛋:打最近")
	U(s, "ally_tree").egg = "x"
	ok(AI.pick_target(s, db, U(s, "slime"), foes).id == "ally_tree", "敌人优先追持蛋者")

func t_relic_chain():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 0)], ["mage", Vector2i(3, 0)], ["slime", Vector2i(4, 1)]])
	var hp0: int = U(s, "slime").hp
	var s2: Dictionary = s.duplicate(true)
	t.skill(s, "hero", "bolt", Vector2i(3, 0))
	ok(U(s, "slime").hp == hp0, "无遗物:雷不连锁")
	mods(s2, ["chain"])
	t.skill(s2, "hero", "bolt", Vector2i(3, 0))
	ok(U(s2, "slime").hp < hp0, "连锁避雷针:额外雷击 1 个敌人")

func t_relic_ram():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 3)], ["mage", Vector2i(1, 3)]])
	var s2: Dictionary = s.duplicate(true)
	t.skill(s, "hero", "strike", Vector2i(1, 3))
	mods(s2, ["ram"])
	t.skill(s2, "hero", "strike", Vector2i(1, 3))
	ok(U(s2, "mage").pos.x == U(s, "mage").pos.x + 1, "攻城锤:击退 +1 格 %d vs %d" % [U(s2, "mage").pos.x, U(s, "mage").pos.x])

func t_relic_flint():
	var s: Dictionary = t.arena([["hero", Vector2i(5, 3)], ["mage", Vector2i(6, 3)]])
	Board.tile(s, Vector2i(7, 3)).type = "wall"
	mods(s, ["flint"])
	var r: Dictionary = t.skill(s, "hero", "strike", Vector2i(6, 3))
	ok(r.ev.any(func(e): return e.t == "text" and e.s == "撞出火花!") and int(U(s, "mage").temp) > 0, "燧石:撞墙点燃")
	var s2: Dictionary = t.arena([["hero", Vector2i(5, 3)], ["mage", Vector2i(6, 3)]])
	Board.tile(s2, Vector2i(7, 3)).type = "wall"
	mods(s2, ["flint"])
	s2.actor = "mage"
	C.knock(s2, db, [], U(s2, "hero"), Vector2i(-1, 0), 999)
	ok(int(U(s2, "hero").temp) == 0, "燧石只对敌人生效")

func t_relic_frost():
	var s: Dictionary = t.arena([["hero", Vector2i(1, 2)], ["mage", Vector2i(3, 3)]])
	mods(s, ["frost"])
	t.skill(s, "hero", "splash", Vector2i(3, 3))
	ok(C.has(s, U(s, "mage"), "frozen") and Board.tile(s, Vector2i(3, 3)).type == "ice", "霜之心:泼水即冻结")

func t_relic_nest():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 0)]])
	var h = U(s, "hero")
	h.egg = "x"
	mods(s, ["nest"])
	C.expose(s, db, [], h)
	ok(not C.has(s, h, "exposed"), "巢之护符:持蛋者不进破绽")
	h.egg = null
	C.expose(s, db, [], h)
	ok(C.has(s, h, "exposed"), "不持蛋照常破绽")

func t_relic_mud():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 3)]])
	for x in range(1, 8):
		Board.tile(s, Vector2i(x, 3)).type = "mud"
	for y in s.h:
		if y != 3:
			for x in s.w:
				Board.tile(s, Vector2i(x, y)).type = "wall"
	var n0: int = Rules.move_cells(s, U(s, "hero")).size()
	mods(s, ["mudboots"])
	ok(Rules.move_cells(s, U(s, "hero")).size() > n0, "泥沼靴:泥地不减速")

func t_relic_build():
	var r := Run.new_run("hero", "normal", 3)
	r.relics = ["raincloud", "anvil", "kettle"]
	var s: Dictionary = Rw.enter(r, Run.available(r)[0])
	ok(s.units.all(func(u): return C.has(s, u, "wet")), "雨云瓶:开局全场湿")
	ok(int(s.team_mods.player.get("power_if_full_hp", 0)) == 2, "满血铁砧钩子写入 team_mods")
	U(s, "hero").hp -= 6
	s.over = "win"
	RB.finish(r, s)
	ok(r.party[0].hp == r.party[0].max_hp - 2 and not r.party[0].bonus.has("power"), "野营锅:战后回复;遗物属性不写回")

func t_elite_relic():
	var r := Run.new_run("hero", "normal", 3)
	var n := {"id": 0, "type": "elite", "row": 2}
	var s: Dictionary = RB.build(r, n)
	ok(s.units.filter(func(u): return u.team == "enemy").size() >= 2, "精英战")
	s.over = "win"
	var out: Dictionary = RB.finish(r, s)
	ok(out.relic != "" and out.relic in r.relics, "精英必掉一件遗物")
	ok(is_equal_approx(float(db.run.get("elite_relic2_chance", -1)), 0.0), "默认第二件概率 0")
	ok(out.relic2 == "" and r.relics.size() == 1, "默认精英只掉一件")
	# 开满第二件：两件都进包
	var r1 := Run.new_run("hero", "normal", 5)
	db.run.elite_relic2_chance = 1.0
	var s1: Dictionary = RB.build(r1, {"id": 0, "type": "elite", "row": 2})
	s1.over = "win"
	var o1: Dictionary = RB.finish(r1, s1)
	ok(o1.relic != "" and o1.relic2 != "" and o1.relic2 in r1.relics and r1.relics.size() == 2, "概率1时精英掉两件")
	db.run.elite_relic2_chance = 0.0


func t_battle_relic():
	ok(is_equal_approx(float(db.run.get("battle_relic_chance", -1)), 0.0), "默认普通战不掉遗物")
	ok(is_equal_approx(float(db.run.get("chest_relic_chance", -1)), 0.45), "宝箱遗物仍可能")
	var r0 := Run.new_run("hero", "normal", 4)
	var s0: Dictionary = RB.build(r0, {"id": 0, "type": "battle", "row": 1})
	s0.over = "win"
	var o0: Dictionary = RB.finish(r0, s0)
	ok(o0.relic == "" and r0.relics.is_empty(), "默认普通战不掉遗物")
	# 临时开满仍能掉(数据开关还在)
	var r := Run.new_run("hero", "normal", 3)
	db.run.battle_relic_chance = 1.0
	var n := {"id": 0, "type": "battle", "row": 1}
	var s: Dictionary = RB.build(r, n)
	s.over = "win"
	var out: Dictionary = RB.finish(r, s)
	ok(out.relic != "" and out.relic in r.relics and out.relic2 == "", "概率1时普通战掉一件")
	db.run.battle_relic_chance = 0.0

func t_boss_relic():
	var r := Run.new_run("hero", "normal", 7)
	var before: int = r.relics.size()
	var s: Dictionary = RB.build(r, {"id": 0, "type": "boss", "row": 5})
	ok(s.node == "boss", "Boss 战")
	s.over = "win"
	var out: Dictionary = RB.finish(r, s)
	ok(out.relic != "" and out.relic in r.relics and r.relics.size() == before + 1, "Boss 战后必多一件遗物")
	ok(r.phase == "drop" or r.phase == "learn", "仍进掉落/学技流程")
	var drops: Array = r.pending.get("drops", [])
	if drops.is_empty():
		drops = r.pending.get("after_payload", {}).get("drops", [])
	ok(not drops.is_empty() and drops.any(func(d): return d.kind == "equip") and drops.any(func(d): return d.kind == "relic"), "三选一仍含装备与遗物")
	# 选装备不覆盖已给的必掉遗物
	var kept: String = out.relic
	if r.phase == "learn":
		ok(kept in r.relics, "学技插队时必掉遗物已在包里")
	else:
		ok(Rw.choose_drop(r, 0, "hero") and kept in r.relics, "三选一选装备后必掉遗物仍在")

func t_shop_match():
	var r := Run.new_run("hero", "normal", 5)
	r.relics = ["wet_bolt"]
	var hit := false
	var all_match := true
	for i in 30:
		var st: Array = Rw.shop_stock(r, "mm%d" % i)
		var has_match := st.any(func(it): return it.kind == "relic" and it.get("match", false))
		if not has_match:
			all_match = false
		for it in st:
			if it.kind != "relic" or not it.get("match", false):
				continue
			hit = true
			var base := Rw.scaled_price(r, int(db.run.shop.price.relic))
			var expect := maxi(1, roundi(float(base) * float(db.run.shop.match_mult)))
			ok(int(it.price) == expect, "同系遗物按 match_mult 计价")
			break
	ok(hit and all_match, "持有湿雷符后每家店第一件必出同系优惠")

func t_chest_match():
	var Bias = load("res://core/relic_bias.gd")
	var owned_tags: Dictionary = Bias.owned_relic_tags({"relics": ["wet_bolt"]})
	ok(not owned_tags.is_empty(), "湿雷符有 tags")
	var all_ok := true
	for i in 40:
		var r := Run.new_run("hero", "normal", 5 + i)
		r.relics = ["wet_bolt"]
		var before: Array = r.relics.duplicate()
		var got: String = Rw.give_random_relic(r, "cm%d" % i)
		if got == "":
			all_ok = false
			break
		var tags: Array = db.relics.get(got, {}).get("tags", [])
		var is_match: bool = tags.any(func(t): return int(owned_tags.get(t, 0)) > 0)
		if not is_match or got in before or got not in r.relics:
			all_ok = false
			break
	ok(all_ok, "持有湿雷符后宝箱/战掉遗物硬保证同系")

func t_drop_match():
	var Bias = load("res://core/relic_bias.gd")
	var owned_tags: Dictionary = Bias.owned_relic_tags({"relics": ["wet_bolt"]})
	ok(not owned_tags.is_empty(), "湿雷符有 tags")
	var all_ok := true
	for i in 40:
		var r := Run.new_run("hero", "normal", 40 + i)
		r.relics = ["wet_bolt"]
		r.floor = 1
		r.theme = "outskirts"
		r.boss = "brigand"
		var opts: Array = Rw.drop_options(r)
		var relic_opts: Array = opts.filter(func(d): return d.kind == "relic")
		if relic_opts.is_empty():
			all_ok = false
			break
		var rid: String = str(relic_opts[0].id)
		var tags: Array = db.relics.get(rid, {}).get("tags", [])
		var is_match: bool = tags.any(func(tg): return int(owned_tags.get(tg, 0)) > 0)
		if not is_match or rid == "wet_bolt":
			all_ok = false
			break
	ok(all_ok, "持有湿雷符后 Boss 掉落遗物硬保证同系")

func t_shop():
	var r := Run.new_run("hero", "normal", 5)
	r.at = 0
	r.pending = {"stock": Rw.shop_stock(r, "x")}
	var st: Array = r.pending.stock
	ok(st.any(func(i): return i.kind == "relic") and st.any(func(i): return i.kind == "equip") and st.any(func(i): return i.kind == "heal"), "一层商店:装备/遗物/治疗")
	ok(not st.any(func(i): return i.kind == "scroll") and not st.any(func(i): return i.kind == "gem"), "一层商店不上架技能书/宝石")
	var ri := st.find(st.filter(func(i): return i.kind == "relic")[0])
	r.gold = 10
	ok(not Rw.buy(r, ri), "钱不够不能买")
	r.gold = 200
	ok(Rw.buy(r, ri) and r.gold == 200 - int(db.run.shop.price.relic) and st[ri].id in r.relics, "买遗物扣钱")
	ok(not Rw.buy(r, ri), "已售出")
	var u: Dictionary = r.party[0]
	var ei := st.find(st.filter(func(i): return i.kind == "equip")[0])
	ok(not Rw.buy(r, ei) and Rw.buy(r, ei, u.id) and st[ei].id in u.equip, "装备需指定队员")
	r.floor = 3
	var st2: Array = Rw.shop_stock(r, "x2")
	ok(st2.any(func(i): return i.kind == "scroll") and st2.any(func(i): return i.kind == "gem"), "三层货架才上技能书与宝石")
	var si := st2.find(st2.filter(func(i): return i.kind == "scroll")[0])
	r.pending = {"stock": st2}
	u.skills.erase(st2[si].id)
	ok(Rw.buy(r, si, u.id) and st2[si].id in u.skills, "技能书教会技能")

func _event(r: Dictionary, id: String) -> void:
	r.pending = {"id": id, "plan": preload("res://core/events.gd").plan(r, id)}
	r.phase = "event"

func t_event():
	var r := Run.new_run("hero", "normal", 5)
	r.gold = 10
	_event(r, "merchant")
	ok(not Rw.can_choose(r, 0), "金币不足不可选")
	var mx: int = r.party[0].max_hp
	var res: Dictionary = Rw.choose_event(r, 1)
	ok(r.gold == 40 and r.party[0].max_hp == mx - 2 and r.phase == "map", "抢劫:+30 金,上限 -2")
	ok(res.gold == [10, 40] and res.cap[r.party[0].id] == [mx, mx - 2], "结果明细:金币与上限变化")
	_event(r, "altar")
	var promised: Array = r.pending.plan[0].relics
	ok(promised.size() == 1, "选之前就定好是哪个遗物")
	var hp0: int = r.party[0].hp
	var o: Dictionary = Rw.choose_event(r, 0)
	ok(o.relics == promised and promised[0] in r.relics and r.party[0].hp == hp0 - 4, "祭坛:献血换的正是预告的遗物")

func t_chest_camp():
	var r := Run.new_run("hero", "normal", 5)
	r.map.nodes[0].type = "chest"
	var g0: int = r.gold
	Rw.enter(r, 0)
	ok(r.phase == "chest" and r.gold > g0, "宝箱给金币")
	Rw.leave(r)
	var u: Dictionary = r.party[0]
	u.max_hp -= 3
	u.hp = 2
	u.wounds = {"leg": 1}
	r.pending = {}
	Rw.camp(r, "rest")
	ok(u.hp > 2 and u.max_hp == u.base_hp - 3, "营地休息回血")
	Rw.camp(r, "mend")
	ok(u.max_hp == u.base_hp and u.wounds.is_empty(), "营地疗伤恢复上限")

func t_recruit():
	var r := Run.new_run("hero", "normal", 5)
	ok(Rw.recruit_options(r).size() == int(db.run.recruit_choices), "招募 3 选 1")
	ok(not Rw.recruit_options(r).any(func(k): return r.party.any(func(u): return u.tpl == k)), "候选不含已在队伍的")
	while Run.party_count(r) < 4:
		Run.add_member(r, Run.recruitables(r)[0])
	ok(Rw.recruit_options(r).is_empty(), "满 4 人不再招募")
	Run.add_member(r, "golem_juv")
	ok(Run.party_count(r) == 4 and r.party.size() == 5, "幼体不占名额")

func t_hatch_unlock():
	var r := Run.new_run("hero", "normal", 2)
	ok(r.theme == "outskirts" and r.boss == "brigand", "第1层郊外+无赖头目")
	r.pending = {"drops": Rw.drop_options(r)}
	r.phase = "drop"
	var kinds: Array = r.pending.drops.map(func(d): return d.kind)
	ok(kinds == ["equip", "relic", "egg"], "Boss 掉落三选一 %s" % [kinds])
	ok(not Rw.choose_drop(r, 2), "蛋要指定持有者")
	ok(Rw.choose_drop(r, 2, "hero") and r.party[0].egg.tpl == "brigand_juv" and r.phase == "recruit", "选蛋 -> 招募")
	var opts: Array = r.pending.recruits
	Rw.recruit(r, opts[0])
	ok(r.phase == "cleared" and r.party.any(func(u): return u.tpl == opts[0]), "招募入队")
	ok(not r.party.any(func(u): return u.tpl == "brigand_juv") and r.party[0].egg != null and r.pending.waiting == ["hero"], "本层得到的蛋本层不孵化")
	var unl: Array = r.pending.unlocked
	r.party[0].hp = 1
	var mx: int = r.party[0].max_hp
	var fh: Dictionary = Rw.continue_run(r)
	ok(r.party[0].hp == 1 + int(ceil(mx * db.run.floor_heal_ratio)) and fh.hp.has("hero"), "进入下一层回复 floor_heal_ratio×上限 %s" % [fh])
	ok(r.floor == 2 and r.theme in db.run.floors[1].themes and r.phase == "map" and r.map.nodes[-1].type == "boss", "进入第2层(废墟/湿地)")
	ok(db.units[r.boss].get("boss", false) and r.boss in db.themes[r.theme].bosses, "第2层 Boss 来自该主题")
	r.pending = {"drops": Rw.drop_options(r)}
	Rw.choose_drop(r, 0, "hero")
	if r.phase == "recruit":
		Rw.recruit(r, "")
	ok(r.phase == "cleared" and r.party.any(func(u): return u.tpl == "brigand_juv") and r.party[0].egg == null, "第2层通关时孵化上一层的蛋")
	ok(r.floor == 2, "第2层通关还不是整局结束")
	Rw.continue_run(r)
	ok(r.floor == 3 and r.theme in db.run.floors[2].themes, "进入第3层(古战场/冰原)")
	r.pending = {"drops": Rw.drop_options(r)}
	ok(r.pending.drops.all(func(d): return d.kind != "egg") and Rw.recruit_options(r).is_empty(), "最终层:不掉蛋、不招募")
	Rw.choose_drop(r, 0, "hero")
	if r.phase == "recruit":
		Rw.recruit(r, "")
	ok(r.phase == "victory", "第3层通关 = 整局通关")
	ok(not "hero_dwarf" in unl and not "hero_dwarf" in Unlock.load_progress().unlocked, "开局已可选的角色通关不再重复解锁")
	ok(Unlock.start_options().any(func(o): return o.tpl == "hero_dwarf" and not o.locked), "矮人在开局列表且可点")
	ok(not "hero_dragon" in Unlock.load_progress().unlocked, "龙人仍未写入进度(需通关湿地)")

func t_multi_undo():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 0)], ["ally_tree", Vector2i(2, 0)], ["giant", Vector2i(7, 7)]])
	Rules.apply(s, {"type": "move", "id": "hero", "to": Vector2i(0, 2)})
	Rules.apply(s, {"type": "move", "id": "ally_tree", "to": Vector2i(1, 0)})
	ok(Rules.can_undo(s, "hero") and Rules.can_undo(s, "ally_tree"), "每个单位各自可撤回")
	Rules.apply(s, {"type": "undo", "id": "hero"})
	ok(U(s, "hero").pos == Vector2i(0, 0) and U(s, "ally_tree").pos == Vector2i(1, 0), "撤回只影响该单位")
	Rules.apply(s, {"type": "move", "id": "hero", "to": Vector2i(2, 0)})
	Rules.apply(s, {"type": "undo", "id": "ally_tree"})
	ok(U(s, "ally_tree").pos == Vector2i(2, 0) or not Rules.can_undo(s, "ally_tree"), "原位被占不能撤回")
	var s2: Dictionary = t.arena([["hero", Vector2i(0, 0)], ["ally_tree", Vector2i(2, 0)], ["giant", Vector2i(7, 7)]])
	Rules.apply(s2, {"type": "move", "id": "hero", "to": Vector2i(0, 1)})
	ok(t.skill(s2, "ally_tree", "splash", Vector2i(2, 2)).ok, "队友行动")
	ok(not Rules.can_undo(s2, "hero"), "任何人行动后不能撤回")

func t_golem():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 3)], ["golem", Vector2i(4, 3)]])
	var g = U(s, "golem")
	g.facing = Vector2i(0, 1)
	var plan: Array = AI.plan(s, "golem")
	ok(not plan.any(func(a): return a.type == "face"), "魔像不再每次行动后免费转身")
	var last_dir: Vector2i = g.facing
	for a in plan:
		var p0: Vector2i = g.pos
		Rules.apply(s, a)
		if a.type == "move" and g.pos != p0:
			last_dir = g.facing
		elif a.type == "skill" and a.target != p0:
			last_dir = Board.toward(p0, a.target)
	ok(g.facing == last_dir, "面朝 = 最后一次实际移动/攻击方向")
	var s2: Dictionary = t.arena([["hero", Vector2i(3, 3)], ["golem", Vector2i(4, 3)]])
	U(s2, "golem").facing = Vector2i(-1, 0)
	var h0: int = U(s2, "golem").hp
	t.skill(s2, "hero", "strike", Vector2i(4, 3))
	ok(U(s2, "golem").hp == h0, "石面挡正面")
	var s3: Dictionary = t.arena([["hero", Vector2i(4, 2)], ["golem", Vector2i(4, 3)]])
	U(s3, "golem").facing = Vector2i(-1, 0)
	t.skill(s3, "hero", "strike", Vector2i(4, 3))
	ok(U(s3, "golem").hp < h0, "侧面能打")
	# 石面只挡正面物理近战:正面的远程魔法/元素照常命中,且远程被挡也绝不移动施法者(旧 bug:吸到石面前)
	for skn in ["bolt", "flame", "splash"]:
		var s4: Dictionary = t.arena([["hero", Vector2i(1, 3)], ["golem", Vector2i(4, 3)]])
		var g4 = U(s4, "golem")
		g4.facing = Vector2i(-1, 0)
		var hp4: int = g4.hp
		var r4: Dictionary = t.skill(s4, "hero", skn, g4.pos)
		ok(r4.ok and not r4.ev.any(func(e): return e.get("blocked", false)) and U(s4, "hero").pos == Vector2i(1, 3), "石面不挡正面远程 %s,施法者不被拉近" % skn)
		if skn != "splash":
			ok(g4.hp < hp4, "正面 %s 造成伤害" % skn)
	# 正面助跑近战被挡:助跑本身仍会移动(玩家自己的冲刺),但不造成伤害
	var s5: Dictionary = t.arena([["hero", Vector2i(1, 3)], ["golem", Vector2i(4, 3)]])
	U(s5, "golem").facing = Vector2i(-1, 0)
	var r5: Dictionary = t.skill(s5, "hero", "strike", Vector2i(4, 3))
	ok(r5.ev.any(func(e): return e.get("blocked", false)), "正面助跑近战被石面挡")
	# 通用盾规则:石面/盾/树皮盾都只挡正面近战,射击/投掷/魔法都穿过
	var gd = U(s5, "golem")
	for eq in ["stone_face", "shield", "bark_shield"]:
		gd.equip = [eq]
		var fr: Vector2i = gd.pos + gd.facing * 3
		ok(C.blocked(db, gd, gd.pos + gd.facing, db.skills.strike) and not C.blocked(db, gd, fr, db.skills.throw) \
			and not C.blocked(db, gd, fr, db.skills.shoot) and not C.blocked(db, gd, fr, db.skills.bolt), "%s 只挡正面近战" % eq)

func t_bogking():
	var s: Dictionary = t.arena([["hero", Vector2i(0, 3)], ["bogking", Vector2i(3, 3)]])
	var b = U(s, "bogking")
	b.hp -= 10
	C.set_status(s, db, [], b, "wet")
	var h0: int = b.hp
	t.skill(s, "hero", "bolt", b.pos)
	ok(b.hp > h0, "蟾王湿身吸收雷电回血")
	C.set_status(s, db, [], b, "wet")
	b.st.erase("wet")
	b.acted = false
	var plan: Array = AI.plan(s, "bogking")
	ok(not plan.is_empty(), "蟾王有行动")
	var s2: Dictionary = t.arena([["hero", Vector2i(0, 0)], ["bogking", Vector2i(3, 3)]])
	Rules.apply(s2, {"type": "skill", "id": "bogking", "skill": "mudwave", "target": Vector2i(3, 3)})
	ok(C.has(s2, U(s2, "bogking"), "wet"), "泥浪让自己保持湿身")
	var s3: Dictionary = t.arena([["hero", Vector2i(0, 0)], ["bogking", Vector2i(3, 3)]])
	Board.tile(s3, Vector2i(3, 3)).type = "mud"
	U(s3, "bogking").hp -= 5
	var hp1: int = U(s3, "bogking").hp
	Rules.end_round(s3)
	ok(U(s3, "bogking").hp == hp1 + 2, "泥地回血")
