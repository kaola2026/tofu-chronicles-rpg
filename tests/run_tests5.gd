## 第五批(ITERATION-4):金属部位引雷、湿身破绝缘、破绽折算要害、木/油装备烧毁、双刃遗物、修理、敌方追击破绽。由 run_tests.gd 调用。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const AI = preload("res://core/ai.gd")
const Binds = preload("res://core/binds.gd")
const Mods = preload("res://core/mods.gd")
const Run = preload("res://core/run.gd")
const RB = preload("res://core/run_battle.gd")
const Rw = preload("res://core/rewards.gd")

const NAMES := ["t_metal_part_lightning", "t_wet_breaks_insulation", "t_vital_exposed", "t_burn_gear",
	"t_relic_feather", "t_relic_dry_fuse", "t_relic_thorn", "t_relic_ash", "t_relic_dew", "t_relic_pulse",
	"t_relic_foe_hooks", "t_repair", "t_ai_chase_exposed", "t_amphibious_dry", "t_elem_execute"]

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
	U(s, id).acted = false
	return t.skill(s, id, skill, c, part)

func texts(r: Dictionary, id: String) -> Array:
	return r.ev.filter(func(e): return e.t == "text" and e.get("id", "") == id).map(func(e): return e.s)

func dmg_ev(r: Dictionary, id: String) -> Dictionary:
	for e in r.ev:
		if e.t == "dmg" and e.id == id:
			return e
	return {}

func t_metal_part_lightning() -> void:
	var s := A([["hero", Vector2i(0, 3)], ["giant", Vector2i(3, 3)]])
	U(s, "giant").equip.append("rubber_cloak")
	var r := sk(s, "hero", "bolt", Vector2i(3, 3))
	var tx := texts(r, "giant")
	ok("金属甲引雷(无视魔防)" in tx and "导电触电!" in tx, "板甲躯干挨雷:引雷+触电")
	ok(not "橡胶绝缘!" in tx and int(dmg_ev(r, "giant").get("mdef", -1)) == 0, "金属引雷无视魔防与绝缘")
	var s2 := A([["hero", Vector2i(0, 3)], ["archer", Vector2i(3, 3)]])
	U(s2, "archer").equip = ["helm", "rubber_cloak"]
	var r2 := sk(s2, "hero", "bolt", Vector2i(3, 3))
	var tx2 := texts(r2, "archer")
	ok("导电触电!" in tx2 and not "金属甲引雷(无视魔防)" in tx2, "只戴铁盔、雷落躯干:触电但不引雷")
	ok("橡胶绝缘!" in tx2 and int(dmg_ev(r2, "archer").mdef) == 1, "雷没落在金属上:魔防与绝缘照算")
	var s3 := A([["hero", Vector2i(0, 3)], ["archer", Vector2i(3, 3)]])
	U(s3, "archer").equip = ["helm"]
	C.set_status(s3, db, [], U(s3, "archer"), "exposed")
	var r3 := sk(s3, "hero", "bolt", Vector2i(3, 3), "head")
	ok("金属甲引雷(无视魔防)" in texts(r3, "archer"), "破绽时瞄准铁盔:引雷")
	ok(r3.ev.any(func(e): return e.t == "bind" and e.part == "head"), "雷打金属头盔:头部电麻(封头)")

func t_wet_breaks_insulation() -> void:
	var s := A([["hero", Vector2i(0, 3)], ["archer", Vector2i(3, 3)]])
	U(s, "archer").equip = ["rubber_cloak"]
	var dry := sk(s.duplicate(true), "hero", "bolt", Vector2i(3, 3))
	ok("橡胶绝缘!" in texts(dry, "archer"), "干燥橡胶:绝缘")
	C.set_status(s, db, [], U(s, "archer"), "wet")
	var wet := sk(s, "hero", "bolt", Vector2i(3, 3))
	ok(not "橡胶绝缘!" in texts(wet, "archer") and C.has(s, U(s, "archer"), "exposed"), "湿身:绝缘失效,触电破绽")

