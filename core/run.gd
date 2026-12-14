## 一局(roguelike 外层):建局、杀戮尖塔式节点图、进入节点。纯字典,确定性(局种子)。
## run.phase: map | battle | event | shop | drop | give | recruit | cleared | lost
extends RefCounted

const Db = preload("res://core/db.gd")
const Rng = preload("res://core/rng.gd")
const Spawn = preload("res://core/spawn.gd")

static func new_run(start_char: String, difficulty: String = "normal", rng_seed: int = 1, theme: String = "") -> Dictionary:
	var db := Db.get_data()
	db.config.difficulty = difficulty
	var r := Rng.make(rng_seed, "theme")
	var run := {"seed": rng_seed, "difficulty": difficulty, "theme": theme if theme != "" else Rng.pick(r, db.run.floors[0].themes),
		"floor": 1, "at": -1, "visited": [], "party": [], "relics": [], "gems": [], "gold": int(db.run.gold.start),
		"phase": "map", "pending": {}, "log": [], "boss": "",
		"battles_done": 0, "seen_elite": false}
	add_member(run, start_char)
	var pool := recruitables(run).filter(func(k): return db.units[k].get("companion", false))
	for t in Rng.sample(Rng.make(rng_seed, "companion"), pool, int(db.run.start_companions)):
		add_member(run, t)
	run.map = gen_map(db, run)
	run.boss = Rng.pick(Rng.make(rng_seed, "boss"), db.themes[run.theme].bosses)
	return run

static func floor_count() -> int:
	return Db.get_data().run.floors.size()

## 进入下一层:主题从该层主题池随机,重新生成节点图与 Boss。
static func next_floor(run: Dictionary, theme: String = "") -> void:
	var db := Db.get_data()
	run.floor += 1
	var fl: Dictionary = db.run.floors[run.floor - 1]
	run.theme = theme if theme != "" else Rng.pick(Rng.make(run.seed, "theme%d" % run.floor), fl.themes)
	run.map = gen_map(db, run)
	run.boss = Rng.pick(Rng.make(run.seed, "boss%d" % run.floor), db.themes[run.theme].bosses)
	run.at = -1
	run.visited = []
	run.pending = {}
	run.erase("shop_tax")
	for u in run.party:
		u.erase("mind")
	run.phase = "map"

static func gold_mult(run: Dictionary) -> float:
	return float(Db.get_data().run.floors[run.floor - 1].get("gold_mult", 1.0))

## 遗物倍率钩子连乘(没有则 1)。gold_gain_mult / shop_price_mult / camp_heal_mult / hurt_heal_mult。
static func hook_mult(run: Dictionary, key: String) -> float:
	var m := 1.0
	var relics: Dictionary = Db.get_data().relics
	for rid in run.get("relics", []):
		var h: Dictionary = relics.get(rid, {}).get("hooks", {})
		if h.has(key):
			m *= float(h[key])
	return m

## 遗物整数钩子相加(没有则 0)。repair_bonus 等。
static func hook_sum(run: Dictionary, key: String) -> int:
	var n := 0
	var relics: Dictionary = Db.get_data().relics
	for rid in run.get("relics", []):
		n += int(relics.get(rid, {}).get("hooks", {}).get(key, 0))
	return n

## 布尔钩子,任一持有即为真。camp_repair_half 等营地规则。
static func hook_flag(run: Dictionary, key: String) -> bool:
	var relics: Dictionary = Db.get_data().relics
	for rid in run.get("relics", []):
		if relics.get(rid, {}).get("hooks", {}).get(key, false):
			return true
	return false

## 浮点钩子取最大(没有则 default)。bench_xp 用这个,避免缺省被当成 1。
static func hook_max(run: Dictionary, key: String, default: float = 0.0) -> float:
	var m := default
	var relics: Dictionary = Db.get_data().relics
	for rid in run.get("relics", []):
		var h: Dictionary = relics.get(rid, {}).get("hooks", {})
		if h.has(key):
			m = maxf(m, float(h[key]))
	return m

## 战斗/宝箱金币:层倍率 × 遗物 gold_gain_mult,一次取整。
static func gold_gain(run: Dictionary, roll: int) -> int:
	return maxi(roundi(float(roll) * gold_mult(run) * hook_mult(run, "gold_gain_mult")), 0)

