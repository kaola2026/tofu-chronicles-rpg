extends SceneTree
const Run = preload("res://core/run.gd")
const RB = preload("res://core/run_battle.gd")
const Rules = preload("res://core/rules.gd")
const AI = preload("res://core/ai.gd")
const Auto = preload("res://tools/autoplay.gd")
const Db = preload("res://core/db.gd")

func _init() -> void:
	var db := Db.get_data()
	var run := Run.new_run("hero", "easy", 7, "battlefield")
	Run.next_floor(run, "battlefield")
	run.boss = "general"
	run.party.clear()
	Run.add_member(run, "hero")
	Run.add_member(run, "ally_mage")
	Run.add_member(run, "ally_tree")
	for u in run.party:
		u.hp = u.max_hp
		if u.tpl == "ally_mage":
			u.skills = ["flame", "fireball", "blaze", "inferno", "analyze"]
	var s: Dictionary = RB.build(run, run.map.nodes[-1])
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	# 人为点满火
	for y in s.h:
		for x in s.w:
			if (x+y) % 2 == 0:
				s.tiles[y][x].st["fire"] = s.round + 3
	for i in 8:
		if s.over != "": break
		Auto.team_turn(s, rng)
		for id in Rules.enemy_queue(s):
			for a in AI.plan(s, id):
				Rules.apply(s, a)
		var ev: Array = Rules.end_round(s)
		var fires := 0
		for y in s.h:
			for x in s.w:
				if s.tiles[y][x].st.has("fire"): fires += 1
		var anim_ms := 0.0
		var fb = db.config.feedback
		for e in ev:
			match e.t:
				"move": anim_ms += fb.anim_ms * e.get("path", []).size()
				"knock": anim_ms += fb.anim_ms * 0.7
				"dmg": anim_ms += fb.hitstop_ms
				"cast": anim_ms += fb.anim_ms
				_: anim_ms += fb.anim_ms * 0.5
		print("round=%d fires=%d end_ev=%d est_anim=%.1fs over=%s" % [s.round-1, fires, ev.size(), anim_ms/1000.0, s.over])
	quit()
