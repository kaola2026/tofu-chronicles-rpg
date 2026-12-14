## 用真实 main 场景播动画打第2层 Boss,检测 busy 卡死
extends SceneTree

const Run = preload("res://core/run.gd")
const RB = preload("res://core/run_battle.gd")
const Rules = preload("res://core/rules.gd")
const AI = preload("res://core/ai.gd")
const Auto = preload("res://tools/autoplay.gd")
const Db = preload("res://core/db.gd")

func _init() -> void:
	call_deferred("go")

func go() -> void:
	var db := Db.get_data()
	for th in ["battlefield", "tundra"]:
		for boss in db.themes[th].bosses:
			print("UI_TRY %s/%s" % [th, boss])
			var ok := await _fight(th, boss, 42)
			print("UI_RESULT %s/%s %s" % [th, boss, ok])
	print("UI_BOSS_DONE")
	quit()

func _fight(theme: String, boss: String, seed: int) -> String:
	var run := Run.new_run("hero", "easy", seed, theme)
	Run.next_floor(run, theme)
	run.boss = boss
	run.party.clear()
	Run.add_member(run, "hero")
	Run.add_member(run, "ally_mage")
	Run.add_member(run, "ally_tree")
	for u in run.party:
		u.hp = u.max_hp
		u.level = 5
		# 给火术士高等火技模拟用户局
		if u.tpl == "ally_mage":
			u.skills = ["flame", "fireball", "blaze", "inferno", "analyze"]
	var s: Dictionary = RB.build(run, run.map.nodes[-1])
	var main = load("res://view/main.tscn").instantiate()
	main.run_mode = true
	root.add_child(main)
	main.start_battle(s)
	await process_frame
	await process_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var turns := 0
	while s.over == "" and turns < 50:
		turns += 1
		if main.busy:
			var wait := 0
			while main.busy and wait < 600:
				await process_frame
				wait += 1
			if main.busy:
				root.remove_child(main)
				main.free()
				return "BUSY_STUCK_BEFORE_PLAYER turn=%d" % turns
		# 玩家自动
		Auto.team_turn(s, rng)
		main.board.sync()
		main._refresh()
		await process_frame
		# 结束回合(走真实 UI 路径含动画)
		main._on_end()
		var wait2 := 0
		while main.busy and wait2 < 900:
			await process_frame
			wait2 += 1
		if main.busy:
			var foes = s.units.filter(func(u): return u.team=="enemy" and u.hp>0).map(func(u): return "%s@%s hp%d st=%s" % [u.tpl,u.pos,u.hp,u.st])
			var me = s.units.filter(func(u): return u.team=="player").map(func(u): return "%s acted=%s hp%d st=%s" % [u.tpl,u.acted,u.hp,u.st])
			root.remove_child(main)
			main.free()
			return "BUSY_STUCK_ENEMY turn=%d round=%d foes=%s me=%s" % [turns, s.round, foes, me]
		print("  turn %d round=%d over=%s busy=%s" % [turns, s.round, s.over, main.busy])
	var result := "over=%s turns=%d" % [s.over if s.over != "" else "timeout", turns]
	root.remove_child(main)
	main.free()
	return result