## debug 开局把 run.json 里的遗物套塞进背包(未知键跳过,不重复)。
static func apply_relic_kit(run: Dictionary, key: String) -> Array:
	var kit: Array = Db.get_data().run.get("debug", {}).get(key, [])
	var got := []
	for id in kit:
		var sid := str(id)
		if Db.get_data().relics.has(sid) and not sid in run.relics:
			run.relics.append(sid)
			note_relic(run, sid)
			got.append(sid)
	return got

## 加入队伍(全员出战)。返回新单位。一局里按起步套裁技能。
static func add_member(run: Dictionary, tpl: String) -> Dictionary:
	var u: Dictionary = Spawn.spawn({"units": run.party}, Db.get_data(), tpl, Vector2i.ZERO)
	preload("res://core/pace.gd").apply_starter(run, u)
	return u

static func party_count(run: Dictionary) -> int:
	return run.party.filter(func(u): return not Db.get_data().units[u.tpl].get("pet", false)).size()

## 可招募的模板(不在队伍中的 recruit 模板)。
static func recruitables(run: Dictionary) -> Array:
	var db := Db.get_data()
	var have: Array = run.party.map(func(u): return u.tpl)
	return db.units.keys().filter(func(k): return not k.begins_with("_") and db.units[k].get("recruit", false) and not k in have)

## 节点图:rows 行 × cols 列,paths 条路径逐行左/中/右移动,并集即节点与边;最后接 Boss。
static func gen_map(db: Dictionary, run: Dictionary) -> Dictionary:
	var m: Dictionary = db.run.map.duplicate(true)
	var fl: Dictionary = db.run.floors[run.floor - 1] if run.floor - 1 < db.run.floors.size() else {}
	if fl.has("map"):
		m.merge(fl.map, true)
	var r := Rng.make(run.seed, "map%d" % run.floor)
	var diff: Dictionary = db.difficulty[run.difficulty]
	var rows: int = int(m.rows)
	var cols: int = int(m.cols)
	var at := {}   # Vector2i(col,row) -> id
	var nodes := []
	var _edges := {}
	for p in int(m.paths):
		var c := r.randi_range(0, cols - 1)
		var prev := -1
		for row in rows:
			if row > 0:
				c = clampi(c + r.randi_range(-1, 1), 0, cols - 1)
			var key := Vector2i(c, row)
			if not at.has(key):
				at[key] = nodes.size()
				nodes.append({"id": nodes.size(), "row": row, "col": c, "type": "", "next": []})
			var id: int = at[key]
			if prev >= 0 and not id in nodes[prev].next:
				nodes[prev].next.append(id)
			prev = id
	@warning_ignore("integer_division")
	var boss := {"id": nodes.size(), "row": rows, "col": cols / 2, "type": "boss", "next": []}
	var gate := int(diff.get("no_elite_before", m.no_elite_before))
	if hook_flag(run, "early_elite"):
		gate = maxi(gate - 1, 1)
	for n in nodes:
		if n.row == rows - 1:
			n.next.append(boss.id)
		n.type = _node_type(m, r, n.row, rows, diff, gate)
	for g in m.get("guarantee", {}):
		if not nodes.any(func(n): return n.type == g):
			var cand: Array = nodes.filter(func(n): return n.type == "battle" and n.row >= int(m.guarantee[g]) and n.row < rows - 1)
			if cand.is_empty():
				cand = nodes.filter(func(n): return n.row >= 1 and n.row < rows - 1)
			if not cand.is_empty():
				Rng.pick(r, cand).type = g
	# min_shop: 至少这么多家店(把战斗改成店)。保证行仍用 guarantee.shop。
	var need_shop := int(m.get("min_shop", 0))
	var gate_shop := int(m.get("guarantee", {}).get("shop", 1))
	while nodes.filter(func(n): return n.type == "shop").size() < need_shop:
		var cand2: Array = nodes.filter(func(n): return n.type == "battle" and n.row >= gate_shop and n.row < rows - 1)
		if cand2.is_empty():
			break
		Rng.pick(r, cand2).type = "shop"
	var keep_chest := bool(m.get("chest_per_path", false))
	var want_event := bool(m.get("event_per_path", false))
	if bool(m.get("shop_per_path", false)):
		# 开了每路宝箱时店不再占宝箱,避免互相抢。早段仍可占事件。
		_spread_shops(nodes, r, gate_shop, rows, keep_chest, false)
	# min_chest / chest_per_path: 保证宝箱密度(商店之后跑)。
	var need_chest := int(m.get("min_chest", 0))
	var gate_chest := int(m.get("guarantee", {}).get("chest", 1))
	while nodes.filter(func(n): return n.type == "chest").size() < need_chest:
		var cand3: Array = nodes.filter(func(n): return n.type == "battle" and n.row >= gate_chest and n.row < rows - 1)
		if cand3.is_empty():
			break
		Rng.pick(r, cand3).type = "chest"
	if keep_chest:
		_spread_chests(nodes, r, gate_chest, rows, false)
		# 宝箱兜底可能占店,再铺一轮店(仍不占宝箱)。
		if bool(m.get("shop_per_path", false)):
			_spread_shops(nodes, r, gate_shop, rows, true, false)
	# min_event / event_per_path: 保证事件密度(店箱之后跑；瘦路径可暂占店箱再补铺)。
	var need_event := int(m.get("min_event", 0))
	var gate_event := int(m.get("guarantee", {}).get("event", 1))
	while nodes.filter(func(n): return n.type == "event").size() < need_event:
		var cand4: Array = nodes.filter(func(n): return n.type == "battle" and n.row >= gate_event and n.row < rows - 1)
		if cand4.is_empty():
			break
		Rng.pick(r, cand4).type = "event"
	if want_event:
		_spread_events(nodes, r, gate_event, rows)
		# 事件兜底可能暂占店/箱；补铺保事件(多余事件可让给店)。
		if keep_chest:
			_spread_chests(nodes, r, gate_chest, rows, true)
		if bool(m.get("shop_per_path", false)):
			_spread_shops(nodes, r, gate_shop, rows, keep_chest, true)
	# 后铺的店/箱/事件可能互相改掉,结束时再补齐全局最少数量。
	_top_up_count(nodes, rows, "shop", need_shop, gate_shop)
	_top_up_count(nodes, rows, "chest", need_chest, gate_chest)
	_top_up_count(nodes, rows, "event", need_event, gate_event)
	_cap_elites(nodes, m, diff)
	# 每路保证可能把中段战斗铺光。夜市铃要还能把一场战斗改成店。
	_keep_spare_battle(nodes, rows)
	if hook_flag(run, "night_shop"):
		_place_night_shop(nodes, r, rows)
	nodes.append(boss)
	if hook_flag(run, "fork_bait"):
		_spread_on(nodes)
	return {"nodes": nodes, "rows": rows, "cols": cols}

