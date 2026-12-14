## 材质一眼能懂:木怕火(烧凹再烧毁)、湿铁引雷可链、皮耐火/油皮闷烧、布吸水、石不燃不引雷。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Fmt = preload("res://view/fmt.gd")

const NAMES := ["t_wood_fire", "t_wet_iron", "t_leather_oiled", "t_cloth_stone"]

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

func sk(s, id, skill, c) -> Dictionary:
	var u = U(s, id)
	u.acted = false
	u.moved = false
	if not skill in u.skills:
		u.skills.append(skill)
	return t.skill(s, id, skill, c)

func texts(r: Dictionary, id: String) -> Array:
	return r.ev.filter(func(e): return e.t == "text" and e.get("id", "") == id).map(func(e): return e.s)

func _wear(s: Dictionary, id: String, gear: Array) -> Dictionary:
	var u = U(s, id)
	u.equip = gear.duplicate()
	u.broken = {}
	u.dented = {}
	return u

func _dmg(r: Dictionary, id: String) -> int:
	for e in r.ev:
		if e.t == "dmg" and e.id == id:
			return int(e.n)
	return -1

func t_wood_fire() -> void:
	var s := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var b := _wear(s, "thug", ["shield"])
	var r := sk(s, "hero", "flame", b.pos)
	ok("木怕火!" in texts(r, "thug") and b.dented.has("shield") and not b.broken.has("shield"), "火打木盾:飘木怕火,先烧凹")
	ok(Fmt.float_text(db, {"t": "text", "s": "木怕火!"}, false) == "木怕火!", "木怕火会飘出来")
	ok(Fmt.summary(s, db, r.ev, false).contains("木怕火!"), "预览汇总里看得到木怕火")
	var r2 := sk(s, "hero", "flame", b.pos)
	ok(b.broken.has("shield") and "torso" in C.bare_parts(db, b), "再挨火:木盾烧毁,躯干裸露")
	ok(r2.ev.any(func(e): return e.t == "shatter" and e.equip == "shield" and e.get("burnt", false) and "torso" in e.bare), "烧毁事件写明裸露")
	var inn := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var bi := _wear(inn, "thug", ["iron", "shield"])
	sk(inn, "hero", "flame", bi.pos)
	var ri := sk(inn, "hero", "flame", bi.pos)
	ok(bi.broken.has("shield") and not bi.broken.has("iron") and not "torso" in C.bare_parts(db, bi), "木盾烧掉后露铁甲,躯干不裸")
	ok(ri.ev.any(func(e): return e.t == "shatter" and "torso" in e.get("inner", [])), "烧毁事件落到里层")
	var bk := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var bb := _wear(bk, "thug", ["bark"])
	sk(bk, "hero", "flame", bb.pos)
	sk(bk, "hero", "flame", bb.pos)
	ok(bb.broken.has("bark") and "torso" in C.bare_parts(db, bb), "木甲同样烧凹再烧毁")
	var dented := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var bd := _wear(dented, "thug", ["shield"])
	bd.dented["shield"] = true
	sk(dented, "hero", "flame", bd.pos)
	ok(bd.broken.has("shield"), "已经烧凹的木盾,再挨一下火就烧毁")
	var wet := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var bw := _wear(wet, "thug", ["shield"])
	C.set_status(wet, db, [], bw, "wet")
	var rw := sk(wet, "hero", "flame", bw.pos)
	ok(not "木怕火!" in texts(rw, "thug") and not bw.dented.has("shield") and not bw.broken.has("shield"), "湿身:火烧不凹木盾")

func t_wet_iron() -> void:
	var s := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)], ["mage", Vector2i(4, 3)]])
	var b := _wear(s, "thug", ["iron"])
	var dry_hp: int = U(s, "mage").hp
	var dry := sk(s, "hero", "bolt", b.pos)
	ok(not "湿铁引雷!" in texts(dry, "thug") and "导电触电!" in texts(dry, "thug"), "干铁挨雷:不飘湿铁引雷")
	ok(U(s, "mage").hp < dry_hp, "干铁本身导电,雷仍能链到旁边")
	var w := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)], ["mage", Vector2i(4, 3)]])
	var bw := _wear(w, "thug", ["iron"])
	C.set_status(w, db, [], bw, "wet")
	var hp0: int = U(w, "mage").hp
	var r := sk(w, "hero", "bolt", bw.pos)
	ok("湿铁引雷!" in texts(r, "thug"), "湿铁挨雷:飘湿铁引雷")
	ok(U(w, "mage").hp < hp0, "湿铁引雷可以链到旁边的人")
	ok(not bw.broken.has("iron"), "雷不会砸碎铁甲")
	var fire := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var bf := _wear(fire, "thug", ["iron"])
	var rf := sk(fire, "hero", "flame", bf.pos)
	ok("铁不着" in texts(rf, "thug") and not bf.broken.has("iron") and not C.has(fire, bf, "exposed"), "火打铁甲:飘铁不着,不破绽")
	C.set_status(fire, db, [], bf, "burning")
	Rules.end_round(fire)
	ok(not bf.broken.has("iron"), "铁甲燃烧到回合结束也不烧毁")