func t_vital_exposed() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a = U(s, "archer")
	a.equip = ["holy_robe"]
	ok(not Binds.vital(db, a, "torso", s), "1点躯甲:平时不是要害")
	C.set_status(s, db, [], a, "exposed")
	ok(Binds.vital(db, a, "torso", s), "1点躯甲:破绽折半为0→要害")
	a.equip = ["leather"]
	ok(not Binds.vital(db, a, "torso", s), "2点皮甲破绽折半仍有1→不是要害")
	a.equip = ["holy_robe"]
	a.hp = 3
	var r := sk(s, "hero", "strike", Vector2i(3, 3), "torso")
	ok("处决!" in texts(r, "archer") and a.hp <= 0, "破绽+1点甲+残血:处决")
	var s2 := A([["hero", Vector2i(2, 3)], ["dwarf", Vector2i(3, 3)]])
	C.set_status(s2, db, [], U(s2, "dwarf"), "exposed")
	ok(AI.pick_part(s2, db, db.skills.strike, U(s2, "dwarf")) != "torso", "AI:铁甲躯干不当要害打")

func t_burn_gear() -> void:
	var s := A([["hero", Vector2i(0, 0)], ["dwarf", Vector2i(3, 3)], ["tree", Vector2i(5, 5)]])
	var d = U(s, "dwarf")
	var tr = U(s, "tree")
	C.set_status(s, db, [], d, "burning")
	C.set_status(s, db, [], tr, "burning")
	var ev := Rules.end_round(s)
	ok(d.broken.has("shield") and not d.broken.has("iron"), "燃烧到回合结束:木盾烧毁,铁甲不烧")
	ok(ev.any(func(e): return e.t == "shatter" and e.get("burnt", false)), "烧毁事件")
	ok(tr.broken.has("bark"), "树皮甲烧毁")
	C.set_status(s, db, [], tr, "exposed")
	ok(Binds.vital(db, tr, "torso", s), "树皮烧光→躯干成要害")
	var s2 := A([["hero", Vector2i(0, 0)], ["dwarf", Vector2i(3, 3)]])
	var d2 = U(s2, "dwarf")
	C.set_status(s2, db, [], d2, "burning")
	C.set_status(s2, db, [], d2, "wet")
	Rules.end_round(s2)
	ok(d2.broken.is_empty(), "湿身不烧装备")

func t_relic_feather() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["mage", Vector2i(3, 3)]])
	s.team_mods = {"player": Mods.merge(db, ["feather"])}
	var h = U(s, "hero")
	h.focus = 0
	U(s, "mage").hp = 1
	sk(s, "hero", "strike", Vector2i(3, 3))
	ok(h.focus == 2, "猎杀羽:击杀回2专注")
	h.focus = 3
	C.hit(s, db, [], h, 10)
	ok(h.focus == 1, "猎杀羽代价:受重伤多掉1专注")

func t_relic_dry_fuse() -> void:
	var s := A([["hero", Vector2i(0, 3)], ["dwarf", Vector2i(3, 3)]])
	C.set_status(s, db, [], U(s, "dwarf"), "wet")
	var base := sk(s.duplicate(true), "hero", "flame", Vector2i(3, 3))
	s.team_mods = {"player": Mods.merge(db, ["dry_fuse"])}
	var r := sk(s, "hero", "flame", Vector2i(3, 3))
	ok(C.has(s, U(s, "dwarf"), "exposed") and not C.has(s, U(s, "dwarf"), "wet"), "干引信:湿身也挡不住木盾着火")
	ok(int(dmg_ev(r, "dwarf").n) > int(dmg_ev(base, "dwarf").n), "干引信:湿身不再减半火伤")
	ok(Mods.merge(db, ["dry_fuse"], "foe_hooks").get("fire_ignores_wet", false), "干引信对敌方同样生效")

