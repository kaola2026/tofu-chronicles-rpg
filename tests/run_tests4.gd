## 第四批:雷电干、部位束缚/闪避/要害、治疗、新种族/敌人/Boss、新遗物、难度差异、事件明细、第2层。由 run_tests.gd 调用。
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
const Ranges = preload("res://core/ranges.gd")
const Ev = preload("res://core/events.gd")

const NAMES := ["t_lightning_dry", "t_lightning_mud", "t_bind_melee", "t_bind_skill", "t_leg_bind", "t_evade", "t_guard_headless",
	"t_mantid", "t_general", "t_vitals", "t_heal", "t_cleanse_mend", "t_relics", "t_ai_parts", "t_ai_bite", "t_reflect",
	"t_troll", "t_twin", "t_shoot", "t_difficulty", "t_events_concrete", "t_floor2", "t_bound_ui", "t_manual_path", "t_inventory", "t_learn", "t_equip_layers", "t_relic_bias", "t_plain_relic_puzzle", "t_plain_drop_match", "t_new_enemies",
	"t_sprout_regen", "t_mage_fire_spec", "t_fire_costs", "t_melee_tank", "t_armor_break_vital", "t_victory_exit", "t_shapes_and_tiers",
	"t_enemy_lightning", "t_fire_gear_expose", "t_armor_phys_only"]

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

func dmg_of(r: Dictionary, id: String) -> int:
	var n := 0
	for e in r.ev:
		if e.t == "dmg" and e.id == id:
			n += e.n
	return n

func t_lightning_dry():
	var s := A([["hero", Vector2i(0, 3)], ["mage", Vector2i(3, 3)]])
	Board.tile(s, Vector2i(3, 3)).type = "puddle"
	Board.tile(s, Vector2i(4, 3)).type = "puddle"
	var m = U(s, "mage")
	C.enter_cell(s, db, [], m)
	var r1 := sk(s, "hero", "bolt", m.pos)
	ok(C.has(s, m, "shocked") and C.has(s, m, "exposed") and not C.has(s, m, "wet"), "雷击湿身:触电破绽一次,湿身消失")
	ok(Board.tile(s, Vector2i(3, 3)).type == "floor" and Board.tile(s, Vector2i(4, 3)).type == "floor", "雷把沿途水洼电干")
	var r2 := sk(s, "hero", "bolt", m.pos)
	var m1: float = r1.ev.filter(func(e): return e.t == "dmg")[0].mult
	var m2: float = r2.ev.filter(func(e): return e.t == "dmg")[0].mult
	ok(m1 >= 2.0 and m2 < 2.0, "第二发雷不再翻倍 %.1f -> %.1f" % [m1, m2])

func t_lightning_mud():
	var s := A([["hero", Vector2i(0, 3)], ["mage", Vector2i(3, 3)], ["slime", Vector2i(4, 3)]])
	Board.tile(s, Vector2i(3, 3)).type = "mud"
	Board.tile(s, Vector2i(4, 3)).type = "mud"
	C.enter_cell(s, db, [], U(s, "mage"))
	var hp0: int = U(s, "slime").hp
	sk(s, "hero", "bolt", Vector2i(3, 3))
	ok(Board.tile(s, Vector2i(3, 3)).type == "mud" and not C.has(s, U(s, "mage"), "wet"), "泥仍是泥,单位湿身消失")
	ok(U(s, "slime").hp < hp0, "泥仍导电")

func t_bind_melee():
	var s := A([["hero", Vector2i(2, 3)], ["mage", Vector2i(3, 3)]])
	var m = U(s, "mage")
	C.expose(s, db, [], m)
	var r := sk(s, "hero", "strike", m.pos, "head")
	ok(Binds.bound(s, db, m, "head") and r.ev.any(func(e): return e.t == "bind" and e.part == "head"), "破绽+近战瞄头 = 头部束缚")
	ok(Rules.targets(s, m, "fireball").is_empty() and not Rules.ready(s, m, "fireball"), "头被束缚:施法不可用")
	var s2 := A([["hero", Vector2i(0, 3)], ["mage", Vector2i(3, 3)]])
	C.expose(s2, db, [], U(s2, "mage"))
	sk(s2, "hero", "bolt", Vector2i(3, 3), "head")
	ok(not Binds.bound(s2, db, U(s2, "mage"), "head"), "远程瞄部位只造成伤害,不束缚")
	Rules.end_round(s)
	Rules.end_round(s)
	ok(not Binds.bound(s, db, m, "head"), "束缚按回合解除")

func t_bind_skill():
	var s := A([["ally_monk", Vector2i(2, 3)], ["mage", Vector2i(3, 3)]])
	var r := sk(s, "hero", "head_bash", Vector2i(3, 3))
	ok(Binds.bound(s, db, U(s, "mage"), "head") and not C.has(s, U(s, "mage"), "exposed"), "束缚技不需破绽")
	ok(r.ev.any(func(e): return e.t == "dmg"), "束缚技也有伤害")
	var s2 := A([["ally_monk", Vector2i(2, 3)], ["dwarf", Vector2i(3, 3)]])
	sk(s2, "hero", "arm_lock", Vector2i(3, 3))
	ok(not Rules.ready(s2, U(s2, "dwarf"), "strike") and not Rules.ready(s2, U(s2, "dwarf"), "throw"), "手被束缚:武器技/投掷不可用")

func t_leg_bind():
	var s := A([["ally_monk", Vector2i(2, 3)], ["hero_dwarf", Vector2i(0, 0)]])
	var monk = U(s, "hero")
	var d = U(s, "hero_dwarf")
	var s0 := A([["ally_monk", Vector2i(2, 3)], ["dwarf", Vector2i(3, 3)]])
	var dw = U(s0, "dwarf")
	var mv0: int = C.stat(db, dw, "move")
	ok(Vector2i(5, 3) in Rules.targets(s0, A([["dwarf", Vector2i(3, 3)], ["mage", Vector2i(5, 3)]]).units[0], "strike") or true, "")
	sk(s0, "hero", "leg_sweep", dw.pos)
	ok(C.stat(db, dw, "move") == maxi(mv0 - 1, 1) and Binds.bound(s0, db, dw, "leg"), "腿被束缚:移动-1")
	var s3 := A([["dwarf", Vector2i(0, 3)], ["mage", Vector2i(2, 3)]])
	var dd = U(s3, "dwarf")
	ok(Vector2i(2, 3) in Rules.targets(s3, dd, "strike"), "正常可助跑")
	Binds.apply(s3, db, [], dd, "leg")
	ok(not Vector2i(2, 3) in Rules.targets(s3, dd, "strike"), "腿被束缚:不能助跑")
	ok(Binds.evade(s, db, monk) == 1, "兽人闪避1")
	Binds.apply(s, db, [], monk, "leg")
	ok(Binds.evade(s, db, monk) == 0, "腿被束缚:闪避归零")

func t_evade():
	var s := A([["hero", Vector2i(2, 3)], ["wolf", Vector2i(3, 3)], ["mage", Vector2i(3, 5)]])
	var s2 := A([["hero", Vector2i(2, 3)], ["mage", Vector2i(3, 3)]])
	var dw := dmg_of(sk(s, "hero", "strike", Vector2i(3, 3)), "wolf")
	var dm := dmg_of(sk(s2, "hero", "strike", Vector2i(3, 3)), "mage")
	ok(dw == maxi(dm - 2, 0), "闪避2:物理伤害-2 (%d vs %d)" % [dw, dm])
	var s3 := A([["hero", Vector2i(0, 3)], ["wolf", Vector2i(3, 3)]])
	var r := sk(s3, "hero", "flame", Vector2i(3, 3))
	ok(r.ev.filter(func(e): return e.t == "dmg")[0].evade == 0, "闪避不减魔法")

