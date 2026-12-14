## relic-dual-phys:四件双刃遗物,每件一条能看见的规则变化。物理/破绽/装备与风土,不碰雷。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Mods = preload("res://core/mods.gd")
const Pace = preload("res://core/pace.gd")
const Run = preload("res://core/run.gd")
const D = preload("res://view/desc.gd")

const NAMES := ["t_gore", "t_faceplate", "t_shear", "t_tamp"]
const IDS := ["gore", "faceplate", "shear", "tamp"]

var t: Object
var db: Dictionary

func run(main: Object) -> void:
	t = main
	db = Db.get_data()
	for n in NAMES:
		var before: int = t.fails
		db.config.difficulty = "normal"
		call(n)
		print(("PASS " if t.fails == before else "FAIL ") + n)
	db.config.difficulty = "normal"

func ok(c: bool, m: String) -> void:
	t.check(c, m)

func U(s, id):
	return Rules.unit(s, id)

func A(spec: Array) -> Dictionary:
	return t.arena(spec)

func _mods(ids: Array) -> Dictionary:
	return {"player": Mods.merge(db, ids), "enemy": {}}

func _wear(u: Dictionary, gear: Array, face: Vector2i) -> void:
	u.equip = gear.duplicate()
	u.broken = {}
	u.dented = {}
	u.facing = face

func _rubble(s: Dictionary, c: Vector2i) -> void:
	var tile := Board.tile(s, c)
	tile.type = "dirt"
	tile.st = {"rubble": 99}

func t_gore() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	var early := Run.new_run("hero", "normal", 1)
	early.floor = 2
	ok(IDS.all(func(id): return not Pace.relic_ok(early, id)), "四件不在第2层")
	early.floor = 3
	ok(IDS.all(func(id): return Pace.relic_ok(early, id)), "第3层可出撞角/偏面/裂风/夯泥")
	ok(D.hooks_text("gore").begins_with("代价 被击退+1") and D.hooks_text("faceplate").contains("侧面") and D.hooks_text("shear").contains("友军") and D.hooks_text("tamp").contains("碎土"), "四件代价能读出来")
	var plain := A([["hero", Vector2i(1, 3)], ["thug", Vector2i(2, 3)]])
	_wear(U(plain, "thug"), ["leather"], Vector2i(0, 1))
	Board.tile(plain, Vector2i(4, 3)).type = "wall"
	ok(Rules.apply(plain, {"type": "skill", "id": "hero", "skill": "strike", "target": U(plain, "thug").pos}).ok, "没角也能重击")
	ok(U(plain, "thug").pos == Vector2i(3, 3) and Board.tile(plain, Vector2i(4, 3)).type == "wall" and not C.has(plain, U(plain, "thug"), "exposed"), "没角:退1格,墙还在,没撞出破绽")
	var horn := A([["hero", Vector2i(1, 3)], ["thug", Vector2i(2, 3)]])
	horn.team_mods = _mods(["gore"])
	_wear(U(horn, "thug"), ["leather"], Vector2i(0, 1))
	Board.tile(horn, Vector2i(4, 3)).type = "wall"
	var slammed: Dictionary = Rules.apply(horn, {"type": "skill", "id": "hero", "skill": "strike", "target": U(horn, "thug").pos})
	ok(U(horn, "thug").pos == Vector2i(3, 3) and Board.tile(horn, Vector2i(4, 3)).type != "wall" and C.has(horn, U(horn, "thug"), "exposed"), "撞角:多退1格,撞碎土墙并破绽")
	ok(slammed.ev.any(func(e): return e.t == "knock" and e.get("wall", false)), "撞角有撞墙事件")
	var bare := A([["giant", Vector2i(0, 4)], ["hero", Vector2i(1, 4)]])
	ok(Rules.apply(bare, {"type": "skill", "id": "giant", "skill": "strike", "target": U(bare, "hero").pos}).ok, "巨人能推人")
	var shoved := A([["giant", Vector2i(0, 4)], ["hero", Vector2i(1, 4)]])
	shoved.team_mods = _mods(["gore"])
	ok(Rules.apply(shoved, {"type": "skill", "id": "giant", "skill": "strike", "target": U(shoved, "hero").pos}).ok, "带角也能被推")
	ok(U(shoved, "hero").pos.x == U(bare, "hero").pos.x + 1, "撞角:自己被击退多1格(%s→%s)" % [U(bare, "hero").pos, U(shoved, "hero").pos])