func t_relic_thorn() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["dwarf", Vector2i(3, 3)]])
	Board.tile(s, Vector2i(1, 3)).type = "stone"
	s.team_mods = {"player": Mods.merge(db, ["thorn_mail"])}
	s.actor = "dwarf"
	var hp0: int = U(s, "dwarf").hp
	var ev := []
	C.knock(s, db, ev, U(s, "hero"), Vector2i(-1, 0), 0, 1)
	ok(U(s, "dwarf").hp < hp0 and ev.any(func(e): return e.t == "text" and e.s == "荆棘反伤!"), "荆棘甲:撞我方的人受反伤")
	ok(ev.any(func(e): return e.t == "knock" and int(e.cells) == 2), "荆棘甲代价:我方被击退多退1格")

func t_relic_ash() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["mage", Vector2i(3, 3)], ["archer", Vector2i(4, 3)]])
	Board.tile(s, Vector2i(3, 2)).type = "grass"
	s.team_mods = {"player": Mods.merge(db, ["ash_ring"])}
	var m = U(s, "mage")
	m.hp = 1
	C.set_status(s, db, [], m, "burning")
	var hh: int = U(s, "hero").hp
	var ha: int = U(s, "archer").hp
	var r := sk(s, "hero", "strike", Vector2i(3, 3))
	ok("灰烬爆裂!" in texts(r, "mage") and U(s, "archer").hp < ha, "灰烬戒:燃烧敌人死亡爆裂伤及相邻")
	ok(U(s, "hero").hp < hh, "灰烬戒代价:相邻的我方也挨炸")
	ok(Board.active(Board.tile(s, Vector2i(3, 2)).st, "fire", s.round), "爆裂点燃相邻草地")

func t_relic_dew() -> void:
	var s := A([["hero", Vector2i(0, 3)], ["stormcaller", Vector2i(3, 3)]])
	var d0 := int(dmg_ev(sk(s.duplicate(true), "stormcaller", "bolt", Vector2i(0, 3)), "hero").n)
	s.team_mods = {"player": Mods.merge(db, ["mirror_dew"])}
	var d1 := int(dmg_ev(sk(s.duplicate(true), "stormcaller", "bolt", Vector2i(0, 3)), "hero").n)
	U(s, "hero").hp -= 1
	var d2 := int(dmg_ev(sk(s, "stormcaller", "bolt", Vector2i(0, 3)), "hero").n)
	ok(d1 == d0 - 1, "镜露:满血元素伤害-1 (%d vs %d)" % [d1, d0])
	ok(d2 == d0 + 1, "镜露代价:不满血元素伤害+1 (%d vs %d)" % [d2, d0])

func t_relic_pulse() -> void:
	var s := A([["hero", Vector2i(0, 3)], ["mage", Vector2i(3, 3)]])
	s.team_mods = {"player": Mods.merge(db, ["pulse_drum"])}
	sk(s, "hero", "strike", Vector2i(3, 3))
	ok(C.has(s, U(s, "mage"), "exposed"), "脉鼓:助跑2格命中→目标破绽")
	ok(C.has(s, U(s, "hero"), "exposed"), "脉鼓代价:冲锋者自己也破绽")
	var s2 := A([["hero", Vector2i(2, 3)], ["mage", Vector2i(3, 3)]])
	s2.team_mods = {"player": Mods.merge(db, ["pulse_drum"])}
	sk(s2, "hero", "strike", Vector2i(3, 3))
	ok(not C.has(s2, U(s2, "hero"), "exposed"), "不助跑不触发")

