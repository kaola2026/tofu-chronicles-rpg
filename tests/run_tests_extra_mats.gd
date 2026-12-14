## 橡胶绝缘、干铜引雷、甲壳怕火。木/铁/皮/布/石仍走 material-tell。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Fmt = preload("res://view/fmt.gd")

const NAMES := ["t_rubber", "t_copper", "t_shell"]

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

func _mult(r: Dictionary, id: String) -> float:
	for e in r.ev:
		if e.t == "dmg" and e.id == id:
			return float(e.mult)
	return -1.0

func t_rubber() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	var bare := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	_wear(bare, "thug", [])
	var rb := sk(bare, "hero", "bolt", U(bare, "thug").pos)
	var s := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var b := _wear(s, "thug", ["rubber_cloak"])
	var r := sk(s, "hero", "bolt", b.pos)
	ok("橡胶绝缘!" in texts(r, "thug") and not "导电触电!" in texts(r, "thug"), "干橡胶挨雷:飘橡胶绝缘")
	ok(is_equal_approx(_mult(r, "thug"), 0.5) and _mult(rb, "thug") > 0.9, "橡胶雷伤倍率减半")
	ok(_dmg(r, "thug") * 2 <= _dmg(rb, "thug"), "橡胶雷伤不高于裸身的一半 %d vs %d" % [_dmg(r, "thug"), _dmg(rb, "thug")])
	ok(Fmt.float_text(db, {"t": "text", "s": "橡胶绝缘!"}, false) == "橡胶绝缘!", "橡胶绝缘会飘出来")
	ok(Fmt.summary(s, db, r.ev, false).contains("橡胶绝缘!"), "预览汇总里看得到橡胶绝缘")
	var wet := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var bw := _wear(wet, "thug", ["rubber_cloak"])
	C.set_status(wet, db, [], bw, "wet")
	var rw := sk(wet, "hero", "bolt", bw.pos)
	ok(not "橡胶绝缘!" in texts(rw, "thug") and _dmg(rw, "thug") > _dmg(r, "thug"), "湿身破绝缘,雷伤不再减半")
	var metal := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var bm := _wear(metal, "thug", ["iron", "rubber_cloak"])
	var rm := sk(metal, "hero", "bolt", bm.pos)
	ok(not "橡胶绝缘!" in texts(rm, "thug") and "金属甲引雷(无视魔防)" in texts(rm, "thug"), "躯干露出铁甲:绝缘破")
	var helm := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var bh := _wear(helm, "thug", ["helm", "rubber_cloak"])
	var rh := sk(helm, "hero", "bolt", bh.pos)
	ok("橡胶绝缘!" in texts(rh, "thug") and not "金属甲引雷(无视魔防)" in texts(rh, "thug"), "铁盔不在雷的落点:橡胶仍绝缘")

func t_copper() -> void:
	var s := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)], ["mage", Vector2i(4, 3)]])
	var b := _wear(s, "thug", ["copper_mail"])
	var hp0: int = U(s, "mage").hp
	var r := sk(s, "hero", "bolt", b.pos)
	ok("铜引雷!" in texts(r, "thug") and "导电触电!" in texts(r, "thug"), "干铜挨雷:飘铜引雷")
	ok(U(s, "mage").hp < hp0, "干铜把雷链到旁边")
	ok(not b.broken.has("copper_mail"), "雷不砸碎铜甲")
	ok(Fmt.summary(s, db, r.ev, false).contains("铜引雷!"), "预览汇总里看得到铜引雷")
	var wet := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)], ["mage", Vector2i(4, 3)]])
	var bw := _wear(wet, "thug", ["copper_mail"])
	C.set_status(wet, db, [], bw, "wet")
	var rw := sk(wet, "hero", "bolt", bw.pos)
	ok(not "铜引雷!" in texts(rw, "thug") and U(wet, "mage").hp < U(wet, "mage").max_hp, "湿铜不飘铜引雷,雷仍能传开")
	var fire := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var bf := _wear(fire, "thug", ["copper_mail"])
	var rf := sk(fire, "hero", "flame", bf.pos)
	ok("铜不着" in texts(rf, "thug") and not bf.broken.has("copper_mail") and not bf.dented.has("copper_mail"), "火打铜甲:飘铜不着,不烧凹")
	ok(not C.has(fire, bf, "exposed"), "铜甲遇火不破绽")
	C.set_status(fire, db, [], bf, "burning")
	Rules.end_round(fire)
	ok(not bf.broken.has("copper_mail"), "铜甲烧到回合结束也不毁")

func t_shell() -> void:
	var s := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var b := _wear(s, "thug", ["chitin"])
	var r := sk(s, "hero", "flame", b.pos)
	ok("甲壳怕火!" in texts(r, "thug") and b.dented.has("chitin") and not b.broken.has("chitin"), "火打甲壳:先烧凹")
	ok(Fmt.summary(s, db, r.ev, false).contains("甲壳怕火!"), "预览汇总里看得到甲壳怕火")
	var r2 := sk(s, "hero", "flame", b.pos)
	ok(b.broken.has("chitin") and "torso" in C.bare_parts(db, b), "再挨火:甲壳烧毁,躯干裸露")
	ok(r2.ev.any(func(e): return e.t == "shatter" and e.equip == "chitin" and e.get("burnt", false) and "torso" in e.bare), "烧毁事件写明裸露")
	var inn := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var bi := _wear(inn, "thug", ["iron", "chitin"])
	sk(inn, "hero", "flame", bi.pos)
	var ri := sk(inn, "hero", "flame", bi.pos)
	ok(bi.broken.has("chitin") and not bi.broken.has("iron") and not "torso" in C.bare_parts(db, bi), "甲壳烧掉后露铁甲,躯干不裸")
	ok(ri.ev.any(func(e): return e.t == "shatter" and "torso" in e.get("inner", [])), "烧毁事件落到里层")
	var covered := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var bc := _wear(covered, "thug", ["chitin", "plate"])
	var rc := sk(covered, "hero", "flame", bc.pos)
	ok("铁不着" in texts(rc, "thug") and not "甲壳怕火!" in texts(rc, "thug") and not bc.dented.has("chitin"), "铁甲盖住甲壳:先按铁,不烧里面")
	var wet := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(3, 3)]])
	var bw := _wear(wet, "thug", ["chitin"])
	C.set_status(wet, db, [], bw, "wet")
	var rw := sk(wet, "hero", "flame", bw.pos)
	ok(not "甲壳怕火!" in texts(rw, "thug") and not bw.dented.has("chitin"), "湿身:火烧不凹甲壳")
	var smash := A([["hero", Vector2i(2, 3)], ["thug", Vector2i(3, 3)]])
	var bs := _wear(smash, "thug", ["chitin"])
	sk(smash, "hero", "strike", bs.pos)
	ok(bs.dented.has("chitin") and not bs.broken.has("chitin"), "砸会把甲壳打凹")
	var slash := A([["hero", Vector2i(2, 3)], ["thug", Vector2i(3, 3)]])
	var bl := _wear(slash, "thug", ["chitin"])
	sk(slash, "hero", "lash", bl.pos)
	ok(not bl.dented.has("chitin") and not bl.broken.has("chitin"), "斩不容易把甲壳打凹")
	var leather := A([["hero", Vector2i(2, 3)], ["thug", Vector2i(3, 3)]])
	var bp := _wear(leather, "thug", ["leather"])
	sk(leather, "hero", "lash", bp.pos)
	ok(bp.dented.has("leather"), "斩仍会把皮甲打凹")
