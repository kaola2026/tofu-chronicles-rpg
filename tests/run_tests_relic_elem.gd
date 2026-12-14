## relic-dual-elem:四件元素反应/地形双刃遗物。余电、长芯、薄冰、滞泥。
## 湿格预告仍标湿。纯湿不标电。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Mods = preload("res://core/mods.gd")
const Pace = preload("res://core/pace.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Fx = preload("res://core/skill_fx.gd")
const D = preload("res://view/desc.gd")

const NAMES := ["t_spark_mat", "t_long_wick", "t_thin_ice", "t_mud_lag"]
const IDS := ["spark_mat", "long_wick", "thin_ice", "mud_lag"]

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

func _texts(r: Dictionary, id: String) -> Array:
	return r.ev.filter(func(e): return e.t == "text" and e.get("id", "") == id).map(func(e): return str(e.s))

func _tile_texts(r: Dictionary) -> Array:
	return r.ev.filter(func(e): return e.t == "tile_text").map(func(e): return str(e.s))

func _give(u: Dictionary, id: String) -> void:
	if not id in u.skills:
		u.skills.append(id)

func t_spark_mat() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	var early := Run.new_run("hero", "normal", 1)
	early.floor = 2
	ok(IDS.all(func(id): return not Pace.relic_ok(early, id)), "四件不在第2层")
	early.floor = 3
	ok(IDS.all(func(id): return Pace.relic_ok(early, id)), "第3层可出余电/长芯/薄冰/滞泥")
	var pool: Array = Rw.relic_pool(early)
	ok(IDS.all(func(id): return id in pool and not id in Pace.cfg().simple_relics), "四件进复杂池,不进朴素池")
	ok(D.hooks_text("spark_mat").begins_with("代价 踩湿即触电") and D.hooks_text("long_wick").contains("专注") and D.hooks_text("thin_ice").contains("破绽") and D.hooks_text("mud_lag").contains("失速"), "四件代价能读出来")
	var dry := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(4, 0)]])
	dry.team_mods = _mods(["spark_mat"])
	_give(U(dry, "mage"), "bolt")
	var poked: Dictionary = Rules.apply(dry, {"type": "skill", "id": "mage", "skill": "bolt", "target": U(dry, "hero").pos})
	ok(poked.ok and not C.has(dry, U(dry, "hero"), "shocked") and not C.has(dry, U(dry, "hero"), "exposed"), "余电不是潮行靴:干燥挨雷不因此触电")
	var bare := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(3, 0)]])
	Board.tile(bare, Vector2i(3, 0)).type = "puddle"
	var plain: Dictionary = Rules.apply(bare, {"type": "skill", "id": "hero", "skill": "bolt", "target": Vector2i(3, 0)})
	ok(plain.ok and Board.tile(bare, Vector2i(3, 0)).type == "floor" and not Board.tile(bare, Vector2i(3, 0)).st.has("spark"), "没余电:水洼蒸发成空地,不留火花")
	var muds := A([["hero", Vector2i(0, 0)], ["thug", Vector2i(2, 2)]])
	muds.team_mods = _mods(["spark_mat"])
	Board.tile(muds, Vector2i(2, 2)).type = "mud"
	Board.tile(muds, Vector2i(3, 0)).type = "puddle"
	var mud_bolt: Dictionary = Rules.apply(muds, {"type": "skill", "id": "hero", "skill": "bolt", "target": Vector2i(2, 2)})
	ok(mud_bolt.ok and Board.tile(muds, Vector2i(2, 2)).type == "mud" and not Board.tile(muds, Vector2i(2, 2)).st.has("spark") and Board.tile(muds, Vector2i(3, 0)).type == "puddle", "余电不把泥地蒸成火花,也不顺着泥电到旁边的水")
	var live := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(3, 0)], ["thug", Vector2i(4, 0)]])
	live.team_mods = _mods(["spark_mat"])
	Board.tile(live, Vector2i(3, 0)).type = "puddle"
	var evaporated: Dictionary = Rules.apply(live, {"type": "skill", "id": "hero", "skill": "bolt", "target": Vector2i(3, 0)})
	var spark := Board.tile(live, Vector2i(3, 0))
	ok(evaporated.ok and spark.type == "floor" and spark.st.has("spark") and "蒸发" in _tile_texts(evaporated) and "火花!" in _tile_texts(evaporated), "余电:水洼蒸发后留下火花")
	ok(Board.ground_marks(live, db, [Vector2i(3, 0)]).wet.is_empty(), "火花地板不再标湿")
	var spark_volt: Dictionary = Fx.volt_marks(live, db, U(live, "hero"), db.skills.bolt, Vector2i(3, 0))
	ok(spark_volt.cells.is_empty() and spark_volt.ids.is_empty(), "火花地板不因曾经是水就标电")
	if U(live, "mage").hp > 0:
		ok(Rules.apply(live, {"type": "move", "id": "mage", "path": [Vector2i(3, 1)]}).ok, "被蒸的人让开火花")
	var cloth = U(live, "thug")
	var hp_cloth: int = cloth.hp
	var stepped: Dictionary = Rules.apply(live, {"type": "move", "id": "thug", "path": [Vector2i(3, 0)]})
	ok(stepped.ok and cloth.pos == Vector2i(3, 0) and C.has(live, cloth, "shocked") and C.has(live, cloth, "exposed") and cloth.hp == hp_cloth and "踩到火花!" in _texts(stepped, "thug"), "布甲踩火花:触电破绽,不因此掉血")
	var iron := A([["hero", Vector2i(0, 1)], ["mage", Vector2i(3, 1)], ["thug", Vector2i(4, 1)]])
	iron.team_mods = _mods(["spark_mat"])
	Board.tile(iron, Vector2i(3, 1)).type = "puddle"
	ok(Rules.apply(iron, {"type": "skill", "id": "hero", "skill": "bolt", "target": Vector2i(3, 1)}).ok and Board.tile(iron, Vector2i(3, 1)).type == "floor" and Board.tile(iron, Vector2i(3, 1)).st.has("spark"), "铁甲这场也能蒸出水洼")
	if U(iron, "mage").hp > 0:
		ok(Rules.apply(iron, {"type": "move", "id": "mage", "path": [Vector2i(3, 2)]}).ok, "铁甲这场让开落点")
	var plated = U(iron, "thug")
	plated.equip = ["plate"]
	plated.broken = {}
	var hp_iron: int = plated.hp
	var zapped: Dictionary = Rules.apply(iron, {"type": "move", "id": "thug", "path": [Vector2i(3, 1)]})
	ok(zapped.ok and plated.hp < hp_iron and C.has(iron, plated, "shocked") and C.has(iron, plated, "exposed") and ("导电触电!" in _texts(zapped, "thug") or "金属甲引雷(无视魔防)" in _texts(zapped, "thug")), "铁甲踩火花:电引进身体,比布甲更伤")
	var wet_step := A([["hero", Vector2i(0, 2)]])
	wet_step.team_mods = _mods(["spark_mat"])
	Board.tile(wet_step, Vector2i(1, 2)).type = "puddle"
	var hero = U(wet_step, "hero")
	var hp0: int = hero.hp
	var splashed: Dictionary = Rules.apply(wet_step, {"type": "move", "id": "hero", "path": [Vector2i(1, 2)]})
	ok(splashed.ok and C.has(wet_step, hero, "wet") and C.has(wet_step, hero, "shocked") and C.has(wet_step, hero, "exposed") and hero.hp == hp0 and "踩湿触电!" in _texts(splashed, "hero"), "余电:自己踩湿也触电破绽,不另扣血")
	var calm := A([["hero", Vector2i(0, 2)]])
	Board.tile(calm, Vector2i(1, 2)).type = "puddle"
	var walked: Dictionary = Rules.apply(calm, {"type": "move", "id": "hero", "path": [Vector2i(1, 2)]})
	ok(walked.ok and C.has(calm, U(calm, "hero"), "wet") and not C.has(calm, U(calm, "hero"), "shocked") and not C.has(calm, U(calm, "hero"), "exposed"), "没余电:踩湿只湿身")
	var mark := A([["hero", Vector2i(0, 4)]])
	mark.team_mods = _mods(["spark_mat"])
	Board.tile(mark, Vector2i(1, 4)).type = "puddle"
	Board.tile(mark, Vector2i(2, 4)).st["wet"] = 9
	var g: Dictionary = Board.ground_marks(mark, db, [Vector2i(1, 4), Vector2i(2, 4)])
	ok(Vector2i(1, 4) in g.wet and Vector2i(2, 4) in g.wet, "余电不取消湿徽章")
	var vz: Dictionary = Fx.volt_marks(mark, db, U(mark, "hero"), db.skills.bolt, Vector2i(1, 4))
	ok(Vector2i(1, 4) in vz.cells and not Vector2i(2, 4) in vz.cells and vz.ids.is_empty(), "水洼仍可标电;旁边的纯湿不因余电标电")

