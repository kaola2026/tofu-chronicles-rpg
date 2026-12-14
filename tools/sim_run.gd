## 整局快速模拟(第1层→第2层→第3层→通关):贪心脚本玩家(路线随机、商店买得起就买、事件选第一个可选项)。
## 用法: godot --headless --path . -s tools/sim_run.gd -- [局数] [难度] [char=hero] [theme=第1层主题] [f1only]
extends SceneTree

const Run = preload("res://core/run.gd")
const RB = preload("res://core/run_battle.gd")
const Rw = preload("res://core/rewards.gd")
const Rules = preload("res://core/rules.gd")
const AI = preload("res://core/ai.gd")
const Auto = preload("res://tools/autoplay.gd")
const Unlock = preload("res://core/unlock.gd")
const Aim = preload("res://core/aim.gd")

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var n := int(args[0]) if args.size() > 0 else 10
	var diff: String = args[1] if args.size() > 1 else "normal"
	var ch := "hero"
	var theme := ""
	for a in args:
		if a.begins_with("char="):
			ch = a.substr(5)
		if a.begins_with("theme="):
			theme = a.substr(6)
	Unlock.path = "user://sim_progress.json"
	Auto.aim_log = {}
	Aim.enemy_log = {}
	var st := {"victory": 0, "lost": 0, "f1": 0, "heals": 0, "binds": 0, "battles": 0, "rounds": 0, "deaths": 0, "relics": 0, "levels": 0, "timeouts": 0}
	var by_theme := {}
	for i in n:
		var rng := RandomNumberGenerator.new()
		rng.seed = 500 + i
		var run := Run.new_run(ch, diff, 500 + i, theme)
		var line := []
		while run.phase != "victory" and run.phase != "lost":
			match run.phase:
				"map":
					var av := Run.available(run)
					Rw.enter(run, av[rng.randi_range(0, av.size() - 1)])
					line.append(Run.node(run, run.at).type.substr(0, 2))
				"aim_tip":
					run.seen_aim_tip = true
					run.phase = "battle"
				"battle":
					var s: Dictionary = run.battle
					while s.over == "" and s.round <= 30:
						_count(st, s, Auto.team_turn(s, rng), "P")
						for id in Rules.enemy_queue(s):
							for a in AI.plan(s, id):
								_count(st, s, Rules.apply(s, a).ev, "E")
						_count(st, s, Rules.end_round(s), "R")
					if s.over == "":
						s.over = "lose"
						st.timeouts += 1
						line.append("超时")
					st.battles += 1
					st.rounds += s.round
					if s.over == "lose":
						line.append("败于%s[%s]" % [s.node, ",".join(s.units.filter(func(u): return u.team == "enemy" and u.hp > 0).map(func(u): return "%s%d" % [u.tpl, u.hp]))])
					var out := RB.finish(run, s)
					st.deaths += out.dead.size()
				"chest":
					Rw.leave(run)
				"camp":
					Rw.camp(run, "mend" if run.party.any(func(u): return u.max_hp < u.base_hp - 4) else ("repair" if Rw.broken_count(run) >= 2 else "rest"))
				"shop":
					for k in run.pending.stock.size():
						Rw.buy(run, k, run.party[0].id)
					Rw.leave(run)
				"event":
					var k := 0
					while not Rw.can_choose(run, k):
						k += 1
					Rw.choose_event(run, k)
				"drop":
					Rw.choose_drop(run, mini(2, run.pending.drops.size() - 1), run.party[0].id)
				"recruit":
					Rw.recruit(run, run.pending.recruits[0])
				"learn":
					var Learn = preload("res://core/learn.gd")
					var SkTree = preload("res://core/tree.gd")
					if SkTree.autopilot(run):
						pass
					else:
						var item: Dictionary = run.pending.learn[0]
						var u = null
						for m in run.party:
							if m.id == item.id: u = m
						var forget := ""
						if u.skills.size() >= Learn.cap(Db()):
							var fgt: Array = Learn.forgettable(Db(), u)
							forget = fgt[0] if not fgt.is_empty() else ""
						Learn.apply(run, item.choices[0], forget)
				"cleared":
					st.f1 += 1
					st["f1_" + run.theme] = st.get("f1_" + run.theme, 0) + 1
					line.append("|")
					if "f1only" in args:
						run.phase = "victory"
						continue
					Rw.continue_run(run)
		st[run.phase] += 1
		st.relics += run.relics.size()
		for m in run.party:
			st.broken_end = st.get("broken_end", 0) + m.broken.size()
		st.levels += run.party.map(func(u): return u.level).max() if not run.party.is_empty() else 0
		var key: String = "F%d:%s" % [run.floor, run.theme]
		var bt: Dictionary = by_theme.get(key, {"won": 0, "n": 0})
		bt.n += 1
		bt.won += 1 if run.phase == "victory" else 0
		by_theme[key] = bt
		print("run %d F%d %s %s %s gold=%d relics=%s party=%s" % [i, run.floor, run.theme, run.phase, "-".join(line), run.gold, run.relics,
			run.party.map(func(u): return "%s:L%d:%d/%d" % [u.tpl, u.level, u.hp, u.max_hp])])
	print("SIMRUN %s n=%d floor1_cleared=%d victory=%d lost=%d heals/run=%.1f binds/run=%.1f avg_battle_rounds=%.1f deaths/run=%.1f relics/run=%.1f maxlv=%.1f timeouts=%d end=%s" % [diff, n,
		st.f1, st.victory, st.lost, float(st.heals) / n, float(st.binds) / n, float(st.rounds) / maxi(st.battles, 1), float(st.deaths) / n, float(st.relics) / n, float(st.levels) / n, st.timeouts, by_theme])
	print("TRACE ", st)
	print("AIM ", Auto.aim_log)
	print("ENEMY_AIM ", Aim.enemy_log)
	quit()

