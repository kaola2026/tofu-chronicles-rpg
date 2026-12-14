## 战斗节点:由一局生成战场(主题地图+全员出战+敌人组),战后把 HP/重伤/经验/蛋写回队伍并按难度处理倒下。
extends RefCounted

const Db = preload("res://core/db.gd")
const Rng = preload("res://core/rng.gd")
const Spawn = preload("res://core/spawn.gd")
const Mapgen = preload("res://core/mapgen.gd")
const Mods = preload("res://core/mods.gd")
const Xp = preload("res://core/xp.gd")
const C = preload("res://core/combat.gd")
const Board = preload("res://core/board.gd")

const PERSIST := ["hp", "max_hp", "base_hp", "wounds", "disabled", "broken", "dented", "dent_scar", "equip", "skills", "level", "xp", "egg", "wear", "trial"]

## 进入战斗节点:生成战场 s,存进 run.battle。
static func build(run: Dictionary, n: Dictionary) -> Dictionary:
	var db := Db.get_data()
	var th: Dictionary = db.themes[run.theme]
	var r := Rng.make(run.seed, "battle%d_%d" % [run.floor, n.id])
	var Pace = preload("res://core/pace.gd")
	var tiles := Mapgen.tiles(db, th, r, Pace.tile_p(run, n))
	var s := {"round": 1, "w": int(th.map.w), "h": int(th.map.h), "tiles": tiles, "units": [], "over": "",
		"level": "run", "node": n.type, "team_mods": {"player": Mods.merge(db, run.relics), "enemy": Mods.merge(db, run.relics, "foe_hooks")}, "kills": [], "contrib": {},
		"pace": "early" if Pace.is_early_battle(run, n) else "full"}
	var party: Array = run.party.filter(func(u): return u.hp > 0)
	if not Pace.open(run, "party") and not party.is_empty():
		party = [party[0]]
	var pc := Mapgen.spawn_cells(s.w, s.h, false, party.size())
	for i in party.size():
		var u: Dictionary = party[i].duplicate(true)
		u.pos = pc[i]
		u.merge({"st": {}, "moved": false, "acted": false, "spent_move": 0, "cd": {}, "temp": 0, "mass_mod": 0, "split_done": false,
			"facing": Vector2i(0, -1)})
		if not u.has("dented"):
			u.dented = {}
		if s.team_mods.player.get("wet_slow", 0):
			u.wet_slow = int(s.team_mods.player.wet_slow)
		for rl in run.relics:
			var st: Dictionary = db.relics[rl].get("stats", {})
			for k in st:
				u.bonus[k] = int(u.bonus.get(k, 0)) + int(st[k])
		u.focus = preload("res://core/body.gd").focus_max(db, u)
		s.units.append(u)
	var foes: Array
	match n.type:
		"boss":
			foes = [run.boss] + th.boss_adds
		"elite":
			foes = Pace.pick_foes(run, n, th, r, Rng.pick(r, th.elites))
		_:
			foes = Pace.pick_foes(run, n, th, r, Rng.pick(r, th.groups))
	var ec := Mapgen.spawn_cells(s.w, s.h, true, foes.size())
	for i in foes.size():
		var eu: Dictionary = Spawn.spawn(s, db, foes[i], ec[i])
		Pace.apply_foe(run, n, eu)
	for st in s.team_mods.player.get("start_status", []):
		for u in s.units:
			C.set_status(s, db, [], u, st)
	for st in s.team_mods.player.get("start_team_status", []):
		for u in s.units:
			if u.team == "player":
				C.set_status(s, db, [], u, st)
	for st in s.team_mods.player.get("start_enemy_status", []):
		for u in s.units:
			if u.team == "enemy":
				C.set_status(s, db, [], u, st)
	for c in pc + ec:
		s.tiles[c.y][c.x].type = "floor" if db.tiles[s.tiles[c.y][c.x].type].tags.has("solid") else s.tiles[c.y][c.x].type
	_stamp_shed_yard(run, n, s, db)
	apply_mark(run, s, db)
	_apply_boon(run, s, db)
	_stamp_lane(run, s, db)
	_stamp_elite_elements(run, n, s, db)
	C.open_relics(s, db)
	run.battle = s
	if n.type in ["elite", "boss"]:
		run.seen_elite = true
	run.phase = "battle"
	return s

