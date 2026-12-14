## 第六批(ITERATION-5):装备碎裂/被撬→部位裸露、物理技(盾撞/掷武器/撬甲/踩踏/扫腿分配)、六个元素双刃遗物。由 run_tests.gd 调用。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const AI = preload("res://core/ai.gd")
const Binds = preload("res://core/binds.gd")
const Mods = preload("res://core/mods.gd")
const Track = preload("res://core/track.gd")
const Run = preload("res://core/run.gd")
const RB = preload("res://core/run_battle.gd")
const Rw = preload("res://core/rewards.gd")
const Intel = preload("res://core/intel.gd")

const NAMES := ["t_bare_head", "t_bare_torso_execute", "t_bare_ai", "t_dent_and_pry", "t_pry_shield", "t_stomp",
	"t_shield_bash", "t_weapon_throw", "t_relic_ember", "t_relic_steam", "t_relic_abyss", "t_relic_frost",
	"t_relic_wind", "t_relic_earth", "t_learnsets", "t_dented_persist"]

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
	var u = U(s, id)
	u.acted = false
	if not skill in u.skills:
		u.skills.append(skill)
	return t.skill(s, id, skill, c, part)

func texts(r: Dictionary, id: String) -> Array:
	return r.ev.filter(func(e): return e.t == "text" and e.get("id", "") == id).map(func(e): return e.s)

func dmg_ev(r: Dictionary, id: String) -> Dictionary:
	for e in r.ev:
		if e.t == "dmg" and e.id == id:
			return e
	return {}

func t_bare_head() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a = U(s, "archer")
	a.equip = ["helm", "leather"]
	ok("conductive" in C.tags(s, db, a), "戴铁盔:有导电标签")
	C.set_status(s, db, [], a, "exposed")
	ok(not Binds.vital(db, a, "head", s), "完好铁盔:头不是要害")
	a.st.erase("exposed")
	ok(C.aim_parts(s, db, a).is_empty(), "无破绽、无裸露:不能瞄准")
	var ev := []
	C.break_gear(db, ev, a, "helm")
	ok(ev[0].t == "shatter" and ev[0].bare == ["head"], "铁盔碎裂:事件报头部裸露")
	ok(C.bare_parts(db, a) == ["head"] and not "conductive" in C.tags(s, db, a), "头裸露:护甲0、失去铁的导电")
	ok(C.aim_parts(s, db, a) == ["head"], "裸露部位不需破绽也能瞄准")
	ok(Binds.vital(db, a, "head", s), "裸露的头=要害")
	var r := sk(s.duplicate(true), "hero", "strike", Vector2i(3, 3), "head")
	ok("要害!" in texts(r, "archer") and dmg_ev(r, "archer").part == "head" and dmg_ev(r, "archer").bare, "瞄准裸露的头:要害,伤害事件标裸露")
	var r2 := sk(s, "hero", "strike", Vector2i(3, 3), "arm")
	ok(dmg_ev(r2, "archer").part == "torso", "未裸露的手:没有破绽仍不能瞄准")
	var b := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	C.set_status(b, db, [], U(b, "archer"), "exposed")
	ok(not Binds.vital(db, U(b, "archer"), "head", b), "从没戴头盔的头不算要害")
	ok(Intel.inspect(s, db, U(s, "hero"), a).bare == ["head"], "解析:列出裸露部位")

func t_bare_torso_execute() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a = U(s, "archer")
	C.break_gear(db, [], a, "leather")
	a.hp = 3
	var r := sk(s, "hero", "strike", Vector2i(3, 3), "torso")
	ok("处决!" in texts(r, "archer") and a.hp <= 0, "皮甲碎→躯干裸露:无破绽也能瞄准要害并处决")

func t_bare_ai() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var h = U(s, "hero")
	h.equip = ["helm", "leather"]
	ok(AI.pick_part(s, db, db.skills.strike, h) == "", "AI:没有裸露/破绽不选部位")
	C.break_gear(db, [], h, "helm")
	ok(AI.pick_part(s, db, db.skills.strike, h) == "head", "AI:优先打裸露的头")

