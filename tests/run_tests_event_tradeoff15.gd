## dent-tell:眼孔盔 / 双斩影 / 分功龛 / 首领巢。每个选项都有可见代价。
extends RefCounted

const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Ev = preload("res://core/events.gd")
const RB = preload("res://core/run_battle.gd")
const Sc = preload("res://view/screens.gd")
const D = preload("res://view/desc.gd")

const NEW := ["eye_helm", "twin_shade", "xp_share", "boss_nest"]
const NAMES := ["t_version_and_copy", "t_eye_open", "t_eye_weld", "t_shade_pull", "t_shade_cut", "t_xp_split", "t_xp_hog", "t_nest_keep", "t_nest_smash"]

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

func fresh() -> Dictionary:
	var r := Run.new_run("hero", "normal", 5)
	r.gold = 40
	return r

func strip(run: Dictionary) -> void:
	for u in run.party:
		u.equip = []
		u.broken = {}
		u.dented = {}
		u.wear = {}
		u.disabled = {}
		u.egg = null

func open(run: Dictionary, id: String) -> Array:
	var plan := Ev.plan(run, id)
	run.pending = {"type": "event", "id": id, "plan": plan}
	run.phase = "event"
	return plan

func idx(plan: Array, text: String) -> int:
	for i in plan.size():
		if str(plan[i].text) == text:
			return i
	return -1

func line(run: Dictionary, i: int) -> String:
	return str(Sc.event(run)[2][i].text)

func grid() -> Dictionary:
	var tiles := []
	for y in 8:
		var row := []
		for x in 8:
			row.append({"type": "floor", "st": {}})
		tiles.append(row)
	return {"round": 1, "w": 8, "h": 8, "tiles": tiles, "units": []}

func count_type(s: Dictionary, kind: String) -> int:
	var n := 0
	for y in range(2, int(s.h) - 2):
		for x in int(s.w):
			if str(s.tiles[y][x].type) == kind:
				n += 1
	return n

func count_fire(s: Dictionary) -> int:
	var n := 0
	for y in range(2, int(s.h) - 2):
		for x in int(s.w):
			if int(s.tiles[y][x].st.get("fire", 0)) >= int(s.round):
				n += 1
	return n

func battle(run: Dictionary) -> Dictionary:
	run.seen_elite = true
	return RB.build(run, {"id": 91, "type": "battle"})

func unit(s: Dictionary, id: String):
	for u in s.units:
		if u.id == id:
			return u
	return null

func t_version_and_copy() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	ok(str(Sc.start("hero", "normal")[1]).contains("dent-tell"), "开局写出版本")
	var old_text := {}
	var old_ops: Array = []
	for id in db.events:
		if str(id).begins_with("_") or str(id) in NEW:
			continue
		for ch in db.events[id].choices:
			old_text[str(ch.text)] = true
			old_ops.append(ch.ops)
	for id in NEW:
		ok(db.events.has(id), "事件表有 " + id)
		ok(db.events[id].choices.size() == 2, id + " 两个选项")
		var run := fresh()
		var plan := open(run, id)
		ok(Sc.event(run)[0] == db.events[id].name, "旧界面标题 " + id)
		for i in plan.size():
			var shown := line(run, i)
			var ch: Dictionary = db.events[id].choices[i]
			ok(ch.ops.size() > 0, id + " 选项有代价")
			ok(not old_text.has(str(ch.text)), "选项文案不重复 " + str(ch.text))
			var dup := false
			for o in old_ops:
				if o == ch.ops:
					dup = true
			ok(not dup, "效果不重复 " + id + " " + str(ch.text))
			ok(not shown.contains("什么也不发生"), "写明得失 " + shown)
			ok(not str(db.events[id].text).contains("电") and not str(ch.text).contains("电"), "不剧透电 " + id)
	ok(db.events.eye_helm.name == "眼孔盔" and db.events.twin_shade.name == "双斩影", "盔和影")
	ok(db.events.xp_share.name == "分功龛" and db.events.boss_nest.name == "首领巢", "龛和巢")