## 事件留下的下场印记。地形(烤干/火焰地板/冰)这一场就消耗。
## 湿身、破绽、临时力量技巧只打在本场上场的人身上;没上场的留到他上场的那一战。
static func apply_mark(run: Dictionary, s: Dictionary, db: Dictionary) -> void:
	if not run.has("mark"):
		return
	var mk: Dictionary = run.mark
	if mk.get("dry", false):
		for c in _ahead(s):
			var t: Dictionary = s.tiles[c.y][c.x]
			if t.type == "mud":
				t.type = "dirt"
				t.st = {}
			elif t.type == "puddle":
				t.type = "floor"
				t.st = {}
	var fire_left := int(mk.get("fire", 0))
	for c in _ahead(s):
		if fire_left <= 0:
			break
		if not _can_burn(s, db, c):
			continue
		var t: Dictionary = s.tiles[c.y][c.x]
		var dur: int = int(db.config.fire.get("floor_rounds", 1))
		var tags: Array = db.tiles[t.type].get("tags", [])
		if "flammable" in tags:
			dur += int(db.tiles[t.type].get("fuel", db.config.fire.get("fuel_extra", 1)))
		t.st["fire"] = s.round + dur
		fire_left -= 1
	var ice_left := int(mk.get("ice", 0))
	for c in _ahead(s):
		if ice_left <= 0:
			break
		var t: Dictionary = s.tiles[c.y][c.x]
		if t.type != "floor" or t.st.has("fire") or Board.unit_at(s, c) != null:
			continue
		t.type = "ice"
		t.st = {}
		ice_left -= 1
	var mud_left := int(mk.get("mud", 0))
	for c in _ahead(s):
		if mud_left <= 0:
			break
		var t: Dictionary = s.tiles[c.y][c.x]
		if t.type != "floor" or Board.unit_at(s, c) != null:
			continue
		t.type = "mud"
		t.st = {}
		mud_left -= 1
	var puddle_left := int(mk.get("puddle", 0))
	for c in _ahead(s):
		if puddle_left <= 0:
			break
		var t: Dictionary = s.tiles[c.y][c.x]
		if t.type != "floor" or Board.unit_at(s, c) != null:
			continue
		t.type = "puddle"
		t.st = {}
		puddle_left -= 1
	if int(mk.get("rods", 0)) > 0:
		_place_rods(s, int(mk.rods))
	var wet_left: Array = []
	for uid in mk.get("wet", []):
		var u = _player(s, str(uid))
		if u == null:
			wet_left.append(uid)
		else:
			C.set_status(s, db, [], u, "wet")
	var linger_all: Dictionary = mk.get("linger", {})
	var linger_left := {}
	var expose_left: Array = []
	for uid in mk.get("expose", []):
		var u = _player(s, str(uid))
		if u == null:
			expose_left.append(uid)
			if linger_all.has(str(uid)):
				linger_left[str(uid)] = int(linger_all[str(uid)])
		else:
			C.set_status(s, db, [], u, "exposed")
			var extra := int(linger_all.get(str(uid), 0))
			if extra > 0:
				u.st.exposed = int(u.st.exposed) + extra
	var temp_left := {}
	for uid in mk.get("temp", {}):
		var u = _player(s, str(uid))
		if u == null:
			temp_left[uid] = mk.temp[uid]
			continue
		var add: Dictionary = mk.temp[uid]
		for k in add:
			u.bonus[k] = int(u.bonus.get(k, 0)) + int(add[k])
	var eye_wide_left := ""
	if str(mk.get("eye_wide", "")) != "":
		var eu = _player(s, str(mk.eye_wide))
		if eu == null:
			eye_wide_left = str(mk.eye_wide)
		else:
			eu.eye_wide = 1.6
	var eye_shut_left := ""
	if str(mk.get("eye_shut", "")) != "":
		var su = _player(s, str(mk.eye_shut))
		if su == null:
			eye_shut_left = str(mk.eye_shut)
		else:
			su.eye_shut = true
	var seam_left := ""
	if str(mk.get("seam_wide", "")) != "":
		var smu = _player(s, str(mk.seam_wide))
		if smu == null:
			seam_left = str(mk.seam_wide)
		else:
			smu.seam_wide = 1.8
	var wrap_left := {}
	if typeof(mk.get("wrap", {})) == TYPE_DICTIONARY and str(mk.get("wrap", {}).get("uid", "")) != "":
		var wu = _player(s, str(mk.wrap.uid))
		if wu == null:
			wrap_left = mk.wrap
		else:
			wu.wrap = str(mk.wrap.kind)
	var gear_left := eye_wide_left != "" or eye_shut_left != "" or seam_left != "" or not wrap_left.is_empty()
	if wet_left.is_empty() and expose_left.is_empty() and temp_left.is_empty() and not gear_left:
		run.erase("mark")
	else:
		run.mark = {"wet": wet_left, "expose": expose_left, "temp": temp_left, "dry": false, "fire": 0, "ice": 0}
		if not linger_left.is_empty():
			run.mark.linger = linger_left
		if eye_wide_left != "":
			run.mark.eye_wide = eye_wide_left
		if eye_shut_left != "":
			run.mark.eye_shut = eye_shut_left
		if seam_left != "":
			run.mark.seam_wide = seam_left
		if not wrap_left.is_empty():
			run.mark.wrap = wrap_left

