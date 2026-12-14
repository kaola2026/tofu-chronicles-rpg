## dent-tell:四件探路/窥视双刃遗物。探隙镜眼孔开战破绽、精英饵多金开战破绽、轻装囊湿格省步裂甲、泥鼻泥地自由踩碎土成泥。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Mods = preload("res://core/mods.gd")
const Pace = preload("res://core/pace.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const RB = preload("res://core/run_battle.gd")
const Bias = preload("res://core/relic_bias.gd")
const Aim = preload("res://core/aim.gd")
const D = preload("res://view/desc.gd")

const NAMES := ["t_pool", "t_scout_lens", "t_elite_lure", "t_light_pack", "t_mire_nose"]
const IDS := ["scout_lens", "elite_lure", "light_pack", "mire_nose"]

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

func _rubble(s: Dictionary, c: Vector2i) -> void:
	Board.tile(s, c).type = "dirt"
	Board.tile(s, c).st["rubble"] = 99

func t_pool() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	var names := {}
	for id in db.relics.keys():
		if str(id).begins_with("_"):
			continue
		var nm := str(db.relics[id].name)
		ok(not names.has(nm), "遗物重名 " + nm)
		names[nm] = id
	for id in IDS:
		ok(db.relics.has(id), "有遗物 " + id)
		ok(str(db.relics[id].get("cost", "")) != "", id + " 有短代价")
	var early := Run.new_run("hero", "normal", 2)
	ok(IDS.all(func(id): return not Pace.relic_ok(early, id)), "四件不进第1层")
	early.floor = 2
	ok(IDS.all(func(id): return not Pace.relic_ok(early, id)), "四件不进第2层")
	early.floor = 3
	ok(IDS.all(func(id): return Pace.relic_ok(early, id)), "第3层可出这四件")
	var w: Dictionary = Bias.weights(early)
	var floor1 := Run.new_run("hero", "normal", 3)
	ok(IDS.all(func(id): return id in w and not id in Pace.cfg().simple_relics and not id in Pace.filter_relic_weights(floor1, w)), "复杂池有,朴素池和第1层权重没有")
	ok(IDS.all(func(id): return id in Rw.relic_pool(early) and id in Pace.filter_relic_weights(early, w)), "第3层权重和遗物池都有")
	for id in IDS:
		ok(str(D.hooks_text(id)).begins_with("代价 " + str(db.relics[id].cost)), "%s 先写短代价" % db.relics[id].name)
	ok(db.relics.scout_lens.name == "探隙镜" and db.relics.elite_lure.name == "精英饵", "镜和饵")
	ok(db.relics.light_pack.name == "轻装囊" and db.relics.mire_nose.name == "泥鼻", "囊和鼻")

func t_scout_lens() -> void:
	ok(is_equal_approx(float(db.relics.scout_lens.hooks.eye_scale), 1.5) and bool(db.relics.scout_lens.hooks.self_expose), "探隙镜:眼孔×1.5,开战破绽")
	var run := Run.new_run("hero", "normal", 8)
	run.relics = ["scout_lens"]
	var battle: Dictionary = RB.build(run, {"id": 8, "type": "battle"})
	var hero = battle.units.filter(func(u): return u.id == "hero")[0]
	ok(C.has(battle, hero, "exposed"), "开战破绽")
	ok(battle.units.filter(func(u): return u.team == "enemy").all(func(u): return not C.has(battle, u, "exposed")), "敌人开战不破绽")
	var plain := A([["hero", Vector2i(2, 4)], ["archer", Vector2i(5, 4)]])
	var wide := A([["hero", Vector2i(2, 4)], ["archer", Vector2i(5, 4)]])
	wide.team_mods = _mods(["scout_lens"])
	var helm = U(wide, "archer")
	helm.equip = ["helm", "leather"]
	helm.broken = {}
	helm.dented = {}
	var fl: Dictionary = Aim.flags(wide, db, helm)
	ok(fl.gaps.get("eye", false), "铁盔开着眼孔")
	var p0: Dictionary = Aim.params_for(db, U(plain, "hero"), db.skills.strike, plain)
	var p1: Dictionary = Aim.params_for(db, U(wide, "hero"), db.skills.strike, wide)
	ok(is_equal_approx(float(p1.get("eye", 1.0)), 1.5), "探隙镜:眼孔倍率来自数据")
	ok(float(p1.get("eye", 1.0)) > float(p0.get("eye", 1.0)), "探隙镜比无遗物眼孔更大")
	var r0: Rect2 = Aim.rect(db, "eye", p0, "thrust")
	var r1: Rect2 = Aim.rect(db, "eye", p1, "thrust")
	ok(r1.size.x > r0.size.x and r1.size.y > r0.size.y, "眼孔矩形更大")
	ok(str(D.hooks_text("scout_lens")).contains("开战就破绽") and str(D.hooks_text("scout_lens")).contains("眼孔"), "探隙镜代价与利可读")

func t_elite_lure() -> void:
	ok(is_equal_approx(float(db.relics.elite_lure.hooks.gold_gain_mult), 1.3) and bool(db.relics.elite_lure.hooks.self_expose), "精英饵:金币×1.3,开战破绽")
	var run := Run.new_run("hero", "normal", 8)
	run.relics = ["elite_lure"]
	ok(is_equal_approx(Run.hook_mult(run, "gold_gain_mult"), 1.3), "金币倍率钩子×1.3")
	var battle: Dictionary = RB.build(run, {"id": 9, "type": "battle"})
	var hero = battle.units.filter(func(u): return u.id == "hero")[0]
	ok(C.has(battle, hero, "exposed"), "开战破绽")
	var bare := Run.new_run("hero", "normal", 8)
	ok(is_equal_approx(Run.hook_mult(bare, "gold_gain_mult"), 1.0), "无饵时金币倍率1")
	ok(str(D.hooks_text("elite_lure")).contains("开战就破绽") and str(D.hooks_text("elite_lure")).contains("金币"), "精英饵代价与利可读")

func t_light_pack() -> void:
	ok(int(db.relics.light_pack.hooks.wet_discount) == 1 and bool(db.relics.light_pack.hooks.brittle_self), "轻装囊:湿格-1,挨打裂甲")
	var bare := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	for x in range(1, 6):
		Board.tile(bare, Vector2i(x, 0)).type = "puddle"
	var far: Dictionary = Rules.move_cells(bare, U(bare, "hero"))
	ok(far.has(Vector2i(3, 0)) and not far.has(Vector2i(5, 0)), "没囊时水洼按1点,走不到第5格")
	var wet := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(7, 7)]])
	for x in range(1, 6):
		Board.tile(wet, Vector2i(x, 0)).type = "puddle"
	wet.team_mods = _mods(["light_pack"])
	ok(Rules.move_cells(wet, U(wet, "hero")).has(Vector2i(5, 0)), "轻装囊:水洼消耗0,走到第5格")
	var mud := A([["hero", Vector2i(0, 1)], ["mage", Vector2i(7, 7)]])
	Board.tile(mud, Vector2i(1, 1)).type = "mud"
	mud.team_mods = _mods(["light_pack"])
	var stepped: Dictionary = Rules.apply(mud, {"type": "move", "id": "hero", "path": [Vector2i(1, 1)]})
	ok(stepped.ok and int(U(mud, "hero").spent_move) == 1, "轻装囊:泥地消耗 2-1=1")
	var plain := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(1, 3)]])
	U(plain, "hero").equip = ["plate"]
	U(plain, "hero").broken = {}
	U(plain, "hero").dented = {}
	ok(Rules.apply(plain, {"type": "skill", "id": "thug", "skill": "strike", "target": U(plain, "hero").pos}).ok, "无赖能打中")
	ok(not U(plain, "hero").broken.has("plate"), "没囊:挨打不裂甲")
	var crack := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(1, 3)]])
	crack.team_mods = _mods(["light_pack"])
	U(crack, "hero").equip = ["plate"]
	U(crack, "hero").broken = {}
	U(crack, "hero").dented = {}
	var hit: Dictionary = Rules.apply(crack, {"type": "skill", "id": "thug", "skill": "strike", "target": U(crack, "hero").pos})
	ok(hit.ok and U(crack, "hero").broken.has("plate"), "轻装囊:挨物理外层甲裂开")
	ok(str(D.hooks_text("light_pack")).contains("挨打即裂甲") and str(D.hooks_text("light_pack")).contains("湿格"), "轻装囊代价与利可读")