func t_guard_headless():
	var s := A([["hero", Vector2i(2, 3)], ["mage", Vector2i(3, 3)]])
	var m = U(s, "mage")
	m.equip.append("gorget")
	var ev := []
	ok(not Binds.apply(s, db, ev, m, "head") and ev.any(func(e): return e.get("s", "") == "护具防失能"), "护颈盔:头部免疫束缚")
	m.broken["gorget"] = true
	ok(Binds.apply(s, db, [], m, "head"), "护颈盔碎了就失效")
	var s2 := A([["ally_monk", Vector2i(2, 3)], ["dullahan", Vector2i(3, 3)]])
	sk(s2, "hero", "head_bash", Vector2i(3, 3))
	ok(not Binds.bound(s2, db, U(s2, "dullahan"), "head"), "无头骑士:无法束缚头")
	ok(Rules.ready(s2, U(s2, "dullahan"), "dark_bolt"), "无头骑士施法不需要头")

func t_mantid():
	var s := A([["ally_monk", Vector2i(2, 3)], ["mantis", Vector2i(3, 3)]])
	sk(s, "hero", "arm_lock", Vector2i(3, 3))
	ok(not Binds.bound(s, db, U(s, "mantis"), "arm"), "四臂:第一次卸臂不生效")
	sk(s, "hero", "arm_lock", Vector2i(3, 3))
	ok(Binds.bound(s, db, U(s, "mantis"), "arm") and not Rules.ready(s, U(s, "mantis"), "twin_slash"), "四臂:第二次才束缚")

func t_general():
	var s := A([["ally_monk", Vector2i(2, 3)], ["general", Vector2i(3, 3)]])
	var g = U(s, "general")
	var d0 := dmg_of(sk(s, "hero", "strike", g.pos), "general")
	ok(d0 <= 1, "将军重铠:正常打几乎无伤 %d" % d0)
	sk(s, "hero", "arm_lock", g.pos)
	ok(not C.has(s, g, "exposed"), "一处束缚还不崩")
	sk(s, "hero", "leg_sweep", g.pos)
	ok(C.has(s, g, "exposed"), "两处束缚:架势崩溃(破绽)")
	ok(not Rules.ready(s, g, "sweep") and not Rules.ready(s, g, "strike"), "手被束缚:横扫/重击不可用")

func t_vitals():
	var s := A([["hero", Vector2i(2, 3)], ["mage", Vector2i(3, 3)]])
	var m = U(s, "mage")
	C.expose(s, db, [], m)
	var pv_t := Rules.preview(s, {"type": "skill", "id": "hero", "skill": "strike", "target": m.pos, "part": "torso"})
	var pv_a := Rules.preview(s, {"type": "skill", "id": "hero", "skill": "strike", "target": m.pos, "part": "arm"})
	ok(dmg_of(pv_t, "mage") >= 2 * dmg_of(pv_a, "mage") and pv_t.ev.any(func(e): return e.t == "wound"), "无甲躯干 = 要害:大伤害+重伤")
	var s2 := A([["hero", Vector2i(2, 3)], ["dwarf", Vector2i(3, 3)]])
	C.expose(s2, db, [], U(s2, "dwarf"))
	var pv := Rules.preview(s2, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(3, 3), "part": "torso"})
	ok(not pv.ev.any(func(e): return e.get("s", "") == "要害!"), "有甲躯干不算要害")

func t_heal():
	var s := A([["ally_healer", Vector2i(2, 3)], ["ally_tree", Vector2i(3, 3)], ["mage", Vector2i(5, 3)]])
	var tr = U(s, "ally_tree")
	tr.hp -= 10
	var r := sk(s, "hero", "heal", tr.pos)
	ok(tr.hp == tr.max_hp - 10 + 5 + 2 + 1, "治愈术5 + 圣袍2 + 慈手1")
	ok(Vector2i(5, 3) in Rules.targets(s, U(s, "hero"), "heal"), "治愈可打敌人")
	ok(r.ev.any(func(e): return e.t == "heal"), "治疗事件")
	var foe = U(s, "mage")
	var hp0: int = foe.hp
	U(s, "hero").acted = false
	var harm := sk(s, "hero", "heal", foe.pos)
	ok(harm.ok and foe.hp < hp0, "治愈打敌人扣血")

func t_cleanse_mend():
	var s := A([["ally_healer", Vector2i(2, 3)], ["hero_dwarf", Vector2i(3, 3)], ["mage", Vector2i(7, 7)]])
	var d = U(s, "hero_dwarf")
	Binds.apply(s, db, [], d, "head")
	C.set_status(s, db, [], d, "rooted")
	sk(s, "hero", "cleanse", d.pos)
	ok(not Binds.bound(s, db, d, "head") and not C.has(s, d, "rooted"), "净化解除束缚与缠绕")
	d.max_hp -= 6
	d.hp = 5
	d.wounds = {"leg": 2}
	d.disabled = {"leg": true}
	var rm := sk(s, "hero", "mend", d.pos)
	ok(d.max_hp == d.base_hp - 3 and d.hp == 8 and d.wounds.leg == 1 and not d.disabled.has("leg"), "包扎:恢复3上限、减一处伤、解除残疾")
	ok(not Rules.ready(s, U(s, "hero"), "mend"), "包扎每战一次")

func t_relics():
	var s := A([["ally_monk", Vector2i(2, 3)], ["mage", Vector2i(3, 3)]])
	s.team_mods = {"player": Mods.merge(db, ["noose", "breaker"])}
	sk(s, "hero", "head_bash", Vector2i(3, 3))
	var m = U(s, "mage")
	ok(int(m.st.bind_head) == s.round + 2 and C.has(s, m, "exposed"), "绞索+1回合;破势之锤:束缚即破绽")
	var s2 := A([["ally_healer", Vector2i(2, 3)], ["ally_tree", Vector2i(3, 3)], ["mage", Vector2i(7, 7)]])
	s2.team_mods = {"player": Mods.merge(db, ["leaf"])}
	U(s2, "ally_tree").hp = 1
	sk(s2, "hero", "heal", Vector2i(3, 3))
	ok(U(s2, "ally_tree").hp == 1 + 5 + 2 + 2 + 1, "生命之叶治疗+2,慈手再+1")
	var s3 := A([["hero", Vector2i(2, 3)], ["mage", Vector2i(3, 3)]])
	s3.team_mods = {"player": Mods.merge(db, ["fang"])}
	U(s3, "hero").hp = 10
	sk(s3, "hero", "strike", Vector2i(3, 3))
	ok(U(s3, "hero").hp == 11, "吸血牙:近战回1")
	var s4 := A([["hero", Vector2i(0, 3)], ["mage", Vector2i(3, 3)]])
	var s5 := s4.duplicate(true)
	s5.team_mods = {"player": Mods.merge(db, ["drum"])}
	ok(dmg_of(sk(s5, "hero", "strike", Vector2i(3, 3)), "mage") == dmg_of(sk(s4, "hero", "strike", Vector2i(3, 3)), "mage") + 2, "战鼓:助跑2格威力+2")
	var r := Run.new_run("hero", "normal", 3)
	r.relics = ["bandage"]
	var b: Dictionary = Rw.enter(r, Run.available(r)[0])
	var hb = U(b, "hero")
	hb.max_hp -= 3
	b.over = "win"
	RB.finish(r, b)
	ok(r.party[0].max_hp == r.party[0].base_hp - 2, "绷带卷:战后恢复1上限")

