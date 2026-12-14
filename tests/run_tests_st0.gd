## st1 技能树:全部可玩角色加点。软门槛,没有整支硬锁。
extends RefCounted

const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const Learn = preload("res://core/learn.gd")
const SkTree = preload("res://core/tree.gd")
const Xp = preload("res://core/xp.gd")
const C = preload("res://core/combat.gd")
const Rules = preload("res://core/rules.gd")
const Aim = preload("res://core/aim.gd")
const Pace = preload("res://core/pace.gd")
const Unlock = preload("res://core/unlock.gd")
const Sc = preload("res://view/screens.gd")

const NAMES := ["t_tree_data", "t_start_pick", "t_mage_soft_mix", "t_blade_soft_mix", "t_level_points",
	"t_attr_combat", "t_players_use_tree", "t_tree_ui", "t_forget_fold"]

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

func _spend_attr(key: String, u: Dictionary) -> void:
	var parts := key.split(":", true, 1)
	if parts[0] == "attr":
		SkTree.spend(db, u, parts[1])

func _flat(tpl: String) -> Array:
	var out: Array = []
	for b in db.skill_trees[tpl].branches:
		for n in b.nodes:
			out.append(str(n.skill))
	return out

func _card(opts: Array, nid: String) -> Dictionary:
	for o in opts:
		if str(o.get("kind", "")) != "tree":
			continue
		for b in o.get("branches", []):
			for n in b.get("nodes", []):
				if str(n.get("nid", "")) == nid:
					return n
	return {}

func _dmg(res: Dictionary, id: String) -> int:
	for e in res.ev:
		if e.t == "dmg" and str(e.id) == id:
			return int(e.n)
	return -1

func t_tree_data() -> void:
	ok(str(db.config.version) == "dent-tell", "版本字符串 dent-tell")
	ok(str(Sc.start("hero", "normal")[1]).contains("dent-tell"), "开局页写出版本")
	var melee := ["power", "speed", "skill_attr"]
	var caster := ["intel", "spirit", "control"]
	for tpl in PLAYERS:
		var spec: Dictionary = db.skill_trees[tpl]
		ok(int(spec.points_per_level) == 2, "%s 每级 2 点" % tpl)
		var want: Array = melee if spec.attrs[0] == "power" else caster
		ok(spec.attrs == want, "%s 三维 %s" % [tpl, spec.attrs])
		ok(spec.branches.size() == 2, "%s 两支" % tpl)
		for b in spec.branches:
			ok(not b.has("mutex") and b.nodes.size() >= 2 and b.nodes.size() <= 3, "%s/%s 浅链" % [tpl, b.id])
			var prev := ""
			for n in b.nodes:
				ok(n.has("req") and n.has("requires") and not str(n.skill) in ["heal", "bolt"], "%s 节点 %s 有门槛且不是跨职业招" % [tpl, n.id])
				if prev != "":
					ok(prev in n.requires, "%s %s 连着上一节" % [tpl, n.id])
				prev = str(n.id)
	ok(Pace.cfg().starters.ally_mage == ["flame", "ward_vitals", "analyze"], "火术士开局招牌不变")
	ok(Pace.cfg().starters.ally_blade == ["strike", "dodge_step", "analyze"], "疾刃开局招牌不变")
	ok(not "bolt" in _flat("hero") and not "heal" in _flat("hero") and not "flame" in _flat("hero"), "转生者树里没有雷/治愈/火焰")
	ok("fireball" in _flat("ally_mage") and "fireball" in _flat("hero_dragon"), "火球归火职")
	ok("thunder_line" in _flat("ally_spark") and not "thunder_line" in _flat("hero"), "雷链归雷行者")

func t_start_pick() -> void:
	var opts: Array = Unlock.start_options()
	var tpls: Array = opts.map(func(o): return str(o.tpl))
	ok(tpls == PLAYERS, "开局列出全部试装职业")
	ok(opts.all(func(o): return not o.locked), "这些职业开局都能点")
	var st: Array = Sc.start("hero", "normal")
	ok(st[2].any(func(o): return str(o.text).begins_with("[转生者")), "默认框住转生者")
	var blade: Array = Sc.start("ally_blade", "normal")
	ok(blade[2].any(func(o): return str(o.text).begins_with("[疾刃")) and blade[2].any(func(o): return str(o.text).begins_with("火术士")), "点选后框住疾刃,火术士仍在列表")
	for tpl in PLAYERS:
		var run := Run.new_run(tpl, "normal", 1)
		ok(run.party[0].tpl == tpl and run.party[0].has("tree"), "%s 可直接开局并带技能树" % tpl)

