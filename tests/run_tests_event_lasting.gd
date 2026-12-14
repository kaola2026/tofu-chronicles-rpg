## 事件搜金/纯金选项改长久收益:断旗杆/白骨坑/裂冰湖 + 锈湖/瓦砾/霜偶/雪窖/补给/蚂蟥 + 石匠/雷桩/墓锁/尘合唱。
extends RefCounted

const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Ev = preload("res://core/events.gd")

const TARGETS := [
	{"id": "banner_pole", "text": "割旗布缠绷带"},
	{"id": "bone_pit", "text": "用矛拨灰"},
	{"id": "crack_lake", "text": "敲出冰晶"},
	{"id": "rust_altar", "text": "浸湿取锈符"},
	{"id": "rubble_cache", "text": "乱刨取匣"},
	{"id": "frost_idol", "text": "敲碎取晶"},
	{"id": "snow_cache", "text": "砸壁取靴"},
	{"id": "supply_crate", "text": "放火逼匣"},
	{"id": "leech_pool", "text": "踢翻捞渣"},
	{"id": "mason_bet", "text": "认输练手"},
	{"id": "thunder_stump", "text": "绕开练步"},
	{"id": "crypt_lock", "text": "硬撞取匣"},
	{"id": "dust_choir", "text": "捂耳悟声"},
]
const NAMES := [
	"t_no_gold_sink", "t_banner_bandage", "t_bone_xp", "t_crack_lens",
	"t_rust_ash", "t_rubble_relic", "t_frost_xp", "t_snow_shoes", "t_crate_relic", "t_leech_xp",
	"t_mason_xp", "t_stump_xp", "t_crypt_relic", "t_choir_xp",
]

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

func has_sink(ops: Dictionary) -> bool:
	if int(ops.get("gold", 0)) < 0:
		return true
	if int(ops.get("stake", 0)) > 0:
		return true
	if int(ops.get("die_gold", 0)) < 0:
		return true
	return false

func t_no_gold_sink() -> void:
	for row in TARGETS:
		var id: String = row.id
		ok(db.events.has(id), "事件表有 " + id)
		var run := fresh()
		strip(run)
		run.party[0].equip = ["leather", "plate"]
		var plan := open(run, id)
		var i := idx(plan, str(row.text))
		ok(i >= 0, id + " 有选项 " + str(row.text))
		if i < 0:
			continue
		var ops: Dictionary = plan[i].ops
		ok(not has_sink(ops), id + " 选项无负金/stake " + str(ops))
		ok(int(ops.get("gold", 0)) == 0, id + " 选项不含正金吞换 " + str(ops))
		ok(not plan[i].off, id + " 选项可点")

func t_banner_bandage() -> void:
	var run := fresh()
	strip(run)
	var g0: int = run.gold
	var plan := open(run, "banner_pole")
	var i := idx(plan, "割旗布缠绷带")
	ok(i >= 0 and plan[i].relics.has("bandage"), "计划给绷带卷")
	ok(plan[i].wet.size() == 1 and plan[i].wet[0] == "hero", "弄湿领队")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.relics.has("bandage"), "拿到绷带卷遗物")
	ok(run.gold == g0, "金币不动")
	ok(run.mark.wet.has("hero") or (res.has("wet") and res.wet.has("hero")), "记下湿身")

func t_bone_xp() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["leather", "plate"]
	var g0: int = run.gold
	var xp0: int = int(run.party[0].get("xp", 0))
	var plan := open(run, "bone_pit")
	var i := idx(plan, "用矛拨灰")
	ok(i >= 0 and int(plan[i].ops.xp_all) == 12 and plan[i].has("dent"), "计划经验+凹甲")
	ok(plan[i].dent.equip == "leather" or plan[i].dent.equip == "plate", "凹的是身上甲")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.gold == g0, "金币不动")
	ok(int(res.xp.get(run.party[0].id, 0)) == 12, "领队得 12 经验")
	ok(run.party[0].dented.has("leather") or run.party[0].dented.has("plate"), "甲凹了")
	ok(int(run.party[0].xp) == xp0 + 12, "经验+12")

func t_crack_lens() -> void:
	var run := fresh()
	strip(run)
	var g0: int = run.gold
	var plan := open(run, "crack_lake")
	var i := idx(plan, "敲出冰晶")
	ok(i >= 0 and plan[i].relics.has("ice_lens"), "计划给冰晶透镜")
	ok(int(plan[i].ice) == 2, "结冰 2")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.relics.has("ice_lens"), "拿到冰晶透镜")
	ok(run.gold == g0, "金币不动")
	ok(int(res.get("ice", 0)) == 2 or int(run.mark.get("ice", 0)) == 2, "记下结冰")

func t_rust_ash() -> void:
	var run := fresh()
	strip(run)
	var g0: int = run.gold
	var plan := open(run, "rust_altar")
	var i := idx(plan, "浸湿取锈符")
	ok(i >= 0 and plan[i].relics.has("ash_ring"), "计划给灰烬戒")
	ok(plan[i].wet.size() == 1, "弄湿一人")
	Rw.choose_event(run, i)
	ok(run.relics.has("ash_ring"), "拿到灰烬戒")
	ok(run.gold == g0, "金币不动")