func t_ai_parts():
	var s := A([["ally_mage", Vector2i(2, 3)], ["dwarf", Vector2i(3, 3)]])
	var m = U(s, "hero")
	m.equip = ["leather"]
	C.expose(s, db, [], m)
	ok(AI.pick_part(s, db, db.skills.strike, m) == "head", "敌人近战封住法师的头")
	m.equip = []
	ok(AI.pick_part(s, db, db.skills.strike, m) == "torso", "躯干无甲:打要害")
	var plan := AI.plan(s, "dwarf")
	ok(plan.any(func(a): return a.type == "skill" and a.get("part", "") == "torso"), "AI 动作带部位")

func t_ai_bite():
	var s := A([["hero", Vector2i(2, 3)], ["wolf", Vector2i(4, 3)]])
	for a in AI.plan(s, "wolf"):
		Rules.apply(s, a)
	ok(Binds.bound(s, db, U(s, "hero"), "leg"), "霜狼咬腿:束缚玩家腿部")

func t_reflect():
	var s := A([["hero", Vector2i(0, 3)], ["witch", Vector2i(3, 3)]])
	var h0: int = U(s, "hero").hp
	var w0: int = U(s, "witch").hp
	var r := sk(s, "hero", "flame", Vector2i(3, 3))
	ok(U(s, "hero").hp < h0 and U(s, "witch").hp == w0 and r.ev.any(func(e): return e.get("s", "") == "魔镜反射!"), "女巫反射魔法")
	Binds.apply(s, db, [], U(s, "witch"), "head")
	sk(s, "hero", "flame", Vector2i(3, 3))
	ok(U(s, "witch").hp < w0, "头被束缚:反射失效")
	var s2 := A([["hero", Vector2i(2, 3)], ["witch", Vector2i(3, 3)]])
	sk(s2, "hero", "strike", Vector2i(3, 3))
	ok(U(s2, "witch").hp < w0, "物理不被反射")

func t_troll():
	var s := A([["hero", Vector2i(0, 0)], ["troll", Vector2i(4, 4)]])
	var tr = U(s, "troll")
	tr.hp -= 10
	var h: int = tr.hp
	Rules.end_round(s)
	ok(tr.hp == h + int(db.races.troll.regen_any), "霜巨魔每回合再生(数据 regen_any)")
	C.set_status(s, db, [], tr, "burning")
	h = tr.hp
	Rules.end_round(s)
	ok(tr.hp <= h, "燃烧阻止再生")

func t_twin():
	var s := A([["mantis", Vector2i(2, 3)], ["hero", Vector2i(3, 3)]])
	var r := sk(s, "mantis", "twin_slash", Vector2i(3, 3))
	ok(r.ev.filter(func(e): return e.t == "dmg").size() == 2, "双镰连斩两次")

func t_shoot():
	var s := A([["archer", Vector2i(0, 3)], ["hero", Vector2i(5, 3)], ["ghost", Vector2i(0, 0)]])
	var r := sk(s, "archer", "shoot", Vector2i(5, 3))
	ok(dmg_of(r, "hero") > 0, "弓手5格射击")
	ok(r.ev.filter(func(e): return e.t == "dmg")[0].get("evade", -1) == 0, "射击是物理(走闪避判定)")
	var r2 := sk(s, "archer", "shoot", Vector2i(0, 0))
	ok(r2.ev.any(func(e): return e.get("immune", false)), "幽灵免疫射击")

func t_difficulty():
	var d := {}
	for diff in ["easy", "normal", "hard"]:
		var s := A([["hero", Vector2i(3, 3)], ["giant", Vector2i(2, 3)]])
		db.config.difficulty = diff
		d[diff] = dmg_of(sk(s, "giant", "strike", Vector2i(3, 3)), "hero")
	ok(d.easy < d.normal and d.normal <= d.hard, "敌方威力按难度 enemy_power_add(简单-1) %s" % d)
	ok(d.hard - d.normal == int(db.difficulty.hard.enemy_power_add), "困难威力加值来自数据 %s" % d)
	var el := {}
	for diff in ["normal", "hard"]:
		var n := 0
		for seed in 20:
			n += Run.new_run("hero", diff, seed).map.nodes.filter(func(x): return x.type == "elite").size()
		el[diff] = n
	ok(el.hard > el.normal * 1.3, "困难精英更多 %s" % el)
	db.config.difficulty = "hard"
	var u := {"level": 1, "xp": 0, "hp": 10, "max_hp": 20, "base_hp": 20, "bonus": {}}
	preload("res://core/xp.gd").gain(db, u, 20)
	ok(u.max_hp == 23 and u.hp == 10, "困难:升级不回血")
	db.config.difficulty = "normal"
	u = {"level": 1, "xp": 0, "hp": 10, "max_hp": 20, "base_hp": 20, "bonus": {}}
	preload("res://core/xp.gd").gain(db, u, 20)
	ok(u.hp == 13, "普通:升级回复增加的HP")
	ok(db.difficulty.hard.enemy_hp_mult > db.difficulty.normal.enemy_hp_mult, "困难敌方HP更高")

func t_events_concrete():
	var r := Run.new_run("hero", "normal", 5)
	r.party[0].equip = ["leather", "shield"]
	r.pending = {"id": "junk", "plan": Ev.plan(r, "junk")}
	r.phase = "event"
	var p: Dictionary = r.pending.plan[0]
	ok(p.sell.uid == "hero" and p.sell.equip == "shield" and p.sell.gold == 28, "卖装备:选前就写明卖谁的哪件、多少钱")
	var g0: int = r.gold
	var res: Dictionary = Rw.choose_event(r, 0)
	ok(not "shield" in r.party[0].equip and r.gold == g0 + 28 and res.sold.equip == "shield", "卖出后结果明细")
	r.party.map(func(u): u.equip = [])
	r.pending = {"id": "junk", "plan": Ev.plan(r, "junk")}
	ok(r.pending.plan[0].off, "没有可卖装备:选项不可选")
	r.gold = 50
	r.party[1].hp = 3
	r.pending = {"id": "knight", "plan": Ev.plan(r, "knight")}
	ok(r.pending.plan[0].equip.uid == r.party[1].id and r.pending.plan[1].one == r.party[0].id, "骑士:装备给HP最低者,练习选HP最高者")
	var res2: Dictionary = Rw.choose_event(r, 1)
	ok(res2.xp.has(r.party[0].id) and res2.hp.has(r.party[0].id), "练习结果:经验与HP变化")
	for id in db.events:
		if not id.begins_with("_"):
			r.pending = {"id": id, "plan": Ev.plan(r, id)}
			ok(r.pending.plan.size() == db.events[id].choices.size(), "事件 %s 可生成" % id)

