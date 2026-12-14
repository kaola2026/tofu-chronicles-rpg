## relic-dual-wound:四件部位受伤/破绽双刃遗物。断臂拆甲、跛足换射程、折腕互失能、血渗换破绽时长。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Binds = preload("res://core/binds.gd")
const Db = preload("res://core/db.gd")
const Mods = preload("res://core/mods.gd")
const Pace = preload("res://core/pace.gd")
const Ranges = preload("res://core/ranges.gd")
const Run = preload("res://core/run.gd")
const RB = preload("res://core/run_battle.gd")
const D = preload("res://view/desc.gd")

const NAMES := ["t_stub_arm", "t_lame_hunt", "t_snap_wrist", "t_blood_seep"]
const IDS := ["stub_arm", "lame_hunt", "snap_wrist", "blood_seep"]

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

func _open(s: Dictionary) -> void:
	C.open_relics(s, db)

func t_stub_arm() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	var early := Run.new_run("hero", "normal", 5)
	early.floor = 2
	ok(IDS.all(func(id): return not Pace.relic_ok(early, id)), "四件不进第2层")
	early.floor = 3
	ok(IDS.all(func(id): return Pace.relic_ok(early, id)), "第3层可出断臂契/跛足猎/折腕/血渗符")
	ok(not IDS.any(func(id): return id in Pace.cfg().simple_relics), "不在简单池名单里")
	ok(D.hooks_text("stub_arm").contains("手臂本场残疾") and D.hooks_text("lame_hunt").contains("腿") and D.hooks_text("snap_wrist").contains("失能") and D.hooks_text("blood_seep").contains("开战就破绽"), "四件代价能读出来")
	var plain := A([["hero", Vector2i(1, 3)], ["thug", Vector2i(2, 3)]])
	U(plain, "thug").equip = ["leather"]
	U(plain, "thug").broken = {}
	ok(Rules.apply(plain, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(2, 3)}).ok, "没契也能打")
	ok(not U(plain, "thug").broken.has("leather") and not U(plain, "hero").disabled.has("arm"), "没契:皮甲还在,自己的手不残")
	var held := A([["hero", Vector2i(1, 3)], ["thug", Vector2i(2, 3)]])
	held.team_mods = _mods(["stub_arm"])
	U(held, "thug").equip = ["leather"]
	U(held, "thug").broken = {}
	var pow0: int = C.stat(db, U(held, "hero"), "power")
	var sk0: int = C.stat(db, U(held, "hero"), "skill")
	_open(held)
	ok(U(held, "hero").disabled.has("arm") and not Binds.bound(held, db, U(held, "hero"), "arm"), "断臂契:手残疾,但没有被失能锁死")
	ok(C.stat(db, U(held, "hero"), "power") == pow0 - 1 and C.stat(db, U(held, "hero"), "skill") == sk0 - 1, "残疾按部位表掉威力和技巧")
	ok(not U(held, "thug").disabled.has("arm"), "敌人不跟着残")
	var hit: Dictionary = Rules.apply(held, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(2, 3)})
	ok(hit.ok and U(held, "thug").broken.has("leather"), "手残疾时近战拆掉外层甲")
	ok(hit.ev.any(func(e): return e.t == "text" and str(e.s) == "断臂破甲!"), "断臂破甲飘字")
	var whole := A([["hero", Vector2i(1, 3)], ["thug", Vector2i(2, 3)]])
	whole.team_mods = _mods(["stub_arm"])
	U(whole, "thug").equip = ["leather"]
	U(whole, "thug").broken = {}
	ok(Rules.apply(whole, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(2, 3)}).ok and not U(whole, "thug").broken.has("leather"), "手还完好:近战不拆甲")
	var shot := A([["hero", Vector2i(1, 3)], ["thug", Vector2i(2, 3)]])
	shot.team_mods = _mods(["stub_arm"])
	U(shot, "hero").skills.append("shoot")
	U(shot, "thug").equip = ["leather"]
	U(shot, "thug").broken = {}
	_open(shot)
	ok(Rules.apply(shot, {"type": "skill", "id": "hero", "skill": "shoot", "target": Vector2i(2, 3)}).ok and not U(shot, "thug").broken.has("leather"), "远程不吃断臂破甲")
	var run := Run.new_run("hero", "normal", 6)
	run.party[0].disabled = {"leg": true}
	run.relics = ["stub_arm"]
	var battle: Dictionary = RB.build(run, {"id": 3, "type": "battle"})
	var hero = battle.units.filter(func(u): return u.id == "hero")[0]
	ok(hero.disabled.has("arm") and hero.disabled.has("leg"), "开战叠上手臂残疾,原来的腿残还在")
	ok(battle.units.filter(func(u): return u.team == "enemy").all(func(u): return not u.disabled.has("arm")), "敌方手臂不残")
	hero.wounds = {"arm": int(db.config.wound.threshold)}
	battle.over = "win"
	RB.finish(run, battle)
	ok(run.party[0].disabled.has("arm") and run.party[0].disabled.has("leg"), "伤够阈值的手残留下,原有腿残也留下")
	var fade := Run.new_run("hero", "normal", 7)
	fade.relics = ["stub_arm"]
	var b2: Dictionary = RB.build(fade, {"id": 4, "type": "battle"})
	b2.over = "win"
	RB.finish(fade, b2)
	ok(not fade.party[0].disabled.has("arm"), "没打出重伤的话,战后手臂残疾消退")