## 岔路饵:这条岔带进战场的一格导电水洼或火焰地板。用过就清掉。
static func _stamp_lane(run: Dictionary, s: Dictionary, db: Dictionary) -> void:
	var kind := str(run.get("lane", ""))
	if kind != "puddle" and kind != "fire":
		return
	var spot := Vector2i(-1, -1)
	for c in _ahead(s):
		if Board.unit_at(s, c) != null:
			continue
		var tile: Dictionary = s.tiles[c.y][c.x]
		if db.tiles[tile.type].get("tags", []).has("solid"):
			continue
		if kind == "puddle" and tile.type != "puddle":
			spot = c
			break
		if kind == "fire" and not tile.st.has("fire") and not tile.type in ["puddle", "mud", "ice", "snow"]:
			spot = c
			break
	if spot.x < 0:
		for c in _ahead(s):
			if Board.unit_at(s, c) != null:
				continue
			if db.tiles[s.tiles[c.y][c.x].type].get("tags", []).has("solid"):
				continue
			spot = c
			break
	if spot.x < 0:
		run.erase("lane")
		return
	var t: Dictionary = s.tiles[spot.y][spot.x]
	if kind == "puddle":
		t.type = "puddle"
		t.st = {}
	else:
		if t.type in ["puddle", "mud", "ice", "snow"]:
			t.type = "floor"
		t.st["fire"] = int(s.round) + int(db.config.fire.get("floor_rounds", 1))
	run.erase("lane")

## 前方:出生区以外的格子。我方在最下两行,敌方在最上两行,中间才铺。
static func _ahead(s: Dictionary) -> Array:
	var out := []
	for y in s.h:
		if y < 2 or y >= s.h - 2:
			continue
		for x in s.w:
			out.append(Vector2i(x, y))
	return out

static func _can_burn(s: Dictionary, db: Dictionary, c: Vector2i) -> bool:
	if Board.unit_at(s, c) != null:
		return false
	var t: Dictionary = s.tiles[c.y][c.x]
	if t.type in ["puddle", "mud", "ice", "snow"]:
		return false
	if db.tiles[t.type].get("tags", []).has("solid"):
		return false
	return not t.st.has("fire")

static func _player(s: Dictionary, id: String):
	for u in s.units:
		if u.id == id and u.team == "player" and u.hp > 0:
			return u
	return null

## 事件许诺的下场效果:风推、变轻、土墙、全队湿、易燃自燃、破绽窗口、敌方湿。用过即消。
static func _apply_boon(run: Dictionary, s: Dictionary, db: Dictionary) -> void:
	var b: Dictionary = run.get("boon", {})
	if b.is_empty():
		return
	if int(b.get("wind", 0)) > 0:
		s.wind_left = int(b.wind)
	var light := int(b.get("light", 0))
	var wet: bool = bool(b.get("wet", false))
	for u in s.units:
		if u.team != "player":
			continue
		if light > 0:
			u.mass_mod = int(u.get("mass_mod", 0)) - light
		if wet:
			C.set_status(s, db, [], u, "wet")
	if int(b.get("walls", 0)) > 0:
		_place_walls(s, int(b.walls))
	if b.get("kindle", false):
		s.kindle = true
	if float(b.get("exec", 0)) > 0.0:
		s.exec_extra = float(b.exec)
	if float(b.get("hot_extra", 0)) > 0.0:
		s.team_mods.player.hot_extra = float(s.team_mods.player.get("hot_extra", 0.0)) + float(b.hot_extra)
	if float(b.get("eye_aim", 0)) > float(s.team_mods.player.get("eye_scale", 1.0)):
		s.team_mods.player.eye_scale = float(b.eye_aim)
	if str(b.get("late", "")) != "":
		var late_u = _player(s, str(b.late))
		if late_u != null:
			late_u.late = 1
	if str(b.get("hot", "")) != "":
		var hot_u = _player(s, str(b.hot))
		if hot_u != null:
			hot_u.hot = true
	if b.get("wet_foe", false):
		for u2 in s.units:
			if u2.team == "enemy" and u2.hp > 0:
				C.set_status(s, db, [], u2, "wet")
	run.erase("boon")