func _smash(s: Dictionary) -> Dictionary:
	var th = U(s, "thug")
	th.acted = false
	th.cd.clear()
	return Rules.apply(s, {"type": "skill", "id": "thug", "skill": "strike", "target": U(s, "hero").pos})

func t_faceplate() -> void:
	var plain := A([["hero", Vector2i(3, 4)], ["thug", Vector2i(3, 3)]])
	_wear(U(plain, "hero"), ["shield"], Vector2i(0, -1))
	_smash(plain)
	var broke: Dictionary = _smash(plain)
	ok(U(plain, "hero").broken.has("shield") and broke.ev.any(func(e): return e.get("cracked", false)), "没偏面:第二下砸破盾")
	var held := A([["hero", Vector2i(3, 4)], ["thug", Vector2i(3, 3)]])
	held.team_mods = _mods(["faceplate"])
	_wear(U(held, "hero"), ["shield"], Vector2i(0, -1))
	var first: Dictionary = _smash(held)
	ok(U(held, "hero").dented.has("shield") and not U(held, "hero").broken.has("shield") and "盾凹了!" in _texts(first, "hero"), "偏面:第一下仍只是凹")
	var second: Dictionary = _smash(held)
	ok(not U(held, "hero").broken.has("shield") and "厚面!" in _texts(second, "hero") and not second.ev.any(func(e): return e.get("cracked", false)), "偏面:凹过的盾再扛一次砸")
	var third: Dictionary = _smash(held)
	ok(U(held, "hero").broken.has("shield") and third.ev.any(func(e): return e.get("cracked", false)), "偏面:第三次砸才破")
	var open := A([["hero", Vector2i(3, 4)], ["thug", Vector2i(4, 4)]])
	_wear(U(open, "hero"), ["iron", "shield"], Vector2i(0, -1))
	var side0: Dictionary = _smash(open)
	ok(not C.has(open, U(open, "hero"), "exposed") and side0.ev.any(func(e): return e.t == "dmg" and e.id == "hero" and int(e.armor) > 0), "没偏面:侧面仍算甲,不因此破绽")
	var flank := A([["hero", Vector2i(3, 4)], ["thug", Vector2i(4, 4)]])
	flank.team_mods = _mods(["faceplate"])
	_wear(U(flank, "hero"), ["iron", "shield"], Vector2i(0, -1))
	var hp0: int = U(flank, "hero").hp
	var side: Dictionary = _smash(flank)
	var hp1: int = U(open, "hero").hp
	ok(C.has(flank, U(flank, "hero"), "exposed") and "侧面露了!" in _texts(side, "hero") and "侧面甲不挡!" in _texts(side, "hero"), "偏面:侧面破绽,甲不算")
	ok(side.ev.any(func(e): return e.t == "dmg" and e.id == "hero" and int(e.armor) == 0) and U(flank, "hero").hp < hp0 and (hp0 - U(flank, "hero").hp) > (U(open, "hero").max_hp - hp1), "偏面侧面比有甲时伤得更重")

func _texts(r: Dictionary, id: String) -> Array:
	return r.ev.filter(func(e): return e.t == "text" and e.get("id", "") == id).map(func(e): return e.s)

func t_shear() -> void:
	var plain := A([["hero", Vector2i(0, 2)], ["thug", Vector2i(3, 2)], ["hero_dwarf", Vector2i(3, 3)]])
	ok(Rules.apply(plain, {"type": "skill", "id": "hero", "skill": "wind", "target": U(plain, "thug").pos}).ok, "风推可放")
	ok(U(plain, "thug").pos == Vector2i(4, 2) and U(plain, "hero_dwarf").pos == Vector2i(3, 3), "没裂风:敌退1格,旁边友军不动")
	var gust := A([["hero", Vector2i(0, 2)], ["thug", Vector2i(3, 2)], ["hero_dwarf", Vector2i(3, 3)]])
	gust.team_mods = _mods(["shear"])
	var blew: Dictionary = Rules.apply(gust, {"type": "skill", "id": "hero", "skill": "wind", "target": U(gust, "thug").pos})
	ok(U(gust, "thug").pos == Vector2i(5, 2), "裂风:敌人多推1格")
	ok(U(gust, "hero_dwarf").pos == Vector2i(5, 3) and "友军挨风!" in _texts(blew, "hero_dwarf"), "裂风:目标旁的友军也被推开")

