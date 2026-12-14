## map-triad-hud:地图/战斗抬头回显当前三维,和分配点数分开。
## triad-power-stat:力量点不进 combat.stat(免得魔法吃到、物伤加两次),抬头「当前:力量」另加已分配点。
extends RefCounted

const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const C = preload("res://core/combat.gd")
const Rules = preload("res://core/rules.gd")
const Sign = preload("res://core/sign.gd")
const SkTree = preload("res://core/tree.gd")
const Sc = preload("res://view/screens.gd")

const NAMES := ["t_map_header_current", "t_battle_header_current", "t_power_current"]

const PLAYERS := ["hero", "hero_dwarf", "hero_dragon", "ally_tree", "ally_mage", "ally_healer", "ally_monk", "ally_spark", "ally_warden", "ally_blade"]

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

func _parts(line: String) -> Array:
	var i := line.find("分配:")
	if i < 0:
		return [line, ""]
	return [line.substr(0, i), line.substr(i + 3)]

func _pin(u: Dictionary, run: Dictionary) -> void:
	var text := Sign.triad_text(db, u)
	var bars: Array = Sign.triad(db, u)
	ok(bars.size() == 3 and text.begins_with("当前:"), "%s 当前三维 %s" % [u.tpl, text])
	for b in bars:
		ok(int(b.n) == C.stat(db, u, str(b.key)), "%s %s 等于 combat.stat %d" % [u.tpl, b.cn, int(b.n)])
		ok(text.contains("%s%d" % [str(b.cn), int(b.n)]), "%s 文案含 %s%d" % [u.tpl, b.cn, int(b.n)])
	var line := Sc.member_line(u, run)
	var parts: Array = _parts(line)
	ok(Sc.status(run).contains(line), "%s 地图抬头含队员行" % u.tpl)
	ok(str(parts[0]).contains(text), "%s 当前写在分配前面 %s" % [u.tpl, line])
	ok(str(parts[1]) != "" and not str(parts[0]).contains("分配:"), "%s 分配单独成段" % u.tpl)

func t_map_header_current() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	for tpl in PLAYERS:
		var run := Run.new_run(tpl, "normal", 1)
		_pin(run.party[0], run)
	var blade_run := Run.new_run("ally_blade", "normal", 2)
	var blade: Dictionary = blade_run.party[0]
	var line := Sc.member_line(blade, blade_run)
	var parts: Array = _parts(line)
	ok(str(parts[0]).contains("当前:力量1 速度3 技巧5"), "疾刃当前三维非零 %s" % parts[0])
	ok(not str(parts[0]).contains("技巧0"), "当前段不是技巧 0")
	ok(str(parts[1]).begins_with("力量0 速度0 技巧0"), "未花点仍写分配全 0 %s" % parts[1])
	var mage_run := Run.new_run("ally_mage", "normal", 2)
	var mage: Dictionary = mage_run.party[0]
	var mage_parts: Array = _parts(Sc.member_line(mage, mage_run))
	ok(str(mage_parts[0]).contains("当前:智力3 精神1 操控3"), "术士用智力/精神/操控 %s" % mage_parts[0])
	ok(str(mage_parts[1]).begins_with("智力0 精神0 操控0"), "术士分配仍是已花点数")
	var overlay = load("res://view/map_overlay.gd").new()
	t.root.add_child(overlay)
	if overlay.header == null:
		overlay._ready()
	overlay.open(blade_run)
	ok(str(overlay.header.text).contains("当前:力量1 速度3 技巧5"), "地图浮层抬头含疾刃当前三维")
	ok(str(overlay.header.text).contains("分配:力量0 速度0 技巧0"), "浮层仍保留分配全 0")
	overlay.free()
	var before := Sign.triad_text(db, blade)
	blade.tree.points = 1
	ok(SkTree.spend(db, blade, "skill_attr"), "花 1 点技巧")
	var after := Sign.triad_text(db, blade)
	ok(after == "当前:力量1 速度3 技巧6" and after != before, "加点后当前技巧跟着涨 %s" % after)
	ok(C.stat(db, blade, "skill") == 6, "涨的是 combat.stat")
	var spent: Array = _parts(Sc.member_line(blade, blade_run))
	ok(str(spent[0]).contains("当前:力量1 速度3 技巧6"), "地图行当前技巧 6")
	ok(str(spent[1]).begins_with("力量0 速度0 技巧1"), "分配写成已花的技巧 1 %s" % spent[1])