func t_mage_soft_mix() -> void:
	var run := Run.new_run("ally_mage", "normal", 3)
	var m: Dictionary = run.party[0]
	ok(m.tpl == "ally_mage" and m.has("tree") and int(m.tree.points) == 0, "火术士开局有空树")
	m.tree.points = 2
	ok(SkTree.spend(db, m, "intel") and SkTree.attr(m, "intel") == 1 and int(m.tree.points) == 1, "花 1 点智力")
	ok(not SkTree.spend(db, m, "power"), "火术士不能点力量")
	ok(not SkTree.can_light(db, m, "F1") and SkTree.why(db, m, "F1") == "未达标", "智力 1 点不了火球")
	ok(SkTree.spend(db, m, "intel") and SkTree.can_light(db, m, "F1"), "智力 2 可以点火球")
	ok(not "fireball" in m.skills, "达标不会自动学会")
	ok(SkTree.light(db, m, "F1") and "fireball" in m.skills, "点亮火球后进入技能列表")
	m.tree.attrs.intel = 4
	m.tree.attrs.control = 4
	m.tree.attrs.spirit = 2
	ok(SkTree.can_light(db, m, "F2") and SkTree.can_light(db, m, "G1"), "点数够时爆发第二节和控场第一节都能点")
	ok(SkTree.light(db, m, "F2") and SkTree.light(db, m, "G1"), "混点 A1+A2+B1")
	ok("blaze" in m.skills and "oil_splash" in m.skills, "两支技能都进列表")
	ok(SkTree.why(db, m, "F3") == "未达标" and not SkTree.light(db, m, "F3"), "同样这些点不够业火")
	var focused := Run.new_run("ally_mage", "normal", 3)
	var f: Dictionary = focused.party[0]
	f.tree.attrs.intel = 6
	f.tree.attrs.control = 4
	ok(SkTree.light(db, f, "F1") and SkTree.light(db, f, "F2") and SkTree.light(db, f, "F3") and "inferno" in f.skills, "智力 6 操控 4 一路点到业火")

func t_blade_soft_mix() -> void:
	var run := Run.new_run("ally_blade", "normal", 4)
	var b: Dictionary = run.party[0]
	ok(b.tpl == "ally_blade", "疾刃开局")
	b.tree.points = 8
	ok(not SkTree.spend(db, b, "intel"), "疾刃不能点智力")
	for _i in 2:
		ok(SkTree.spend(db, b, "power"), "点力量")
	ok(SkTree.why(db, b, "S1") == "" and SkTree.why(db, b, "S2") == "未达标", "力量 2 能破甲,不能突刺")
	ok(SkTree.why(db, b, "V1") == "未达标", "没点速度不能扫腿")
	ok(SkTree.light(db, b, "S1") and "armor_break" in b.skills, "点亮破甲")
	b.tree.attrs.power = 5
	b.tree.attrs.skill_attr = 2
	b.tree.attrs.speed = 2
	ok(SkTree.can_light(db, b, "S2") and SkTree.can_light(db, b, "V1"), "力量够突刺,速度够扫腿")
	ok(SkTree.light(db, b, "S2") and SkTree.light(db, b, "V1") and "lunge" in b.skills and "leg_sweep" in b.skills, "混点拆甲前两节和疾步第一节")
	ok(SkTree.why(db, b, "S3") == "未达标" and not SkTree.light(db, b, "S3"), "技巧只到 2,挑甲点不了")
	var focused := Run.new_run("ally_blade", "normal", 4)
	var f: Dictionary = focused.party[0]
	f.tree.attrs.power = 5
	f.tree.attrs.skill_attr = 4
	ok(SkTree.light(db, f, "S1") and SkTree.light(db, f, "S2") and SkTree.light(db, f, "S3") and "strip" in f.skills, "力量 5 技巧 4 一路点到挑甲")

func t_level_points() -> void:
	var run := Run.new_run("ally_mage", "normal", 5)
	var m: Dictionary = run.party[0]
	var hp0: int = m.max_hp
	var sk0: int = int(m.bonus.get("skill", 0))
	var ups := Xp.gain(db, m, int(db.run.xp.levels[1]))
	ok(ups == 1 and m.level == 2 and int(m.tree.points) == 2, "升 1 级发 2 点")
	ok(m.max_hp == hp0 + 3 and int(m.bonus.get("skill", 0)) == sk0, "生命仍加,不再白送技巧")
	ok(Learn.enter(run, {m.id: ups}, "map") and run.phase == "learn" and str(run.pending.learn[0].mode) == "tree", "升级进入加点界面")
	var hero := Run.new_run("hero", "normal", 5)
	var h: Dictionary = hero.party[0]
	Xp.gain(db, h, int(db.run.xp.levels[1]))
	ok(h.has("tree") and int(h.tree.points) == 2 and int(h.bonus.get("skill", 0)) == 0, "转生者升级发属性点,不再白送技巧")

