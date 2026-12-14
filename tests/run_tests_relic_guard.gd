## dent-tell:四件防御双刃遗物。盾缘持盾多扛开战破绽、厚巾甲垫湿身减速、钉板首击不凹击退+1、沼守临终留命踩碎土成泥。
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
const D = preload("res://view/desc.gd")

const NAMES := ["t_pool", "t_guard_rim", "t_pad_coif", "t_nail_plate", "t_ward_mire"]
const IDS := ["guard_rim", "pad_coif", "nail_plate", "ward_mire"]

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

func _wear(u: Dictionary, gear: Array, face: Vector2i) -> void:
	u.equip = gear.duplicate()
	u.broken = {}
	u.dented = {}
	u.facing = face

func _smash(s: Dictionary) -> Dictionary:
	var th = U(s, "thug")
	th.acted = false
	th.cd.clear()
	return Rules.apply(s, {"type": "skill", "id": "thug", "skill": "strike", "target": U(s, "hero").pos})

func _texts(r: Dictionary, id: String) -> Array:
	return r.ev.filter(func(e): return e.t == "text" and e.get("id", "") == id).map(func(e): return e.s)

func _said(ev: Array, id: String, s: String) -> bool:
	return ev.any(func(e): return e.t == "text" and e.get("id", "") == id and str(e.s) == s)

func _dmg(ev: Array, id: String) -> Dictionary:
	for e in ev:
		if e.t == "dmg" and e.get("id", "") == id:
			return e
	return {}

func _reset(u: Dictionary, pos: Vector2i) -> void:
	u.pos = pos
	u.acted = false
	u.moved = false
	u.spent_move = 0
	u.cd.clear()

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
	ok(db.relics.guard_rim.name == "盾缘" and db.relics.pad_coif.name == "厚巾", "缘和巾")
	ok(db.relics.nail_plate.name == "钉板" and db.relics.ward_mire.name == "沼守", "板和守")

func t_guard_rim() -> void:
	ok(bool(db.relics.guard_rim.hooks.shield_hold) and bool(db.relics.guard_rim.hooks.self_expose), "盾缘:盾多扛,开战破绽")
	var run := Run.new_run("hero", "normal", 8)
	run.relics = ["guard_rim"]
	var battle: Dictionary = RB.build(run, {"id": 8, "type": "battle"})
	var hero = battle.units.filter(func(u): return u.id == "hero")[0]
	ok(C.has(battle, hero, "exposed"), "开战破绽")
	ok(battle.units.filter(func(u): return u.team == "enemy").all(func(u): return not C.has(battle, u, "exposed")), "敌人开战不破绽")
	var plain := A([["hero", Vector2i(3, 4)], ["thug", Vector2i(3, 3)]])
	_wear(U(plain, "hero"), ["shield"], Vector2i(0, -1))
	_smash(plain)
	var broke: Dictionary = _smash(plain)
	ok(U(plain, "hero").broken.has("shield") and broke.ev.any(func(e): return e.get("cracked", false)), "没盾缘:第二下砸破盾")
	var held := A([["hero", Vector2i(3, 4)], ["thug", Vector2i(3, 3)]])
	held.team_mods = _mods(["guard_rim"])
	_wear(U(held, "hero"), ["shield"], Vector2i(0, -1))
	var first: Dictionary = _smash(held)
	ok(U(held, "hero").dented.has("shield") and not U(held, "hero").broken.has("shield") and "盾凹了!" in _texts(first, "hero"), "盾缘:第一下仍只是凹")
	var second: Dictionary = _smash(held)
	ok(not U(held, "hero").broken.has("shield") and "厚面!" in _texts(second, "hero"), "盾缘:凹过的盾再扛一次砸")
	var third: Dictionary = _smash(held)
	ok(U(held, "hero").broken.has("shield") and third.ev.any(func(e): return e.get("cracked", false)), "盾缘:第三次砸才破")
	ok(str(D.hooks_text("guard_rim")).contains("开战就破绽") and str(D.hooks_text("guard_rim")).contains("盾"), "盾缘代价与利可读")

func t_pad_coif() -> void:
	ok(int(db.relics.pad_coif.hooks.armor_pad) == 1 and int(db.relics.pad_coif.hooks.wet_slow) == 1, "厚巾:甲垫+1,湿身移-1")
	var soft: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	soft.team_mods = _mods(["pad_coif"])
	var hs = U(soft, "hero")
	hs.equip = ["silk_mail"]
	hs.broken = {}
	hs.dented = {}
	var thick: Dictionary = Rules.apply(soft, {"type": "skill", "id": "thug", "skill": "strike", "target": hs.pos})
	var thick_d: Dictionary = _dmg(thick.ev, "hero")
	var base: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	var hb = U(base, "hero")
	hb.equip = ["silk_mail"]
	hb.broken = {}
	hb.dented = {}
	var base_hit: Dictionary = Rules.apply(base, {"type": "skill", "id": "thug", "skill": "strike", "target": hb.pos})
	var base_d: Dictionary = _dmg(base_hit.ev, "hero")
	ok(int(thick_d.get("armor", 0)) == int(base_d.get("armor", 0)) + 1 and int(base_d.n) - int(thick_d.n) == 1, "甲还在时物理少受1点")
	ok(_said(thick.ev, "hero", "缝甲更厚!") or int(thick_d.get("armor", 0)) > int(base_d.get("armor", 0)), "厚巾加厚生效")
	var run := Run.new_run("hero", "normal", 3)
	run.relics = ["pad_coif", "kettle"]
	var b: Dictionary = Rw.enter(run, Run.available(run)[0])
	var run2 := Run.new_run("hero", "normal", 3)
	run2.relics = ["kettle"]
	var b2: Dictionary = Rw.enter(run2, Run.available(run2)[0])
	ok(C.stat(db, U(b, "hero"), "move") == C.stat(db, U(b2, "hero"), "move") - 1, "厚巾代价:我方湿身移动-1")
	ok(not b.units.filter(func(u): return u.team == "enemy").any(func(u): return u.has("wet_slow")), "敌人不受减速")
	ok(str(D.hooks_text("pad_coif")).contains("湿身移速-1") and str(D.hooks_text("pad_coif")).contains("减伤"), "厚巾代价与利可读")

