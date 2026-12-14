## dent-tell:四件节奏双刃遗物。急步钉移速开战失速、缓息符待机回专注不能弹反、抢先徽首回合移速开战破绽、拖泥锚邻敌失速离泥失速。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Mods = preload("res://core/mods.gd")
const Pace = preload("res://core/pace.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const RB = preload("res://core/run_battle.gd")
const Bias = preload("res://core/relic_bias.gd")
const D = preload("res://view/desc.gd")
const Body = preload("res://core/body.gd")

const NAMES := ["t_pool", "t_haste_spike", "t_rest_sigil", "t_first_badge", "t_mire_anchor"]
const IDS := ["haste_spike", "rest_sigil", "first_badge", "mire_anchor"]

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

func _mods(ids: Array) -> Dictionary:
	return {"player": Mods.merge(db, ids), "enemy": {}}

func _texts(r: Dictionary, id: String) -> Array:
	return r.ev.filter(func(e): return e.t == "text" and e.get("id", "") == id).map(func(e): return e.s)

func _said(ev: Array, id: String, s: String) -> bool:
	return ev.any(func(e): return e.t == "text" and e.get("id", "") == id and str(e.s) == s)

func _reset(u: Dictionary, pos: Vector2i) -> void:
	u.pos = pos
	u.acted = false
	u.moved = false
	u.spent_move = 0
	u.cd.clear()

func t_pool() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	var names := {}
	for id in db.relics.keys():
		if str(id).begins_with("_"):
			continue
		var nm := str(db.relics[id].name)
		ok(not names.has(nm), "遗物重名 " + nm)
		names[nm] = id
	for id in IDS:
		ok(db.relics.has(id), "有遗物 " + id)
		ok(str(db.relics[id].get("cost", "")) != "", id + " 有短代价")
	var early := Run.new_run("hero", "normal", 2)
	ok(IDS.all(func(id): return not Pace.relic_ok(early, id)), "四件不进第1层")
	early.floor = 2
	ok(IDS.all(func(id): return not Pace.relic_ok(early, id)), "四件不进第2层")
	early.floor = 3
	ok(IDS.all(func(id): return Pace.relic_ok(early, id)), "第3层可出这四件")
	var w: Dictionary = Bias.weights(early)
	var floor1 := Run.new_run("hero", "normal", 3)
	ok(IDS.all(func(id): return id in w and not id in Pace.cfg().simple_relics and not id in Pace.filter_relic_weights(floor1, w)), "复杂池有,朴素池和第1层权重没有")
	ok(IDS.all(func(id): return id in Rw.relic_pool(early) and id in Pace.filter_relic_weights(early, w)), "第3层权重和遗物池都有")
	for id in IDS:
		ok(str(D.hooks_text(id)).begins_with("代价 " + str(db.relics[id].cost)), "%s 先写短代价" % db.relics[id].name)
	ok(db.relics.haste_spike.name == "急步钉" and db.relics.rest_sigil.name == "缓息符", "钉和符")
	ok(db.relics.first_badge.name == "抢先徽" and db.relics.mire_anchor.name == "拖泥锚", "徽和锚")

func t_haste_spike() -> void:
	ok(int(db.relics.haste_spike.hooks.move_bonus) == 1 and bool(db.relics.haste_spike.hooks.start_lag), "急步钉:移速+1,开战失速")
	var bare := A([["hero", Vector2i(2, 4)], ["thug", Vector2i(5, 4)]])
	var base: int = C.stat(db, U(bare, "hero"), "move", bare)
	var spiked := A([["hero", Vector2i(2, 4)], ["thug", Vector2i(5, 4)]])
	spiked.team_mods = _mods(["haste_spike"])
	var hs = U(spiked, "hero")
	ok(C.stat(db, hs, "move", spiked) == base + 1, "急步钉:常驻移速+1")
	var run := Run.new_run("hero", "normal", 8)
	run.relics = ["haste_spike"]
	var battle: Dictionary = RB.build(run, {"id": 8, "type": "battle"})
	var hero = battle.units.filter(func(u): return u.id == "hero")[0]
	ok(int(hero.get("lag_round", -1)) == int(battle.round), "开战记失速回合")
	var with_lag: int = C.stat(db, hero, "move", battle)
	hero.erase("lag_round")
	var no_lag: int = C.stat(db, hero, "move", battle)
	ok(no_lag == with_lag + 1, "开战失速抵消急步的那一格")
	ok(no_lag >= base + 1, "去掉失速后至少比无遗物多1")
	ok(str(D.hooks_text("haste_spike")).contains("开战失速") and str(D.hooks_text("haste_spike")).contains("移动"), "急步钉代价与利可读")

func t_rest_sigil() -> void:
	ok(int(db.relics.rest_sigil.hooks.wait_focus) == 1 and bool(db.relics.rest_sigil.hooks.wait_mute), "缓息符:待机回专注,不能弹反")
	var s := A([["hero", Vector2i(3, 4)], ["thug", Vector2i(3, 3)]])
	s.team_mods = _mods(["rest_sigil"])
	var h = U(s, "hero")
	h.focus = 1
	h.facing = Vector2i(0, -1)
	h.skills = ["strike", "guard_stance"]
	var before: int = int(h.focus)
	var waited: Dictionary = Rules.apply(s, {"type": "wait", "id": "hero"})
	ok(waited.ok and h.acted and int(h.focus) == before + 1 and _said(waited.ev, "hero", "缓息+1"), "待机回+1专注")
	ok(bool(h.get("wait_mute", false)) and _said(waited.ev, "hero", "不能反击"), "待机标记不能反击")
	var armed: Dictionary = Rules.apply(s, {"type": "skill", "id": "hero", "skill": "guard_stance", "target": h.pos})
	ok(not armed.ok, "已待机不能再格挡")
	# 新场:先格挡再待机,弹反被静音
	var g := A([["hero", Vector2i(3, 4)], ["thug", Vector2i(3, 3)]])
	g.team_mods = _mods(["rest_sigil"])
	var gh = U(g, "hero")
	gh.facing = Vector2i(0, -1)
	gh.skills = ["strike", "guard_stance"]
	ok(Rules.apply(g, {"type": "skill", "id": "hero", "skill": "guard_stance", "target": gh.pos}).ok and C.has(g, gh, "guard_stance"), "先架起格挡")
	gh.acted = false
	ok(Rules.apply(g, {"type": "wait", "id": "hero"}).ok and bool(gh.get("wait_mute", false)), "格挡后再待机")
	var th = U(g, "thug")
	th.acted = false
	th.cd.clear()
	g.actor = "thug"
	var hit: Dictionary = Rules.apply(g, {"type": "skill", "id": "thug", "skill": "strike", "target": gh.pos})
	ok(hit.ok and _said(hit.ev, "hero", "格挡!") and not _said(hit.ev, "thug", "弹反!"), "待机后格挡仍在,但不弹反")
	var plain := A([["hero", Vector2i(3, 4)], ["thug", Vector2i(3, 3)]])
	var ph = U(plain, "hero")
	ph.facing = Vector2i(0, -1)
	ph.skills = ["strike", "guard_stance"]
	ok(Rules.apply(plain, {"type": "skill", "id": "hero", "skill": "guard_stance", "target": ph.pos}).ok, "无符也能格挡")
	var pt = U(plain, "thug")
	pt.acted = false
	pt.cd.clear()
	plain.actor = "thug"
	var raw: Dictionary = Rules.apply(plain, {"type": "skill", "id": "thug", "skill": "strike", "target": ph.pos})
	ok(raw.ok and _said(raw.ev, "thug", "弹反!"), "无符:正面近战仍弹反")
	ok(str(D.hooks_text("rest_sigil")).contains("待机不能反击") and str(D.hooks_text("rest_sigil")).contains("专注"), "缓息符代价与利可读")

func t_first_badge() -> void:
	ok(bool(db.relics.first_badge.hooks.self_expose) and int(db.relics.first_badge.hooks.first_move) == 1, "抢先徽:开战破绽,首回合移+1")
	var run := Run.new_run("hero", "normal", 8)
	run.relics = ["first_badge"]
	var battle: Dictionary = RB.build(run, {"id": 8, "type": "battle"})
	var hero = battle.units.filter(func(u): return u.id == "hero")[0]
	ok(C.has(battle, hero, "exposed"), "开战破绽")
	ok(battle.units.filter(func(u): return u.team == "enemy").all(func(u): return not C.has(battle, u, "exposed")), "敌人开战不破绽")
	var bare := A([["hero", Vector2i(2, 4)], ["thug", Vector2i(5, 4)]])
	var base: int = C.stat(db, U(bare, "hero"), "move", bare)
	var tagged := A([["hero", Vector2i(2, 4)], ["thug", Vector2i(5, 4)]])
	tagged.team_mods = _mods(["first_badge"])
	tagged.round = 1
	ok(C.stat(db, U(tagged, "hero"), "move", tagged) == base + 1, "首回合移速再+1")
	tagged.round = 2
	ok(C.stat(db, U(tagged, "hero"), "move", tagged) == base, "第二回合不再加")
	ok(str(D.hooks_text("first_badge")).contains("开战就破绽") and str(D.hooks_text("first_badge")).contains("首回合"), "抢先徽代价与利可读")

func t_mire_anchor() -> void:
	ok(bool(db.relics.mire_anchor.hooks.mud_stall) and bool(db.relics.mire_anchor.hooks.adj_lag), "拖泥锚:离泥失速,邻敌失速")
	var s := A([["hero", Vector2i(2, 4)], ["thug", Vector2i(4, 4)]])
	s.team_mods = _mods(["mire_anchor"])
	var th = U(s, "thug")
	var base: int = C.stat(db, th, "move", s)
	var stepped: Dictionary = Rules.apply(s, {"type": "move", "id": "thug", "path": [Vector2i(3, 4)]})
	ok(stepped.ok and th.pos == Vector2i(3, 4) and Board.dist(U(s, "hero").pos, th.pos) == 1, "敌人走到邻格")
	ok(int(th.get("lag_round", -1)) == int(s.round) + 1 and _said(stepped.ev, "thug", "拖泥失速!"), "邻接结束移动则失速")
	ok(C.stat(db, th, "move", s) == base, "当回合还不失速")
	Rules.end_round(s)
	ok(C.stat(db, th, "move", s) == base - 1, "下一回合敌人移动-1")
	var far := A([["hero", Vector2i(0, 0)], ["thug", Vector2i(4, 4)]])
	far.team_mods = _mods(["mire_anchor"])
	var ft = U(far, "thug")
	var fb: int = C.stat(db, ft, "move", far)
	var away: Dictionary = Rules.apply(far, {"type": "move", "id": "thug", "path": [Vector2i(5, 4)]})
	ok(away.ok and not ft.has("lag_round") and not _said(away.ev, "thug", "拖泥失速!"), "不邻接不拖泥")
	ok(C.stat(db, ft, "move", far) == fb, "远距离移动不减速")
	var leave := A([["hero", Vector2i(0, 0)], ["thug", Vector2i(0, 5)]])
	leave.team_mods = _mods(["mire_anchor"])
	Board.tile(leave, Vector2i(1, 0)).type = "mud"
	var hh = U(leave, "hero")
	var hb: int = C.stat(db, hh, "move", leave)
	var left: Dictionary = Rules.apply(leave, {"type": "move", "id": "hero", "path": [Vector2i(1, 0), Vector2i(2, 0)]})
	ok(left.ok and int(hh.get("lag_round", -1)) == int(leave.round) + 1 and _said(left.ev, "hero", "离泥失速!"), "持有者离泥失速")
	ok(C.has(leave, hh, "wet") and not C.has(leave, hh, "shocked"), "踩泥只湿不标电")
	Rules.end_round(leave)
	ok(C.stat(db, hh, "move", leave) == hb - 1, "离泥下一回合移动-1")
	ok(str(D.hooks_text("mire_anchor")).contains("离泥失速") and str(D.hooks_text("mire_anchor")).contains("相邻"), "拖泥锚代价与利可读")