func t_attr_combat() -> void:
	var s: Dictionary = t.arena([["ally_mage", Vector2i(2, 3)], ["thug", Vector2i(3, 3)]])
	var m = Rules.unit(s, "hero")
	var th = Rules.unit(s, "thug")
	th.equip = []
	var d0 := _dmg(Rules.preview(s, {"type": "skill", "id": "hero", "skill": "strike", "target": th.pos}), "thug")
	m.tree.attrs.power = 2
	var d1 := _dmg(Rules.preview(s, {"type": "skill", "id": "hero", "skill": "strike", "target": th.pos}), "thug")
	ok(d0 > 0 and d1 == d0 + 2, "力量每点物理伤害 +1 (%d→%d)" % [d0, d1])
	var s2: Dictionary = t.arena([["ally_mage", Vector2i(1, 3)], ["thug", Vector2i(4, 3)]])
	var m2 = Rules.unit(s2, "hero")
	Rules.unit(s2, "thug").equip = []
	var a0 := _dmg(Rules.preview(s2, {"type": "skill", "id": "hero", "skill": "flame", "target": Vector2i(4, 3)}), "thug")
	m2.tree.attrs.intel = 2
	var a1 := _dmg(Rules.preview(s2, {"type": "skill", "id": "hero", "skill": "flame", "target": Vector2i(4, 3)}), "thug")
	ok(a0 > 0 and a1 == a0 + 2, "智力每点魔法伤害 +1 (%d→%d)" % [a0, a1])
	var t0: float = float(Aim.params_for(db, m2, db.skills.flame).time)
	var c0: int = C.stat(db, m2, "control")
	m2.tree.attrs.control = 2
	ok(C.stat(db, m2, "control") == c0 + 2 and float(Aim.params_for(db, m2, db.skills.flame).time) > t0, "操控加进法术瞄准窗口")
	var sb: Dictionary = t.arena([["ally_blade", Vector2i(2, 3)], ["thug", Vector2i(5, 3)]])
	var b = Rules.unit(sb, "hero")
	var k0: float = float(Aim.params_for(db, b, db.skills.strike).time)
	var sk0: int = C.stat(db, b, "skill")
	b.tree.attrs.skill_attr = 3
	ok(C.stat(db, b, "skill") == sk0 + 3 and float(Aim.params_for(db, b, db.skills.strike).time) > k0, "技巧加进处决瞄准窗口")
	b.stats.speed = 0
	var mv0: int = C.stat(db, b, "move")
	b.tree.attrs.speed = 3
	ok(C.stat(db, b, "move") == mv0, "速度 3 点移动不变")
	b.tree.attrs.speed = 4
	ok(C.stat(db, b, "move") == mv0 + 1, "速度每 4 点移动 +1")
	var sp0: int = C.stat(db, m, "spirit")
	m.tree.attrs.spirit = 3
	ok(C.stat(db, m, "spirit") == sp0 + 3, "精神并进现有精神")
	m.equip = []
	m.focus = 3
	var hit0: Dictionary = s.duplicate(true)
	var u0 = Rules.unit(hit0, "hero")
	u0.equip = []
	u0.focus = 3
	u0.tree.attrs.spirit = 0
	C.hit(hit0, db, [], u0, 8)
	var lost0: int = 3 - int(u0.focus)
	var hit1: Dictionary = s.duplicate(true)
	var u1 = Rules.unit(hit1, "hero")
	u1.equip = []
	u1.focus = 3
	u1.tree.attrs.spirit = 3
	C.hit(hit1, db, [], u1, 8)
	var lost1: int = 3 - int(u1.focus)
	ok(lost0 > lost1, "精神 3 点少掉专注 (%d→%d)" % [lost0, lost1])

func t_players_use_tree() -> void:
	for tpl in PLAYERS:
		ok(not db.learnsets.has(tpl), "%s 不在旧学习池" % tpl)
		var run := Run.new_run(tpl, "normal", 3)
		run.pace_all = true
		var u: Dictionary = run.party[0]
		u.level = 4
		ok(Learn.pool(db, u, run).is_empty(), "%s 旧池为空" % tpl)
		var q: Array = Learn.queue_for(run, {u.id: 1})
		ok(q.size() == 1 and str(q[0].get("mode", "")) == "tree", "%s 升级走加点" % tpl)
	ok(not "bolt" in _flat("ally_blade") and not "heal" in _flat("ally_warden"), "疾刃树没有雷击,盾卫树没有治愈")