## 事件立的避雷针:前方空地放下铜刃,连成一排就导电。没有主人,战完清掉,不收回背包。
static func _place_rods(s: Dictionary, n: int) -> void:
	var Track = preload("res://core/track.gd")
	var left := n
	for c in _ahead(s):
		if left <= 0:
			return
		var t: Dictionary = s.tiles[c.y][c.x]
		if t.type != "floor" or t.st.has("fire") or Board.unit_at(s, c) != null:
			continue
		Track.drop_item(s, [], c, "copper_dagger", "")
		left -= 1

## 下战开局的土墙:放在我方出生区上一行的中间,不占出生格。
static func _place_walls(s: Dictionary, n: int) -> void:
	var used := {}
	for u in s.units:
		used[u.pos] = true
	var spots: Array = []
	var y := int(s.h) - 3
	@warning_ignore("integer_division")
	for x in range(maxi(int(s.w) / 2 - 1, 0), int(s.w)):
		var c := Vector2i(x, y)
		if Board.inside(s, c) and not used.has(c):
			spots.append(c)
		if spots.size() >= n:
			break
	if spots.size() < n:
		for yy in range(int(s.h) - 1, -1, -1):
			for x2 in int(s.w):
				var c2 := Vector2i(x2, yy)
				if not Board.inside(s, c2) or used.has(c2) or c2 in spots:
					continue
				spots.append(c2)
				if spots.size() >= n:
					break
			if spots.size() >= n:
				break
	s.boon_walls = []
	for c3 in spots.slice(0, n):
		var t: Dictionary = Board.tile(s, c3)
		t.type = "wall"
		t.st = {}
		s.boon_walls.append(c3)

## 精英战偷偷埋可互动元素:水洼(湿/导电)、草木(易燃)、一格火焰地板。普战不动。
## 一层郊外主题本身没元素,法师没场景就打不出破绽;这里保证中场至少有几格能联动。
static func _stamp_elite_elements(_run: Dictionary, n: Dictionary, s: Dictionary, db: Dictionary) -> void:
	if str(n.get("type", "")) != "elite":
		return
	var need: Array = ["puddle", "puddle", "grass", "grass", "wood", "fire"]
	var free: Array = []
	for c in _ahead(s):
		if Board.unit_at(s, c) != null:
			continue
		var t0: Dictionary = s.tiles[c.y][c.x]
		if db.tiles[t0.type].get("tags", []).has("solid"):
			continue
		free.append(c)
	for i in need.size():
		if free.is_empty():
			return
		@warning_ignore("integer_division")
		var idx: int = mini(int((i + 1) * free.size() / (need.size() - i + 1)), free.size() - 1)
		var kind: String = need[i]
		if kind == "fire":
			var found := -1
			for j in free.size():
				var jj: int = (idx + j) % free.size()
				if _can_burn(s, db, free[jj]):
					found = jj
					break
			if found < 0:
				return
			idx = found
		var c: Vector2i = free[idx]
		free.remove_at(idx)
		var t: Dictionary = s.tiles[c.y][c.x]
		if kind == "fire":
			var dur: int = int(db.config.fire.get("floor_rounds", 1))
			var tags: Array = db.tiles[t.type].get("tags", [])
			if "flammable" in tags:
				dur += int(db.tiles[t.type].get("fuel", db.config.fire.get("fuel_extra", 1)))
			t.st["fire"] = int(s.round) + dur
		elif kind == "puddle":
			t.type = "puddle"
			t.st = {}
		else:
			t.type = kind
			t.st = {}

## 第2层精英战里有树精时,在他们邻格压干木/干草,方便弃甲和着火。不改第1层。
static func _stamp_shed_yard(run: Dictionary, n: Dictionary, s: Dictionary, db: Dictionary) -> void:
	if int(run.get("floor", 1)) < 2 or str(n.get("type", "")) != "elite":
		return
	var kinds := ["wood", "grass", "grass"]
	var ki := 0
	for u in s.units:
		if u.team != "enemy" or u.race != "treant":
			continue
		for d in Board.DIRS:
			if ki >= kinds.size():
				return
			var c: Vector2i = u.pos + d
			if not Board.inside(s, c) or Board.unit_at(s, c) != null:
				continue
			var t: Dictionary = Board.tile(s, c)
			if db.tiles[t.type].get("tags", []).has("solid"):
				continue
			t.type = kinds[ki]
			t.st = {}
			ki += 1
		if ki >= 2:
			return