func _fire_at(s: Dictionary, who: String, c: Vector2i) -> Dictionary:
	_give(U(s, who), "fireball")
	U(s, who).focus = 3
	U(s, who).acted = false
	U(s, who).cd.clear()
	return Rules.apply(s, {"type": "skill", "id": who, "skill": "fireball", "target": c})

func _splash(s: Dictionary, who: String, c: Vector2i) -> Dictionary:
	_give(U(s, who), "splash")
	U(s, who).focus = maxi(int(U(s, who).focus), 1)
	U(s, who).acted = false
	U(s, who).cd.clear()
	return Rules.apply(s, {"type": "skill", "id": who, "skill": "splash", "target": c})

func t_long_wick() -> void:
	var c := Vector2i(3, 2)
	var plain := A([["hero", Vector2i(0, 2)], ["hero_dwarf", Vector2i(3, 4)]])
	ok(_fire_at(plain, "hero", c).ok, "没长芯也能火球")
	var plain_left: int = int(Board.tile(plain, c).st.get("fire", 0)) - int(plain.round)
	var wick := A([["hero", Vector2i(0, 2)], ["hero_dwarf", Vector2i(3, 4)], ["mage", Vector2i(6, 2)]])
	wick.team_mods = _mods(["long_wick"])
	var lit: Dictionary = _fire_at(wick, "hero", c)
	var ally = U(wick, "hero_dwarf")
	ok(lit.ok and int(Board.tile(wick, c).st.get("fire", 0)) - int(wick.round) == plain_left and plain_left == int(db.config.fire.floor_rounds), "长芯不加火焰回合,不是燎原坛")
	ok(not C.has(wick, ally, "burning") and not lit.ev.any(func(e): return str(e.get("s", "")) == "友军吃烫!"), "长芯不烫旁边的友军")
	var once: Dictionary = _splash(wick, "hero", c)
	ok(once.ok and Board.tile(wick, c).st.has("fire") and "焰还咬着!" in _tile_texts(once) and not Board.tile(wick, c).has("cling"), "长芯:第一下水浇不灭")
	var twice: Dictionary = _splash(wick, "hero", c)
	ok(twice.ok and not Board.tile(wick, c).st.has("fire") and not "焰还咬着!" in _tile_texts(twice), "长芯:第二下水才灭")
	var foe := A([["hero", Vector2i(0, 2)], ["mage", Vector2i(6, 2)]])
	foe.team_mods = _mods(["long_wick"])
	ok(_fire_at(foe, "mage", c).ok and not Board.tile(foe, c).has("cling"), "敌人的火不挂长芯")
	var washed: Dictionary = _splash(foe, "hero", c)
	ok(washed.ok and not Board.tile(foe, c).st.has("fire") and not "焰还咬着!" in _tile_texts(washed), "泼掉敌人的火,一下就灭")
	var soaked := A([["hero", Vector2i(1, 1)], ["mage", Vector2i(4, 1)]])
	soaked.team_mods = _mods(["long_wick"])
	U(soaked, "hero").focus = 3
	var doused: Dictionary = _splash(soaked, "mage", U(soaked, "hero").pos)
	ok(doused.ok and int(U(soaked, "hero").focus) == 2 and "专注被浇灭!" in _texts(doused, "hero"), "长芯:泼到自己身上掉1点专注")
	var dry := A([["hero", Vector2i(1, 1)], ["mage", Vector2i(4, 1)]])
	U(dry, "hero").focus = 3
	var spared: Dictionary = _splash(dry, "mage", U(dry, "hero").pos)
	ok(spared.ok and int(U(dry, "hero").focus) == 3 and not "专注被浇灭!" in _texts(spared, "hero"), "没长芯:泼水不掉专注")
	var puddle := A([["hero", Vector2i(0, 0)]])
	puddle.team_mods = _mods(["long_wick"])
	Board.tile(puddle, Vector2i(1, 0)).type = "puddle"
	U(puddle, "hero").focus = 3
	var waded: Dictionary = Rules.apply(puddle, {"type": "move", "id": "hero", "path": [Vector2i(1, 0)]})
	ok(waded.ok and C.has(puddle, U(puddle, "hero"), "wet") and int(U(puddle, "hero").focus) == 2 and "专注被浇灭!" in _texts(waded, "hero"), "长芯:踩进水里也浇灭专注")

