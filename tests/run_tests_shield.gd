## 盾:正面近战挡住并凹,侧面/背后绕过;再砸、撬、破甲击破。
## 击破后覆盖部位裸露,或落到里层;失去这面盾的材质。木盾怕火,铁塔盾导电。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Aim = preload("res://core/aim.gd")
const Binds = preload("res://core/binds.gd")
const Fmt = preload("res://view/fmt.gd")

const NAMES := ["t_front_side_back", "t_smash_pry_break", "t_inner_layer", "t_wood_fire", "t_iron_lightning"]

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

func sk(s, id, skill, c, part := "") -> Dictionary:
	var u = U(s, id)
	u.acted = false
	u.moved = false
	u.cd.clear()
	if not skill in u.skills:
		u.skills.append(skill)
	return t.skill(s, id, skill, c, part)

func texts(r: Dictionary, id: String) -> Array:
	return r.ev.filter(func(e): return e.t == "text" and e.get("id", "") == id).map(func(e): return e.s)

func _wear(s: Dictionary, id: String, gear: Array) -> Dictionary:
	var u = U(s, id)
	u.equip = gear.duplicate()
	u.broken = {}
	u.dented = {}
	u.facing = Vector2i(0, 1)
	return u

func _front(gear: Array) -> Dictionary:
	var s := A([["hero", Vector2i(3, 4)], ["thug", Vector2i(3, 3)]])
	_wear(s, "thug", gear)
	return s

func t_front_side_back() -> void:
	var s := _front(["shield"])
	var b = U(s, "thug")
	var hp0: int = b.hp
	var r := sk(s, "hero", "strike", b.pos)
	ok(b.hp == hp0 and r.ev.any(func(e): return e.get("blocked", false) and not e.get("cracked", false)), "木盾挡住正面重击")
	ok(b.dented.has("shield") and "盾挡!" in texts(r, "thug") and "盾凹了!" in texts(r, "thug"), "第一下砸凹,飘字能看懂挡")
	U(s, "hero").acted = false
	var pv: Dictionary = Rules.preview(s, {"type": "skill", "id": "hero", "skill": "strike", "target": b.pos, "part": ""})
	ok(Fmt.summary(s, db, pv.ev, false).contains("盾会被砸破"), "再砸的预览是击破")
	var side := A([["hero", Vector2i(4, 3)], ["thug", Vector2i(3, 3)]])
	var bs = _wear(side, "thug", ["shield"])
	var hs: int = bs.hp
	var rs: Dictionary = sk(side, "hero", "strike", bs.pos)
	ok(bs.hp < hs and not rs.ev.any(func(e): return e.get("blocked", false)), "侧面绕过盾")
	ok(rs.ev.any(func(e): return e.t == "dmg" and e.id == "thug" and int(e.armor) > 0), "侧面仍打在甲上")
	var back := A([["hero", Vector2i(3, 2)], ["thug", Vector2i(3, 3)]])
	var bb = _wear(back, "thug", ["shield"])
	var hb: int = bb.hp
	var rb: Dictionary = sk(back, "hero", "strike", bb.pos)
	ok(bb.hp < hb and not rb.ev.any(func(e): return e.get("blocked", false)), "背后绕过盾")
	var thrust := _front(["shield"])
	var bt = U(thrust, "thug")
	sk(thrust, "hero", "strike", bt.pos)
	var rl: Dictionary = sk(thrust, "hero", "lunge", bt.pos)
	ok(not bt.broken.has("shield") and rl.ev.any(func(e): return e.get("blocked", false) and not e.get("cracked", false)), "刺不破已凹的盾")

func t_smash_pry_break() -> void:
	var s := _front(["shield"])
	var b = U(s, "thug")
	var h = U(s, "hero")
	sk(s, "hero", "strike", b.pos)
	var r2: Dictionary = sk(s, "hero", "strike", b.pos)
	ok(b.broken.has("shield") and not C.has_shield(db, b) and b.hp == b.max_hp, "再砸击破木盾,这一击不掉血")
	ok("torso" in C.bare_parts(db, b) and C.armor(db, b, "torso") == 0, "击破后躯干裸露,护甲归零")
	ok(not "flammable_gear" in C.tags(s, db, b), "击破后失去木盾的可燃")
	ok("盾破了!" in texts(r2, "thug") and r2.ev.any(func(e): return e.get("cracked", false)), "飘字是盾破了")
	ok(Aim.should_aim(s, db, h, db.skills.strike, b), "裸露躯干可进瞄准")
	ok(Binds.vital(db, b, "torso", s), "无甲躯干是要害")
	b.hp = maxi(int(float(b.max_hp) * 0.2), 1)
	var r3: Dictionary = sk(s, "hero", "strike", b.pos, "torso")
	ok("处决!" in texts(r3, "thug"), "裸露残血躯干可处决")
	var pry := _front(["shield"])
	var bp = U(pry, "thug")
	sk(pry, "hero", "strike", bp.pos)
	sk(pry, "hero", "pry_armor", bp.pos)
	ok(bp.broken.has("shield") and "torso" in C.bare_parts(db, bp) and not "flammable_gear" in C.tags(pry, db, bp), "撬掉凹盾:裸露并失去材质")
	var br := _front(["shield"])
	var bb = U(br, "thug")
	var hp1: int = bb.hp
	var ra: Dictionary = sk(br, "hero", "armor_break", bb.pos)
	ok(bb.broken.has("shield") and bb.hp == hp1 and ra.ev.any(func(e): return e.get("cracked", false)), "破甲技正面直接击破,不掉血")
	ok("torso" in C.bare_parts(db, bb) and C.armor(db, bb, "torso") == 0, "破甲击破后躯干裸露")