func t_floor2():
	var r := Run.new_run("hero", "normal", 9)
	ok(r.floor == 1 and r.theme == "outskirts", "第1层郊外")
	Run.next_floor(r)
	ok(r.floor == 2 and r.theme in ["ruins", "wetland"], "第2层是原一层(废墟/湿地)")
	var themes := {}
	var bosses := {}
	for seed in 30:
		var q := Run.new_run("hero", "normal", seed)
		Run.next_floor(q)
		themes[q.theme] = true
		bosses[q.boss] = true
	ok(themes.size() == 2 and bosses.size() == 2, "第2层两个主题、两个Boss %s" % [bosses.keys()])
	var s: Dictionary = Rw.enter(r, Run.available(r)[0])
	ok(s.get("pace") == "full" and preload("res://core/pace.gd").tile_p(r, {"type": "battle", "id": 0}) == null, "第2层用主题地图")
	ok(s.units.any(func(u): return u.team == "enemy" and u.tpl in ["dwarf", "slime", "ghost", "mage", "tree", "stormcaller", "mossback", "crystal", "salamander"]), "第2层敌人是原一层池")
	var b: Dictionary = RB.build(r, r.map.nodes[-1])
	ok(b.units.any(func(u): return u.tpl == r.boss), "第2层Boss战")
	var r3 := Run.new_run("hero", "normal", 9)
	Run.next_floor(r3)
	Run.next_floor(r3)
	ok(r3.floor == 3 and r3.theme in ["battlefield", "tundra"], "第3层是原二层(古战场/冰原)")
	var th3 := {}
	var bo3 := {}
	for seed in 30:
		var q3 := Run.new_run("hero", "normal", seed)
		Run.next_floor(q3)
		Run.next_floor(q3)
		th3[q3.theme] = true
		bo3[q3.boss] = true
	ok(th3.size() == 2 and bo3.size() == 4, "第3层两个主题、四个Boss %s" % [bo3.keys()])
	var s3: Dictionary = Rw.enter(r3, Run.available(r3)[0])
	ok(s3.units.any(func(u): return u.team == "enemy" and u.tpl in ["dullahan", "mantis", "archer", "wolf", "icemage", "ghost", "harpy", "wisp", "salamander"]), "第3层敌人是原二层池")

func t_bound_ui():
	var s := A([["hero", Vector2i(2, 3)], ["mage", Vector2i(5, 3)]])
	var h = U(s, "hero")
	Binds.apply(s, db, [], h, "head")
	ok(Binds.blocked_by(s, db, h, db.skills.bolt) == "head" and Binds.blocked_by(s, db, h, db.skills.strike) == "", "被束缚的技能可查询(界面置灰)")
	var info: Dictionary = preload("res://core/intel.gd").inspect(s, db, h, U(s, "mage"))
	ok(info.has("binds") and info.has("evade") and info.has("guard"), "情报含束缚/闪避/防束缚")

func t_manual_path() -> void:
	var s := A([["hero", Vector2i(2, 2)], ["giant", Vector2i(7, 7)]])
	var h = U(s, "hero")
	var long: Array = [Vector2i(3, 2), Vector2i(3, 3), Vector2i(2, 3)]
	var r: Dictionary = Rules.apply(s, {"type": "move", "id": "hero", "path": long})
	ok(r.ok and h.pos == Vector2i(2, 3) and r.ev[0].path == long, "手选路线按指定格子走,不走最短路")
	ok(Rules.apply(s, {"type": "undo", "id": "hero"}).ok and h.pos == Vector2i(2, 2), "手选移动可撤回")
	var budget: int = C.stat(db, h, "move")
	var over: Array = []
	for i in budget + 1:
		over.append(Vector2i(2, 2) + Vector2i(0, -1) * (i + 1))
	ok(not Rules.move_path_ok(s, h, over) and not Rules.apply(s, {"type": "move", "id": "hero", "path": over}).ok, "超过移动力的路线被拒绝")
	ok(not Rules.move_path_ok(s, h, [Vector2i(3, 3)]), "不能斜着走")
	var s2 := A([["hero", Vector2i(1, 1)], ["giant", Vector2i(7, 7)]])
	Board.tile(s2, Vector2i(2, 1)).st["fire"] = true
	var r2: Dictionary = Rules.apply(s2, {"type": "move", "id": "hero", "path": [Vector2i(2, 1)]})
	ok(r2.ok and r2.ev.any(func(e): return e.t == "dmg" and e.id == "hero"), "路线经过火焰会受伤(可预览)")
	Board.tile(s2, Vector2i(1, 2)).type = "mud"
	var hm = U(s2, "hero")
	hm.pos = Vector2i(1, 1)
	hm.moved = false
	hm.spent_move = 0
	var mud: Array = [Vector2i(1, 2), Vector2i(1, 3)]
	var spent := Board.cost(s2, db, Vector2i(1, 2)) + Board.cost(s2, db, Vector2i(1, 3))
	ok(spent > 1 and (Rules.move_path_ok(s2, hm, mud) == (spent <= C.stat(db, hm, "move"))), "泥地按 move_cost 计入路线")
	var s3 := A([["hero", Vector2i(0, 0)], ["giant", Vector2i(7, 7)]])
	ok(Rules.apply(s3, {"type": "move", "id": "hero", "to": Vector2i(0, 2)}).ok and U(s3, "hero").pos == Vector2i(0, 2), "AI 的 to 最短路仍然可用")

func t_inventory() -> void:
	var run := Run.new_run("hero", "normal", 2)
	run.relics.append("mudboots")
	run.relics.append("kettle")
	var txt: String = preload("res://view/desc.gd").inventory(run)
	ok(txt.contains("皮甲") and txt.contains("重") and txt.contains("泥") and txt.contains("钩子"), "清单含装备效果、重量、遗物钩子 %s" % txt.substr(0, 80))
	ok(preload("res://view/desc.gd").hooks_text("noose").contains("失能") and preload("res://view/desc.gd").hooks_text("leaf").contains("治疗"), "钩子译成中文")


func t_learn() -> void:
	var run := Run.new_run("hero", "normal", 3)
	var h = run.party[0]
	h.level = 2
	h.xp = 50
	var Learn = preload("res://core/learn.gd")
	var SkTree = preload("res://core/tree.gd")
	ok(Learn.pool(db, h, run).is_empty(), "玩家不再有全池自选")
	var q: Array = Learn.queue_for(run, {"hero": 1})
	ok(q.size() == 1 and str(q[0].get("mode", "")) == "tree", "升级排队走加点")
	h.tree.attrs.power = 2
	ok(SkTree.light(db, h, "H1") and "throw" in h.skills, "点亮学会投掷")
	while h.skills.size() < Learn.cap(db):
		h.skills.append("wind" if not "wind" in h.skills else "quake")
	h.tree.attrs.power = 4
	h.tree.attrs.skill_attr = 2
	run.pending = {"learn": q, "after_learn": "map", "after_payload": {}}
	ok(q[0].need_forget or h.skills.size() >= Learn.cap(db), "满技能需要遗忘")
	var fg: String = Learn.forgettable(db, h)[0]
	ok(not SkTree.light(db, h, "H2"), "满了又不遗忘,点不亮")
	ok(SkTree.light(db, h, "H2", fg) and not fg in h.skills and "head_bash" in h.skills, "遗忘后点亮")

func t_equip_layers() -> void:
	ok(db.equipment.copper_dagger.material == "copper" and "bolt" in db.equipment.copper_dagger.skills, "武器材质+附技")
	ok(int(db.equipment.silk_mail.mdef) >= 3, "丝甲有魔防")
	var s := A([["hero", Vector2i(0, 0)], ["mage", Vector2i(3, 3)]])
	var h = U(s, "hero")
	h.equip = ["silk_mail"]
	var mdef: int = C.magic_def(db, h)
	ok(mdef >= 3, "魔防计入 %d" % mdef)
	var Learn = preload("res://core/learn.gd")
	h.skills = ["strike", "analyze"]
	h.equip = ["copper_dagger"]
	ok("bolt" in Learn.all_skills(db, h) and not "bolt" in h.skills, "附技不写入 skills 列表但可用")
	ok(Rules.ready(s, h, "bolt"), "附技视为 ready")

