## relic-dual-pet:四件宠物蛋/保管者双刃遗物。壳抱换甲、引雏换被追、窝径换移速、壳撑换破绽。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const AI = preload("res://core/ai.gd")
const Db = preload("res://core/db.gd")
const Mods = preload("res://core/mods.gd")
const Pace = preload("res://core/pace.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const D = preload("res://view/desc.gd")

const NAMES := ["t_shell_clutch", "t_lure_egg", "t_brood_mire", "t_brace_egg"]
const IDS := ["shell_clutch", "lure_egg", "brood_mire", "brace_egg"]

var t: Object
var db: Dictionary

func run(main: Object) -> void:
	t = main
	db = Db.get_data()
	for n in NAMES:
		var before: int = t.fails
		db.config.difficulty = "normal"
		db.run.egg.on_slam = "drop"
		call(n)
		print(("PASS " if t.fails == before else "FAIL ") + n)
	db.config.difficulty = "normal"
	db.run.egg.on_slam = "drop"

func ok(c: bool, m: String) -> void:
	t.check(c, m)

func U(s, id):
	return Rules.unit(s, id)

func A(spec: Array) -> Dictionary:
	return t.arena(spec)

func _mods(ids: Array) -> Dictionary:
	return {"player": Mods.merge(db, ids), "enemy": {}}

func _said(ev: Array, id: String, msg: String) -> bool:
	return ev.any(func(e): return e.get("t", "") == "text" and str(e.get("id", "")) == id and str(e.get("s", "")) == msg)

func _dmg(ev: Array, id: String) -> Dictionary:
	for e in ev:
		if str(e.get("t", "")) == "dmg" and str(e.get("id", "")) == id:
			return e
	return {}

func _plate(u: Dictionary) -> void:
	u.equip = ["plate"]
	u.broken = {}
	u.dented = {}

func _slam(s: Dictionary, id: String) -> Array:
	var ev := []
	s.actor = "giant"
	C.knock(s, db, ev, U(s, id), Vector2i(1, 0), 999)
	s.actor = ""
	return ev

func _pool() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	var early := Run.new_run("hero", "normal", 2)
	ok(IDS.all(func(id): return not Pace.relic_ok(early, id)), "四件不进第1层简单池")
	early.floor = 2
	ok(IDS.all(func(id): return not Pace.relic_ok(early, id)), "四件不在第2层")
	early.floor = 3
	ok(IDS.all(func(id): return Pace.relic_ok(early, id)), "第3层可出这四件")
	var pool: Array = Rw.relic_pool(early)
	ok(IDS.all(func(id): return id in pool and not id in Pace.cfg().simple_relics), "四件进复杂池,不进朴素池")
	ok(not "nest" in IDS and db.relics.nest.hooks.egg_no_expose, "不重复巢之护符")
	for id in IDS:
		ok(str(D.hooks_text(id)).begins_with("代价 " + str(db.relics[id].cost)), "%s 先写短代价" % db.relics[id].name)
		ok(not db.relics[id].has("foe_hooks"), "%s 代价在自己身上" % db.relics[id].name)

func t_shell_clutch() -> void:
	_pool()
	ok(db.relics.shell_clutch.hooks.egg_shell, "壳抱:钩子开着")
	var held: Dictionary = A([["hero", Vector2i(6, 3)], ["giant", Vector2i(5, 3)]])
	held.team_mods = _mods(["shell_clutch"])
	var h = U(held, "hero")
	_plate(h)
	h.egg = "golem_juv"
	var saved: Array = _slam(held, "hero")
	ok(h.egg == "golem_juv" and not held.get("ground_eggs", {}).has(h.pos), "有甲:蛋留在身上")
	ok(h.broken.has("plate") and C.armor(db, h, "torso") == 0, "护蛋的外层甲裂开,躯干不再挡")
	ok(C.has(held, h, "exposed") and _said(saved, "hero", "壳抱住了!") and not _said(saved, "hero", "蛋掉了!"), "人仍破绽,蛋没掉")
	var bare: Dictionary = A([["hero", Vector2i(6, 3)], ["giant", Vector2i(5, 3)]])
	bare.team_mods = _mods(["shell_clutch"])
	var hb = U(bare, "hero")
	hb.equip = []
	hb.broken = {}
	hb.egg = "golem_juv"
	var dropped: Array = _slam(bare, "hero")
	ok(hb.egg == null and bare.get("ground_eggs", {}).has(hb.pos) and _said(dropped, "hero", "蛋掉了!"), "没甲:蛋照旧掉在原地")
	ok(not _said(dropped, "hero", "壳抱住了!"), "没甲不喊壳抱")
	var plain: Dictionary = A([["hero", Vector2i(6, 3)], ["giant", Vector2i(5, 3)]])
	var hp = U(plain, "hero")
	_plate(hp)
	hp.egg = "golem_juv"
	var lost: Array = _slam(plain, "hero")
	ok(hp.egg == null and not hp.broken.has("plate") and _said(lost, "hero", "蛋掉了!"), "没遗物:甲还在,蛋掉了")
	db.run.egg.on_slam = "break"
	var cracked: Dictionary = A([["hero", Vector2i(6, 3)], ["giant", Vector2i(5, 3)]])
	cracked.team_mods = _mods(["shell_clutch"])
	var hc = U(cracked, "hero")
	_plate(hc)
	hc.egg = "golem_juv"
	var kept: Array = _slam(cracked, "hero")
	ok(hc.egg == "golem_juv" and hc.broken.has("plate") and not _said(kept, "hero", "蛋碎了!"), "碎蛋模式:甲仍替蛋裂开")
	var smashed: Dictionary = A([["hero", Vector2i(6, 3)], ["giant", Vector2i(5, 3)]])
	smashed.team_mods = _mods(["shell_clutch"])
	var hs = U(smashed, "hero")
	hs.equip = []
	hs.broken = {}
	hs.egg = "golem_juv"
	var broke: Array = _slam(smashed, "hero")
	ok(hs.egg == null and not smashed.has("ground_eggs") and _said(broke, "hero", "蛋碎了!"), "碎蛋模式没甲:蛋碎")
	db.run.egg.on_slam = "drop"

func t_lure_egg() -> void:
	ok(db.relics.lure_egg.hooks.egg_mark and int(db.relics.lure_egg.hooks.egg_chase) == 3, "引雏:近战破绽,追击再近3")
	var open: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	open.team_mods = _mods(["lure_egg"])
	var ho = U(open, "hero")
	ho.egg = "golem_juv"
	var mark: Dictionary = Rules.apply(open, {"type": "skill", "id": "hero", "skill": "strike", "target": U(open, "thug").pos})
	ok(mark.ok and C.has(open, U(open, "thug"), "exposed") and _said(mark.ev, "thug", "引雏!"), "持蛋近战让目标破绽")
	ok(ho.egg == "golem_juv", "这一击不把蛋打掉")
	var loose: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(3, 4)]])
	loose.team_mods = _mods(["lure_egg"])
	var plain: Dictionary = Rules.apply(loose, {"type": "skill", "id": "hero", "skill": "strike", "target": U(loose, "thug").pos})
	ok(plain.ok and not C.has(loose, U(loose, "thug"), "exposed") and not _said(plain.ev, "thug", "引雏!"), "没蛋:近战不因此破绽")
	var far: Dictionary = A([["hero", Vector2i(0, 4)], ["thug", Vector2i(3, 4)]])
	far.team_mods = _mods(["lure_egg"])
	U(far, "hero").egg = "golem_juv"
	var bolt: Dictionary = Rules.apply(far, {"type": "skill", "id": "hero", "skill": "bolt", "target": U(far, "thug").pos})
	ok(bolt.ok and not C.has(far, U(far, "thug"), "exposed") and not _said(bolt.ev, "thug", "引雏!"), "远程不引雏")
	var hunt: Dictionary = A([["hero", Vector2i(0, 0)], ["ally_tree", Vector2i(0, 6)], ["slime", Vector2i(0, 1)]])
	var foes: Array = [U(hunt, "hero"), U(hunt, "ally_tree")]
	var slime = U(hunt, "slime")
	ok(AI.pick_target(hunt, db, slime, foes).id == "hero", "无蛋:打最近")
	U(hunt, "ally_tree").egg = "golem_juv"
	ok(AI.pick_target(hunt, db, slime, foes).id == "hero", "原追击距离还是打更近的人")
	hunt.team_mods = _mods(["lure_egg"])
	ok(AI.pick_target(hunt, db, slime, foes).id == "ally_tree", "引雏:持蛋者被追得更紧")
	U(hunt, "ally_tree").egg = null
	ok(AI.pick_target(hunt, db, slime, foes).id == "hero", "蛋不在身上就不再加追")

