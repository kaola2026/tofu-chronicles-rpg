extends SceneTree
const Run = preload("res://core/run.gd")
const RB = preload("res://core/run_battle.gd")
const Rules = preload("res://core/rules.gd")
const AI = preload("res://core/ai.gd")
const Auto = preload("res://tools/autoplay.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")

func _init() -> void:
	var db := Db.get_data()
	print("AI stress")
	for th in ["battlefield", "tundra"]:
		for b in db.themes[th].bosses:
			for seed in 20:
				var t0 := Time.get_ticks_msec()
				var run := Run.new_run("hero", "normal", 2000+seed, th)
				Run.next_floor(run, th)
				run.boss = b
				run.party.clear()
				Run.add_member(run, "hero")
				Run.add_member(run, "ally_mage")
				Run.add_member(run, "ally_tree")
				var s: Dictionary = RB.build(run, run.map.nodes[-1])
				var rng := RandomNumberGenerator.new()
				rng.seed = seed
				# 故意制造极端状态
				for u in s.units:
					if u.team == "player":
						C.set_status(s, db, [], u, "wet")
				for round_i in 15:
					if s.over != "":
						break
					Auto.team_turn(s, rng)
					for id in Rules.enemy_queue(s):
						var t1 := Time.get_ticks_msec()
						var plan = AI.plan(s, id)
						var dt := Time.get_ticks_msec() - t1
						if dt > 500:
							print("SLOW_AI %s/%s seed=%d round=%d id=%s dt=%d plan=%s" % [th,b,seed,s.round,id,dt,plan])
						for a in plan:
							var r = Rules.apply(s, a)
							if not r.ok:
								print("BAD %s/%s %s %s" % [th,b,id,a])
					# 冰息/冻结后继续
					Rules.end_round(s)
				var total := Time.get_ticks_msec() - t0
				if total > 5000:
					print("SLOW_FIGHT %s/%s seed=%d total=%dms over=%s" % [th,b,seed,total,s.over])
			print("done %s/%s" % [th, b])
	print("AI_STRESS OK")
	quit()