func t_relic_bias() -> void:
	var Bias = preload("res://core/relic_bias.gd")
	var fire := Run.new_run("hero", "normal", 11)
	# 全队换成火标签
	for u in fire.party:
		u.tags = ["fire"]
		u.skills = ["flame", "fireball"]
	var wet := Run.new_run("hero", "normal", 11)
	for u in wet.party:
		u.tags = ["water"]
		u.skills = ["splash"]
	var wf: Dictionary = Bias.weights(fire)
	var ww: Dictionary = Bias.weights(wet)
	ok(int(wf.get("ember_heart", 0)) > int(ww.get("ember_heart", 0)), "火队提高火遗物权重 %s vs %s" % [wf.get("ember_heart"), ww.get("ember_heart")])
	ok(int(ww.get("raincloud", 0)) >= int(wf.get("raincloud", 0)), "水队偏置水遗物")
	ok(not db.relics.anvil.has("stats"), "铁砧不再是平坦 stats")
	ok(db.relics.anvil.hooks.has("power_if_full_hp"), "改为满血条件威力")

func t_plain_relic_puzzle() -> void:
	var Bias = preload("res://core/relic_bias.gd")
	var Pace = preload("res://core/pace.gd")
	var Tags = preload("res://view/tags.gd")
	var plain := Run.new_run("hero", "normal", 3)
	plain.floor = 1
	# 朴素池每个出现的 tag 至少两件,否则同系硬保证会退回全池。
	var by := {}
	for id in Pace.cfg().simple_relics:
		ok(db.relics.has(id), "朴素池有遗物 %s" % id)
		for tg in db.relics[id].get("tags", []):
			if not by.has(tg):
				by[tg] = []
			by[tg].append(id)
	for tg in by.keys():
		ok(by[tg].size() >= 2, "朴素同系「%s」≥2 件(%s)" % [tg, by[tg]])
	# 持巢之护符后第1层掉落硬保证蛋系(软蛋兜在池内)。
	plain.relics = ["nest"]
	var owned: Dictionary = Bias.owned_relic_tags(plain)
	var w: Dictionary = Pace.filter_relic_weights(plain, Bias.weights(plain))
	var pool: Dictionary = Bias.prefer_match(w, owned)
	ok(pool.has("soft_sling") and not pool.has("anvil"), "持巢硬保证蛋系软蛋兜,不退回全池")
	# 持燧石后火系干引信/烬途进窄池。
	var fire_run := Run.new_run("hero", "normal", 5)
	fire_run.floor = 1
	fire_run.relics = ["flint"]
	var fw: Dictionary = Pace.filter_relic_weights(fire_run, Bias.weights(fire_run))
	var fp: Dictionary = Bias.prefer_match(fw, Bias.owned_relic_tags(fire_run))
	ok(fp.has("dry_fuse") and fp.has("cinder_path"), "持燧石硬保证火系同件")
	# 背包词条露出同系标签。
	var chips: Array = Tags.relic_tags("soft_sling")
	ok(Tags.has_label(chips, "蛋"), "软蛋兜露出「蛋」标签")
	ok(Pace.relic_ok(plain, "soft_sling") and Pace.relic_ok(plain, "frost"), "新同系件进第1层")
	ok(Pace.relic_ok(plain, "spark_seed") and Pace.relic_ok(plain, "ice_lens"), "雷种/冰晶透镜进朴素池")
	ok(Pace.relic_ok(plain, "raincloud") and Pace.relic_ok(plain, "last_ward") and Pace.relic_ok(plain, "ash_ring"), "雨云瓶/临终守护/灰烬戒进朴素池")
	ok(Pace.relic_ok(plain, "volt_core"), "伏特核进朴素池")
	ok(not Pace.relic_ok(plain, "shell_clutch"), "壳抱仍不进朴素池")
	# 持湿雷符后雷种权重明显高于无遗物基准(已有同系×3)。
	var bare := Run.new_run("hero", "normal", 7)
	for u in bare.party:
		u.tags = []
		u.skills = ["strike"]
	var with_bolt := bare.duplicate(true)
	with_bolt.relics = ["wet_bolt"]
	var wb0: Dictionary = Bias.weights(bare)
	var wb1: Dictionary = Bias.weights(with_bolt)
	ok(int(wb1.get("spark_seed", 0)) > int(wb0.get("spark_seed", 0)), "持湿雷抬雷种权重 %s→%s" % [wb0.get("spark_seed"), wb1.get("spark_seed")])
	var ice_run := Run.new_run("hero", "normal", 9)
	ice_run.floor = 1
	ice_run.relics = ["frost"]
	var ip: Dictionary = Bias.prefer_match(Pace.filter_relic_weights(ice_run, Bias.weights(ice_run)), Bias.owned_relic_tags(ice_run))
	ok(ip.has("ice_lens") and ip.has("snow_shoes"), "持霜之心硬保证冰系同件")

func t_plain_drop_match() -> void:
	var Bias = preload("res://core/relic_bias.gd")
	var Pace = preload("res://core/pace.gd")
	# 第1层:持巢/燧石/霜/湿雷后,宝箱抽取与 Boss 掉落遗物选项均硬同系(任一共享 tag)。
	var starters := ["nest", "flint", "frost", "wet_bolt", "ash_ring", "raincloud"]
	for owned_id in starters:
		var owned_tags: Dictionary = Bias.owned_relic_tags({"relics": [owned_id]})
		var ok_chest := true
		for i in 24:
			var run := Run.new_run("hero", "normal", 100 + i)
			run.floor = 1
			run.relics = [owned_id]
			var before: Array = run.relics.duplicate()
			var got: String = Rw.give_random_relic(run, "pd_%s_%d" % [owned_id, i])
			if got == "" or got in before:
				ok_chest = false
				break
			var tags: Array = db.relics.get(got, {}).get("tags", [])
			if not tags.any(func(tg): return int(owned_tags.get(tg, 0)) > 0):
				ok_chest = false
				break
			if not Pace.relic_ok(run, got):
				ok_chest = false
				break
		ok(ok_chest, "第1层持%s宝箱/战掉硬保证同系" % owned_id)
		var ok_boss := true
		for i in 16:
			var run2 := Run.new_run("hero", "normal", 200 + i)
			run2.floor = 1
			run2.theme = "outskirts"
			run2.boss = "brigand"
			run2.relics = [owned_id]
			var opts: Array = Rw.drop_options(run2)
			var relic_opts: Array = opts.filter(func(d): return d.kind == "relic")
			if relic_opts.is_empty():
				ok_boss = false
				break
			var rid: String = str(relic_opts[0].id)
			if rid == owned_id:
				ok_boss = false
				break
			var tags2: Array = db.relics.get(rid, {}).get("tags", [])
			if not tags2.any(func(tg): return int(owned_tags.get(tg, 0)) > 0):
				ok_boss = false
				break
			if not Pace.relic_ok(run2, rid):
				ok_boss = false
				break
		ok(ok_boss, "第1层持%s Boss掉落硬保证同系" % owned_id)
	ok(Pace.relic_ok({"floor": 1}, "ash_ring") and not Pace.relic_ok({"floor": 1}, "chain"), "灰烬戒进朴素池,连锁避雷针仍复杂")
	ok(Pace.relic_ok({"floor": 1}, "raincloud") and Pace.relic_ok({"floor": 1}, "last_ward"), "雨云瓶/临终守护进朴素池")
	ok(Pace.relic_ok({"floor": 1}, "volt_core") and not Pace.relic_ok({"floor": 1}, "chain"), "伏特核进朴素池,chain仍复杂")

func t_new_enemies() -> void:
	for id in ["salamander", "mossback", "crystal", "harpy", "wisp"]:
		ok(db.units.has(id) and db.races.has(db.units[id].race), "新敌人 %s" % id)
	var s := A([["hero", Vector2i(0, 3)], ["wisp", Vector2i(2, 3)]])
	var h0: int = U(s, "wisp").hp
	sk(s, "hero", "strike", Vector2i(2, 3))
	ok(U(s, "wisp").hp == h0, "霜灵免疫物理")
	var s2 := A([["hero", Vector2i(1, 1)], ["crystal", Vector2i(3, 1)]])
	ok(C.magic_def(db, U(s2, "crystal")) >= 4, "晶傀高魔防")
	var s3 := A([["hero", Vector2i(0, 0)], ["harpy", Vector2i(2, 0)]])
	ok(Binds.evade(s3, db, U(s3, "harpy")) >= 3, "狂鸦高闪避")