## 夜市铃:把一个中间战斗改成商店,让本层至少多出一间店。
static func _place_night_shop(nodes: Array, r: RandomNumberGenerator, rows: int) -> int:
	var cand: Array = nodes.filter(func(n): return str(n.type) == "battle" and int(n.row) >= 1 and int(n.row) < rows - 1)
	if cand.is_empty():
		cand = nodes.filter(func(n): return str(n.type) != "shop" and str(n.type) != "boss" and int(n.row) >= 1 and int(n.row) < rows - 1)
	if cand.is_empty():
		return -1
	var pick: Dictionary = Rng.pick(r, cand)
	pick.type = "shop"
	return int(pick.id)

## 难度与本层 map 表共同决定精英权重。gate 是精英最早行(难度优先,店铃会把它提前一档)。
static func _node_type(m: Dictionary, r: RandomNumberGenerator, row: int, rows: int, diff: Dictionary, gate: int) -> String:
	if row == 0:
		return m.first
	if row == rows - 1:
		return m.last
	var w: Dictionary = m.weights.duplicate()
	w.elite = roundi(float(w.elite) * float(diff.get("elite_weight_mult", 1.0)))
	return Rng.weighted(r, w, ["elite"] if row < gate else [])

## 每条从首行出发的路上尽量有一家店:优先战斗,兜底事件/箱/精英/中段营地(末行营地不占)。
static func _spread_shops(nodes: Array, r: RandomNumberGenerator, gate: int, rows: int, keep_chest: bool = false, keep_event: bool = false) -> void:
	# 稀有瘦路径几乎全营地/精英时,旧兜底(只事件/箱)铺不出店。
	var fb: Array = []
	if not keep_chest:
		fb.append("chest")
	if not keep_event:
		fb.append("event")
	fb.append_array(["elite", "camp"])
	_spread_type(nodes, r, gate, rows, "shop", ["battle"], fb)
	if keep_event:
		# 保至少一件事件:路上仍无店且事件≥2时,拿一件事件改店。
		_spread_shop_from_surplus_event(nodes, r, gate, rows)