func t_lame_hunt() -> void:
	ok(int(db.relics.lame_hunt.hooks.hunt_range) == 1 and db.relics.lame_hunt.hooks.self_bind[0] == "leg", "跛足猎:射程+1,腿失能")
	var far := Vector2i(6, 3)
	var near := Vector2i(5, 3)
	var plain := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(6, 3)]])
	U(plain, "hero").skills.append("shoot")
	ok(not Rules.apply(plain, {"type": "skill", "id": "hero", "skill": "shoot", "target": far}).ok, "没猎:5格射击够不着6格")
	var mid := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(5, 3)]])
	U(mid, "hero").skills.append("shoot")
	ok(Rules.apply(mid, {"type": "skill", "id": "hero", "skill": "shoot", "target": near}).ok, "没猎:5格刚好够")
	var healed := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(6, 3)]])
	healed.team_mods = _mods(["lame_hunt"])
	U(healed, "hero").skills.append("shoot")
	ok(not Rules.apply(healed, {"type": "skill", "id": "hero", "skill": "shoot", "target": far}).ok, "腿还好:有遗物也不加射程")
	var hunt := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(6, 3)]])
	hunt.team_mods = _mods(["lame_hunt"])
	var h = U(hunt, "hero")
	h.skills.append("shoot")
	h.bonus.evade = 2
	var mv: int = C.stat(db, h, "move", hunt)
	_open(hunt)
	ok(h.disabled.has("leg") and Binds.bound(hunt, db, h, "leg"), "跛足猎:腿残疾并且失能")
	ok(C.stat(db, h, "move", hunt) == mv - 2 and Binds.evade(hunt, db, h) == 0, "移动按残疾和失能各-1,闪避归零")
	ok(Ranges.skill_range(hunt, h, db.skills.shoot) == int(db.skills.shoot.range) + 1, "腿伤着时射程+1")
	ok(Rules.apply(hunt, {"type": "skill", "id": "hero", "skill": "shoot", "target": far}).ok, "6格射得到")
	var dash := A([["hero", Vector2i(1, 3)], ["thug", Vector2i(3, 3)]])
	ok(Rules.apply(dash, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(3, 3)}).ok, "腿好时可以助跑打到两格外")
	var limp := A([["hero", Vector2i(1, 3)], ["thug", Vector2i(3, 3)]])
	limp.team_mods = _mods(["lame_hunt"])
	_open(limp)
	ok(not Rules.apply(limp, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(3, 3)}).ok, "腿失能不能助跑")
	var step := A([["hero", Vector2i(2, 3)], ["thug", Vector2i(3, 3)]])
	step.team_mods = _mods(["lame_hunt"])
	_open(step)
	ok(Rules.apply(step, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(3, 3)}).ok, "贴身近战还在")