func t_eye_open() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "eye_helm")
	var i := idx(plan, "开眼孔")
	ok(plan[i].temp.uid == "hero" and int(plan[i].temp.skill) == 1 and int(plan[i].temp.power) == 0, "下一战技巧+1")
	ok(plan[i].expose[0] == "hero", "领队破绽")
	var shown := line(run, i)
	ok(shown.contains("技巧") and shown.contains("破绽"), "按钮写技巧和破绽 " + shown)
	var sk0 := C.stat(db, run.party[0], "skill")
	Rw.choose_event(run, i)
	ok(run.mark.expose.has("hero") and int(run.mark.temp["hero"].skill) == 1, "记下破绽和技巧")
	ok(C.armor(db, run.party[0], "torso") == 4, "开眼孔不伤甲")
	var fight := battle(run)
	var hero = unit(fight, "hero")
	ok(C.has(fight, hero, "exposed") and C.stat(db, hero, "skill", fight) == sk0 + 1, "进场破绽,技巧+1")
	var again := battle(run)
	ok(not C.has(again, unit(again, "hero"), "exposed") and C.stat(db, unit(again, "hero"), "skill", again) == sk0, "再下一战技巧回去")

func t_eye_weld() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "eye_helm")
	var i := idx(plan, "焊眼缝")
	ok(int(plan[i].ops.gold) == 14 and int(plan[i].fire) == 3, "金币+14,3 格火")
	ok(not plan[i].has("temp") and not plan[i].has("expose"), "焊缝不加技巧不破绽")
	var shown := line(run, i)
	ok(shown.contains("金币+14") and shown.contains("火焰"), "按钮写金和火 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 + 14 and int(run.mark.fire) == 3, "金币到账,记下火")
	ok(C.armor(db, run.party[0], "torso") == 4, "焊缝不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_fire(s) == 3, "前方火焰")

func t_shade_pull() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "twin_shade")
	var i := idx(plan, "拉影")
	ok(plan[i].temp.uid == "hero" and int(plan[i].temp.power) == 2 and plan[i].expose[0] == "hero", "力量+2,破绽")
	var shown := line(run, i)
	ok(shown.contains("力量") and shown.contains("破绽"), "按钮写力量和破绽 " + shown)
	var pow0 := C.stat(db, run.party[0], "power")
	Rw.choose_event(run, i)
	ok(run.mark.expose.has("hero") and int(run.mark.temp["hero"].power) == 2, "记下破绽和力量")
	var fight := battle(run)
	var hero = unit(fight, "hero")
	ok(C.has(fight, hero, "exposed") and C.stat(db, hero, "power", fight) == pow0 + 2, "进场破绽,力量+2")

func t_shade_cut() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["rapier"]
	var plan := open(run, "twin_shade")
	var i := idx(plan, "斩影")
	ok(plan[i].nicked.equip == "rapier" and int(plan[i].fire) == 2, "刃耐久1,2 格火")
	ok(not plan[i].has("temp") and not plan[i].has("expose"), "斩影不加力量不破绽")
	var shown := line(run, i)
	ok(shown.contains("耐久") and shown.contains("火焰"), "按钮写耐久和火 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.party[0].wear.rapier) == 1 and int(run.mark.fire) == 2, "记下耐久和火")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_fire(s) == 2, "前方火焰")
	var bare := fresh()
	strip(bare)
	var pb := open(bare, "twin_shade")
	ok(not pb[idx(pb, "斩影")].off and pb[idx(pb, "斩影")].get("nick_bare", false), "没武器改破绽仍可选")

func t_xp_split() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	for u in run.party:
		u.xp = 0
		u.level = 1
	var plan := open(run, "xp_share")
	var i := idx(plan, "均分功")
	ok(int(plan[i].ops.xp_all) == 12 and int(plan[i].mud) == 2, "全队经验+12,2 格泥")
	ok(not plan[i].has("dent"), "均分不凹甲")
	var shown := line(run, i)
	ok(shown.contains("经验") and shown.contains("泥"), "按钮写经验和泥 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(res.xp.size() == run.party.size(), "每人记经验")
	for u in run.party:
		ok(int(res.xp[u.id]) == 12, "每人 +12 " + str(u.id))
	ok(C.armor(db, run.party[0], "torso") == 4, "均分不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 2, "前方泥")

func t_xp_hog() -> void:
	var run := fresh()
	strip(run)
	for u in run.party:
		u.hp = 10
		u.max_hp = 10
		u.xp = 0
		u.level = 1
		u.equip = []
	run.party[0].hp = 30
	run.party[0].max_hp = 30
	run.party[0].equip = ["plate"]
	var plan := open(run, "xp_share")
	var i := idx(plan, "独吞功")
	ok(str(plan[i].one) == "hero" and int(plan[i].ops.xp_one) == 18 and plan[i].dent.equip == "plate", "血最多的人独吞,凹板甲")
	var shown := line(run, i)
	ok(shown.contains("经验") and shown.contains("板甲") and shown.contains("受损"), "按钮写经验和凹甲 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(int(res.xp.get("hero", 0)) == 18 and res.xp.size() == 1, "只有英雄得经验")
	ok(run.party[0].dented.has("plate") and not run.party[0].broken.has("plate"), "板甲凹了还能挡")
	ok(C.armor(db, run.party[0], "torso") > 0, "凹甲仍护身")
	var bare := fresh()
	strip(bare)
	var pb := open(bare, "xp_share")
	ok(pb[idx(pb, "独吞功")].off and not pb[idx(pb, "均分功")].off, "没有完好甲不能独吞,均分仍可")

func t_nest_keep() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "boss_nest")
	var i := idx(plan, "抱巢蛋")
	ok(plan[i].keep == "hero" and str(plan[i].egg.tpl) == "brigand_juv" and int(plan[i].mud) == 2, "甲厚的人领蛋,2 格泥")
	ok(not plan[i].has("expose"), "抱巢蛋不破绽")
	var shown := line(run, i)
	ok(shown.contains("保管蛋") and shown.contains("泥"), "按钮写保管和泥 " + shown)
	Rw.choose_event(run, i)
	ok(run.party[0].egg.tpl == "brigand_juv" and int(run.mark.mud) == 2, "持蛋,记下泥")
	ok(C.armor(db, run.party[0], "torso") == 4, "领蛋不拆甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 2 and count_type(s, "ice") == 0, "前方泥,没有冰")
	var fight := battle(run)
	ok(unit(fight, "hero").egg.tpl == "brigand_juv", "进场持蛋")

func t_nest_smash() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	run.party[1].egg = {"tpl": "brigand_juv", "floor": 0}
	var plan := open(run, "boss_nest")
	var i := idx(plan, "摔巢蛋")
	ok(plan[i].drop_egg.uid == run.party[1].id and int(plan[i].ice) == 3, "丢掉同伴的蛋,3 格冰")
	ok(not plan[i].has("keep") and not plan[i].has("mud"), "摔蛋不领蛋不铺泥")
	var shown := line(run, i)
	ok(shown.contains("丢掉") and shown.contains("冰"), "按钮写丢掉和冰 " + shown)
	Rw.choose_event(run, i)
	ok(run.party[1].egg == null and int(run.mark.ice) == 3, "蛋没了,记下冰")
	ok(C.armor(db, run.party[0], "torso") == 4, "摔蛋不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "ice") == 3, "前方冰")
	var none := fresh()
	strip(none)
	var pn := open(none, "boss_nest")
	var k := idx(pn, "摔巢蛋")
	ok(not pn[k].off and pn[k].get("egg_none", false), "没有蛋也能摔,代价还在")
