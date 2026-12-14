## radar1:开局三维各不相同,且等于开战 combat.stat;每个职业一条招牌被动,规则里能观察到。
extends RefCounted

const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const C = preload("res://core/combat.gd")
const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const Binds = preload("res://core/binds.gd")
const Aim = preload("res://core/aim.gd")
const Intel = preload("res://core/intel.gd")
const Sign = preload("res://core/sign.gd")
const SkTree = preload("res://core/tree.gd")
const Sc = preload("res://view/screens.gd")

const NAMES := ["t_opening_attrs", "t_signature_rules", "t_select_ui"]

const PLAYERS := ["hero", "hero_dwarf", "hero_dragon", "ally_tree", "ally_mage", "ally_healer", "ally_monk", "ally_spark", "ally_warden", "ally_blade"]

## 三维顺序与技能树 attrs 一致。近战 力量/速度/技巧,施法 智力/精神/操控。
const WANT := {
	"hero": [1, 2, 2],
	"hero_dwarf": [3, 1, 2],
	"hero_dragon": [2, 2, 2],
	"ally_tree": [1, 3, 2],
	"ally_mage": [3, 1, 3],
	"ally_healer": [2, 4, 1],
	"ally_monk": [2, 3, 3],
	"ally_spark": [2, 1, 3],
	"ally_warden": [3, 1, 1],
	"ally_blade": [1, 3, 5],
}

var t: Object
var db: Dictionary

func run(main: Object) -> void:
	t = main
	db = Db.get_data()
	for n in NAMES:
		var before: int = t.fails
		call(n)
		print(("PASS " if t.fails == before else "FAIL ") + n)

func ok(c: bool, m: String) -> void:
	t.check(c, m)

func _nums(u: Dictionary) -> Array:
	var out: Array = []
	for k in db.skill_trees[u.tpl].attrs:
		out.append(C.stat(db, u, str(SkTree.STAT_OF[str(k)])))
	return out

func _dmg(res: Dictionary, id: String) -> int:
	for e in res.ev:
		if e.t == "dmg" and str(e.id) == id:
			return int(e.n)
	return -1

func _heal(res: Dictionary, id: String) -> int:
	for e in res.ev:
		if e.t == "heal" and str(e.id) == id:
			return int(e.n)
	return -1

func _off(tpl: String) -> String:
	var old := str(db.skill_trees[tpl].passive)
	db.skill_trees[tpl].passive = ""
	return old

func _on(tpl: String, old: String) -> void:
	db.skill_trees[tpl].passive = old

func _live(n: Node, want: String) -> Node:
	if n.name == want and not n.is_queued_for_deletion():
		return n
	for c in n.get_children():
		if c.is_queued_for_deletion():
			continue
		var f := _live(c, want)
		if f != null:
			return f
	return null

func t_opening_attrs() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	var seen := {}
	for tpl in PLAYERS:
		var u: Dictionary = Run.new_run(tpl, "normal", 1).party[0]
		var got: Array = _nums(u)
		ok(got == WANT[tpl], "%s 开局三维 %s,设计 %s" % [tpl, got, WANT[tpl]])
		var key := ",".join(got)
		ok(not seen.has(key), "%s 的三维和其他职业不同 %s" % [tpl, key])
		seen[key] = tpl
		var shown: Array = Sign.triad(db, u)
		ok(shown.size() == 3 and shown.all(func(b): return int(b.n) == C.stat(db, u, str(b.key))), "%s 雷达读的就是 combat.stat" % tpl)