func t_tree_ui() -> void:
	var run := Run.new_run("ally_mage", "normal", 8)
	var m: Dictionary = run.party[0]
	m.tree.points = 2
	run.pending = {"learn": [{"id": m.id, "mode": "tree", "choices": [], "locked": []}], "after_learn": "map", "after_payload": {}}
	run.phase = "learn"
	var sc: Array = Sc.learn(run)
	ok(str(sc[0]) == "升级·加点", "标题是加点")
	ok(str(sc[1]).contains("智力") and str(sc[1]).contains("精神") and str(sc[1]).contains("操控") and str(sc[1]).contains("未分配 2"), "正文写三维和未分配点数")
	ok(not str(sc[1]).contains("skill_attr"), "界面不出现 skill_attr")
	var trees: Array = sc[2].filter(func(o): return str(o.get("kind", "")) == "tree")
	ok(trees.size() == 1 and trees[0].branches.size() == 2, "一棵树,两支")
	ok(str(trees[0].branches[0].name) == "爆发" and str(trees[0].branches[0].nodes[0].name) == "火球", "爆发支从火球起")
	ok(str(trees[0].branches[1].nodes[0].name) == "油焰泼洒", "控场支从油焰起")
	ok(int(trees[0].branches[0].nodes[0].depth) == 0 and int(trees[0].branches[0].nodes[1].depth) == 1 and int(trees[0].branches[0].nodes[2].depth) == 2, "节点按前置链缩进")
	ok("≥" not in str(trees[0].branches[0].nodes[0].name) and str(trees[0].branches[0].nodes[0].req).contains("智力"), "名字和门槛分开,名字不被门槛挤在一起")
	ok(bool(_card(sc[2], "F1").off) and str(_card(sc[2], "F1").action) == "未达标", "不够智力时火球是灰的")
	ok(bool(_card(sc[2], "F2").off) and bool(_card(sc[2], "G1").off), "烈焰和油焰一开始也灰")
	var line := Sc.member_line(m, run)
	ok(line.contains("智力0") and line.contains("待分2"), "队员行显示已分配和待分")
	var p = load("res://view/panel.gd").new()
	p._ready()
	p.chosen.connect(_spend_attr.bind(m))
	p.show_screen(sc[0], sc[1], sc[2], sc[3])
	var names: Array = p.box.find_children("node_name", "Label", true, false)
	ok(names.size() == 6, "六节都画出来")
	var font := ThemeDB.fallback_font
	for lab in names:
		var tw := font.get_string_size(str(lab.text), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		ok(not lab.clip_text and lab.custom_minimum_size.x + 0.5 >= tw, "节点名不裁切 %s" % lab.text)
		ok(tw + 64.0 + 44.0 + 24.0 <= 408.0, "节点名加按钮放得进竖屏 %s" % lab.text)
	ok(p.box.find_children("link", "ColorRect", true, false).size() >= 4, "子节点有连到上一节的线")
	var plus: Button = null
	for c in p.box.get_children():
		if not c is HBoxContainer:
			continue
		for b in c.get_children():
			if b is Button and str(b.text) == "+智力":
				plus = b
	ok(plus != null and not plus.disabled, "有可点的 +智力")
	if plus != null:
		plus.pressed.emit()
		ok(SkTree.attr(m, "intel") == 1 and int(m.tree.points) == 1, "点 +智力 加上 1 点")
		plus.pressed.emit()
		ok(SkTree.attr(m, "intel") == 2 and int(m.tree.points) == 0, "再点一次智力到 2")
	sc = Sc.learn(run)
	ok(not bool(_card(sc[2], "F1").off) and str(_card(sc[2], "F1").action) == "点亮", "达标后火球卡可点")
	ok(bool(_card(sc[2], "F2").off), "烈焰仍未达标")
	SkTree.light(db, m, "F1")
	m.tree.attrs.spirit = 6
	sc = Sc.learn(run)
	ok(str(_card(sc[2], "G1").action) == "点亮" and not bool(_card(sc[2], "G1").off), "点了爆发,油焰仍可点")
	p.free()

## 主动满额时树贴在属性行下,遗忘卡默认收起,业火不用翻过一堵卡。
func t_forget_fold() -> void:
	var run := Run.new_run("ally_mage", "normal", 9)
	var m: Dictionary = run.party[0]
	m.tree.attrs.intel = 4
	m.tree.attrs.control = 4
	m.tree.attrs.spirit = 2
	ok(SkTree.light(db, m, "F1") and SkTree.light(db, m, "F2") and SkTree.light(db, m, "G1"), "混点到满额")
	ok(m.skills.size() >= Learn.cap(db), "主动已满 %d/%d" % [m.skills.size(), Learn.cap(db)])
	ok(SkTree.why(db, m, "F3") == "未达标", "业火仍未达标")
	run.pending = {"learn": [{"id": m.id, "mode": "tree", "choices": [], "locked": []}], "after_learn": "map", "after_payload": {}}
	run.phase = "learn"
	var sc: Array = Sc.learn(run)
	var kinds: Array = []
	for o in sc[2]:
		kinds.append(str(o.get("kind", o.get("key", ""))))
	ok(kinds == ["attrrow", "tree", "forgetfold", "learn_skip"], "满额顺序是属性、树、折叠遗忘 %s" % str(kinds))
	ok(sc[2].filter(func(o): return str(o.get("kind", "")) == "card").is_empty(), "遗忘卡不直接铺在树前面")
	var fold: Dictionary = sc[2][2]
	ok(not bool(fold.open) and fold.items.size() == Learn.forgettable(db, m).size() and fold.items.size() > 0, "遗忘默认收起,条目还在")
	ok(fold.items.all(func(c): return str(c.get("kind", "")) == "card" and str(c.key).begins_with("forget:")), "折叠里仍是遗忘卡")
	ok(str(_card(sc[2], "F3").action) == "未达标" and bool(_card(sc[2], "F3").off), "业火状态留在树上")
	ok(str(sc[1]).contains("已满"), "正文说明已满")
	var fresh := Run.new_run("ally_mage", "normal", 9)
	fresh.pending = {"learn": [{"id": fresh.party[0].id, "mode": "tree", "choices": [], "locked": []}], "after_learn": "map", "after_payload": {}}
	ok(Sc.learn(fresh)[2].all(func(o): return str(o.get("kind", "")) != "forgetfold"), "未满不出现遗忘区")
	var p = load("res://view/panel.gd").new()
	p._ready()
	p.show_screen(sc[0], sc[1], sc[2], sc[3])
	ok(p.box.get_child_count() == 4, "面板四块")
	var names: Array = p.box.get_child(1).find_children("node_name", "Label", true, false)
	ok(names.any(func(l): return str(l.text) == "业火"), "业火画在树里,树在遗忘区前面")
	var fold_ui: Node = p.box.get_child(2)
	ok(str(fold_ui.name) == "forget_fold", "遗忘是树下面单独一块")
	var list: Control = fold_ui.get_node("forget_list")
	var toggle: Button = fold_ui.get_node("forget_toggle")
	ok(not list.visible and str(toggle.text).begins_with("展开遗忘"), "打开界面时列表收起")
	var attr_h := (p.box.get_child(0) as Control).get_combined_minimum_size().y
	var tree_h := (p.box.get_child(1) as Control).get_combined_minimum_size().y
	var fold_h := (fold_ui as Control).get_combined_minimum_size().y
	ok(fold_h < 80.0, "收起后遗忘区只有一条 %.0f" % fold_h)
	ok(attr_h + tree_h < p.scroll.size.y, "整棵树放得进视口 attr %.0f tree %.0f scroll %.0f" % [attr_h, tree_h, p.scroll.size.y])
	toggle.pressed.emit()
	ok(list.visible and str(toggle.text).begins_with("收起遗忘") and list.get_child_count() == fold.items.size(), "点开后列出全部遗忘卡")
	toggle.pressed.emit()
	ok(not list.visible, "再点收起")
	var named: Array = Sc.learn(run, "flame")
	ok(str(named[2][2].picked) == db.skills.flame.name, "折叠条记下将遗忘的技能")
	ok(named[2][2].items.any(func(c): return str(c.action) == "已选" and str(c.key) == "forget:flame"), "选中的卡标成已选")
	var warned: Array = Sc.learn(run, "", true)
	ok(bool(warned[2][2].open) and str(warned[1]).contains("请先选择要遗忘的技能"), "没选遗忘就点亮时展开并提示")
	var copy: Dictionary = m.duplicate(true)
	copy.tree.attrs.intel = 6
	ok(SkTree.why(db, copy, "F3") == "" and not SkTree.light(db, copy, "F3", ""), "满额不选遗忘点不亮")
	var fg := str(Learn.forgettable(db, copy)[0])
	ok(SkTree.light(db, copy, "F3", fg) and "inferno" in copy.skills and not fg in copy.skills, "选了遗忘才能点亮新技能")
	p.free()
