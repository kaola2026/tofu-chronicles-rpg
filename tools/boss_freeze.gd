## 复现第2层 Boss 战卡死
extends SceneTree

const Run = preload("res://core/run.gd")
const RB = preload("res://core/run_battle.gd")
const Rules = preload("res://core/rules.gd")
const AI = preload("res://core/ai.gd")
const Auto = preload("res://tools/autoplay.gd")
const Db = preload("res://core/db.gd")

func _init() -> void:
	print("START")
	var db := Db.get_data()
	print("DB ok themes=%s" % [db.themes.keys()])
	for th in ["battlefield", "tundra"]:
		for b in db.themes[th].bosses:
			print("TRY %s/%s" % [th, b])
			var ok := _one(th, b, 1001)
			print("RESULT %s/%s -> %s" % [th, b, ok])
	print("DONE")
	quit()

func _one(theme: String, boss: String, seed: int) -> String:
	var run := Run.new_run("hero", "easy", seed, theme)
	print("  new_run floor=%d" % run.floor)
	Run.next_floor(run, theme)
	run.boss = boss
	run.party.clear()
	Run.add_member(run, "hero")
	Run.add_member(run, "ally_mage")
	Run.add_member(run, "ally_tree")
	for u in run.party:
		u.hp = u.max_hp
	print("  build boss node")
	var s: Dictionary = RB.build(run, run.map.nodes[-1])
	print("  units=%s" % [s.units.map(func(u): return "%s/%s@%s" % [u.id, u.tpl, u.pos])])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for round_i in 40:
		if s.over != "":
			return "over=%s@%d" % [s.over, s.round]
		print("  round %d begin" % s.round)
		var t0 := Time.get_ticks_msec()
		print("  autoplay...")
		Auto.team_turn(s, rng)
		print("  autoplay done %dms" % [Time.get_ticks_msec() - t0])
		for id in Rules.enemy_queue(s):
			print("  AI %s..." % id)
			t0 = Time.get_ticks_msec()
			var plan: Array = AI.plan(s, id)
			print("  AI %s plan=%s %dms" % [id, plan, Time.get_ticks_msec() - t0])
			for a in plan:
				var r: Dictionary = Rules.apply(s, a)
				if not r.ok:
					return "ai_fail %s %s" % [id, a]
		print("  end_round")
		Rules.end_round(s)
	return "timeout@%d" % s.round