func t_inner_layer() -> void:
	var s := _front(["iron", "shield"])
	var b = U(s, "thug")
	ok("flammable_gear" in C.tags(s, db, b) and not C.metal_on(db, b, "torso"), "木盾盖住躯干:怕火,躯干不引雷")
	sk(s, "hero", "strike", b.pos)
	var r: Dictionary = sk(s, "hero", "strike", b.pos)
	ok(b.broken.has("shield") and not b.broken.has("iron"), "再砸只破外层木盾")
	ok(not "torso" in C.bare_parts(db, b) and C.armor(db, b, "torso") > 0, "里层铁甲还在,躯干不裸露")
	ok(r.ev.any(func(e): return e.t == "shatter" and e.equip == "shield" and "torso" in e.get("inner", [])), "碎甲事件落到里层")
	ok(C.metal_on(db, b, "torso") and not "flammable_gear" in C.tags(s, db, b), "外盾没了,躯干按铁甲,不再怕火")
	ok(not Binds.vital(db, b, "torso", s), "里层还在就不是无甲要害")

func t_wood_fire() -> void:
	var s := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var b = _wear(s, "thug", ["shield"])
	var r: Dictionary = sk(s, "hero", "flame", b.pos)
	ok("木/油装备着火!" in texts(r, "thug") and C.has(s, b, "exposed") and not b.broken.has("shield"), "火烧木盾:破绽,盾还在")
	var wet := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var bw = _wear(wet, "thug", ["shield"])
	C.set_status(wet, db, [], bw, "wet")
	var rw: Dictionary = sk(wet, "hero", "flame", bw.pos)
	ok(not "木/油装备着火!" in texts(rw, "thug") and not bw.broken.has("shield"), "湿身:火烧不着木盾")
	var burn := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var bb = _wear(burn, "thug", ["shield"])
	C.set_status(burn, db, [], bb, "burning")
	Rules.end_round(burn)
	ok(bb.broken.has("shield") and "torso" in C.bare_parts(db, bb) and not "flammable_gear" in C.tags(burn, db, bb), "烧毁木盾:躯干裸露,不再怕火")
	ok(Aim.should_aim(burn, db, U(burn, "hero"), db.skills.strike, bb), "烧毁后裸露可瞄准")

func t_iron_lightning() -> void:
	var s := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var g = _wear(s, "thug", ["tower_shield"])
	var r: Dictionary = sk(s, "hero", "bolt", g.pos)
	ok("导电触电!" in texts(r, "thug") and "金属甲引雷(无视魔防)" in texts(r, "thug"), "雷打铁塔盾:导电并引雷")
	var wet := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var gw = _wear(wet, "thug", ["tower_shield"])
	C.set_status(wet, db, [], gw, "wet")
	var rw: Dictionary = sk(wet, "hero", "bolt", gw.pos)
	ok("触电!(水被电离)" in texts(rw, "thug"), "湿身铁盾挨雷:水导电")
	var br := _front(["tower_shield"])
	var gb = U(br, "thug")
	sk(br, "hero", "strike", gb.pos)
	sk(br, "hero", "strike", gb.pos)
	ok(gb.broken.has("tower_shield") and "torso" in C.bare_parts(db, gb) and not "conductive" in C.tags(br, db, gb), "砸破铁盾:躯干裸露,不再导电")
	var r2: Dictionary = sk(br, "hero", "bolt", gb.pos)
	ok(not "导电触电!" in texts(r2, "thug") and not "金属甲引雷(无视魔防)" in texts(r2, "thug"), "盾没了,雷不再沿铁盾入体")
	ok(Aim.should_aim(br, db, U(br, "hero"), db.skills.strike, gb), "铁盾破了也能进瞄准")
