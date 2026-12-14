## 19-e:精英/Boss 甲破只喊一次;甲破后不再造势;树精/苔背弃甲。普通战不刷字。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const AI = preload("res://core/ai.gd")
const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const RB = preload("res://core/run_battle.gd")

const NAMES := ["t_break_once", "t_setup_after_break", "t_shed_hit", "t_shed_pressure", "t_no_spam", "t_floor2_stamp", "t_floor1_tattered", "t_flee_quiet"]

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

func n_text(ev: Array, who: String, s: String) -> int:
	var n := 0
	for e in ev:
		if str(e.get("t", "")) == "text" and str(e.get("id", "")) == who and str(e.get("s", "")) == s:
			n += 1
	return n

func has_big(ev: Array, who: String, s: String) -> bool:
	for e in ev:
		if str(e.get("t", "")) == "text" and str(e.get("id", "")) == who and str(e.get("s", "")) == s and bool(e.get("big", false)):
			return true
	return false

func skill_of(acts: Array) -> String:
	for a in acts:
		if str(a.get("type", "")) == "skill":
			return str(a.get("skill", ""))
	return ""

func say_of(acts: Array) -> String:
	for a in acts:
		var s := str(a.get("say", ""))
		if s != "":
			return s
	return ""

func fuel_near(s: Dictionary, u: Dictionary) -> bool:
	for d in Board.DIRS:
		var c: Vector2i = u.pos + d
		if Board.inside(s, c) and Board.tile(s, c).type in ["wood", "grass"]:
			return true
	return false

func t_break_once() -> void:
	var s: Dictionary = t.arena([["hero", Vector2i(2, 3)], ["giant", Vector2i(3, 3)]])
	s.node = "elite"
	var h = Rules.unit(s, "hero")
	var g = Rules.unit(s, "giant")
	h.skills.append("armor_break")
	var r: Dictionary = Rules.apply(s, {"type": "skill", "id": "hero", "skill": "armor_break", "target": g.pos, "part": "torso"})
	ok(n_text(r.ev, "giant", "甲破!") == 1, "破甲喊一次甲破")
	ok(has_big(r.ev, "giant", "甲破!"), "甲破是大字")
	ok(C.armor(db, g, "torso") == 0, "躯干甲被拆掉")
	ok(C.has(s, g, "exposed") and "torso" in C.aim_parts(s, db, g), "甲破给现有破绽窗口,能瞄躯干")
	h.acted = false
	h.cd.erase("armor_break")
	var r2: Dictionary = Rules.apply(s, {"type": "skill", "id": "hero", "skill": "armor_break", "target": g.pos, "part": "torso"})
	ok(n_text(r2.ev, "giant", "甲破!") == 0, "再打已经没甲不再喊")
	var ev: Array = Rules.end_round(s)
	ok(n_text(ev, "giant", "甲破!") == 0, "回合结束不重复甲破")
	# 撬落
	var s3: Dictionary = t.arena([["hero", Vector2i(2, 3)], ["giant", Vector2i(3, 3)]])
	s3.node = "boss"
	var g3 = Rules.unit(s3, "giant")
	g3.dented = {"plate": true}
	Rules.unit(s3, "hero").skills.append("pry_armor")
	var rp: Dictionary = Rules.apply(s3, {"type": "skill", "id": "hero", "skill": "pry_armor", "target": g3.pos})
	ok(g3.broken.has("plate") and n_text(rp.ev, "giant", "甲破!") == 1, "撬落躯干甲也喊一次")
	# 烧毁(不走弃甲)
	var sb: Dictionary = t.arena([["hero", Vector2i(0, 0)], ["tree", Vector2i(3, 3)]])
	sb.node = "elite"
	var tr = Rules.unit(sb, "tree")
	var bev := []
	C.burn_gear(sb, db, bev, tr)
	ok(tr.broken.has("bark") and n_text(bev, "tree", "甲破!") == 1 and n_text(bev, "tree", "弃甲") == 0, "烧毁喊甲破,不喊弃甲")
	var bev2 := []
	C.burn_gear(sb, db, bev2, tr)
	ok(n_text(bev2, "tree", "甲破!") == 0, "树皮已经没了,烧毁不再喊")
	# 开局就没甲:连过几回合也不喊
	var so: Dictionary = t.arena([["hero", Vector2i(1, 1)], ["salamander", Vector2i(3, 1)]])
	so.node = "elite"
	var sal = Rules.unit(so, "salamander")
	sal.broken = {"leather": true}
	var quiet := 0
	for _i in 3:
		quiet += n_text(Rules.end_round(so), "salamander", "甲破!")
	ok(C.armor(db, sal, "torso") == 0 and quiet == 0, "开局破皮不过回合刷甲破")