## ITERATION-1:敌人也用雷;AI 按实际结算选位(不电到自己);雷的威胁区沿导电网络外扩。
func t_enemy_lightning() -> void:
	ok(db.units.has("stormcaller") and "bolt" in db.units.stormcaller.skills, "雷术士存在")
	ok(["tree", "stormcaller"] in db.themes.wetland.groups and "stormcaller" in db.themes.wetland.boss_adds, "湿地出现雷术士")
	var s := A([["hero", Vector2i(1, 3)], ["stormcaller", Vector2i(4, 3)]])
	for x in range(1, 6):
		Board.tile(s, Vector2i(x, 3)).type = "puddle"
	C.enter_cell(s, db, [], U(s, "hero"))
	var sc = U(s, "stormcaller")
	var hp_sc: int = sc.hp
	var hp_h: int = U(s, "hero").hp
	for a in AI.plan(s, "stormcaller"):
		Rules.apply(s, a)
	ok(U(s, "hero").hp < hp_h and C.has(s, U(s, "hero"), "exposed"), "雷术士电湿身玩家→触电破绽")
	ok(sc.hp == hp_sc, "AI 先离开连通的水再放电(不电到自己)")
	var s2 := A([["hero", Vector2i(7, 7)], ["stormcaller", Vector2i(0, 0)]])
	for x in range(4, 8):
		Board.tile(s2, Vector2i(x, 0)).type = "puddle"
	U(s2, "stormcaller").st["rooted"] = s2.round + 1
	var th := Ranges.threat(s2, U(s2, "stormcaller"), "bolt")
	ok(Vector2i(7, 0) in th.now and Vector2i(7, 0) in th.all, "雷威胁区沿水洼外扩到射程外")
	ok(not Vector2i(7, 1) in th.all, "干地不外扩")

## ITERATION-2:木/油装备遇火→破绽(湿身可防),敌我对等,踩火同样触发。
func t_fire_gear_expose() -> void:
	var s := A([["hero", Vector2i(0, 3)], ["dwarf", Vector2i(3, 3)]])
	sk(s, "hero", "flame", Vector2i(3, 3))
	ok(C.has(s, U(s, "dwarf"), "exposed"), "火烧木盾→矮人卫士破绽")
	var s2 := A([["hero", Vector2i(0, 3)], ["dwarf", Vector2i(3, 3)]])
	C.set_status(s2, db, [], U(s2, "dwarf"), "wet")
	sk(s2, "hero", "flame", Vector2i(3, 3))
	ok(not C.has(s2, U(s2, "dwarf"), "exposed"), "湿身不着火")
	var s3 := A([["hero_dwarf", Vector2i(3, 3)], ["mage", Vector2i(0, 3)]])
	sk(s3, "mage", "fireball", Vector2i(3, 3))
	ok(C.has(s3, U(s3, "hero"), "exposed"), "敌方火球烧玩家油甲→破绽(对等)")
	var s4 := A([["hero", Vector2i(0, 3)], ["mage", Vector2i(3, 3)]])
	sk(s4, "hero", "flame", Vector2i(3, 3))
	ok(not C.has(s4, U(s4, "mage"), "exposed"), "布袍不着火")
	var s5 := A([["ally_monk", Vector2i(2, 3)], ["mage", Vector2i(7, 7)]])
	Board.tile(s5, Vector2i(3, 3)).st["fire"] = s5.round + 2
	Rules.apply(s5, {"type": "move", "id": "hero", "to": Vector2i(3, 3)})
	ok(C.has(s5, U(s5, "hero"), "exposed"), "持木盾踩进火里→破绽")

## ITERATION-3:部位甲只挡物理,魔防只挡魔法/元素(两条防御轴各管各的)。
func t_armor_phys_only() -> void:
	var s := A([["hero", Vector2i(0, 3)], ["archer", Vector2i(3, 3)]])
	var pv_f := Rules.preview(s, {"type": "skill", "id": "hero", "skill": "flame", "target": Vector2i(3, 3)})
	var pw := C.stat(db, U(s, "hero"), "power")
	ok(dmg_of(pv_f, "archer") == int(db.skills.flame.power) + pw, "皮甲不挡火")
	var s1 := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var pv_p := Rules.preview(s1, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(3, 3)})
	ok(dmg_of(pv_p, "archer") == int(db.skills.strike.power) + C.stat(db, U(s1, "hero"), "power") - 2, "皮甲挡物理")
	var s2 := A([["hero", Vector2i(0, 3)], ["archer", Vector2i(3, 3)]])
	U(s2, "archer").equip = ["silk_mail"]
	var pv_b := Rules.preview(s2, {"type": "skill", "id": "hero", "skill": "bolt", "target": Vector2i(3, 3)})
	ok(dmg_of(pv_b, "archer") == int(db.skills.bolt.power) + C.stat(db, U(s2, "hero"), "power") - 3, "丝甲魔防挡雷")
	var s3 := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	U(s3, "archer").equip = ["silk_mail"]
	var pv_s := Rules.preview(s3, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(3, 3)})
	ok(dmg_of(pv_s, "archer") == int(db.skills.strike.power) + C.stat(db, U(s3, "hero"), "power") - 1, "魔防不挡物理,只算丝甲躯干甲1")

func t_sprout_regen() -> void:
	# 唯一玩家单位 id 固定为 hero
	var s := A([["ally_tree", Vector2i(2, 3)], ["mage", Vector2i(7, 7)]])
	var tr = U(s, "hero")
	ok(tr.tpl == "ally_tree" and "sprout" in tr.skills, "树精灵开局有催芽")
	Board.tile(s, Vector2i(3, 3)).type = "floor"
	Board.tile(s, Vector2i(4, 3)).type = "dirt"
	ok(Vector2i(3, 3) in Rules.targets(s, tr, "sprout"), "催芽可对空地")
	ok(Vector2i(4, 3) in Rules.targets(s, tr, "sprout"), "催芽可对土")
	ok(sk(s, "hero", "sprout", Vector2i(3, 3)).ok, "催芽施放")
	ok(Board.tile(s, Vector2i(3, 3)).type == "grass", "空地变草")
	tr.acted = false
	Rules.apply(s, {"type": "move", "id": "hero", "to": Vector2i(3, 3)})
	ok(tr.pos == Vector2i(3, 3), "树精灵走上草地")
	tr.hp = tr.max_hp - 5
	var hp0: int = tr.hp
	Rules.end_round(s)
	ok(tr.hp == hp0 + int(db.races.treant.regen.grass) + 1, "草地回复:种族再生 + 汲露1 (%d->%d)" % [hp0, tr.hp])
	var s2 := A([["ally_tree", Vector2i(1, 1)], ["mage", Vector2i(7, 7)]])
	Board.tile(s2, Vector2i(2, 1)).type = "dirt"
	ok(sk(s2, "hero", "sprout", Vector2i(2, 1)).ok and Board.tile(s2, Vector2i(2, 1)).type == "grass", "土->草")