## phase: P=我方回合 E=敌方回合 R=回合结束。破绽按来源计数(同一事件列表里紧邻的撞击/触电/崩溃)。
func _count(st: Dictionary, s: Dictionary, ev: Array, phase: String = "") -> void:
	var cause := {}
	for e in ev:
		var u = Rules.unit(s, e.get("id", ""))
		var side: String = "P" if u != null and u.team == "player" else "E"
		if e.t == "knock" and e.get("cells", 0) > 0:
			cause[e.id] = "slam"
		elif e.t == "text" and e.s in ["触电!(水被电离)", "导电触电!"]:
			cause[e.id] = "shock"
			st["shock_on_" + side] = st.get("shock_on_" + side, 0) + 1
		elif e.t == "text" and e.s == "架势崩溃!":
			cause[e.id] = "posture"
		elif e.t == "text" and e.s == "木/油装备着火!":
			cause[e.id] = "fire_gear"
		elif e.t == "status" and e.s == "exposed":
			var k: String = "expose_on_%s_%s" % [side, cause.get(e.id, "other")]
			st[k] = st.get(k, 0) + 1
		elif e.t == "text" and e.s in ["护甲破裂!", "处决!", "碎冰!"]:
			var k2: String = "%s_on_%s" % [e.s.trim_suffix("!"), side]
			st[k2] = st.get(k2, 0) + 1
		elif e.t == "shatter" and e.get("burnt", false):
			st["burnt_on_" + side] = st.get("burnt_on_" + side, 0) + 1
		elif e.t == "text" and e.s in ["金属甲引雷(无视魔防)", "冲势撞开架势!", "收不住脚", "荆棘反伤!", "灰烬爆裂!", "干引信:水压不住火!",
				"冻脆碎甲!", "浸透:皮/布甲失效", "致盲:失准", "余烬:装备闷烧", "火蔓延!", "推进火里!", "拾回武器", "没有受损的装备",
				"心口!", "爆头!", "擦过", "偏了", "打空", "敞门!"]:
			st[e.s] = st.get(e.s, 0) + 1
		elif e.t == "tile":
			st["tile_by_" + phase] = st.get("tile_by_" + phase, 0) + 1
		if e.t == "cast" and phase == "E":
			st["ecast_" + e.skill] = st.get("ecast_" + e.skill, 0) + 1
		if e.t == "cast" and phase == "P":
			st["pcast_" + e.skill] = st.get("pcast_" + e.skill, 0) + 1
		if e.t == "shatter" and not e.get("bare", []).is_empty():
			st["bared_on_" + side] = st.get("bared_on_" + side, 0) + 1
		if e.t == "dmg" and e.get("bare", false):
			st["barehit_on_" + side] = st.get("barehit_on_" + side, 0) + 1
		if e.t == "tile_text" and e.s in ["蒸汽爆!", "风卷火!", "风卷水!"]:
			st[e.s] = st.get(e.s, 0) + 1
		if e.t == "heal":
			st.heals += 1
		elif e.t == "bind":
			st.binds += 1
			st["bind_on_" + side] = st.get("bind_on_" + side, 0) + 1
		elif e.t == "text" and e.s == "要害!":
			st["vital_on_" + side] = st.get("vital_on_" + side, 0) + 1

func Db() -> Dictionary:
	return preload("res://core/db.gd").get_data()