func t_setup_after_break() -> void:
	var s: Dictionary = t.arena([["hero", Vector2i(3, 2)], ["salamander", Vector2i(2, 2)]])
	s.node = "elite"
	Board.tile(s, Vector2i(3, 2)).type = "grass"
	var acts: Array = AI.plan(s, "salamander")
	ok(skill_of(acts) in ["flame", "fireball"] and say_of(acts) == "先点燃", "甲在贴着干草优先点燃 %s" % [acts])
	var r: Dictionary = Rules.apply(s, acts.filter(func(a): return a.type == "skill")[0])
	ok(n_text(r.ev, "salamander", "先点燃") == 1 and has_big(r.ev, "salamander", "先点燃"), "出手飘先点燃")
	var sal = Rules.unit(s, "salamander")
	C.break_gear(db, [], sal, "leather", {}, s)
	sal.acted = false
	Board.tile(s, Vector2i(3, 2)).type = "grass"
	Board.tile(s, Vector2i(3, 2)).st.clear()
	var acts2: Array = AI.plan(s, "salamander")
	ok(skill_of(acts2) == "strike" and say_of(acts2) == "", "甲破后贴身改重击 %s" % [acts2])
	var r2: Dictionary = Rules.apply(s, acts2.filter(func(a): return a.type == "skill")[0])
	ok(n_text(r2.ev, "salamander", "先点燃") == 0 and n_text(r2.ev, "salamander", "先泼湿") == 0 and n_text(r2.ev, "salamander", "推进火") == 0, "甲破后不再造势")
	# 苔背:甲在先泼湿,甲破改重击
	var sw: Dictionary = t.arena([["hero", Vector2i(4, 4)], ["mossback", Vector2i(3, 4)]])
	sw.node = "elite"
	var mw: Array = AI.plan(sw, "mossback")
	ok(skill_of(mw) in ["splash", "mudwave"] and say_of(mw) == "先泼湿", "树皮还在先泼湿 %s" % [mw])
	C.break_gear(db, [], Rules.unit(sw, "mossback"), "bark", {}, sw)
	Rules.unit(sw, "mossback").acted = false
	var mw2: Array = AI.plan(sw, "mossback")
	ok(skill_of(mw2) == "strike" and say_of(mw2) == "", "树皮破了改重击 %s" % [mw2])
	# 击退下一格是火:甲在喊推进火,甲破后不喊
	var sp: Dictionary = t.arena([["hero", Vector2i(3, 2)], ["giant", Vector2i(2, 2)]])
	sp.node = "elite"
	Board.tile(sp, Vector2i(4, 2)).st.fire = 5
	var gp: Array = AI.plan(sp, "giant")
	ok(skill_of(gp) == "strike" and say_of(gp) == "推进火", "甲在会为落火加分 %s" % [gp])
	C.break_gear(db, [], Rules.unit(sp, "giant"), "plate", {}, sp)
	Rules.unit(sp, "giant").acted = false
	var gp2: Array = AI.plan(sp, "giant")
	ok(say_of(gp2) == "" and skill_of(gp2) == "strike", "甲破后重击不再喊推进火 %s" % [gp2])