func _freeze(s: Dictionary, c: Vector2i) -> Dictionary:
	_give(U(s, "hero"), "freeze")
	U(s, "hero").focus = 3
	U(s, "hero").acted = false
	U(s, "hero").cd.clear()
	return Rules.apply(s, {"type": "skill", "id": "hero", "skill": "freeze", "target": c})

func t_thin_ice() -> void:
	var slide: int = int(db.config.physics.ice_slide)
	ok(slide == 2, "冰面基础滑行仍是2格")
	var plain := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(1, 3)]])
	Board.tile(plain, Vector2i(2, 3)).type = "puddle"
	ok(_freeze(plain, Vector2i(2, 3)).ok and Board.tile(plain, Vector2i(2, 3)).type == "ice" and not Board.tile(plain, Vector2i(2, 3)).get("slick", false), "没薄冰:湿地结冰,但不加滑")
	U(plain, "hero").acted = false
	ok(Rules.apply(plain, {"type": "skill", "id": "hero", "skill": "wind", "target": U(plain, "thug").pos}).ok, "没薄冰也能风推")
	ok(U(plain, "thug").pos == Vector2i(1 + 1 + slide, 3) and not C.has(plain, U(plain, "thug"), "exposed"), "没薄冰:推1再滑2,落地不破绽")
	var slick := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(1, 3)]])
	slick.team_mods = _mods(["thin_ice"])
	Board.tile(slick, Vector2i(2, 3)).type = "puddle"
	var froze: Dictionary = _freeze(slick, Vector2i(2, 3))
	ok(froze.ok and Board.tile(slick, Vector2i(2, 3)).type == "ice" and Board.tile(slick, Vector2i(2, 3)).get("slick", false) and "薄冰!" in _tile_texts(froze), "薄冰:我方冻出的冰带滑")
	U(slick, "hero").acted = false
	var blew: Dictionary = Rules.apply(slick, {"type": "skill", "id": "hero", "skill": "wind", "target": U(slick, "thug").pos})
	ok(blew.ok and U(slick, "thug").pos == Vector2i(1 + 1 + slide + 1, 3) and C.has(slick, U(slick, "thug"), "exposed"), "薄冰:击退多滑1格,落地破绽")
	ok("滑!" in _texts(blew, "thug") and "薄冰滑!" in _texts(blew, "thug") and "落地破绽!" in _texts(blew, "thug"), "薄冰滑行有自己的句子")
	var road := A([["hero", Vector2i(0, 0)], ["thug", Vector2i(7, 7)]])
	road.team_mods = _mods(["thin_ice"])
	Board.tile(road, Vector2i(1, 0)).type = "puddle"
	ok(_freeze(road, Vector2i(1, 0)).ok, "脚下前方可以冻上")
	U(road, "hero").acted = false
	var skated: Dictionary = Rules.apply(road, {"type": "move", "id": "hero", "path": [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]})
	ok(skated.ok and U(road, "hero").pos == Vector2i(2, 0) and int(U(road, "hero").spent_move) == 1 and C.has(road, U(road, "hero"), "exposed") and "薄冰滑!" in _texts(skated, "hero") and "落地破绽!" in _texts(skated, "hero"), "薄冰:自己走上多滑1格,后面的路线取消,落地破绽")
	var sheet := A([["hero", Vector2i(0, 1)]])
	sheet.team_mods = _mods(["thin_ice"])
	Board.tile(sheet, Vector2i(1, 1)).type = "ice"
	var crossed: Dictionary = Rules.apply(sheet, {"type": "move", "id": "hero", "path": [Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1)]})
	ok(crossed.ok and U(sheet, "hero").pos == Vector2i(3, 1) and not C.has(sheet, U(sheet, "hero"), "exposed"), "普通冰面不因薄冰自己滑,也不是冰辙")
	var foe := A([["hero", Vector2i(0, 5)], ["thug", Vector2i(4, 5)]])
	foe.team_mods = _mods(["thin_ice"])
	Board.tile(foe, Vector2i(3, 5)).type = "puddle"
	ok(_freeze(foe, Vector2i(3, 5)).ok, "敌人前方的冰也是我方冻的")
	var slid: Dictionary = Rules.apply(foe, {"type": "move", "id": "thug", "path": [Vector2i(3, 5)]})
	ok(slid.ok and U(foe, "thug").pos == Vector2i(2, 5) and C.has(foe, U(foe, "thug"), "exposed") and "落地破绽!" in _texts(slid, "thug"), "敌人踩上这层冰也会多滑并破绽")