func t_signature_rules() -> void:
	for tpl in PLAYERS:
		var id := str(db.skill_trees[tpl].passive)
		ok(db.skills.has(id) and str(db.skills[id].kind) == "passive" and str(db.skills[id].name) != "", "%s 招牌 %s 已登记" % [tpl, id])
		ok(Sign.line(db, tpl).begins_with("招牌 "), "%s 有一行招牌说明" % tpl)
	var s : Dictionary = t.arena([["hero", Vector2i(2, 3)], ["mage", Vector2i(5, 3)]])
	var hero: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = Rules.unit(s, "mage")
	ok(not Intel.inspect(s, db, hero, foe).is_empty(), "解析:能看到护甲")
	hero.skills.erase("analyze")
	ok(Intel.inspect(s, db, hero, foe).is_empty(), "没有解析就看不到")
	var dw : Dictionary = t.arena([["hero_dwarf", Vector2i(2, 3)]])
	var d: Dictionary = Rules.unit(dw, "hero")
	ok(Binds.evade(dw, db, d) == 1, "矮身:闪避 1")
	var old := _off("hero_dwarf")
	ok(Binds.evade(dw, db, d) == 0, "关掉矮身闪避归零")
	_on("hero_dwarf", old)
	var naked := func(tpl: String) -> int:
		var a : Dictionary = t.arena([[tpl, Vector2i(2, 3)], ["mage", Vector2i(3, 3)]])
		Rules.unit(a, "mage").equip = []
		return _dmg(t.skill(a, "hero", "strike", Vector2i(3, 3)), "mage")
	var hit_on: int = naked.call("ally_monk")
	old = _off("ally_monk")
	var hit_off: int = naked.call("ally_monk")
	_on("ally_monk", old)
	ok(hit_on == hit_off + 1, "贴身:近战威力 +1 (%d/%d)" % [hit_on, hit_off])
	var ws : Dictionary = t.arena([["ally_warden", Vector2i(3, 3)], ["thug", Vector2i(3, 2)]])
	var w: Dictionary = Rules.unit(ws, "hero")
	w.facing = Vector2i(0, -1)
	w.equip.erase("tower_shield")
	ok(C.blocked(db, w, Vector2i(3, 2), db.skills.strike), "坚壁:没盾也挡正面")
	old = _off("ally_warden")
	ok(not C.blocked(db, w, Vector2i(3, 2), db.skills.strike), "关掉坚壁就不再挡")
	_on("ally_warden", old)
	var bs : Dictionary = t.arena([["ally_blade", Vector2i(2, 3)], ["thug", Vector2i(6, 3)]])
	var b: Dictionary = Rules.unit(bs, "hero")
	var win: float = float(Aim.params_for(db, b, db.skills.strike).time)
	old = _off("ally_blade")
	var base_t: float = float(Aim.params_for(db, b, db.skills.strike).time)
	_on("ally_blade", old)
	ok(win > base_t, "刃窗:瞄准窗口更长")
	var fs : Dictionary = t.arena([["hero_dragon", Vector2i(2, 3)]])
	var dr: Dictionary = Rules.unit(fs, "hero")
	var hp0: int = dr.hp
	C.element_unit(fs, db, [], dr, "fire", 6)
	var lost: int = hp0 - dr.hp
	var fs2 : Dictionary = t.arena([["hero_dragon", Vector2i(2, 3)]])
	old = _off("hero_dragon")
	var dr2: Dictionary = Rules.unit(fs2, "hero")
	var hp1: int = dr2.hp
	C.element_unit(fs2, db, [], dr2, "fire", 6)
	var lost0: int = hp1 - dr2.hp
	_on("hero_dragon", old)
	ok(lost == lost0 - 1, "鳞甲:火焰 -1 (%d/%d)" % [lost, lost0])
	var gs : Dictionary = t.arena([["ally_tree", Vector2i(2, 3)]])
	Board.tile(gs, Vector2i(2, 3)).type = "grass"
	var tr: Dictionary = Rules.unit(gs, "hero")
	tr.hp -= 5
	var g0: int = tr.hp
	Rules.end_round(gs)
	var grew: int = tr.hp - g0
	var gs2 : Dictionary = t.arena([["ally_tree", Vector2i(2, 3)]])
	Board.tile(gs2, Vector2i(2, 3)).type = "grass"
	old = _off("ally_tree")
	var tr2: Dictionary = Rules.unit(gs2, "hero")
	tr2.hp -= 5
	var g1: int = tr2.hp
	Rules.end_round(gs2)
	var grew0: int = tr2.hp - g1
	_on("ally_tree", old)
	ok(grew == grew0 + 1 and grew0 == int(db.races.treant.regen.grass), "汲露:草地多回 1 (%d/%d)" % [grew, grew0])
	var ms : Dictionary = t.arena([["ally_mage", Vector2i(1, 3)], ["dwarf", Vector2i(4, 3)]])
	var mg: Dictionary = Rules.unit(ms, "hero")
	mg.focus = 3
	ok(t.skill(ms, "hero", "fireball", Vector2i(4, 3)).ok and mg.focus == 3, "薪火:火球不耗专注")
	var ms2 : Dictionary = t.arena([["ally_mage", Vector2i(1, 3)], ["dwarf", Vector2i(4, 3)]])
	old = _off("ally_mage")
	var mg2: Dictionary = Rules.unit(ms2, "hero")
	mg2.focus = 3
	ok(t.skill(ms2, "hero", "fireball", Vector2i(4, 3)).ok and mg2.focus == 2, "没有薪火:火球耗 1 专注")
	_on("ally_mage", old)
	var hs : Dictionary = t.arena([["ally_healer", Vector2i(2, 3)], ["ally_tree", Vector2i(3, 3)]])
	var patient: Dictionary = Rules.unit(hs, "ally_tree")
	patient.hp -= 10
	var hn: int = _heal(t.skill(hs, "hero", "heal", patient.pos), "ally_tree")
	var hs2 : Dictionary = t.arena([["ally_healer", Vector2i(2, 3)], ["ally_tree", Vector2i(3, 3)]])
	old = _off("ally_healer")
	var patient2: Dictionary = Rules.unit(hs2, "ally_tree")
	patient2.hp -= 10
	var hn0: int = _heal(t.skill(hs2, "hero", "heal", patient2.pos), "ally_tree")
	_on("ally_healer", old)
	ok(hn == hn0 + 1 and hn0 == 7, "慈手:治疗 +1 (%d/%d)" % [hn, hn0])
	var ss : Dictionary = t.arena([["ally_spark", Vector2i(0, 0)], ["mage", Vector2i(3, 0)], ["slime", Vector2i(4, 1)]])
	var slime_hp: int = Rules.unit(ss, "slime").hp
	t.skill(ss, "hero", "bolt", Vector2i(3, 0))
	ok(Rules.unit(ss, "slime").hp < slime_hp, "连弧:雷击打到旁边的人")
	var ss2 : Dictionary = t.arena([["ally_spark", Vector2i(0, 0)], ["mage", Vector2i(3, 0)], ["slime", Vector2i(4, 1)]])
	old = _off("ally_spark")
	var slime0: int = Rules.unit(ss2, "slime").hp
	t.skill(ss2, "hero", "bolt", Vector2i(3, 0))
	ok(Rules.unit(ss2, "slime").hp == slime0, "没有连弧就不连锁")
	_on("ally_spark", old)