func t_shed_hit() -> void:
	var s: Dictionary = t.arena([["hero", Vector2i(3, 1)], ["tree", Vector2i(3, 3)]])
	s.node = "elite"
	var tr = Rules.unit(s, "tree")
	ok(not fuel_near(s, tr), "开局邻格没有木草")
	var r: Dictionary = Rules.apply(s, {"type": "skill", "id": "hero", "skill": "flame", "target": tr.pos})
	ok(tr.broken.has("bark") and C.armor(db, tr, "torso") == 0, "火打躯干:树精失去树皮")
	ok(fuel_near(s, tr), "邻格落下木或草")
	ok(n_text(r.ev, "tree", "弃甲") == 1 and has_big(r.ev, "tree", "弃甲"), "飘弃甲")
	ok(n_text(r.ev, "tree", "甲破!") == 1 and C.has(s, tr, "exposed"), "弃甲后甲破并破绽")
	Rules.unit(s, "hero").acted = false
	var r2: Dictionary = Rules.apply(s, {"type": "skill", "id": "hero", "skill": "flame", "target": tr.pos})
	ok(n_text(r2.ev, "tree", "弃甲") == 0 and n_text(r2.ev, "tree", "甲破!") == 0, "同一场不再弃甲、不再甲破")

func t_shed_pressure() -> void:
	var s: Dictionary = t.arena([["hero", Vector2i(5, 3)], ["tree", Vector2i(3, 3)]])
	s.node = "elite"
	Board.tile(s, Vector2i(4, 3)).st.fire = 5
	var tr = Rules.unit(s, "tree")
	var acts: Array = AI.plan(s, "tree")
	ok(acts.size() == 1 and str(acts[0].get("type", "")) == "shed", "邻格着火选择弃甲 %s" % [acts])
	var r: Dictionary = Rules.apply(s, acts[0])
	ok(tr.broken.has("bark") and fuel_near(s, tr), "弃甲失树皮并留下木/草")
	ok(n_text(r.ev, "tree", "弃甲") == 1 and n_text(r.ev, "tree", "甲破!") == 1, "压力弃甲也进甲破")
	tr.acted = false
	Rules.unit(s, "hero").pos = Vector2i(3, 4)
	var acts2: Array = AI.plan(s, "tree")
	ok(skill_of(acts2) == "lash" and say_of(acts2) == "", "弃甲后贴身用藤鞭 %s" % [acts2])
	# 自己着火
	var sb: Dictionary = t.arena([["hero", Vector2i(6, 2)], ["mossback", Vector2i(2, 2)]])
	sb.node = "boss"
	C.set_status(sb, db, [], Rules.unit(sb, "mossback"), "burning")
	var mb: Array = AI.plan(sb, "mossback")
	ok(mb.size() == 1 and str(mb[0].get("type", "")) == "shed", "着火的苔背弃甲 %s" % [mb])
	var rb: Dictionary = Rules.apply(sb, mb[0])
	ok(Rules.unit(sb, "mossback").broken.has("bark") and n_text(rb.ev, "mossback", "弃甲") == 1, "苔背失树皮并飘弃甲")