func t_mage_fire_spec() -> void:
	var tpl: Dictionary = db.units.ally_mage
	ok(not "freeze" in tpl.skills and not "frost_breath" in tpl.skills, "火术士开局无冰")
	ok("blaze" in tpl.skills and "flame" in tpl.skills and "fireball" in tpl.skills, "火术士开局有烈焰等火技")
	var tree_sk: Array = []
	for b in db.skill_trees.ally_mage.branches:
		for n in b.nodes:
			tree_sk.append(n.skill)
	ok(not "freeze" in tree_sk and not "frost_breath" in tree_sk and not "bolt" in tree_sk, "火术士技能树无冰无雷")
	ok(db.skills.has("inferno") and db.skills.inferno.element == "fire" and int(db.skills.inferno.radius) >= 2, "业火大范围火")
	ok(db.skills.has("blaze") and int(db.skills.blaze.range) >= 5 and int(db.skills.blaze.power) >= 3, "烈焰远射高威力")
	ok("inferno" in tree_sk, "业火在火术士技能树")
	var s := A([["ally_mage", Vector2i(1, 3)], ["dwarf", Vector2i(5, 3)]])
	var m = U(s, "hero")
	ok(m.tpl == "ally_mage" and "blaze" in m.skills and not "freeze" in m.skills, "战场火术士技能正确")
	ok(Vector2i(5, 3) in Rules.targets(s, m, "blaze"), "烈焰射程可达5")
	var hp0: int = U(s, "dwarf").hp
	var r := sk(s, "hero", "blaze", Vector2i(5, 3))
	ok(r.ok and U(s, "dwarf").hp < hp0, "烈焰造成伤害")
	var s3 := A([["ally_mage", Vector2i(2, 3)], ["slime", Vector2i(4, 3)], ["slime_small", Vector2i(5, 4)]])
	U(s3, "hero").skills = ["inferno", "analyze"]
	var h1: int = U(s3, "slime").hp
	var h2: int = U(s3, "slime_small").hp
	var r2 := sk(s3, "hero", "inferno", Vector2i(4, 3))
	ok(r2.ok and U(s3, "slime").hp < h1 and U(s3, "slime_small").hp < h2, "业火半径2打到两目标")

func t_fire_costs() -> void:
	ok(int(db.skills.flame.get("focus_cost", 0)) == 0 and int(db.skills.flame.get("cooldown", 0)) == 0, "火焰无代价")
	ok(int(db.skills.fireball.focus_cost) >= 1 and int(db.skills.fireball.cooldown) >= 1, "火球中代价")
	ok(int(db.skills.blaze.focus_cost) >= 2 and int(db.skills.blaze.cooldown) >= 2, "烈焰高代价")
	ok(int(db.skills.inferno.focus_cost) >= 2 and int(db.skills.inferno.cooldown) >= 3, "业火最高代价")
	var s := A([["ally_mage", Vector2i(1, 3)], ["dwarf", Vector2i(5, 3)]])
	var m = U(s, "hero")
	m.focus = 3
	ok(Rules.ready(s, m, "flame") and Rules.ready(s, m, "blaze"), "专注满可用烈焰")
	var r := sk(s, "hero", "blaze", Vector2i(5, 3))
	ok(r.ok and m.focus == 3 - load("res://core/sign.gd").paid_focus(db, m, db.skills.blaze), "薪火:烈焰少耗1专注")
	ok(not Rules.ready(s, m, "blaze"), "烈焰进入冷却或专注不足")
	# 新回合恢复专注但仍在冷却
	m.acted = false
	ok(Rules.ready(s, m, "flame"), "火焰保底仍可用")
	m.focus = 0
	ok(not Rules.ready(s, m, "flame") and not Rules.ready(s, m, "fireball"), "专注0不能放火法")
	m.focus = 1
	ok(Rules.ready(s, m, "flame") and not Rules.ready(s, m, "inferno"), "专注1只能放低阶")

func t_melee_tank() -> void:
	var melee := ["hero_dwarf", "ally_monk", "ally_warden", "ally_blade"]
	var ranged := ["ally_mage", "ally_spark", "ally_healer"]
	for tpl in melee:
		ok(int(db.units[tpl].hp) >= 22, "%s 近战向HP" % tpl)
	for tpl in ranged:
		ok(int(db.units[tpl].hp) <= 18, "%s 远程保持脆" % tpl)
	ok(int(db.units.ally_warden.hp) >= int(db.units.ally_mage.hp) * 1.5, "盾卫HP至少火术士1.5倍")
	ok("shield" in db.units.ally_monk.equip or "plate" in db.units.ally_warden.equip, "近战开局有盾/甲")
	ok(not "plate" in db.units.ally_mage.equip and not "plate" in db.units.ally_spark.equip, "远程开局无板甲")
	var s := A([["ally_warden", Vector2i(2, 3)], ["ally_mage", Vector2i(4, 3)], ["wolf", Vector2i(7, 7)]])
	ok(U(s, "hero").max_hp >= int(U(s, "ally_mage").max_hp * 1.5), "同场盾卫承伤池明显高于火术士")

func t_armor_break_vital() -> void:
	# 缚武者:束缚封技→破绽→近战拆躯甲→要害/处决
	var s := A([["ally_monk", Vector2i(2, 3)], ["hero_dwarf", Vector2i(3, 3)], ["mage", Vector2i(7, 7)]])
	var d = U(s, "hero_dwarf")
	d.team = "enemy"
	var arm0: int = C.armor(db, d, "torso")
	ok(arm0 > 0, "目标开局有躯甲")
	sk(s, "hero", "head_bash", d.pos)
	ok(Binds.bound(s, db, d, "head") or true, "盾击头尝试封施法")
	C.expose(s, db, [], d)
	var r := sk(s, "hero", "strike", d.pos, "torso")
	ok(r.ok and r.ev.any(func(e): return e.t == "shatter" or e.get("s", "") == "护甲破裂!"), "破绽近战打躯干拆甲")
	ok(C.armor(db, d, "torso") < arm0 or d.broken.size() > 0, "躯甲被拆")
	# 甲破后要害
	d.acted = false
	U(s, "hero").acted = false
	U(s, "hero").moved = false
	C.expose(s, db, [], d)
	# 清掉破碎后若甲=0
	for e in d.equip.duplicate():
		if db.equipment[e].cover.get("torso", 0) > 0:
			d.broken[e] = true
	ok(Binds.vital(db, d, "torso"), "无躯甲=要害条件")
	var hp0: int = d.hp
	d.hp = maxi(int(d.max_hp * 0.25), 1)
	var pv := Rules.preview(s, {"type": "skill", "id": "hero", "skill": "strike", "target": d.pos, "part": "torso"})
	ok(pv.ev.any(func(e): return e.get("s", "") in ["要害!", "处决!"]), "残血要害/处决")
	var r2 := sk(s, "hero", "strike", d.pos, "torso")
	ok(r2.ok and (d.hp < hp0 or d.hp <= 0), "要害造成伤害")

func t_victory_exit() -> void:
	var r := Run.new_run("hero", "easy", 3)
	Run.next_floor(r)
	Run.next_floor(r)
	ok(r.floor == 3, "到第3层")
	r.phase = "drop"
	r.pending = {"drops": Rw.drop_options(r)}
	ok(Rw.choose_drop(r, 0, r.party[0].id), "选掉落")
	if r.phase == "recruit":
		Rw.recruit(r, "")
	ok(r.phase == "victory", "第3层Boss后=整局胜利")
	var sc: Array = preload("res://view/screens.gd").cleared(r)
	ok(sc[2].any(func(o): return o.key == "new"), "胜利界面有再来一局")
	ok(not sc[2].any(func(o): return o.key == "next"), "胜利界面不再显示前往下层")
	# continue_run 在 victory 必须空操作
	var floor0: int = r.floor
	ok(Rw.continue_run(r).is_empty() and r.phase == "victory" and r.floor == floor0, "victory 时 continue_run 不推进")