func t_dent_and_pry() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a = U(s, "archer")
	var r0 := sk(s, "hero", "pry_armor", Vector2i(3, 3))
	ok("没有受损的装备" in texts(r0, "archer") and a.broken.is_empty(), "撬甲:没受损的装备撬不动")
	C.hit(s, db, [], a, 3)
	ok(a.dented.has("leather"), "物理命中被皮甲吸收→皮甲受损")
	ok(Intel.inspect(s, db, U(s, "hero"), a).dented == ["leather"], "解析:列出受损(可撬)装备")
	var hp0: int = a.hp
	U(s, "hero").cd.clear()
	var r := sk(s, "hero", "pry_armor", Vector2i(3, 3))
	ok(a.broken.has("leather") and a.hp == hp0, "撬甲:撬掉受损装备,无伤害")
	ok(r.ev.any(func(e): return e.t == "shatter" and e.get("pried", false) and e.bare == ["torso"]), "撬落事件:躯干裸露")

func t_pry_shield() -> void:
	var s := A([["hero", Vector2i(3, 5)], ["dwarf", Vector2i(3, 4)]])
	var d = U(s, "dwarf")
	var r := sk(s, "hero", "strike", Vector2i(3, 4))
	ok("盾挡!" in texts(r, "dwarf") and d.dented.has("shield"), "盾挡下正面一击→盾受损")
	U(s, "hero").cd.clear()
	sk(s, "hero", "pry_armor", Vector2i(3, 4))
	ok(d.broken.has("shield") and not C.has_shield(db, d), "撬甲撬掉受损的盾")

func t_stomp() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a = U(s, "archer")
	U(s, "hero").skills.append("stomp")
	ok(not Vector2i(3, 3) in Rules.targets(s, U(s, "hero"), "stomp"), "踩踏:目标没破绽/没倒地不能用")
	a.st["bind_leg"] = s.round + 1
	ok(Vector2i(3, 3) in Rules.targets(s, U(s, "hero"), "stomp"), "被扫腿(腿束缚)的目标可踩")
	var r := sk(s.duplicate(true), "hero", "stomp", Vector2i(3, 3))
	ok("要害!" in texts(r, "archer") and dmg_ev(r, "archer").part == "torso", "踩踏:皮甲躯干也必中要害")
	a.equip = ["helm", "leather"]
	C.break_gear(db, [], a, "helm")
	var r2 := sk(s, "hero", "stomp", Vector2i(3, 3))
	ok(dmg_ev(r2, "archer").part == "head" and "要害!" in texts(r2, "archer"), "踩踏:裸露的头优先")
	ok("leg_sweep" in db.units.ally_monk.skills, "扫腿(腿束缚1回合:不能助跑/闪避)已在缚武者初始技能")