func t_no_spam() -> void:
	var s: Dictionary = t.arena([["hero", Vector2i(3, 1)], ["tree", Vector2i(3, 3)]])
	s.node = "battle"
	var r: Dictionary = Rules.apply(s, {"type": "skill", "id": "hero", "skill": "flame", "target": Vector2i(3, 3)})
	var tr = Rules.unit(s, "tree")
	ok(not tr.broken.has("bark") and n_text(r.ev, "tree", "弃甲") == 0 and n_text(r.ev, "tree", "甲破!") == 0, "普通战火打树精不弃甲不喊甲破")
	var ss: Dictionary = t.arena([["hero", Vector2i(3, 2)], ["salamander", Vector2i(2, 2)]])
	ss.node = "battle"
	Board.tile(ss, Vector2i(3, 2)).type = "grass"
	var acts: Array = AI.plan(ss, "salamander")
	ok(say_of(acts) == "", "普通战不喊先点燃 %s" % [acts])
	var ev := []
	C.break_gear(db, ev, Rules.unit(ss, "salamander"), "leather", {}, ss)
	ok(n_text(ev, "salamander", "甲破!") == 0, "普通战破甲不喊甲破")
	var se: Dictionary = t.arena([["hero", Vector2i(2, 3)], ["thug", Vector2i(3, 3)]])
	se.node = "elite"
	var ev2 := []
	C.break_gear(db, ev2, Rules.unit(se, "thug"), "leather", {}, se)
	ok(n_text(ev2, "thug", "甲破!") == 0 and n_text(ev2, "thug", "弃甲") == 0, "精英战里的杂兵静默破甲")

func t_floor2_stamp() -> void:
	var run: Dictionary = Run.new_run("hero", "normal", 2)
	Run.next_floor(run, "wetland")
	ok(run.floor == 2 and run.theme == "wetland", "第2层湿地")
	var found := false
	for id in 40:
		var n := {"id": id, "type": "elite", "row": 2}
		var s: Dictionary = RB.build(run, n)
		var trees: Array = s.units.filter(func(u): return u.team == "enemy" and u.race == "treant")
		if trees.is_empty():
			continue
		found = true
		var near := false
		for u in trees:
			if fuel_near(s, u):
				near = true
		ok(near, "树精精英邻格有干木或干草")
		break
	ok(found, "第2层精英能抽到树精")

func t_floor1_tattered() -> void:
	var run: Dictionary = Run.new_run("hero", "normal", 7)
	var s: Dictionary = RB.build(run, {"id": 1, "type": "battle", "row": 0})
	var foes: Array = s.units.filter(func(u): return u.team == "enemy")
	ok(not foes.is_empty() and foes.all(func(u): return u.broken.has("leather")), "一层普通战仍是破皮")
	ok(run.floor == 1, "没有改到第2层")

func t_flee_quiet() -> void:
	var s: Dictionary = t.arena([["hero", Vector2i(2, 7)], ["salamander", Vector2i(2, 2)]])
	s.node = "elite"
	var sal = Rules.unit(s, "salamander")
	C.break_gear(db, [], sal, "leather", {}, s)
	Board.tile(s, Vector2i(2, 3)).st.fire = 9
	var acts: Array = AI.plan(s, "salamander")
	ok(acts.any(func(a): return a.get("type", "") == "move" and a.get("to", Vector2i(-1, -1)) == Vector2i(2, 3)), "甲破后火愈仍可走到火上 %s" % [acts])
	ok(say_of(acts) == "", "逃走不带造势字")
	var ev: Array = []
	for a in acts:
		ev += Rules.apply(s, a).ev
	ok(n_text(ev, "salamander", "站火") == 0 and n_text(ev, "salamander", "先点燃") == 0 and n_text(ev, "salamander", "推进火") == 0, "火愈逃走不喊造势")
	var sw: Dictionary = t.arena([["hero", Vector2i(2, 7)], ["mossback", Vector2i(2, 2)]])
	sw.node = "elite"
	var mb = Rules.unit(sw, "mossback")
	C.break_gear(db, [], mb, "bark", {}, sw)
	Board.tile(sw, Vector2i(2, 3)).type = "puddle"
	var aw: Array = AI.plan(sw, "mossback")
	ok(aw.any(func(a): return a.get("type", "") == "move" and a.get("to", Vector2i(-1, -1)) == Vector2i(2, 3)), "甲破后两栖仍可踩水 %s" % [aw])
	var evw: Array = []
	for a in aw:
		evw += Rules.apply(sw, a).ev
	ok(n_text(evw, "mossback", "踩水") == 0 and n_text(evw, "mossback", "先泼湿") == 0, "踩水逃走不喊造势")