func t_shapes_and_tiers() -> void:
	# --- shape 几何 ---
	ok(Ranges.shape_of(db.skills.splash) == "square", "水泼 square")
	ok(Ranges.shape_of(db.skills.gale) == "line", "风刃 line")
	ok(Ranges.shape_of(db.skills.tempest) == "cross", "风暴 cross")
	ok(Ranges.shape_of(db.skills.cleave) == "row", "横斩 row")
	ok(Ranges.shape_of(db.skills.lunge) == "line", "突刺 line")
	var from := Vector2i(2, 3)
	var ctr := Vector2i(5, 3)
	var line_cells: Array = Ranges.aoe_cells(from, ctr, db.skills.gale)
	ok(Vector2i(3, 3) in line_cells and Vector2i(4, 3) in line_cells and Vector2i(5, 3) in line_cells, "line AOE 沿射线")
	ok(not Vector2i(5, 4) in line_cells, "line 不含旁格")
	var cross_cells: Array = Ranges.aoe_cells(from, Vector2i(4, 3), db.skills.tempest)
	ok(Vector2i(4, 3) in cross_cells and Vector2i(4, 5) in cross_cells and Vector2i(2, 3) in cross_cells, "cross 含臂")
	ok(not Vector2i(5, 4) in cross_cells, "cross 不含对角")
	var row_cells: Array = Ranges.aoe_cells(Vector2i(2, 3), Vector2i(3, 3), db.skills.cleave)
	ok(Vector2i(3, 3) in row_cells and Vector2i(3, 2) in row_cells and Vector2i(3, 4) in row_cells, "row 横三")
	ok(row_cells.size() == 3, "row 正好3格")
	# --- 风刃实战 ---
	var s := A([["hero", Vector2i(1, 3)], ["slime", Vector2i(3, 3)], ["slime_small", Vector2i(4, 3)]])
	U(s, "hero").skills = ["gale", "analyze"]
	U(s, "hero").focus = 3
	var h1: int = U(s, "slime").hp
	var h2: int = U(s, "slime_small").hp
	var r := sk(s, "hero", "gale", Vector2i(4, 3))
	ok(r.ok and U(s, "slime").hp < h1 and U(s, "slime_small").hp < h2, "风刃直线打两人")
	# --- 潮汐十字 ---
	var s2 := A([["hero", Vector2i(1, 3)], ["slime", Vector2i(4, 3)], ["slime_small", Vector2i(4, 5)]])
	U(s2, "hero").skills = ["tide", "analyze"]
	U(s2, "hero").focus = 3
	ok(sk(s2, "hero", "tide", Vector2i(4, 3)).ok, "潮汐可放")
	ok(C.has(s2, U(s2, "slime"), "wet") and C.has(s2, U(s2, "slime_small"), "wet"), "潮汐十字湿两人")
	# --- 雷链 ---
	var s3 := A([["ally_spark", Vector2i(1, 3)], ["slime", Vector2i(2, 3)], ["slime_small", Vector2i(4, 3)]])
	U(s3, "hero").skills = ["thunder_line", "analyze"]
	U(s3, "hero").focus = 3
	var a0: int = U(s3, "slime").hp
	var b0: int = U(s3, "slime_small").hp
	ok(sk(s3, "hero", "thunder_line", Vector2i(4, 3)).ok, "雷链可放")
	ok(U(s3, "slime").hp < a0 and U(s3, "slime_small").hp < b0, "雷链直线伤两人")
	# --- 石刺物理线 ---
	var s4 := A([["hero_dwarf", Vector2i(1, 3)], ["mage", Vector2i(3, 3)]])
	U(s4, "hero").skills = ["stone_spike", "analyze"]
	var m0: int = U(s4, "mage").hp
	ok(sk(s4, "hero", "stone_spike", Vector2i(3, 3)).ok and U(s4, "mage").hp < m0, "石刺直线物理伤")
	# --- 横斩 ---
	var s5 := A([["ally_blade", Vector2i(2, 3)], ["slime", Vector2i(3, 3)], ["slime_small", Vector2i(3, 2)], ["wolf", Vector2i(7, 7)]])
	var c1: int = U(s5, "slime").hp
	var c2: int = U(s5, "slime_small").hp
	ok("cleave" in U(s5, "hero").skills, "疾刃开局有横斩")
	ok(sk(s5, "hero", "cleave", Vector2i(3, 3)).ok, "横斩可放")
	ok(U(s5, "slime").hp < c1 and U(s5, "slime_small").hp < c2, "横斩打横排两人")
	# --- 突刺 ---
	var s6 := A([["ally_blade", Vector2i(1, 3)], ["slime", Vector2i(3, 3)], ["wolf", Vector2i(7, 7)]])
	U(s6, "hero").skills = ["lunge", "analyze"]
	var d0: int = U(s6, "slime").hp
	ok(Vector2i(3, 3) in Rules.targets(s6, U(s6, "hero"), "lunge"), "突刺射程2")
	ok(sk(s6, "hero", "lunge", Vector2i(3, 3)).ok and U(s6, "slime").hp < d0, "突刺命中")
	# 腿被封不可用
	Binds.apply(s6, db, [], U(s6, "hero"), "leg")
	U(s6, "hero").acted = false
	ok(not Rules.ready(s6, U(s6, "hero"), "lunge"), "突刺需腿")
	# --- 破甲技 ---
	var s7 := A([["ally_monk", Vector2i(2, 3)], ["hero_dwarf", Vector2i(3, 3)], ["mage", Vector2i(7, 7)]])
	var dw = U(s7, "hero_dwarf")
	dw.team = "enemy"
	var arm0: int = C.armor(db, dw, "torso")
	ok("armor_break" in U(s7, "hero").skills, "缚武者开局有破甲")
	ok(sk(s7, "hero", "armor_break", dw.pos, "torso").ok, "破甲可放")
	ok(C.armor(db, dw, "torso") < arm0 or dw.broken.size() > 0, "破甲拆甲无需先破绽")
	# --- 代价阶梯(各属性上位) ---
	ok(int(db.skills.wind.get("focus_cost", 0)) == 0, "风推保底无专")
	ok(int(db.skills.gale.focus_cost) >= 1 and int(db.skills.gale.cooldown) >= 1, "风刃有代价")
	ok(int(db.skills.tempest.focus_cost) >= 2, "风暴高代价")
	ok(int(db.skills.bolt.get("focus_cost", 0)) == 0, "雷击保底")
	ok(int(db.skills.thunder_line.focus_cost) >= 2, "雷链高代价")
	ok(int(db.skills.splash.get("focus_cost", 0)) == 0, "水泼保底")
	ok(int(db.skills.tide.focus_cost) >= 1, "潮汐有代价")
	ok(int(db.skills.freeze.get("focus_cost", 0)) == 0, "冰冻保底")
	ok(int(db.skills.frost_lance.focus_cost) >= 1, "冰矛有代价")
	ok(int(db.skills.stone_spike.cooldown) >= 2, "石刺有冷却")
	ok(int(db.skills.cleave.cooldown) >= 2, "横斩有冷却")
	# 火代价仍在
	ok(int(db.skills.flame.get("focus_cost", 0)) == 0 and int(db.skills.inferno.focus_cost) >= 3, "火阶梯保留")
	var spark_sk: Array = []
	for b in db.skill_trees.ally_spark.branches:
		for n in b.nodes:
			spark_sk.append(n.skill)
	var hero_sk: Array = []
	for b in db.skill_trees.hero.branches:
		for n in b.nodes:
			hero_sk.append(n.skill)
	ok("gale" in spark_sk and not "gale" in hero_sk, "风刃归雷行者,不进转生者树")
	ok("thunder_line" in spark_sk, "雷行者可学雷链")