func t_brood_mire() -> void:
	ok(db.relics.brood_mire.hooks.egg_trail and int(db.relics.brood_mire.hooks.egg_slow) == 1, "窝径:留泥,持蛋移动-1")
	var pace: Dictionary = A([["hero", Vector2i(1, 1)]])
	pace.team_mods = _mods(["brood_mire"])
	var hp = U(pace, "hero")
	var full: int = Rules.move_left(pace, hp)
	hp.egg = "golem_juv"
	ok(Rules.move_left(pace, hp) == full - 1 and full - 1 >= int(db.config.move_floor), "持蛋移动少1,仍不低于下限")
	hp.egg = null
	ok(Rules.move_left(pace, hp) == full, "放下蛋移动恢复")
	var trail: Dictionary = A([["hero", Vector2i(1, 1)], ["ally_tree", Vector2i(1, 2)], ["slime", Vector2i(7, 7)]])
	trail.team_mods = _mods(["brood_mire"])
	var ht = U(trail, "hero")
	ht.egg = "golem_juv"
	var step: Dictionary = Rules.apply(trail, {"type": "move", "id": "hero", "to": Vector2i(2, 1)})
	ok(step.ok and Board.tile(trail, Vector2i(1, 1)).type == "mud" and Board.tile(trail, Vector2i(2, 1)).type == "floor", "离开的空地变成泥,落点还是空地")
	ok(step.ev.any(func(e): return e.get("t", "") == "tile_text" and str(e.get("s", "")) == "窝成泥!"), "地上写窝成泥")
	var wade: Dictionary = Rules.apply(trail, {"type": "move", "id": "ally_tree", "to": Vector2i(1, 1)})
	ok(wade.ok and C.has(trail, U(trail, "ally_tree"), "wet"), "泥是湿的,踩上去会湿身")
	var grass: Dictionary = A([["hero", Vector2i(1, 1)]])
	grass.team_mods = _mods(["brood_mire"])
	Board.tile(grass, Vector2i(1, 1)).type = "grass"
	U(grass, "hero").egg = "golem_juv"
	var grew: Dictionary = Rules.apply(grass, {"type": "move", "id": "hero", "to": Vector2i(2, 1)})
	ok(grew.ok and Board.tile(grass, Vector2i(1, 1)).type == "grass", "草不会被踩成泥")
	var dirt: Dictionary = A([["hero", Vector2i(1, 1)]])
	dirt.team_mods = _mods(["brood_mire"])
	Board.tile(dirt, Vector2i(1, 1)).type = "dirt"
	U(dirt, "hero").egg = "golem_juv"
	var dug: Dictionary = Rules.apply(dirt, {"type": "move", "id": "hero", "to": Vector2i(2, 1)})
	ok(dug.ok and Board.tile(dirt, Vector2i(1, 1)).type == "mud", "土地也会变成泥")
	var empty: Dictionary = A([["hero", Vector2i(1, 1)]])
	empty.team_mods = _mods(["brood_mire"])
	var none: Dictionary = Rules.apply(empty, {"type": "move", "id": "hero", "to": Vector2i(2, 1)})
	ok(none.ok and Board.tile(empty, Vector2i(1, 1)).type == "floor", "没蛋不留泥")
	var off: Dictionary = A([["hero", Vector2i(1, 1)]])
	U(off, "hero").egg = "golem_juv"
	var plain: Dictionary = Rules.apply(off, {"type": "move", "id": "hero", "to": Vector2i(2, 1)})
	ok(plain.ok and Board.tile(off, Vector2i(1, 1)).type == "floor", "没遗物不留泥")