## 每条路上尽量有一个宝箱(不抢店):路上没有就把战斗/事件改成宝箱。
static func _spread_chests(nodes: Array, r: RandomNumberGenerator, gate: int, rows: int, keep_event: bool = false) -> void:
	# 末路可占店;调用方随后再 _spread_shops 补回。
	var fb: Array = ["shop"] if keep_event else ["event", "shop"]
	_spread_type(nodes, r, gate, rows, "chest", ["battle"], fb)

## 每条路上尽量有一个事件:按战斗→精英→营地→多余店→多余箱逐级找,避免随机抽到店留下营地。
static func _spread_events(nodes: Array, r: RandomNumberGenerator, gate: int, rows: int) -> void:
	var tiers: Array = [["battle"], ["elite"], ["camp"], ["shop"], ["chest"]]
	var by_id := {}
	for n in nodes:
		by_id[n.id] = n
	for start in nodes:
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
			var n: Dictionary = by_id[id]
			path.append(n)
			for nxt in n.next:
				if by_id.has(nxt):
					stack.append(nxt)
		if path.any(func(n): return n.type == "event"):
			continue
		for tier in tiers:
			var cand: Array = path.filter(func(n): return n.type in tier and int(n.row) >= gate and int(n.row) < rows - 1)
			if cand.is_empty():
				continue
			# 店/箱只在路上已有≥2个时才占,尽量不破 per_path。无多余时仍可占唯一一个(调用方再补铺)。
			Rng.pick(r, cand).type = "event"
			break

## keep_event 补铺:路上无店且事件≥2时,只改「去掉后每条路过该点仍有事件」的点。
static func _spread_shop_from_surplus_event(nodes: Array, r: RandomNumberGenerator, gate: int, rows: int) -> void:
	var by_id := {}
	for n in nodes:
		by_id[n.id] = n
	var starts: Array = nodes.filter(func(n): return int(n.row) == 0)
	var paths: Array = []
	for start in starts:
		var stack: Array = [start.id]
		var seen := {}
		var path: Array = []
		while not stack.is_empty():
			var id: int = stack.pop_back()
			if seen.has(id):
				continue
			seen[id] = true
			var n: Dictionary = by_id[id]
			path.append(n)
			for nxt in n.next:
				if by_id.has(nxt):
					stack.append(nxt)
		paths.append(path)
	for path in paths:
		if path.any(func(n): return n.type == "shop"):
			continue
		var evs: Array = path.filter(func(n): return n.type == "event" and int(n.row) >= gate and int(n.row) < rows - 1)
		if evs.size() < 2:
			continue
		var safe: Array = []
		for e in evs:
			var ok := true
			for p2 in paths:
				if not p2.any(func(n): return n.id == e.id):
					continue
				var other := 0
				for n in p2:
					if n.type == "event" and n.id != e.id and int(n.row) >= gate and int(n.row) < rows - 1:
						other += 1
				if other < 1:
					ok = false
					break
			if ok:
				safe.append(e)
		if safe.is_empty():
			continue
		Rng.pick(r, safe).type = "shop"

## 通用:每条首行出发的路上保证有 want 类型节点。
static func _spread_type(nodes: Array, r: RandomNumberGenerator, gate: int, rows: int, want: String, prefer: Array, fallback: Array) -> void:
	var by_id := {}
	for n in nodes:
		by_id[n.id] = n
	for start in nodes:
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
			var n: Dictionary = by_id[id]
			path.append(n)
			for nxt in n.next:
				if by_id.has(nxt):
					stack.append(nxt)
		if path.any(func(n): return n.type == want):
			continue
		var cand: Array = path.filter(func(n): return n.type in prefer and int(n.row) >= gate and int(n.row) < rows - 1)
		if cand.is_empty():
			cand = path.filter(func(n): return n.type in fallback and int(n.row) >= gate and int(n.row) < rows - 1)
		if cand.is_empty():
			var all_ok: Array = []
			for t in prefer:
				all_ok.append(t)
			for t in fallback:
				if t not in all_ok:
					all_ok.append(t)
			cand = path.filter(func(n): return n.type in all_ok and int(n.row) >= 1 and int(n.row) < rows - 1)
		if cand.is_empty():
			continue
		Rng.pick(r, cand).type = want