func t_tamp() -> void:
	var soft := A([["hero", Vector2i(1, 2)], ["thug", Vector2i(3, 2)]])
	U(soft, "hero").skills.append("earthwall")
	ok(Rules.apply(soft, {"type": "skill", "id": "hero", "skill": "earthwall", "target": Vector2i(4, 2)}).ok, "能立土墙")
	ok(Board.tile(soft, Vector2i(4, 2)).type == "wall" and int(Board.tile(soft, Vector2i(4, 2)).get("brace", 0)) == 0, "没夯泥:土墙一撞就该碎")
	var ev0 := []
	C.knock(soft, db, ev0, U(soft, "thug"), Vector2i(1, 0), 0, 1)
	ok(Board.tile(soft, Vector2i(4, 2)).type == "dirt", "没夯泥:一次撞击墙碎")
	var firm := A([["hero", Vector2i(1, 2)], ["thug", Vector2i(3, 2)]])
	firm.team_mods = _mods(["tamp"])
	U(firm, "hero").skills.append("earthwall")
	ok(Rules.apply(firm, {"type": "skill", "id": "hero", "skill": "earthwall", "target": Vector2i(4, 2)}).ok, "夯泥能立土墙")
	ok(int(Board.tile(firm, Vector2i(4, 2)).get("brace", 0)) == 1, "夯泥:土墙多一层夯")
	var ev1 := []
	C.knock(firm, db, ev1, U(firm, "thug"), Vector2i(1, 0), 0, 1)
	ok(Board.tile(firm, Vector2i(4, 2)).type == "wall" and int(Board.tile(firm, Vector2i(4, 2)).get("brace", 0)) == 0 and ev1.any(func(e): return e.t == "tile_text" and str(e.s) == "夯住!"), "夯泥:第一下撞不碎")
	var ev2 := []
	C.knock(firm, db, ev2, U(firm, "thug"), Vector2i(1, 0), 0, 1)
	ok(Board.tile(firm, Vector2i(4, 2)).type == "dirt" and "rubble" in Board.tile_tags(firm, db, Vector2i(4, 2)), "夯泥:第二下才碎成碎土")
	var slow := A([["hero", Vector2i(0, 0)], ["thug", Vector2i(0, 5)]])
	slow.team_mods = _mods(["tamp"])
	_rubble(slow, Vector2i(1, 0))
	_rubble(slow, Vector2i(2, 0))
	var hero = U(slow, "hero")
	ok(not Rules.move_path_ok(slow, hero, [Vector2i(1, 0), Vector2i(2, 0)]), "夯泥:连续两格碎土按泥算,走不动")
	var stepped: Dictionary = Rules.apply(slow, {"type": "move", "id": "hero", "path": [Vector2i(1, 0)]})
	ok(stepped.ok and int(hero.spent_move) == 2 and Board.tile(slow, Vector2i(1, 0)).type == "mud", "夯泥:踩碎土花费2,格子变泥")
	ok(C.has(slow, hero, "wet") and stepped.ev.any(func(e): return e.t == "tile_text" and str(e.s) == "踩成泥!"), "夯泥:踩成的泥让自己湿身")
	var foe := A([["hero", Vector2i(0, 6)], ["thug", Vector2i(0, 4)]])
	foe.team_mods = _mods(["tamp"])
	_rubble(foe, Vector2i(1, 4))
	var th = U(foe, "thug")
	ok(Rules.apply(foe, {"type": "move", "id": "thug", "path": [Vector2i(1, 4)]}).ok and int(th.spent_move) == 1 and Board.tile(foe, Vector2i(1, 4)).type == "dirt", "夯泥不拖敌人的碎土")