func t_snap_wrist() -> void:
	ok(str(db.relics.snap_wrist.hooks.trade_bind) == "arm", "折腕换的是手臂失能")
	var plain := A([["hero", Vector2i(1, 3)], ["thug", Vector2i(2, 3)]])
	ok(Rules.apply(plain, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(2, 3)}).ok, "没腕也能打躯干")
	ok(not Binds.bound(plain, db, U(plain, "thug"), "arm") and not Binds.bound(plain, db, U(plain, "hero"), "arm"), "打躯干不会让双方手臂失能")
	var snap := A([["hero", Vector2i(1, 3)], ["thug", Vector2i(2, 3)]])
	snap.team_mods = _mods(["snap_wrist"])
	var hit: Dictionary = Rules.apply(snap, {"type": "skill", "id": "hero", "skill": "strike", "target": Vector2i(2, 3)})
	ok(hit.ok and hit.ev.any(func(e): return e.t == "text" and str(e.s) == "折腕!"), "折腕飘字")
	ok(Binds.bound(snap, db, U(snap, "thug"), "arm") and Binds.bound(snap, db, U(snap, "hero"), "arm"), "双方手臂失能")
	U(snap, "hero").acted = false
	ok(not Rules.apply(snap, {"type": "skill", "id": "hero", "skill": "strike", "target": U(snap, "thug").pos}).ok, "自己的手失能后近战用不出")
	ok(Binds.blocked_by(snap, db, U(snap, "hero"), db.skills.strike) == "arm", "挡住的是手臂,不是新标签")
	var shot := A([["hero", Vector2i(1, 3)], ["thug", Vector2i(3, 3)]])
	shot.team_mods = _mods(["snap_wrist"])
	U(shot, "hero").skills.append("shoot")
	ok(Rules.apply(shot, {"type": "skill", "id": "hero", "skill": "shoot", "target": Vector2i(3, 3)}).ok, "远程打得出")
	ok(not Binds.bound(shot, db, U(shot, "hero"), "arm") and not Binds.bound(shot, db, U(shot, "thug"), "arm"), "远程不折腕")

func t_blood_seep() -> void:
	ok(bool(db.relics.blood_seep.hooks.self_expose) and int(db.relics.blood_seep.hooks.expose_rounds) == 1 and not db.relics.blood_seep.has("foe_hooks"), "血渗符:自己破绽,只延长自己造成的")
	var run := Run.new_run("hero", "normal", 8)
	run.relics = ["blood_seep"]
	var battle: Dictionary = RB.build(run, {"id": 8, "type": "battle"})
	var hero = battle.units.filter(func(u): return u.id == "hero")[0]
	ok(C.has(battle, hero, "exposed") and int(hero.st.exposed) == battle.round + int(db.config.status_rounds.exposed), "开战破绽是普通时长,不把自己的加时也算上")
	ok(battle.units.filter(func(u): return u.team == "enemy").all(func(u): return not C.has(battle, u, "exposed")), "敌人开战不破绽")
	var seep := A([["hero", Vector2i(0, 3)], ["thug", Vector2i(2, 3)], ["mage", Vector2i(4, 3)]])
	seep.team_mods = _mods(["blood_seep"])
	seep.actor = "hero"
	C.expose(seep, db, [], U(seep, "thug"))
	ok(int(U(seep, "thug").st.exposed) == seep.round + int(db.config.status_rounds.exposed) + 1, "我方造成的破绽多1回合")
	seep.actor = "mage"
	C.expose(seep, db, [], U(seep, "hero"))
	var mine: int = int(U(seep, "thug").st.exposed)
	var theirs: int = int(U(seep, "hero").st.exposed)
	ok(theirs == seep.round + int(db.config.status_rounds.exposed) and theirs < mine, "敌方造成的破绽不加时")
	seep.round = theirs + 1
	ok(C.has(seep, U(seep, "thug"), "exposed") and not C.has(seep, U(seep, "hero"), "exposed"), "多出来的那一回合只有我方打出的破绽还在")