## 压精英密度:全图上限 + 每条从首行出发的路径上限;超了的改成战斗。
static func _cap_elites(nodes: Array, m: Dictionary, diff: Dictionary) -> void:
	var max_map := maxi(0, int(m.get("max_elite", 99)) + int(diff.get("max_elite_add", 0)))
	var max_path := int(m.get("max_elite_per_path", 99))
	if max_map >= 99 and max_path >= 99:
		return
	var by_id := {}
	for n in nodes:
		by_id[n.id] = n
	# 单路:从每个首行节点 DFS 前进,路上精英超过上限则把靠后的改战斗。
	for start in nodes:
		if int(start.row) != 0:
			continue
		var stack: Array = [start.id]
		var seen := {}
		var elites: Array = []
		while not stack.is_empty():
			var id: int = stack.pop_back()
			if seen.has(id):
				continue
			seen[id] = true
			var n: Dictionary = by_id[id]
			if str(n.type) == "elite":
				elites.append(id)
			for nxt in n.next:
				if by_id.has(nxt):
					stack.append(nxt)
		while elites.size() > max_path:
			var drop_id: int = elites.pop_back()
			by_id[drop_id].type = "battle"
	# 全图再压一次。
	var all_e: Array = nodes.filter(func(n): return str(n.type) == "elite")
	all_e.sort_custom(func(a, b): return int(a.row) > int(b.row) or (int(a.row) == int(b.row) and int(a.id) > int(b.id)))
	while all_e.size() > max_map:
		var n2: Dictionary = all_e.pop_front()
		n2.type = "battle"

## 全局最少数量不够时,把中段战斗/精英/营地改成目标类型。不占末行营地。
static func _top_up_count(nodes: Array, rows: int, want: String, need: int, gate: int) -> void:
	if need <= 0:
		return
	var prefer: Array = ["battle", "elite", "camp"]
	while nodes.filter(func(n): return str(n.type) == want).size() < need:
		var cand: Array = nodes.filter(func(n): return str(n.type) in prefer and int(n.row) >= gate and int(n.row) < rows - 1)
		if cand.is_empty():
			break
		cand.sort_custom(func(a, b): return int(a.id) < int(b.id))
		cand[0].type = want

## 中段至少留一场战斗,让夜市铃还能再开一间店。末行营地不动。
static func _keep_spare_battle(nodes: Array, rows: int) -> void:
	for n in nodes:
		if str(n.type) == "battle" and int(n.row) >= 1 and int(n.row) < rows - 1:
			return
	var best: Dictionary = {}
	for n in nodes:
		if str(n.type) != "camp" or int(n.row) < 1 or int(n.row) >= rows - 1:
			continue
		if best.is_empty() or int(n.row) > int(best.row) or (int(n.row) == int(best.row) and int(n.id) > int(best.id)):
			best = n
	if not best.is_empty():
		best.type = "battle"

## 当前可前往的节点 id。
static func available(run: Dictionary) -> Array:
	if run.phase != "map":
		return []
	if int(run.at) < 0:
		return run.map.nodes.filter(func(n): return n.row == 0).map(func(n): return n.id)
	return run.map.nodes[int(run.at)].next.duplicate()

static func node(run: Dictionary, id: int) -> Dictionary:
	return run.map.nodes[id]

## 地图上画出来的类型。全图永远可见真实节点类型(选路本身是策略)。
## mist_sight 的 fog_sight 钩子留着但不影响揭雾;危险格多耗仍由 danger_tax 结算。
static func face_type(run: Dictionary, n: Dictionary) -> String:
	return str(n.get("type", ""))

static func _next_to_here(run: Dictionary, n: Dictionary) -> bool:
	if int(run.get("at", -1)) < 0:
		return int(n.get("row", -1)) == 0
	return int(n.get("id", -1)) in run.map.nodes[int(run.at)].next

## 店铃:看得见的商店节点标出这一档修理价。类型还是迷雾时不标。
static func shop_mark(run: Dictionary, n: Dictionary) -> String:
	if str(n.get("type", "")) != "shop" or not hook_flag(run, "bell_shop"):
		return ""
	if face_type(run, n) == "unknown":
		return ""
	return "修%d" % int(load("res://core/rewards.gd").piece_mend_price(run))

