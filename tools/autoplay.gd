## 贪心脚本玩家(模拟/截图用,不属于游戏规则):每个我方单位依次枚举 移动×技能×目标,在副本上结算打分。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const Db = preload("res://core/db.gd")
const C = preload("res://core/combat.gd")
const B = preload("res://core/binds.gd")
const Aim = preload("res://core/aim.gd")

## 瞄准落点统计(模拟输出用):{zone: 次数}。
static var aim_log := {}

## 该单位本回合的最佳动作序列。
static func unit_turn(s: Dictionary, id: String, rng: RandomNumberGenerator) -> Array:
	var h = Rules.unit(s, id)
	var best := []
	var best_v := -INF
	var cells: Array = [h.pos] + Rules.move_cells(s, h).keys()
	for c in cells:
		var mv := [] if c == h.pos else [{"type": "move", "id": id, "to": c}]
		var s1 := s.duplicate(true)
		for a in mv:
			Rules.apply(s1, a)
		var opts := [[]]
		for sk in h.skills:
			for t in Rules.targets(s1, Rules.unit(s1, id), sk):
				var tu = Board.unit_at(s1, t)
				var sd: Dictionary = Db.get_data().skills[sk]
				var h1 = Rules.unit(s1, id)
				if Aim.should_aim(s1, Db.get_data(), h1, sd, tu):
					# 打分按"想打的区"(意图),真正执行时再按技巧/操控掷落点,避免贪心先看结果再选
					var fl := Aim.flags(s1, Db.get_data(), tu)
					var want := Aim.goal(fl)
					var ex: Dictionary = Aim.execute_of(sd, h1, Db.get_data())
					var style := str(ex.style)
					var shape := str(ex.shape)
					var n: int = int(ex.hits)
					var gap: float = float(sd.get("parallel_gap", 0.14))
					var pr := Aim.params_for(Db.get_data(), h1, sd, s1)
					if n > 1 or shape in ["twin_slash", "thrust_5"]:
						var rolls: Array = Aim.sim_zones(Db.get_data(), pr, fl, want, rng.randi(), style, n, gap, shape, ex)
						var want_n: Array = []
						for _i in rolls.size():
							want_n.append(want)
						opts.append([{"type": "skill", "id": id, "skill": sk, "target": t, "aims": want_n, "aim": want, "_rolls": rolls}])
					else:
						var rolled: Array = Aim.sim_zones(Db.get_data(), pr, fl, want, rng.randi(), style, 1, gap, shape, ex)
						var roll: String = str(rolled[0]) if not rolled.is_empty() else "miss"
						opts.append([{"type": "skill", "id": id, "skill": sk, "target": t, "aim": want, "_roll": roll}])
					continue
				var aims: Array = C.aim_parts(s1, Db.get_data(), tu) if tu != null and tu.team != h.team and sd.kind in ["melee", "ranged"] and not sd.has("bind") else []
				for p in [""] + aims:
					opts.append([{"type": "skill", "id": id, "skill": sk, "target": t, "part": p}])
		for o in opts:
			var s2 := s1.duplicate(true)
			for a in o:
				Rules.apply(s2, a)
			var v := score(s, s2, id) + rng.randf_range(0, 2)
			if v > best_v:
				best_v = v
				best = mv + o
	for a in best:
		if a.has("_rolls"):
			a.aims = a._rolls
			a.aim = a._rolls[0] if not a._rolls.is_empty() else "miss"
			a.erase("_rolls")
			for z in a.aims:
				aim_log[z] = int(aim_log.get(z, 0)) + 1
		elif a.has("_roll"):
			a.aim = a._roll
			a.erase("_roll")
			aim_log[a.aim] = int(aim_log.get(a.aim, 0)) + 1
	return best

## 全队依次行动(直接改 s),返回所有事件。
static func team_turn(s: Dictionary, rng: RandomNumberGenerator) -> Array:
	var ev := []
	for u in s.units.filter(func(v): return v.team == "player" and v.hp > 0):
		if s.over != "":
			break
		for a in unit_turn(s, u.id, rng):
			ev += Rules.apply(s, a).ev
	return ev

static func score(s0: Dictionary, s: Dictionary, id: String) -> float:
	if s.over == "win":
		return 1e6
	var h = Rules.unit(s, id)
	var v := 0.0
	var caution := maxf(0.0, 1.0 - s0.round / 8.0)   # 后期不再风筝,逼近交战(防止模拟僵持)
	var nearest := 99
	for u in s.units:
		var u0 = Rules.unit(s0, u.id)
		if u0 == null:
			continue
		var nb: int = B.parts(s, Db.get_data(), u).size() - B.parts(s0, Db.get_data(), u0).size()
		if u.team == "enemy":
			v += 3.0 * nb
			v += (u0.hp - u.hp) * 1.0 + (15.0 if u.hp <= 0 and u0.hp > 0 else 0.0)
			if u.hp > 0:
				var d := Board.dist(u.pos, h.pos)
				nearest = mini(nearest, d)
				var reach: int = C.stat(Db.get_data(), u, "move") + (4 if u.ai == "caster" else 1)
				v -= 2.0 * caution if d <= reach else 0.0
				v -= 2.0 * caution if d <= 1 else 0.0
		else:
			v -= (u0.hp - u.hp) * 2.0 + 3.0 * nb
			v += 1.5 * (u.max_hp - u0.max_hp)
	v -= 2.0 if C.has(s, h, "burning") else 0.0
	v -= 4.0 if C.has(s, h, "opened") else 0.0
	v -= 0.3 * nearest * (1.0 - caution)
	return v