func t_select_ui() -> void:
	var panel = load("res://view/panel.gd").new()
	t.root.add_child(panel)
	if panel.box == null:
		panel._ready()
	var battle = load("res://view/main.tscn").instantiate()
	battle.run_mode = true
	t.root.add_child(battle)
	if battle.hud == null:
		battle._ready()
	if battle.hud.restart_btn == null:
		battle.hud._ready()
	for tpl in PLAYERS:
		var sc: Array = Sc.start(tpl, "normal")
		panel.show_screen(sc[0], sc[1], sc[2])
		var radar := _live(panel, "StartRadar")
		var passive := _live(panel, "PassiveLabel")
		var bars := _live(panel, "TriadBars")
		var nm := Sign.name_of(db, tpl)
		ok(radar != null and passive != null and bars != null, "%s 开局有雷达和招牌节点" % tpl)
		if passive == null or bars == null:
			continue
		ok(str(passive.text).contains(nm) and str(passive.text).contains(Sign.effect_of(db, tpl)), "%s 招牌文案 %s" % [tpl, passive.text])
		ok(bars.get_child_count() == 3, "%s 三条属性" % tpl)
		var u: Dictionary = Run.new_run(tpl, "normal", 1).party[0]
		var tri: Array = Sign.triad(db, u)
		for i in 3:
			var row: Node = bars.get_child(i)
			var lab := row.get_node("BarLabel")
			ok(str(lab.text) == "%s %d" % [tri[i].cn, int(tri[i].n)], "%s 条 %s" % [tpl, lab.text])
			ok(row.find_child("BarFill", true, false) != null, "%s 有属性条" % tpl)
		ok(sc[2].any(func(o): return str(o.get("text", "")).contains(nm)), "%s 选项上写着招牌" % tpl)
		var field : Dictionary = t.arena([[tpl, Vector2i(2, 3)], ["thug", Vector2i(6, 3)]])
		battle.start_battle(field)
		ok(str(battle.hud.info.text).contains(nm), "战斗信息写出 %s" % nm)
	panel.free()
	battle.free()