func t_leather_oiled() -> void:
	var wood := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var bw := _wear(wood, "thug", ["shield"])
	var rw := sk(wood, "hero", "flame", bw.pos)
	var leather := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var bl := _wear(leather, "thug", ["leather"])
	var rl := sk(leather, "hero", "flame", bl.pos)
	ok("皮耐火" in texts(rl, "thug") and not "木怕火!" in texts(rl, "thug"), "火打皮甲:飘皮耐火")
	ok(not bl.broken.has("leather") and not bl.dented.has("leather") and not C.has(leather, bl, "exposed"), "皮甲不烧凹、不破绽")
	ok(_dmg(rl, "thug") < _dmg(rw, "thug"), "皮比木耐火 %d < %d" % [_dmg(rl, "thug"), _dmg(rw, "thug")])
	C.set_status(leather, db, [], bl, "burning")
	Rules.end_round(leather)
	ok(not bl.broken.has("leather"), "普通皮烧到回合结束也不毁")
	var oil := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var bo := _wear(oil, "thug", ["oiled"])
	var ro := sk(oil, "hero", "flame", bo.pos)
	sk(oil, "hero", "flame", bo.pos)
	ok("油皮闷烧" in texts(ro, "thug") and not bo.broken.has("oiled"), "油皮闷烧:连挨两下火也不烧毁")
	C.set_status(oil, db, [], bo, "burning")
	var ev := Rules.end_round(oil)
	ok(bo.broken.has("oiled") and ev.any(func(e): return e.t == "shatter" and e.get("burnt", false)), "油皮要燃烧收尾才烧毁")

func t_cloth_stone() -> void:
	var on := A([["hero", Vector2i(1, 3)], ["mage", Vector2i(5, 3)]])
	Board.tile(on, Vector2i(1, 3)).type = "puddle"
	Board.tile(on, Vector2i(5, 3)).type = "puddle"
	var ev := []
	C.enter_cell(on, db, ev, U(on, "hero"))
	C.enter_cell(on, db, ev, U(on, "mage"))
	ok(C.has(on, U(on, "hero"), "wet") and C.has(on, U(on, "mage"), "wet"), "踩水洼都会湿")
	ok(ev.any(func(e): return e.t == "text" and e.id == "mage" and e.s == "布吸水!"), "布甲踩水:飘布吸水")
	ok(not ev.any(func(e): return e.get("id", "") == "hero" and e.get("s", "") == "布吸水!"), "皮甲不飘布吸水")
	Rules.end_round(on)
	Rules.end_round(on)
	ok(C.has(on, U(on, "hero"), "wet") and C.has(on, U(on, "mage"), "wet"), "湿两回合结束都还在")
	Rules.end_round(on)
	ok(not C.has(on, U(on, "hero"), "wet") and C.has(on, U(on, "mage"), "wet"), "布比皮多湿一回合")
	var st := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)], ["mage", Vector2i(4, 3)]])
	var bs := _wear(st, "thug", ["crystal_mail"])
	var hp0: int = U(st, "mage").hp
	var rf := sk(st, "hero", "flame", bs.pos)
	ok("石不燃" in texts(rf, "thug") and not bs.broken.has("crystal_mail") and not C.has(st, bs, "exposed"), "火打石甲:飘石不燃")
	var rb := sk(st, "hero", "bolt", bs.pos)
	ok("石不引雷" in texts(rb, "thug") and not "导电触电!" in texts(rb, "thug") and not "湿铁引雷!" in texts(rb, "thug"), "干石挨雷:飘石不引雷")
	ok(U(st, "mage").hp == hp0, "石不把雷链到旁边")
