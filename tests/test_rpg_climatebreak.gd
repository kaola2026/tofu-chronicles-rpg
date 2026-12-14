extends SceneTree

const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Climate = preload("res://rpg/climate.gd")
const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const Combat = preload("res://core/combat.gd")
const Skills = preload("res://rpg/skills.gd")
const Clock = preload("res://rpg/clock.gd")
const Runtime = preload("res://rpg/runtime.gd")
const Chapters = preload("res://rpg/chapters.gd")
const Db = preload("res://core/db.gd")

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1

func _init() -> void:
	call_deferred("run")

func run() -> void:
	_dry_tempered_no_opening()
	_wet_conductive_opens_and_lightning()
	_hot_metal_loosens()
	_opening_lasts_for_followup()
	_prologue_puddle_strike()
	_old_save_and_start()
	print("RPG CLIMATEBREAK " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func _fresh() -> Dictionary:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	Climate.ensure(s)
	return {"p": p, "s": s}

func _tick(s: Dictionary, p: Dictionary) -> Array:
	var ev: Array = []
	ev.append_array(Climate.tick(s))
	ev.append_array(Rules.end_round(s))
	Runtime.round_start(s)
	ev.append_array(Climate.soak(s))
	Clock.sync_after_round(s)
	Session.detect(s)
	Session.settle(s, p)
	return ev

func _clear_floor(s: Dictionary, c: Vector2i) -> Dictionary:
	s.tiles[c.y][c.x] = {"type": "floor", "st": {}, "heat": 0, "damp": 0}
	return s.tiles[c.y][c.x]

func _foe(s: Dictionary) -> Dictionary:
	for u in s.units:
		if u is Dictionary and u.get("team") == "enemy" and int(u.get("hp", 0)) > 0:
			if str(u.get("id", "")) != Chapters.ID:
				return u
	var pro = Rules.unit(s, Chapters.ID)
	return pro if pro != null else {}

func _arm(u: Dictionary, piece: String) -> void:
	u.equip = [piece]
	u.broken = {}
	u.dented = {}
	u.temp = 0
	u.st.erase("wet")
	u.st.erase("exposed")
	u.st.erase("shocked")
	u.st.erase("burning")
	u.erase("soak")
	u.erase("soak_at")
	u.erase("gear_wet")
	u.erase("seam_wide")

func _place_duel(s: Dictionary, p: Dictionary, h: Dictionary, foe: Dictionary) -> void:
	# 往右打，身后留空，避免这一击先撞墙露出破绽。
	var hero_at := Vector2i(11, 3)
	var foe_at := Vector2i(12, 3)
	for c in [hero_at, foe_at, Vector2i(13, 3), Vector2i(14, 3)]:
		_clear_floor(s, c)
	var park := Vector2i(16, 1)
	for u in s.units:
		if u is Dictionary and u != h and u != foe and int(u.get("hp", 0)) > 0:
			while Board.inside(s, park) and (Board.solid(s, Db.get_data(), park) or Board.unit_at(s, park) != null):
				park += Vector2i.LEFT
			if Board.inside(s, park) and not Board.solid(s, Db.get_data(), park):
				u.pos = park
				park += Vector2i.LEFT
	h.pos = hero_at
	h.facing = Vector2i.RIGHT
	foe.pos = foe_at
	foe.facing = Vector2i.LEFT
	h.ready_at = Clock.time_of(s)
	h.acted = false
	Session.detect(s)
	Session.settle(s, p)

func _strike(s: Dictionary, p: Dictionary, at: Vector2i, part: String = "") -> Dictionary:
	var h: Dictionary = Rules.unit(s, "hero")
	h.ready_at = Clock.time_of(s)
	h.acted = false
	var a := {"type": "skill", "id": "hero", "skill": "strike", "target": at}
	if part != "":
		a.part = part
	return Session.apply(s, p, a)

func _texts(ev: Array, uid: String) -> Array:
	var out: Array = []
	for e in ev:
		if e is Dictionary and e.get("t") == "text" and str(e.get("id", "")) == uid:
			out.append(str(e.get("s", "")))
	return out

func _has_text(ev: Array, uid: String, needle: String) -> bool:
	for s in _texts(ev, uid):
		if needle in s or s.contains(needle):
			return true
	return false

func _first_dmg(ev: Array, uid: String) -> int:
	for e in ev:
		if e is Dictionary and e.get("t") == "dmg" and str(e.get("id", "")) == uid:
			return int(e.get("n", 0))
	return -1

func _dry_tempered_no_opening() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _foe(s)
	check(not foe.is_empty(), "有可打的敌人")
	if foe.is_empty():
		return
	_arm(foe, "copper_mail")
	_place_duel(s, p, h, foe)
	var ev: Dictionary = _strike(s, p, foe.pos)
	check(ev.ok, "干温铜甲可以被重击打到")
	check(not Combat.has(s, foe, "exposed"), "打在干温铜甲上不会得到气候破绽")
	check(not _has_text(ev.ev, foe.id, "湿甲破绽") and not _has_text(ev.ev, foe.id, "热甲破绽") and not _has_text(ev.ev, foe.id, "湿衣破绽"), "干温甲没有新的气候破绽提示")
	check(foe.broken.is_empty(), "一下重击不会剥光干温甲")
	# 皮甲同样：干燥时不会因气候被撕开。
	var pack2: Dictionary = _fresh()
	var p2: Dictionary = pack2.p
	var s2: Dictionary = pack2.s
	var h2: Dictionary = Rules.unit(s2, "hero")
	var foe2: Dictionary = _foe(s2)
	_arm(foe2, "leather")
	_place_duel(s2, p2, h2, foe2)
	var ev2: Dictionary = _strike(s2, p2, foe2.pos)
	check(ev2.ok and not Combat.has(s2, foe2, "exposed"), "打在干燥皮甲上也不会得到气候破绽")

func _wet_conductive_opens_and_lightning() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _foe(s)
	_arm(foe, "copper_mail")
	_place_duel(s, p, h, foe)
	Combat.set_status(s, Db.get_data(), [], foe, "wet")
	foe.gear_wet = {"copper_mail": true}
	var ev: Dictionary = _strike(s, p, foe.pos)
	check(ev.ok, "湿铜甲可以被重击打到")
	check(Combat.has(s, foe, "exposed"), "打在湿导电甲上会露出破绽")
	check(_has_text(ev.ev, foe.id, "湿甲破绽"), "湿导电破绽有可见提示")
	check(foe.broken.is_empty(), "这一击只是露出破绽，不会当场剥光铜甲")
	check(Combat.aim_parts(s, Db.get_data(), foe).has("torso") or Combat.aim_parts(s, Db.get_data(), foe).size() > 0, "破绽后可以瞄准被护住的部位")
	# 铜刃打湿身仍走原触电路径。
	var lit: Dictionary = _fresh()
	var lp: Dictionary = lit.p
	lp.equipped = [1, 2, 3]
	var ls: Dictionary = Session.decode(lp.continuum)
	Session.sync_build(ls, lp)
	Climate.ensure(ls)
	var lh: Dictionary = Rules.unit(ls, "hero")
	var lfoe: Dictionary = _foe(ls)
	_arm(lfoe, "copper_mail")
	_place_duel(ls, lp, lh, lfoe)
	Combat.set_status(ls, Db.get_data(), [], lfoe, "wet")
	lfoe.gear_wet = {"copper_mail": true}
	check("copper_dagger" in lh.equip, "英雄装备了铜匕首")
	var boltish: Dictionary = _strike(ls, lp, lfoe.pos)
	check(boltish.ok, "铜刃仍能打中湿铜甲")
	check(_has_text(boltish.ev, lfoe.id, "刃上引雷") or _has_text(boltish.ev, lfoe.id, "触电"), "湿导电仍走原触电路径")
	check(Combat.has(ls, lfoe, "exposed") or Combat.has(ls, lfoe, "shocked"), "原触电仍会破绽或触电")
	# 雷击湿铜也保持原反应。
	var mag: Dictionary = _fresh()
	var mp: Dictionary = mag.p
	mp.insight = 2
	check(Growth.command(mp, "study:magic_art") == "" and Growth.command(mp, "slot:magic_art") == "", "学雷以便核对原反应")
	var ms: Dictionary = Session.decode(mp.continuum)
	Session.sync_build(ms, mp)
	Climate.ensure(ms)
	var mh: Dictionary = Rules.unit(ms, "hero")
	var mfoe: Dictionary = _foe(ms)
	_arm(mfoe, "copper_mail")
	_place_duel(ms, mp, mh, mfoe)
	Combat.set_status(ms, Db.get_data(), [], mfoe, "wet")
	mfoe.gear_wet = {"copper_mail": true}
	mh.ready_at = Clock.time_of(ms)
	mh.acted = false
	var bolted: Dictionary = Session.apply(ms, mp, {"type": "skill", "id": "hero", "skill": "bolt", "target": mfoe.pos})
	check(bolted.ok, "湿铜甲仍可被雷击打到")
	check(_has_text(bolted.ev, mfoe.id, "触电"), "湿加雷仍走原触电路径")
	check(Combat.has(ms, mfoe, "exposed"), "雷击湿铜后破绽仍在，并留给下一击")

func _hot_metal_loosens() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _foe(s)
	_arm(foe, "plate")
	_place_duel(s, p, h, foe)
	_clear_floor(s, foe.pos)
	s.tiles[foe.pos.y][foe.pos.x].heat = 2
	s.tiles[foe.pos.y][foe.pos.x].damp = -1
	foe.temp = 1
	var ev: Dictionary = _strike(s, p, foe.pos)
	check(ev.ok, "过热铁甲可以被重击打到")
	check(foe.get("dented", {}).has("plate"), "打在过热铁甲上会让这件甲松动")
	check(Combat.has(s, foe, "exposed"), "过热铁甲被打中后露出热软破绽")
	check(_has_text(ev.ev, foe.id, "热甲松动") or _has_text(ev.ev, foe.id, "热甲破绽"), "热甲松动或破绽有可见提示")
	check(foe.broken.is_empty(), "过热甲只是松动，不会当场整件剥掉")
	# 对照：同样一击打在干温铁甲上，不靠气候破绽。
	var dry: Dictionary = _fresh()
	var dp: Dictionary = dry.p
	var ds: Dictionary = dry.s
	var dh: Dictionary = Rules.unit(ds, "hero")
	var dfoe: Dictionary = _foe(ds)
	_arm(dfoe, "plate")
	_place_duel(ds, dp, dh, dfoe)
	var dry_hit: Dictionary = _strike(ds, dp, dfoe.pos)
	var wet_dmg := _first_dmg(ev.ev, foe.id)
	var dry_dmg := _first_dmg(dry_hit.ev, dfoe.id)
	check(dry_hit.ok and not Combat.has(ds, dfoe, "exposed"), "干温铁甲不会因气候露出破绽")
	if wet_dmg >= 0 and dry_dmg >= 0:
		check(wet_dmg <= dry_dmg + 1, "过热开甲不是靠多打一点伤害")
	# 湿皮比干金属更容易露出破绽并松动。
	var cloth: Dictionary = _fresh()
	var cp: Dictionary = cloth.p
	var cs: Dictionary = cloth.s
	var ch: Dictionary = Rules.unit(cs, "hero")
	var cfoe: Dictionary = _foe(cs)
	_arm(cfoe, "leather")
	_place_duel(cs, cp, ch, cfoe)
	Combat.set_status(cs, Db.get_data(), [], cfoe, "wet")
	cfoe.gear_wet = {"leather": true}
	var cev: Dictionary = _strike(cs, cp, cfoe.pos)
	check(cev.ok and Combat.has(cs, cfoe, "exposed"), "打在湿皮甲上会露出破绽")
	check(cfoe.get("dented", {}).has("leather") or _has_text(cev.ev, cfoe.id, "湿衣"), "湿皮会松动或给出可见提示")
	check(cfoe.broken.is_empty() or cfoe.broken.has("leather"), "湿皮不会把身上所有甲一起剥掉")

func _opening_lasts_for_followup() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _foe(s)
	_arm(foe, "copper_mail")
	_place_duel(s, p, h, foe)
	Combat.set_status(s, Db.get_data(), [], foe, "wet")
	foe.gear_wet = {"copper_mail": true}
	var first: Dictionary = _strike(s, p, foe.pos)
	check(first.ok and Combat.has(s, foe, "exposed"), "第一击先打开破绽")
	var until := int(foe.st.get("exposed", 0))
	check(until >= int(s.round) + 1, "破绽至少留到下一轮窗口")
	_tick(s, p)
	check(Combat.has(s, foe, "exposed"), "过一轮后破绽还在，够用来追")
	check(not foe.get("broken", {}).has("copper_mail"), "破绽还在时铜甲仍护着，尚未剥掉")
	h.pos = Vector2i(11, 3)
	if Board.dist(h.pos, foe.pos) != 1:
		# 击退可能把人推开，再贴上去打第二下。
		h.pos = foe.pos + Vector2i.LEFT
		if Board.unit_at(s, h.pos) != null or Board.solid(s, Db.get_data(), h.pos):
			h.pos = foe.pos + Vector2i.RIGHT
	h.facing = Board.toward(h.pos, foe.pos)
	var second: Dictionary = _strike(s, p, foe.pos, "torso")
	check(second.ok, "破绽窗口里可以再打一击")
	check(Combat.has(s, foe, "exposed") or foe.get("broken", {}).has("copper_mail") or Combat.armor(Db.get_data(), foe, "torso") < 2, "追击破绽后更能剥甲或打到被护部位")

func _prologue_puddle_strike() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var puddle := Vector2i(3, 2)
	var train = Rules.unit(s, Chapters.ID)
	check(s.tiles[puddle.y][puddle.x].type == "puddle", "序章营地旁仍有水洼")
	check(train != null and train.pos == Chapters.POS, "训练体仍在(2,7)")
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _foe(s)
	_arm(foe, "copper_mail")
	# 水洼东侧是石墙，从南边打，击退往北，不会先撞墙。
	_clear_floor(s, Vector2i(3, 3))
	h.pos = Vector2i(3, 3)
	h.facing = Vector2i.UP
	foe.pos = puddle
	foe.facing = Vector2i.DOWN
	Climate.ensure(s)
	_tick(s, p)
	check(Combat.has(s, foe, "wet") or (foe.get("gear_wet") is Dictionary and bool(foe.gear_wet.get("copper_mail", false))), "铜甲站在序章水洼上会被打湿")
	var ev: Dictionary = _strike(s, p, foe.pos)
	check(ev.ok, "序章水洼上仍可用重击开打")
	check(Combat.has(s, foe, "exposed"), "打湿序章水洼上的导电甲会露出破绽")
	check(s.tiles[puddle.y][puddle.x].type == "puddle", "这一击不会把序章水洼打没")
	# 训练体仍可用重击接触。
	var pack2: Dictionary = _fresh()
	var p2: Dictionary = pack2.p
	var s2: Dictionary = pack2.s
	var h2: Dictionary = Rules.unit(s2, "hero")
	var pro: Dictionary = Rules.unit(s2, Chapters.ID)
	h2.pos = Vector2i(2, 6)
	h2.facing = Vector2i.DOWN
	Session.detect(s2)
	Session.settle(s2, p2)
	var hit: Dictionary = _strike(s2, p2, pro.pos)
	check(hit.ok, "序章训练体仍可被重击打到")

func _old_save_and_start() -> void:
	var p := Growth.fresh()
	check(Skills.actions(p) == ["strike"], "新档开局只有重击")
	check(not "tide_open" in p.marks and not "heat_conduct" in p.marks, "新档不赠送潮热开甲")
	check(Skills.node_state(p, "tide_open") == "locked", "未学前置时潮热开甲锁定")
	p.insight = 4
	check(Growth.command(p, "study:magic_art") == "", "旧档先学一门技能以便核对保留")
	p.cleared = [0]
	var raw: Dictionary = Session.decode(p.continuum)
	var at := Vector2i(11, 3)
	raw.tiles[at.y][at.x] = {"type": "floor", "st": {}, "heat": 2, "damp": 0, "hold": int(raw.round) + 4}
	for u in raw.units:
		u.erase("soak")
		u.erase("soak_at")
		u.erase("gear_wet")
	p.continuum = Session.encode(raw)
	check(Growth.validate(p) and int(p.schema) == 4, "缺新键的旧档仍可通过校验，schema 仍为 4")
	check(p.marks == ["magic_art"] and p.cleared == [0], "读档不清技能与已通关")
	var s: Dictionary = Session.decode(p.continuum)
	Climate.ensure(s)
	Climate.soak(s)
	check(Growth.validate(p) and int(p.schema) == 4, "补上气候与浸润后 schema 仍为 4")
	check(Climate.temp_of(s.tiles[at.y][at.x]) == 2, "旧档余热仍在")
	check(p.marks == ["magic_art"] and p.cleared == [0], "补浸润后技能与章节仍在")
	var tree := Growth.fresh()
	tree.insight = 5
	check(Growth.command(tree, "study:spring_trail") == "" and Growth.command(tree, "study:residual_favor") == "" and Growth.command(tree, "study:heat_conduct") == "", "先学导热前置")
	check(Skills.node_state(tree, "tide_open") == "open", "学完导热后潮热开甲可学")
	check(Growth.command(tree, "study:tide_open") == "" and "tide_open" in tree.marks, "向导师花研习点可学潮热开甲")
	check(Skills.actions(tree) == ["strike"], "学会潮热开甲后开局动作仍只有重击")
	check(tree.get("playstyle", "") == "", "不改打法互斥")
	Growth.command(tree, "slot:tide_open")
	var live: Dictionary = Session.decode(tree.continuum)
	Session.sync_build(live, tree)
	check(Runtime.has(live, "tide_open"), "装配后潮热开甲生效")
	# 装配后破绽会多留一轮。
	var h: Dictionary = Rules.unit(live, "hero")
	var foe: Dictionary = _foe(live)
	_arm(foe, "copper_mail")
	_place_duel(live, tree, h, foe)
	Combat.set_status(live, Db.get_data(), [], foe, "wet")
	foe.gear_wet = {"copper_mail": true}
	var ev: Dictionary = _strike(live, tree, foe.pos)
	check(ev.ok and Combat.has(live, foe, "exposed"), "装配后打湿导电甲仍会破绽")
	check(int(foe.st.get("exposed", 0)) >= int(live.round) + 2, "潮热开甲让气候破绽多留一轮")
	# 过热且已松动的板甲会裂开甲缝。
	var heatp := Growth.fresh()
	heatp.insight = 5
	Growth.command(heatp, "study:spring_trail")
	Growth.command(heatp, "study:residual_favor")
	Growth.command(heatp, "study:heat_conduct")
	Growth.command(heatp, "study:tide_open")
	Growth.command(heatp, "slot:tide_open")
	var hs: Dictionary = Session.decode(heatp.continuum)
	Session.sync_build(hs, heatp)
	Climate.ensure(hs)
	var hh: Dictionary = Rules.unit(hs, "hero")
	var hfoe: Dictionary = _foe(hs)
	_arm(hfoe, "plate")
	hfoe.dented = {"plate": true}
	_place_duel(hs, heatp, hh, hfoe)
	hfoe.temp = 1
	hs.tiles[hfoe.pos.y][hfoe.pos.x].heat = 2
	hs.tiles[hfoe.pos.y][hfoe.pos.x].damp = -1
	var hv: Dictionary = _strike(hs, heatp, hfoe.pos)
	check(hv.ok and Combat.has(hs, hfoe, "exposed"), "过热已松板甲被打中仍有破绽")
	check(float(hfoe.get("seam_wide", 0.0)) > 1.001 or _has_text(hv.ev, hfoe.id, "热甲裂缝"), "装配后已松的热甲会裂开甲缝")
	check(hfoe.broken.is_empty(), "甲缝裂开时板甲仍在身上挡着")