func t_brace_egg() -> void:
	ok(db.relics.brace_egg.hooks.egg_brace and db.relics.brace_egg.hooks.egg_open, "壳撑:甲不减半,挨打就破绽")
	var open: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(1, 4)]])
	open.team_mods = _mods(["brace_egg"])
	var ho = U(open, "hero")
	_plate(ho)
	ho.egg = "golem_juv"
	var poked: Dictionary = Rules.apply(open, {"type": "skill", "id": "thug", "skill": "strike", "target": ho.pos})
	ok(poked.ok and C.has(open, ho, "exposed") and _said(poked.ev, "hero", "抱蛋露了!"), "持蛋挨物理进入破绽")
	ok(ho.egg == "golem_juv" and not ho.broken.has("plate"), "这一下不掉蛋,也不因此裂甲")
	var shut: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(1, 4)]])
	shut.team_mods = _mods(["brace_egg"])
	_plate(U(shut, "hero"))
	var dry: Dictionary = Rules.apply(shut, {"type": "skill", "id": "thug", "skill": "strike", "target": U(shut, "hero").pos})
	ok(dry.ok and not C.has(shut, U(shut, "hero"), "exposed") and not _said(dry.ev, "hero", "抱蛋露了!"), "没蛋:普通一击不破绽")
	var braced: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(1, 4)]])
	braced.team_mods = _mods(["brace_egg"])
	var hb = U(braced, "hero")
	_plate(hb)
	hb.egg = "golem_juv"
	C.expose(braced, db, [], hb)
	braced.actor = "thug"
	var ev_b := []
	C.hit(braced, db, ev_b, hb, 8)
	var half: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(1, 4)]])
	var hh = U(half, "hero")
	_plate(hh)
	hh.egg = "golem_juv"
	C.expose(half, db, [], hh)
	half.actor = "thug"
	var ev_h := []
	C.hit(half, db, ev_h, hh, 8)
	var bn: int = int(_dmg(ev_b, "hero").get("n", -1))
	var hn: int = int(_dmg(ev_h, "hero").get("n", -1))
	ok(int(_dmg(ev_b, "hero").get("armor", 0)) == C.armor(db, hb, "torso") and int(_dmg(ev_h, "hero").armor) == floori(float(C.armor(db, hh, "torso")) * 0.5), "破绽里甲按满值,没遗物减半")
	ok(bn < hn and bn > 0 and _said(ev_b, "hero", "壳撑住甲!") and not _said(ev_h, "hero", "壳撑住甲!"), "同样一击,壳撑少掉血 %d < %d" % [bn, hn])
	var bare: Dictionary = A([["hero", Vector2i(2, 4)], ["thug", Vector2i(1, 4)]])
	bare.team_mods = _mods(["brace_egg"])
	var hr = U(bare, "hero")
	_plate(hr)
	C.expose(bare, db, [], hr)
	bare.actor = "thug"
	var ev_r := []
	C.hit(bare, db, ev_r, hr, 8)
	ok(int(_dmg(ev_r, "hero").armor) == floori(float(C.armor(db, hr, "torso")) * 0.5) and not _said(ev_r, "hero", "壳撑住甲!"), "没蛋:破绽仍把甲减半")
	var bolt: Dictionary = A([["hero", Vector2i(3, 4)], ["mage", Vector2i(0, 4)]])
	bolt.team_mods = _mods(["brace_egg"])
	var hm = U(bolt, "hero")
	hm.egg = "golem_juv"
	var caster = U(bolt, "mage")
	caster.skills = caster.skills.duplicate()
	caster.skills.append("bolt")
	var magic: Dictionary = Rules.apply(bolt, {"type": "skill", "id": "mage", "skill": "bolt", "target": hm.pos})
	ok(magic.ok and not C.has(bolt, hm, "exposed") and not _said(magic.ev, "hero", "抱蛋露了!"), "雷不因此破绽")