func t_shield_bash() -> void:
	var s := A([["ally_warden", Vector2i(2, 3)], ["giant", Vector2i(3, 3)]])
	var w = U(s, "hero")
	sk(s, "hero", "shield_bash", Vector2i(3, 3))
	ok(U(s, "giant").pos == Vector2i(4, 3), "盾撞:无视体重推开巨人1格")
	var s2 := A([["ally_warden", Vector2i(2, 3)], ["giant", Vector2i(3, 3)]])
	Board.tile(s2, Vector2i(4, 3)).type = "wall"
	sk(s2, "hero", "shield_bash", Vector2i(3, 3))
	ok(C.has(s2, U(s2, "giant"), "exposed"), "盾撞进墙:破绽")
	var s3 := A([["ally_warden", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	Board.tile(s3, Vector2i(4, 3)).type = "puddle"
	sk(s3, "hero", "shield_bash", Vector2i(3, 3))
	ok(C.has(s3, U(s3, "archer"), "wet"), "盾撞进水洼:湿身")
	var s4 := A([["ally_warden", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	Board.tile(s4, Vector2i(4, 3)).st["fire"] = s4.round + 2
	var r4 := sk(s4, "hero", "shield_bash", Vector2i(3, 3))
	ok(C.has(s4, U(s4, "archer"), "burning") and "推进火里!" in texts(r4, "archer"), "盾撞进火:燃烧")
	var s5 := A([["ally_warden", Vector2i(2, 3)], ["archer", Vector2i(3, 3)], ["mage", Vector2i(4, 3)]])
	sk(s5, "hero", "shield_bash", Vector2i(3, 3))
	ok(C.has(s5, U(s5, "archer"), "exposed"), "盾撞进人:破绽")
	w.broken["tower_shield"] = true
	w.acted = false
	w.cd.clear()
	ok(not Rules.ready(s, w, "shield_bash"), "盾碎了不能盾撞")

func t_weapon_throw() -> void:
	var s := A([["ally_spark", Vector2i(0, 3)], ["archer", Vector2i(3, 3)]])
	var sp = U(s, "hero")
	var hp0: int = U(s, "archer").hp
	var r := sk(s, "hero", "weapon_throw", Vector2i(3, 3))
	ok(U(s, "archer").hp < hp0 and not "copper_dagger" in sp.equip, "掷武器:远程命中,武器离手")
	ok(s.ground_items.has(Vector2i(3, 3)) and Track.rod_at(s, db, Vector2i(3, 3)), "铜匕首落地=避雷针")
	ok("conductive" in C.tags(s, db, U(s, "archer")), "站在避雷针上的单位导电")
	ok(not Rules.ready(s, sp, "weapon_throw"), "手里没武器不能再掷")
	ok("掷出铜匕首" in texts(r, "hero"), "掷出文本")
	sp.acted = false
	var r2 := sk(s, "hero", "bolt", Vector2i(3, 3))
	ok("导电触电!" in texts(r2, "archer"), "雷打避雷针上的目标:导电触电")
	U(s, "archer").pos = Vector2i(5, 5)
	sp.moved = false
	sp.acted = false
	Rules.apply(s, {"type": "move", "id": "hero", "to": Vector2i(3, 3)})
	ok("copper_dagger" in sp.equip and not s.ground_items.has(Vector2i(3, 3)), "走过去拾回武器")
	Rules.apply(s, {"type": "undo", "id": "hero"})
	ok(not "copper_dagger" in sp.equip and s.ground_items.has(Vector2i(3, 3)), "撤销移动:武器回到地上")
	Track.return_items(s)
	ok("copper_dagger" in sp.equip and s.ground_items.is_empty(), "战斗结束:地上武器还给主人")

func t_relic_ember() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["dwarf", Vector2i(3, 3)], ["mage", Vector2i(6, 6)]])
	Board.tile(s, Vector2i(2, 2)).type = "grass"
	s.team_mods = {"player": Mods.merge(db, ["ember_heart"]), "enemy": Mods.merge(db, ["ember_heart"], "foe_hooks")}
	var h = U(s, "hero")
	ok("flammable_gear" in C.tags(s, db, h), "余烬之心代价:我方皮甲也算可燃")
	C.set_status(s, db, [], h, "burning")
	var ev := Rules.end_round(s)
	ok(h.broken.is_empty() and C.has(s, h, "exposed"), "燃烧的皮甲不烧毁,改为闷烧破绽")
	ok(ev.any(func(e): return e.t == "text" and e.id == "dwarf" and e.s == "火蔓延!") and C.has(s, U(s, "dwarf"), "burning"), "火蔓延到相邻的木盾矮人")
	ok(Board.active(Board.tile(s, Vector2i(2, 2)).st, "fire", s.round), "火蔓延到相邻草地")
	ok(not C.has(s, U(s, "mage"), "burning"), "不相邻不蔓延")

func t_relic_steam() -> void:
	var s := A([["hero", Vector2i(0, 3)], ["mage", Vector2i(3, 3)], ["archer", Vector2i(3, 4)], ["ally_healer", Vector2i(4, 3)], ["icemage", Vector2i(6, 6)]])
	C.set_status(s, db, [], U(s, "mage"), "wet")
	s.team_mods = {"player": Mods.merge(db, ["steam_boiler"])}
	var r := sk(s, "hero", "flame", Vector2i(3, 3))
	ok(r.ev.any(func(e): return e.t == "tile_text" and e.s == "蒸汽爆!"), "火打湿身:蒸汽爆")
	ok(C.has(s, U(s, "mage"), "blind") and C.has(s, U(s, "archer"), "blind"), "半径1敌人致盲")
	ok(C.has(s, U(s, "ally_healer"), "blind"), "蒸汽锅炉代价:我方也致盲")
	ok(not C.has(s, U(s, "icemage"), "blind"), "远处不受影响")
	var b := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	C.set_status(b, db, [], U(b, "archer"), "exposed")
	var base := sk(b.duplicate(true), "hero", "strike", Vector2i(3, 3), "torso")
	C.set_status(b, db, [], U(b, "hero"), "blind")
	var rb := sk(b, "hero", "strike", Vector2i(3, 3), "torso")
	ok("致盲:失准" in texts(rb, "hero") and int(dmg_ev(rb, "archer").n) < int(dmg_ev(base, "archer").n), "致盲:不能瞄准、威力减半")
	ok("blind" in db.config.cleanse, "净化可解致盲")

func t_relic_abyss() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	C.set_status(s, db, [], U(s, "archer"), "wet")
	var base := sk(s.duplicate(true), "hero", "strike", Vector2i(3, 3))
	s.team_mods = {"player": Mods.merge(db, ["abyss_mark"])}
	var r := sk(s, "hero", "strike", Vector2i(3, 3))
	ok("浸透:皮/布甲失效" in texts(r, "archer") and int(dmg_ev(r, "archer").n) > int(dmg_ev(base, "archer").n), "深渊印记:湿身皮甲不计物防")
	var d := A([["hero", Vector2i(2, 3)], ["dwarf", Vector2i(3, 3)]])
	C.set_status(d, db, [], U(d, "dwarf"), "wet")
	d.team_mods = {"player": Mods.merge(db, ["abyss_mark"])}
	ok(not "浸透:皮/布甲失效" in texts(sk(d, "hero", "strike", Vector2i(3, 3)), "dwarf"), "铁甲不会湿透")
	var run := Run.new_run("hero", "normal", 3)
	run.relics = ["abyss_mark", "kettle"]
	var b: Dictionary = Rw.enter(run, Run.available(run)[0])
	var h = U(b, "hero")
	var run2 := Run.new_run("hero", "normal", 3)
	run2.relics = ["kettle"]
	var b2: Dictionary = Rw.enter(run2, Run.available(run2)[0])
	ok(C.stat(db, h, "move") == C.stat(db, U(b2, "hero"), "move") - 1, "深渊印记代价:我方湿身移动-1")
	ok(not b.units.filter(func(u): return u.team == "enemy").any(func(u): return u.has("wet_slow")), "敌人不受减速")

func t_relic_frost() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["dwarf", Vector2i(3, 3)]])
	var d = U(s, "dwarf")
	d.equip.erase("shield") # 木盾盖在铁甲外,冻脆只碎露出来的金属
	C.set_status(s, db, [], d, "frozen")
	var plain := s.duplicate(true)
	sk(plain, "hero", "strike", Vector2i(3, 3))
	ok(not U(plain, "dwarf").broken.has("iron"), "没遗物:冻结铁甲不碎")
	s.team_mods = {"player": Mods.merge(db, ["frost_brittle"])}
	var r := sk(s, "hero", "strike", Vector2i(3, 3))
	ok(d.broken.has("iron") and "冻脆碎甲!" in texts(r, "dwarf"), "霜脆:冻结金属甲挨物理必碎")
	ok("torso" in C.bare_parts(db, d), "碎甲后躯干裸露")
	var e := A([["hero", Vector2i(0, 3)], ["archer", Vector2i(3, 3)]])
	e.actor = "hero"
	var ev0 := []
	C.element_unit(e.duplicate(true), db, ev0, U(e, "archer"), "ice", 4)
	e.team_mods = {"player": Mods.merge(db, ["frost_brittle"])}
	var ev1 := []
	C.element_unit(e, db, ev1, U(e, "archer"), "ice", 4)
	var n0: int = ev0.filter(func(x): return x.t == "dmg")[0].n
	var n1: int = ev1.filter(func(x): return x.t == "dmg")[0].n
	ok(n1 < n0, "霜脆代价:冰技伤害减半 (%d vs %d)" % [n1, n0])

func t_relic_wind() -> void:
	var s := A([["hero", Vector2i(3, 5)], ["mage", Vector2i(3, 3)], ["archer", Vector2i(5, 5)]])
	s.team_mods = {"player": Mods.merge(db, ["wind_banner"])}
	var h = U(s, "hero")
	h.facing = Vector2i(0, -1)
	var tg: Array = Rules.targets(s, h, "wind")
	ok(Vector2i(3, 3) in tg and not Vector2i(5, 5) in tg, "逆风旗代价:只能朝面朝方向吹")
	Board.tile(s, Vector2i(3, 3)).st["fire"] = s.round + 2
	sk(s, "hero", "wind", Vector2i(3, 3))
	ok(U(s, "mage").pos == Vector2i(3, 2), "风推1格")
	ok(not Board.tile(s, Vector2i(3, 3)).st.has("fire") and Board.active(Board.tile(s, Vector2i(3, 2)).st, "fire", s.round), "火被风吹走1格")
	var w := A([["hero", Vector2i(3, 5)], ["mage", Vector2i(3, 3)]])
	w.team_mods = {"player": Mods.merge(db, ["wind_banner"])}
	U(w, "hero").facing = Vector2i(0, -1)
	Board.tile(w, Vector2i(3, 3)).st["wet"] = w.round + 2
	sk(w, "hero", "wind", Vector2i(3, 3))
	ok(C.has(w, U(w, "mage"), "wet") and not Board.tile(w, Vector2i(3, 3)).st.has("wet"), "水被吹到被推开的目标脚下:湿身")
	var plain := A([["hero", Vector2i(3, 5)], ["mage", Vector2i(3, 3)], ["archer", Vector2i(5, 5)]])
	ok(Vector2i(5, 5) in Rules.targets(plain, U(plain, "hero"), "wind"), "没遗物:风可朝任意方向")

func t_relic_earth() -> void:
	var s := A([["hero", Vector2i(0, 3)], ["harpy", Vector2i(3, 3)]])
	var hp = U(s, "harpy")
	Board.tile(s, Vector2i(3, 3)).st["rubble"] = s.round + 99
	ok(Binds.evade(s, db, hp) > 0, "没遗物:碎石上照常闪避")
	s.team_mods = {"player": Mods.merge(db, ["earth_pact"]), "enemy": Mods.merge(db, ["earth_pact"], "foe_hooks")}
	ok(Binds.evade(s, db, hp) == 0, "大地契约:碎石上闪避0(敌方)")
	var h = U(s, "hero")
	h.equip.append("cloak")
	h.pos = Vector2i(3, 4)
	Board.tile(s, Vector2i(3, 4)).st["rubble"] = s.round + 99
	ok(Binds.evade(s, db, h) == 0, "大地契约代价:我方站碎石也闪避0")
	h.skills.append("earthwall")
	ok(not Rules.ready(s, h, "earthwall"), "大地契约代价:我方不能立土墙")

func t_learnsets() -> void:
	var first := func(ch: String) -> String:
		return str(db.skill_trees[ch].branches[0].nodes[0].skill)
	for ch in ["hero_dwarf", "ally_monk", "ally_warden"]:
		var skills: Array = []
		for b in db.skill_trees[ch].branches:
			for n in b.nodes:
				skills.append(n.skill)
		ok("shield_bash" in skills, "%s 树里有盾撞" % ch)
	ok(first.call("ally_spark") == "spark_field", "雷行者第一支从电场起")
	ok(db.learnsets.keys().all(func(k): return str(k).begins_with("_")), "玩家角已离开旧学习池")
	for k in ["pry_armor", "stomp", "leg_sweep"]:
		var n := 0
		for ch in db.skill_trees:
			if str(ch).begins_with("_"):
				continue
			for b in db.skill_trees[ch].branches:
				for node in b.nodes:
					if node.skill == k:
						n += 1
		ok(n >= 2, "%s 分配到至少2个近战角色(%d)" % [k, n])

func t_dented_persist() -> void:
	var r := Run.new_run("hero", "normal", 3)
	var b: Dictionary = Rw.enter(r, Run.available(r)[0])
	U(b, "hero").dented["leather"] = true
	b.over = "win"
	RB.finish(r, b)
	ok(r.party[0].dented.has("leather"), "受损(凹痕)战后保留:下场还能被撬")
	Rw.repair_all(r)
	ok(r.party[0].dented.is_empty(), "修理顺带敲平凹痕")
