extends SceneTree
const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const Db = preload("res://core/db.gd")
const Auto = preload("res://tools/autoplay.gd")
const Skills = preload("res://rpg/skills.gd")
const Chapters = preload("res://rpg/chapters.gd")
var p: Dictionary
var s: Dictionary
var rng := RandomNumberGenerator.new()
func command(key: String) -> void:
	assert(Growth.command(p, key) == "", key)
	Session.sync_build(s, p)
func path_to(goal: Vector2i) -> Array:
	var start: Vector2i = Rules.unit(s, "hero").pos
	var queue := [start]
	var previous := {start: start}
	while not queue.is_empty():
		var at: Vector2i = queue.pop_front()
		if at == goal:
			var path := []
			while at != start:
				path.push_front(at)
				at = previous[at]
			return path
		for dir in Board.DIRS:
			var next: Vector2i = at + dir
			if not previous.has(next) and Board.inside(s, next) and not Board.solid(s, Db.get_data(), next) and Board.unit_at(s, next) == null:
				previous[next] = at
				queue.append(next)
	return []
func walk(goal: Vector2i) -> void:
	for at in path_to(goal):
		if Rules.unit(s, "hero").acted or Rules.move_left(s, Rules.unit(s, "hero")) <= 0:
			Session.end_turn(s, p)
		assert(Session.apply(s, p, {"type": "move", "id": "hero", "path": [at]}).ok)
		if s.continuity.phase != "explore":
			return
func fight() -> void:
	for turn in 45:
		if s.continuity.phase != "combat":
			return
		for action in Auto.unit_turn(s, "hero", rng):
			Session.apply(s, p, action)
			if s.continuity.phase != "combat":
				return
		Session.end_turn(s, p)
func _init() -> void:
	p = Growth.fresh()
	s = Session.decode(p.continuum)
	Chapters.open(s, 2)
	rng.seed = 551
	command("etch:3")
	command("study:sword_art")
	command("study:magic_art")
	command("slot:sword_art")
	# Native equipment bolt, armor and basic actions win real battles; no HP/levels/reward injection.
	for stage in [4, 5, 6]:
		var foe: Dictionary = Rules.unit(s, "world_foe_%d" % stage)
		for step in 80:
			if stage in s.continuity.claimed:
				break
			if s.continuity.phase == "downed":
				printerr("FAIL native growth route downed stage=" + str(stage))
				quit(1)
				return
			if s.continuity.phase == "combat":
				fight()
			else:
				var goals := [foe.pos + Vector2i.LEFT, foe.pos + Vector2i.UP, foe.pos + Vector2i.DOWN, foe.pos + Vector2i.RIGHT]
				for goal in goals:
					if not path_to(goal).is_empty():
						walk(goal)
						break
		assert(stage in s.continuity.claimed, "native battle completed")
		print("CONTINUOUS GROWTH lesson=%d hp=%d insight=%d round=%d pos=%s" % [stage, Rules.unit(s, "hero").hp, p.insight, s.round, Rules.unit(s, "hero").pos])
		# Return physically to camp, rather than replacing board or resetting enemies.
		walk(Session.HOME)
		if s.continuity.phase == "combat":
			fight()
			walk(Session.HOME)
		assert(Session.rest(s, p) == "", "safe camp reached on same board")
		if stage == 4:
			command("trainmax:sword_art")
			command("evolve:sword_master")
			command("slot:sword_master")
		elif stage == 5:
			command("trainmax:sword_master")
		else:
			command("trainmax:magic_art")
			command("evolve:spellblade")
			command("slot:spellblade")
	assert(Skills.level(p, "spellblade") == 1 and p.retired.sword_master == 10 and p.retired.magic_art == 10)
	assert("strip" in Skills.actions(p) and "splash" in Skills.actions(p))
	p.continuum = Session.encode(s)
	assert(Growth.validate(p))
	print("RPG CAMPAIGN OK native continuous three lessons to swordmaster10+magic10 -> spellblade1; no level/HP injection")
	quit()
