## 批量模拟:简单贪心脚本玩家 vs AI。用法: godot --headless --path . -s tools/sim.gd -- [局数] [难度]
extends SceneTree

const Rules = preload("res://core/rules.gd")
const AI = preload("res://core/ai.gd")
const Board = preload("res://core/board.gd")
const Db = preload("res://core/db.gd")
const C = preload("res://core/combat.gd")

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var n := int(args[0]) if args.size() > 0 else 40
	var diff: String = args[1] if args.size() > 1 else "normal"
	var opts := {}
	for a in args:
		if a.begins_with("level="):
			opts.level = a.substr(6)
		if a.begins_with("char="):
			opts.character = a.substr(5)
	var res := {"win": 0, "lose": 0, "timeout": 0}
	var rounds := 0
	var hp_left := 0
	var src := {}
	for i in n:
		var rng := RandomNumberGenerator.new()
		rng.seed = 1000 + i
		var s := Rules.new_game(diff, opts)
		while s.over == "" and s.round <= 30:
			for a in player_turn(s, rng):
				var pr := Rules.apply(s, a)
				if "trace" in OS.get_cmdline_user_args():
					print("R%d hero %s -> %s" % [s.round, a.get("skill", "move"), str(pr.ev.filter(func(e): return e.t == "dmg").map(func(e): return [e.id, e.n]))])
			for id in Rules.enemy_queue(s):
				for a in AI.plan(s, id):
					tally(src, id, Rules.apply(s, a).ev)
			tally(src, "round_end", Rules.end_round(s))
		res[s.over if s.over != "" else "timeout"] += 1
		rounds += s.round
		if s.over == "win":
			hp_left += Rules.unit(s, "hero").hp
	print("SIM %s n=%d win=%d lose=%d timeout=%d winrate=%.0f%% avg_round=%.1f avg_hp_on_win=%.1f" % [diff, n, res.win, res.lose, res.timeout,
		100.0 * res.win / n, float(rounds) / n, float(hp_left) / maxi(res.win, 1)])
	print("hero dmg by source: ", src)
	quit()

func tally(src: Dictionary, who: String, ev: Array) -> void:
	for e in ev:
		if e.t == "dmg" and e.id == "hero":
			src[who] = src.get(who, 0) + e.n
			if "trace" in OS.get_cmdline_user_args():
				print("  hero <- %s %d %s armor=%d mult=%.2f" % [who, e.n, e.part, e.armor, e.mult])

## 贪心:枚举 移动×技能×目标(破绽时打腿/头),在副本上结算并打分;rng 加小噪声模拟不同玩家。
func player_turn(s: Dictionary, rng: RandomNumberGenerator) -> Array:
	var h = Rules.unit(s, "hero")
	var best := []
	var best_v := -INF
	var cells: Array = [h.pos] + Rules.move_cells(s, h).keys()
	for c in cells:
		var mv := [] if c == h.pos else [{"type": "move", "id": "hero", "to": c}]
		var s1 := s.duplicate(true)
		for a in mv:
			Rules.apply(s1, a)
		var opts := [[]]
		for sk in h.skills:
			for t in Rules.targets(s1, Rules.unit(s1, "hero"), sk):
				for p in ["", "leg", "head"]:
					opts.append([{"type": "skill", "id": "hero", "skill": sk, "target": t, "part": p}])
		for o in opts:
			var s2 := s1.duplicate(true)
			for a in o:
				Rules.apply(s2, a)
			var v := score(s, s2) + rng.randf_range(0, 2)
			if v > best_v:
				best_v = v
				best = mv + o
	return best

func score(s0: Dictionary, s: Dictionary) -> float:
	if s.over == "win":
		return 1e6
	var h = Rules.unit(s, "hero")
	var v := 0.0
	for u in s.units:
		var u0 = Rules.unit(s0, u.id)
		if u.team == "enemy" and u0 != null:
			v += (u0.hp - u.hp) * 1.0 + (15.0 if u.hp <= 0 and u0.hp > 0 else 0.0)
			if u.hp > 0:
				var d := Board.dist(u.pos, h.pos)
				var reach: int = C.stat(Db.get_data(), u, "move") + (4 if u.ai == "caster" else 1)
				v -= 2.0 if d <= reach else 0.0
				v -= 2.0 if d <= 1 else 0.0
	v -= 2.0 if C.has(s, h, "burning") else 0.0
	v -= (Rules.unit(s0, "hero").hp - h.hp) * 2.0
	return v