## 拿到会改地图的遗物时改当前这张图。遗物要已经在 run.relics 里。
static func note_relic(run: Dictionary, id: String) -> void:
	var h: Dictionary = Db.get_data().relics.get(id, {}).get("hooks", {})
	if h.get("early_elite", false):
		pull_early_elite(run)
	if h.get("fork_bait", false):
		spread_forks(run)
	if h.get("night_shop", false):
		add_night_shop(run)

static func note_relics(run: Dictionary, ids: Array) -> void:
	for id in ids:
		note_relic(run, str(id))

## 夜市铃:在未走过的战斗节点上再开一间店。
static func add_night_shop(run: Dictionary) -> int:
	if not hook_flag(run, "night_shop") or not run.has("map"):
		return -1
	var nodes: Array = run.map.nodes
	var visited: Array = run.get("visited", [])
	var cand: Array = []
	for n in nodes:
		if str(n.type) != "battle" or int(n.id) in visited:
			continue
		if int(n.row) <= 0:
			continue
		cand.append(n)
	if cand.is_empty():
		return -1
	var pick: Dictionary = cand[0]
	for n in cand:
		if int(n.id) < int(pick.id):
			pick = n
	pick.type = "shop"
	return int(pick.id)

## 把一格本来还不能出精英的战斗,改成可选路上的精英。已经有了就不再加。
static func pull_early_elite(run: Dictionary) -> int:
	if not hook_flag(run, "early_elite") or not run.has("map"):
		return -1
	var db := Db.get_data()
	var gate := int(db.difficulty[run.difficulty].get("no_elite_before", db.run.map.no_elite_before))
	var nodes: Array = run.map.nodes
	var ahead := {}
	for id in _ahead_ids(run):
		ahead[id] = true
	var visited: Array = run.get("visited", [])
	for n in nodes:
		if str(n.type) == "elite" and int(n.row) > 0 and int(n.row) < gate and not int(n.id) in visited:
			return -1
	var best := -1
	var best_row := 9999
	var loose := -1
	var loose_row := 9999
	for n in nodes:
		if str(n.type) != "battle" or int(n.id) in visited:
			continue
		var row := int(n.row)
		if row <= 0 or row >= gate or not ahead.has(int(n.id)):
			continue
		if row < loose_row or (row == loose_row and (loose < 0 or int(n.id) < loose)):
			loose = int(n.id)
			loose_row = row
		if not _on_branch(nodes, int(n.id)):
			continue
		if row < best_row or (row == best_row and (best < 0 or int(n.id) < best)):
			best = int(n.id)
			best_row = row
	var pick := best if best >= 0 else loose
	if pick >= 0:
		nodes[pick].type = "elite"
	return pick

static func _ahead_ids(run: Dictionary) -> Array:
	var seeds: Array = []
	if int(run.get("at", -1)) < 0:
		for n in run.map.nodes:
			if int(n.row) == 0:
				seeds.append(int(n.id))
	else:
		seeds = run.map.nodes[int(run.at)].next.duplicate()
	var seen := {}
	var q: Array = seeds.duplicate()
	var out: Array = []
	while not q.is_empty():
		var id: int = int(q.pop_front())
		if seen.has(id):
			continue
		seen[id] = true
		out.append(id)
		for nx in run.map.nodes[id].next:
			q.append(int(nx))
	return out

static func _on_branch(nodes: Array, id: int) -> bool:
	for n in nodes:
		if id in n.next and n.next.size() > 1:
			return true
	return false

## 每个事件节点多连一条下一行的岔,并记下这条岔会带出的地形。
static func spread_forks(run: Dictionary) -> void:
	if not hook_flag(run, "fork_bait") or not run.has("map"):
		return
	_spread_on(run.map.nodes)

static func _spread_on(nodes: Array) -> void:
	for n in nodes:
		if str(n.type) != "event" or n.has("bait_to"):
			continue
		var dest := -1
		for m in nodes:
			if int(m.row) != int(n.row) + 1:
				continue
			if int(m.id) in n.next or str(m.type) == "boss":
				continue
			if dest < 0 or int(m.id) < dest:
				dest = int(m.id)
		if dest < 0:
			continue
		n.next.append(dest)
		n.bait_to = dest
		n.bait_kind = "fire" if int(n.id) % 2 == 1 else "puddle"