func t_nail_plate() -> void:
	ok(bool(db.relics.nail_plate.hooks.stud_guard) and int(db.relics.nail_plate.hooks.knocked_extra) == 1, "钉板:首击不凹,击退+1")
	var held: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	held.team_mods = _mods(["nail_plate"])
	var h = U(held, "hero")
	var th = U(held, "thug")
	h.equip = ["plate"]
	h.broken = {}
	h.dented = {}
	h.dent_scar = {}
	var first: Dictionary = Rules.apply(held, {"type": "skill", "id": "thug", "skill": "strike", "target": h.pos})
	ok(first.ok and not h.dented.has("plate") and not h.broken.has("plate") and _said(first.ev, "hero", "铆钉扛住!"), "第一下物理不留凹")
	_reset(h, Vector2i(2, 4))
	_reset(th, Vector2i(3, 4))
	var second: Dictionary = Rules.apply(held, {"type": "skill", "id": "thug", "skill": "strike", "target": h.pos})
	ok(second.ok and h.dented.has("plate") and not h.broken.has("plate"), "第二下才凹")
	var bare: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	var hb = U(bare, "hero")
	hb.equip = ["plate"]
	hb.dented = {}
	hb.dent_scar = {}
	var bare_hit: Dictionary = Rules.apply(bare, {"type": "skill", "id": "thug", "skill": "strike", "target": hb.pos})
	ok(bare_hit.ok and hb.dented.has("plate") and not _said(bare_hit.ev, "hero", "铆钉扛住!"), "没钉板:第一下就凹")
	var plain := A([["giant", Vector2i(0, 4)], ["hero", Vector2i(1, 4)]])
	ok(Rules.apply(plain, {"type": "skill", "id": "giant", "skill": "strike", "target": U(plain, "hero").pos}).ok, "巨人能推人")
	var shoved := A([["giant", Vector2i(0, 4)], ["hero", Vector2i(1, 4)]])
	shoved.team_mods = _mods(["nail_plate"])
	ok(Rules.apply(shoved, {"type": "skill", "id": "giant", "skill": "strike", "target": U(shoved, "hero").pos}).ok, "带钉板也能被推")
	ok(U(shoved, "hero").pos.x == U(plain, "hero").pos.x + 1, "钉板:自己被击退多1格")
	ok(str(D.hooks_text("nail_plate")).contains("被击退+1") and str(D.hooks_text("nail_plate")).contains("凹痕"), "钉板代价与利可读")

func t_ward_mire() -> void:
	ok(bool(db.relics.ward_mire.hooks.once_survive) and bool(db.relics.ward_mire.hooks.rubble_mud), "沼守:临终留命,踩碎土成泥")
	var die: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	die.team_mods = _mods(["ward_mire"])
	var hd = U(die, "hero")
	hd.equip = []
	hd.broken = {}
	hd.hp = 1
	var hit: Dictionary = Rules.apply(die, {"type": "skill", "id": "thug", "skill": "strike", "target": hd.pos})
	ok(hit.ok and hd.hp == 1 and _said(hit.ev, "hero", "临终守护!"), "沼守:首次致命留1HP")
	_reset(hd, Vector2i(2, 4))
	_reset(U(die, "thug"), Vector2i(3, 4))
	var hit2: Dictionary = Rules.apply(die, {"type": "skill", "id": "thug", "skill": "strike", "target": hd.pos})
	ok(hit2.ok and hd.hp <= 0, "沼守:第二次致命不再留")
	var plain: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	var hp = U(plain, "hero")
	hp.equip = []
	hp.hp = 1
	var raw: Dictionary = Rules.apply(plain, {"type": "skill", "id": "thug", "skill": "strike", "target": hp.pos})
	ok(raw.ok and hp.hp <= 0 and not _said(raw.ev, "hero", "临终守护!"), "没沼守:一击致死")
	var stomp := A([["hero", Vector2i(0, 0)], ["thug", Vector2i(0, 5)]])
	stomp.team_mods = _mods(["ward_mire"])
	_rubble(stomp, Vector2i(1, 0))
	var h2 = U(stomp, "hero")
	var stepped: Dictionary = Rules.apply(stomp, {"type": "move", "id": "hero", "path": [Vector2i(1, 0)]})
	ok(stepped.ok and int(h2.spent_move) == 2 and Board.tile(stomp, Vector2i(1, 0)).type == "mud", "沼守:踩碎土花费2,格子变泥")
	ok(C.has(stomp, h2, "wet") and not C.has(stomp, h2, "shocked"), "沼守:湿身不标电")
	ok(str(D.hooks_text("ward_mire")).contains("踩碎土成泥") and str(D.hooks_text("ward_mire")).contains("致命"), "沼守代价与利可读")