## 战斗结束结算。返回 {result, xp:{id:n}, ups:{id:n}, dead:[], gold, relic, relic2}。
static func finish(run: Dictionary, s: Dictionary) -> Dictionary:
	for p0 in run.party:
		p0.erase("learned")
	var db := Db.get_data()
	var diff: Dictionary = db.difficulty[run.difficulty]
	var out := {"result": s.over, "xp": {}, "ups": {}, "dead": [], "gold": 0, "relic": "", "relic2": "", "names": {}}
	var by_id := {}
	for u in s.units:
		by_id[u.id] = u
	preload("res://core/track.gd").return_items(s)
	# 地上没捡回的蛋:战后回收给第一个存活且没蛋的队员
	for c in s.get("ground_eggs", {}):
		for u in s.units:
			if u.team == "player" and u.hp > 0 and u.get("egg") == null:
				u.egg = s.ground_eggs[c]
				break
	C.clear_relic_maim(s, db)
	for p in run.party:
		if by_id.has(p.id):
			for k in PERSIST:
				# 缺键时 get 默认是 null,再赋值会写成 null 键;下局 nick_weapon/trial 会崩。
				if not by_id[p.id].has(k):
					continue
				var v = by_id[p.id][k]
				if v == null:
					p.erase(k)
				else:
					p[k] = v
	run.battles_done = int(run.get("battles_done", 0)) + 1
	if s.over != "win":
		run.phase = "lost"
		return out
	var xp := Xp.award(db, run.party, s.get("kills", []))
	var deployed: Array = []
	for p in run.party:
		if by_id.has(p.id):
			deployed.append(p.id)
	var bench_ratio := preload("res://core/run.gd").hook_max(run, "bench_xp", 0.0)
	if bench_ratio > 0.0:
		Xp.bias_bench(run.party, xp, deployed, bench_ratio)
	for p in run.party.duplicate():
		if p.hp <= 0:
			out.dead.append(p.id)
			out.names[p.id] = p.name
			match diff.death:
				"permadeath":
					run.party.erase(p)
					continue
				"wound":
					p.max_hp = maxi(p.max_hp - int(db.config.wound.cap_loss), 1)
			p.hp = maxi(roundi(p.max_hp * float(diff.revive_ratio)), 1)
		out.xp[p.id] = xp.get(p.id, 0)
		out.ups[p.id] = Xp.gain(db, p, out.xp[p.id])
	var Learn = load("res://core/learn.gd")
	var heal := 0
	var mend := 0
	for rl in run.relics:
		heal += int(db.relics[rl].get("after_battle_heal", 0))
		mend += int(db.relics[rl].get("after_battle_mend", 0))
	for p in run.party:
		var m := mini(mend, p.base_hp - p.max_hp)
		p.max_hp += m
		p.hp = mini(p.hp + heal + m, p.max_hp)
	var g: Array = db.run.gold[s.node]
	out.gold = preload("res://core/run.gd").gold_gain(run, Rng.make(run.seed, "gold%d_%d" % [run.floor, run.at]).randi_range(int(g[0]), int(g[1])))
	run.gold += out.gold
	run.erase("battle")
	if s.node == "elite":
		out.relic = preload("res://core/rewards.gd").give_random_relic(run, "elite%d" % run.at)
		var r2c := float(db.run.get("elite_relic2_chance", 0.0))
		if r2c > 0.0 and Rng.make(run.seed, "elite2_%d_%d" % [run.floor, run.at]).randf() < r2c:
			out.relic2 = preload("res://core/rewards.gd").give_random_relic(run, "elite2_%d" % run.at)
	elif s.node == "battle":
		var chance := float(db.run.get("battle_relic_chance", 0.0))
		if chance > 0.0 and Rng.make(run.seed, "battle_relic%d_%d" % [run.floor, run.at]).randf() < chance:
			out.relic = preload("res://core/rewards.gd").give_random_relic(run, "battle%d" % run.at)
	elif s.node == "boss":
		# Boss 必给一件遗物(写入 run.relics);三选一仍可再选遗物/装备/蛋
		out.relic = preload("res://core/rewards.gd").give_random_relic(run, "boss%d" % run.at)
	var after := "drop" if s.node == "boss" else "map"
	var payload := {}
	if s.node == "boss":
		payload = {"drops": preload("res://core/rewards.gd").drop_options(run)}
	if not Learn.enter(run, out.ups, after, payload):
		run.pending = payload
		run.phase = after
	return out