func t_rubble_relic() -> void:
	var run := fresh()
	strip(run)
	var g0: int = run.gold
	var plan := open(run, "rubble_cache")
	var i := idx(plan, "乱刨取匣")
	ok(i >= 0 and plan[i].relics.size() == 1, "计划给一件遗物")
	ok(plan[i].wet.size() == run.party.size(), "全队湿")
	var rid: String = str(plan[i].relics[0])
	Rw.choose_event(run, i)
	ok(run.relics.has(rid), "拿到遗物 " + rid)
	ok(run.gold == g0, "金币不动")

func t_frost_xp() -> void:
	var run := fresh()
	strip(run)
	var g0: int = run.gold
	var xp0: int = int(run.party[0].get("xp", 0))
	var plan := open(run, "frost_idol")
	var i := idx(plan, "敲碎取晶")
	ok(i >= 0 and int(plan[i].ops.xp_all) == 14 and int(plan[i].ice) == 2, "计划经验+结冰")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.gold == g0, "金币不动")
	ok(int(run.party[0].xp) == xp0 + 14, "经验+14")
	ok(int(res.get("ice", 0)) == 2 or int(run.mark.get("ice", 0)) == 2, "记下结冰")

func t_snow_shoes() -> void:
	var run := fresh()
	strip(run)
	var g0: int = run.gold
	var plan := open(run, "snow_cache")
	var i := idx(plan, "砸壁取靴")
	ok(i >= 0 and plan[i].relics.has("snow_shoes"), "计划给雪靴")
	ok(int(plan[i].ice) == 3, "结冰 3")
	Rw.choose_event(run, i)
	ok(run.relics.has("snow_shoes"), "拿到雪靴")
	ok(run.gold == g0, "金币不动")

func t_crate_relic() -> void:
	var run := fresh()
	strip(run)
	var g0: int = run.gold
	var plan := open(run, "supply_crate")
	var i := idx(plan, "放火逼匣")
	ok(i >= 0 and plan[i].relics.size() == 1 and int(plan[i].fire) == 4, "计划遗物+火")
	var rid: String = str(plan[i].relics[0])
	Rw.choose_event(run, i)
	ok(run.relics.has(rid), "拿到遗物")
	ok(run.gold == g0, "金币不动")

func t_leech_xp() -> void:
	var run := fresh()
	strip(run)
	var g0: int = run.gold
	var xp0: int = int(run.party[0].get("xp", 0))
	var plan := open(run, "leech_pool")
	var i := idx(plan, "踢翻捞渣")
	ok(i >= 0 and int(plan[i].ops.xp_all) == 12, "计划经验 12")
	ok(plan[i].wet.size() == run.party.size(), "全队湿")
	Rw.choose_event(run, i)
	ok(run.gold == g0, "金币不动")
	ok(int(run.party[0].xp) == xp0 + 12, "经验+12")

func t_mason_xp() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var xp0: int = int(run.party[0].get("xp", 0))
	var plan := open(run, "mason_bet")
	var i := idx(plan, "认输练手")
	ok(i >= 0 and int(plan[i].ops.xp_all) == 14 and plan[i].has("broke"), "计划经验+碎甲")
	Rw.choose_event(run, i)
	ok(run.gold == g0, "金币不动")
	ok(run.party[0].broken.has("plate"), "板甲碎了")
	ok(int(run.party[0].xp) == xp0 + 14, "经验+14")

func t_stump_xp() -> void:
	var run := fresh()
	strip(run)
	var g0: int = run.gold
	var xp0: int = int(run.party[0].get("xp", 0))
	var plan := open(run, "thunder_stump")
	var i := idx(plan, "绕开练步")
	ok(i >= 0 and int(plan[i].ops.xp_all) == 10, "计划经验 10")
	ok(plan[i].has("disable") and str(plan[i].disable.part) == "leg", "脚残疾")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(not res.is_empty() and res.has("disable"), "选中并残疾生效")
	ok(run.gold == g0, "金币不动")
	var hit := false
	for u in run.party:
		if u.disabled.has("leg"):
			hit = true
	ok(hit, "脚残了")
	ok(int(run.party[0].xp) == xp0 + 10, "经验+10")

func t_crypt_relic() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "crypt_lock")
	var i := idx(plan, "硬撞取匣")
	ok(i >= 0 and plan[i].relics.size() == 1 and plan[i].has("broke"), "计划遗物+碎甲")
	var rid: String = str(plan[i].relics[0])
	Rw.choose_event(run, i)
	ok(run.relics.has(rid), "拿到遗物")
	ok(run.gold == g0, "金币不动")
	ok(run.party[0].broken.has("plate"), "板甲碎了")

func t_choir_xp() -> void:
	var run := fresh()
	strip(run)
	var g0: int = run.gold
	var xp0: int = int(run.party[0].get("xp", 0))
	var plan := open(run, "dust_choir")
	var i := idx(plan, "捂耳悟声")
	ok(i >= 0 and int(plan[i].ops.xp_all) == 12, "计划经验 12")
	ok(plan[i].has("disable") and str(plan[i].disable.part) == "head", "头残疾")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(not res.is_empty() and res.has("disable"), "选中并残疾生效")
	ok(run.gold == g0, "金币不动")
	var hit := false
	for u in run.party:
		if u.disabled.has("head"):
			hit = true
	ok(hit, "头残了")
	ok(int(run.party[0].xp) == xp0 + 12, "经验+12")