func t_mud_lag() -> void:
	var slow := A([["hero", Vector2i(0, 0)]])
	Board.tile(slow, Vector2i(1, 0)).type = "mud"
	Board.tile(slow, Vector2i(2, 0)).type = "mud"
	var hero0 = U(slow, "hero")
	ok(not Rules.move_path_ok(slow, hero0, [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]), "没滞泥:两格泥加一格干地走不动")
	ok(Rules.apply(slow, {"type": "move", "id": "hero", "path": [Vector2i(1, 0)]}).ok and int(hero0.spent_move) == 2, "没滞泥:一格泥花费2")
	var glide := A([["hero", Vector2i(0, 0)], ["thug", Vector2i(0, 5)]])
	glide.team_mods = _mods(["mud_lag"])
	Board.tile(glide, Vector2i(1, 0)).type = "mud"
	Board.tile(glide, Vector2i(2, 0)).type = "mud"
	Board.tile(glide, Vector2i(1, 5)).type = "mud"
	var hero = U(glide, "hero")
	var base: int = C.stat(db, hero, "move", glide)
	ok(base > 1, "失速前移动大于1")
	ok(Board.cost(glide, db, Vector2i(1, 0)) == 2 and Rules.step_cost(glide, hero, Vector2i(1, 0)) == 1, "滞泥只改走路的人,地块自己仍是2")
	ok(Board.ground_marks(glide, db, [Vector2i(1, 0)]).mud == [Vector2i(1, 0)], "滞泥不取消泥徽章")
	ok(Rules.move_path_ok(glide, hero, [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]), "滞泥:泥里按1格算,三步走得动")
	var left: Dictionary = Rules.apply(glide, {"type": "move", "id": "hero", "path": [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]})
	ok(left.ok and hero.pos == Vector2i(3, 0) and int(hero.spent_move) == 3 and C.has(glide, hero, "wet") and not C.has(glide, hero, "shocked"), "滞泥:走过泥再离泥,只湿身不触电")
	ok(int(hero.lag_round) == int(glide.round) + 1 and C.stat(db, hero, "move", glide) == base and "离泥失速!" in _texts(left, "hero"), "离泥的当回合还不失速")
	Rules.end_round(glide)
	ok(C.stat(db, hero, "move", glide) == base - 1 and Rules.move_left(glide, hero) == base - 1, "下一回合移动-1")
	Rules.end_round(glide)
	ok(C.stat(db, hero, "move", glide) == base, "再过一回合失速结束")
	var th = U(glide, "thug")
	Board.tile(glide, Vector2i(2, 5)).type = "mud"
	ok(not Rules.move_path_ok(glide, th, [Vector2i(1, 5), Vector2i(2, 5)]), "滞泥不让敌人把两格泥当成便宜路")
	Board.tile(glide, Vector2i(2, 5)).type = "floor"
	var foe_left: Dictionary = Rules.apply(glide, {"type": "move", "id": "thug", "path": [Vector2i(1, 5), Vector2i(2, 5)]})
	ok(foe_left.ok and th.pos == Vector2i(2, 5) and int(th.spent_move) == 3 and not th.has("lag_round") and not foe_left.ev.any(func(e): return str(e.get("s", "")) == "离泥失速!"), "敌人离开泥照常花钱,也不失速")