func t_relic_foe_hooks() -> void:
	for k in db.relics:
		if k.begins_with("_"):
			continue
		var h: Dictionary = db.relics[k].get("hooks", {})
		ok(not h.is_empty() or db.relics[k].has("foe_hooks") or db.relics[k].has("after_battle_heal") or db.relics[k].has("after_battle_mend"), "遗物 %s 有效果" % k)
	var r := Run.new_run("hero", "normal", 3)
	r.relics = ["ram", "kettle"]
	var b: Dictionary = Rw.enter(r, Run.available(r)[0])
	ok(int(b.team_mods.enemy.get("knock_bonus", 0)) == 1 and int(b.team_mods.player.get("knock_bonus", 0)) == 1, "攻城锤:敌我击退都+1")
	ok(b.units.filter(func(u): return u.team == "player").all(func(u): return C.has(b, u, "wet")), "野营锅代价:开战我方湿身")
	ok(not b.units.filter(func(u): return u.team == "enemy").any(func(u): return C.has(b, u, "wet")), "野营锅不弄湿敌人")
	var s := A([["ally_healer", Vector2i(2, 3)], ["ally_tree", Vector2i(3, 3)], ["mage", Vector2i(7, 7)]])
	s.team_mods = {"player": Mods.merge(db, ["leaf"])}
	U(s, "ally_tree").hp = 1
	sk(s, "hero", "heal", Vector2i(3, 3))
	ok(Board.tile(s, Vector2i(3, 3)).type == "grass", "生命之叶:治疗处长草")

func t_repair() -> void:
	var r := Run.new_run("hero", "normal", 3)
	var b: Dictionary = Rw.enter(r, Run.available(r)[0])
	U(b, "hero").broken["leather"] = true
	b.over = "win"
	RB.finish(r, b)
	ok(r.party[0].broken.has("leather"), "战后不自动修好")
	var stock := Rw.shop_stock(r, "t")
	var i := -1
	for k in stock.size():
		if stock[k].kind == "repair":
			i = k
	ok(i >= 0 and int(stock[i].price) == int(db.run.shop.price.repair_each) * Rw.broken_count(r), "商店:有破损时上架修理,按件计价")
	r.pending = {"stock": stock}
	r.gold = 100
	ok(Rw.buy(r, i) and r.party[0].broken.is_empty() and r.gold == 100 - int(stock[i].price), "商店修理:修好并扣钱")
	ok(not Rw.shop_stock(r, "t2").any(func(x): return x.kind == "repair"), "没有破损时不上架修理")
	r.party[0].broken["leather"] = true
	var res := Rw.camp(r, "repair")
	ok(r.party[0].broken.is_empty() and res.fixed.has(r.party[0].id), "营地修理:修好全队破损")

func t_amphibious_dry() -> void:
	var s := A([["hero", Vector2i(0, 3)], ["bogking", Vector2i(3, 3)]])
	var dry := s.duplicate(true)
	sk(dry, "hero", "flame", Vector2i(3, 3))
	ok(not C.has(dry, U(dry, "bogking"), "exposed"), "干的蟾王挨火:不破绽")
	C.set_status(s, db, [], U(s, "bogking"), "wet")
	var r := sk(s, "hero", "flame", Vector2i(3, 3))
	ok("黏液烤干!" in texts(r, "bogking") and C.has(s, U(s, "bogking"), "exposed"), "湿身蟾王被火烤干黏液→破绽")
	ok(Binds.vital(db, U(s, "bogking"), "torso", s), "蟾王无甲:破绽后躯干即要害")

func t_elem_execute() -> void:
	var s := A([["hero", Vector2i(0, 3)], ["mage", Vector2i(3, 3)]])
	var m = U(s, "mage")
	C.set_status(s, db, [], m, "exposed")
	m.hp = 4
	var r := sk(s, "hero", "flame", Vector2i(3, 3), "torso")
	ok("处决!" in texts(r, "mage") and m.hp <= 0, "元素瞄准要害也能处决")

func t_ai_chase_exposed() -> void:
	var s := A([["hero", Vector2i(3, 0)], ["ally_monk", Vector2i(3, 5)], ["dwarf", Vector2i(3, 3)]])
	var d = U(s, "dwarf")
	var foes: Array = s.units.filter(func(v): return v.team == "player")
	ok(AI.pick_target(s, db, d, foes).id == "ally_monk", "默认追最近")
	C.set_status(s, db, [], U(s, "hero"), "exposed")
	ok(AI.pick_target(s, db, d, foes).id == "hero", "敌人优先追击破绽中的对手")