func t_mire_nose() -> void:
	ok(bool(db.relics.mire_nose.hooks.mud_free) and bool(db.relics.mire_nose.hooks.rubble_mud), "泥鼻:泥地自由,踩碎土成泥")
	var slow := A([["hero", Vector2i(0, 0)]])
	Board.tile(slow, Vector2i(1, 0)).type = "mud"
	Board.tile(slow, Vector2i(2, 0)).type = "mud"
	var hero0 = U(slow, "hero")
	ok(not Rules.move_path_ok(slow, hero0, [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]), "没泥鼻:两格泥加一格干地走不动")
	var glide := A([["hero", Vector2i(0, 0)], ["thug", Vector2i(0, 5)]])
	glide.team_mods = _mods(["mire_nose"])
	Board.tile(glide, Vector2i(1, 0)).type = "mud"
	Board.tile(glide, Vector2i(2, 0)).type = "mud"
	var hero = U(glide, "hero")
	ok(Rules.step_cost(glide, hero, Vector2i(1, 0)) == 1, "泥鼻:泥里按1格算")
	ok(Rules.move_path_ok(glide, hero, [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]), "泥鼻:泥里三步走得动")
	var left: Dictionary = Rules.apply(glide, {"type": "move", "id": "hero", "path": [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]})
	ok(left.ok and hero.pos == Vector2i(3, 0) and int(hero.spent_move) == 3 and C.has(glide, hero, "wet") and not C.has(glide, hero, "shocked"), "泥鼻:走过泥只湿身不触电")
	var stomp := A([["hero", Vector2i(0, 0)], ["thug", Vector2i(0, 5)]])
	stomp.team_mods = _mods(["mire_nose"])
	_rubble(stomp, Vector2i(1, 0))
	_rubble(stomp, Vector2i(2, 0))
	var h2 = U(stomp, "hero")
	ok(not Rules.move_path_ok(stomp, h2, [Vector2i(1, 0), Vector2i(2, 0)]), "泥鼻:连续两格碎土按泥算,走不动")
	var stepped: Dictionary = Rules.apply(stomp, {"type": "move", "id": "hero", "path": [Vector2i(1, 0)]})
	ok(stepped.ok and int(h2.spent_move) == 2 and Board.tile(stomp, Vector2i(1, 0)).type == "mud", "泥鼻:踩碎土花费2,格子变泥")
	ok(C.has(stomp, h2, "wet") and stepped.ev.any(func(e): return e.t == "tile_text" and str(e.s) == "踩成泥!"), "泥鼻:踩成的泥让自己湿身")
	ok(not C.has(stomp, h2, "shocked"), "湿身不标电")
	var foe := A([["hero", Vector2i(0, 6)], ["thug", Vector2i(0, 4)]])
	foe.team_mods = _mods(["mire_nose"])
	_rubble(foe, Vector2i(1, 4))
	var th = U(foe, "thug")
	ok(Rules.apply(foe, {"type": "move", "id": "thug", "path": [Vector2i(1, 4)]}).ok and int(th.spent_move) == 1 and Board.tile(foe, Vector2i(1, 4)).type == "dirt", "泥鼻不拖敌人的碎土")
	ok(str(D.hooks_text("mire_nose")).contains("踩碎土成泥") and str(D.hooks_text("mire_nose")).contains("泥"), "泥鼻代价与利可读")