func t_battle_header_current() -> void:
	var battle = load("res://view/main.tscn").instantiate()
	battle.run_mode = true
	t.root.add_child(battle)
	if battle.hud == null:
		battle._ready()
	if battle.hud.restart_btn == null:
		battle.hud._ready()
	var field: Dictionary = t.arena([["ally_blade", Vector2i(2, 3)], ["thug", Vector2i(6, 3)]])
	var u: Dictionary = field.units[0]
	battle.start_battle(field)
	var want := Sign.triad_text(db, u)
	ok(want == "当前:力量1 速度3 技巧5", "开战三维 %s" % want)
	ok(str(battle.hud.top.text).contains(want), "战斗抬头含当前三维 %s" % battle.hud.top.text)
	ok(str(battle.hud.info.text).contains(want), "战斗信息条含当前三维")
	ok(not str(battle.hud.top.text).contains("分配:力量0"), "战斗抬头不是只写分配 0")
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(want, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	ok(w <= battle.hud.top.size.x, "当前三维放得进抬头 %s" % w)
	for b in Sign.triad(db, u):
		ok(int(b.n) == C.stat(db, u, str(b.key)), "开战 %s 等于 combat.stat" % b.cn)
	u.tree.points = 1
	ok(SkTree.spend(db, u, "skill_attr"), "战斗中花 1 点技巧")
	battle._refresh()
	var grown := Sign.triad_text(db, u)
	ok(grown == "当前:力量1 速度3 技巧6", "战斗实值涨到技巧 6")
	ok(str(battle.hud.top.text).contains(grown) and str(battle.hud.info.text).contains(grown), "抬头和信息条跟着涨")
	ok(C.stat(db, u, "skill") == int(Sign.triad(db, u)[2].n), "抬头数字仍是 combat.stat")
	battle.free()

func _dmg(res: Dictionary, id: String) -> int:
	for e in res.ev:
		if e.t == "dmg" and str(e.id) == id:
			return int(e.n)
	return -1

## 花 1 点力量后,抬头「当前:力量」= 开局基值 + 1,分配写成 1。物伤 +1,魔法不吃这点。
func t_power_current() -> void:
	var run := Run.new_run("ally_blade", "normal", 2)
	var blade: Dictionary = run.party[0]
	var base := int(Sign.triad(db, blade)[0].n)
	ok(base == 1 and Sign.triad_text(db, blade) == "当前:力量1 速度3 技巧5", "疾刃开局当前力量 1")
	blade.tree.points = 1
	ok(SkTree.spend(db, blade, "power"), "花 1 点力量")
	var after := Sign.triad_text(db, blade)
	ok(after == "当前:力量2 速度3 技巧5" and int(Sign.triad(db, blade)[0].n) == base + 1, "当前力量 = 基值+1 %s" % after)
	var parts: Array = _parts(Sc.member_line(blade, run))
	ok(str(parts[0]).contains("当前:力量2"), "地图抬头当前力量 2")
	ok(str(parts[1]).begins_with("力量1 "), "分配力量 1 %s" % parts[1])
	var overlay = load("res://view/map_overlay.gd").new()
	t.root.add_child(overlay)
	if overlay.header == null:
		overlay._ready()
	overlay.open(run)
	ok(str(overlay.header.text).contains("当前:力量2"), "地图浮层当前力量 2")
	ok(str(overlay.header.text).contains("分配:力量1"), "地图浮层分配力量 1")
	overlay.free()
	var battle = load("res://view/main.tscn").instantiate()
	battle.run_mode = true
	t.root.add_child(battle)
	if battle.hud == null:
		battle._ready()
	if battle.hud.restart_btn == null:
		battle.hud._ready()
	var field: Dictionary = t.arena([["ally_blade", Vector2i(2, 3)], ["thug", Vector2i(6, 3)]])
	var u: Dictionary = field.units[0]
	battle.start_battle(field)
	ok(Sign.triad_text(db, u) == "当前:力量1 速度3 技巧5", "开战当前力量仍是基值")
	u.tree.points = 1
	ok(SkTree.spend(db, u, "power"), "战斗中花 1 点力量")
	battle._refresh()
	var grown := Sign.triad_text(db, u)
	ok(grown == "当前:力量2 速度3 技巧5", "战斗当前力量 2 %s" % grown)
	ok(str(battle.hud.top.text).contains(grown) and str(battle.hud.info.text).contains(grown), "战斗抬头和信息条当前力量 2")
	battle.free()
	var melee: Dictionary = t.arena([["ally_blade", Vector2i(2, 3)], ["thug", Vector2i(3, 3)]])
	var bruiser = Rules.unit(melee, "hero")
	Rules.unit(melee, "thug").equip = []
	var hit := {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(3, 3)}
	var d0 := _dmg(Rules.preview(melee, hit), "thug")
	bruiser.tree.attrs.power = 1
	var d1 := _dmg(Rules.preview(melee, hit), "thug")
	ok(d0 > 0 and d1 == d0 + 1, "物伤每点力量 +1,不翻倍不归零 (%d→%d)" % [d0, d1])
	var mag: Dictionary = t.arena([["ally_mage", Vector2i(1, 3)], ["thug", Vector2i(4, 3)]])
	var mage = Rules.unit(mag, "hero")
	Rules.unit(mag, "thug").equip = []
	var spell := {"type": "skill", "id": "hero", "skill": "flame", "target": Vector2i(4, 3)}
	var m0 := _dmg(Rules.preview(mag, spell), "thug")
	mage.tree.attrs.power = 1
	var m1 := _dmg(Rules.preview(mag, spell), "thug")
	ok(m0 > 0 and m1 == m0, "魔法不吃力量点 (%d)" % m1)
