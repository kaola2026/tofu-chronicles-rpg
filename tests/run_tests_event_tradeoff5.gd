## event-tradeoff-5:冰钉营 / 泥火岸 / 漏水遗物袋 / 外层摊。每个选项都有代价,并进甲、破绽、湿火泥冰。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Ev = preload("res://core/events.gd")
const RB = preload("res://core/run_battle.gd")
const Sc = preload("res://view/screens.gd")
const D = preload("res://view/desc.gd")

const NEW := ["ice_stake", "ash_bank", "leak_pouch", "peel_stall"]
const NAMES := ["t_version_and_copy", "t_ice_crack", "t_ice_lie", "t_ash_mud", "t_ash_fire", "t_leak_drop", "t_leak_kick", "t_peel_layer", "t_peel_pay"]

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
	return RB.build(run, {"id": 81, "type": "battle"})

func unit(s: Dictionary, id: String):
	for u in s.units:
		if u.id == id:
			return u
	return null

func t_version_and_copy() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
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
		var view: Array = Sc.event(run)
		ok(view[0] == db.events[id].name, "旧界面标题 " + id)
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
	ok(db.events.ice_stake.name == "冰钉营" and db.events.ash_bank.name == "泥火岸", "冰钉和泥火")
	ok(db.events.leak_pouch.name == "漏水遗物袋" and db.events.peel_stall.name == "外层摊", "漏袋和外层")

func t_ice_crack() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "ice_stake")
	var i := idx(plan, "套甲")
	ok(plan[i].broke.equip == "plate" and not plan[i].off, "套甲写明板甲")
	var shown := line(run, i)
	ok(shown.contains("板甲") and shown.contains("甲脱落") and shown.contains("裸露") and shown.contains("冰"), "按钮写脱落和冰 " + shown)
	ok(shown.contains("躯干") and shown.contains("手"), "板甲盖住的部位写出来")
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].broken.has("plate") and C.armor(db, run.party[0], "torso") == 0, "板甲脱落,躯干不再挡")
	ok("torso" in C.bare_parts(db, run.party[0]) and "arm" in C.bare_parts(db, run.party[0]), "躯干和手裸露")
	ok(int(res.ice) == 4 and int(run.mark.ice) == 4, "记下 4 格冰")
	ok(str(D.result(run, res)).contains("甲脱落") and str(D.result(run, res)).contains("裸露"), "结果页写脱落和裸露")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "ice") == 4, "前方 4 格冰 %d" % count_type(s, "ice"))
	ok(not run.has("mark"), "冰用完就清")

func t_ice_lie() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var hp0 := int(run.party[0].hp)
	var plan := open(run, "ice_stake")
	var i := idx(plan, "躺上去")
	var shown := line(run, i)
	ok(shown.contains("HP-4") and shown.contains("破绽"), "躺上去写血和破绽 " + shown)
	ok(not plan[i].off, "躺上去不用甲")
	Rw.choose_event(run, i)
	ok(int(run.party[0].hp) == hp0 - 4, "全队先掉血")
	ok(not run.party[0].broken.has("plate") and C.armor(db, run.party[0], "torso") > 0, "甲还在,继续护身")
	var s := battle(run)
	var hero = unit(s, "hero")
	ok(C.has(s, hero, "exposed") and C.armor(db, hero, "torso") > 0, "下场破绽,甲仍然挡着")
	var clean := grid()
	var mark_run := fresh()
	strip(mark_run)
	mark_run.party[0].equip = ["plate"]
	open(mark_run, "ice_stake")
	Rw.choose_event(mark_run, idx(mark_run.pending.plan, "躺上去"))
	RB.apply_mark(mark_run, clean, db)
	ok(count_type(clean, "ice") == 0 and count_fire(clean) == 0, "躺上去不铺冰也不留火")

func t_ash_mud() -> void:
	var run := fresh()
	var plan := open(run, "ash_bank")
	var i := idx(plan, "踏泥")
	var shown := line(run, i)
	ok(shown.contains("泥") and shown.contains("湿身"), "踏泥写泥和湿 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(int(res.mud) == 4 and run.mark.wet[0] == "hero", "前方 4 格泥,领队湿")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 4 and count_fire(s) == 0, "泥 4 格,没有火")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "wet"), "领队进场湿身")

func t_ash_fire() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "ash_bank")
	var i := idx(plan, "踏火")
	var shown := line(run, i)
	ok(shown.contains("板甲") and shown.contains("受损") and shown.contains("火焰地板"), "踏火写凹甲和火 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].dented.has("plate") and not run.party[0].broken.has("plate"), "甲凹了,还没脱落")
	ok(C.armor(db, run.party[0], "torso") > 0, "凹甲仍然护身")
	ok(int(res.fire) == 3, "留下 3 格火")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_fire(s) == 3 and count_type(s, "mud") == 0, "火 3 格,没有泥")
	var bare := fresh()
	strip(bare)
	var pb := open(bare, "ash_bank")
	ok(pb[idx(pb, "踏火")].off and not pb[idx(pb, "踏泥")].off, "没有完好甲不能踏火,踏泥仍可走")

func t_leak_drop() -> void:
	var run := fresh()
	run.relics = ["anvil", "feather"]
	var plan := open(run, "leak_pouch")
	var i := idx(plan, "按进遗物")
	ok(str(plan[i].drop_relic) == "feather" and not plan[i].off, "按进最后一件")
	var shown := line(run, i)
	ok(shown.contains("猎杀羽") and shown.contains("失去遗物"), "按钮写明丢掉哪件 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.relics == ["anvil"] and str(res.drop_relic) == "feather", "猎杀羽没了,铁砧还在")
	ok(not run.has("mark"), "堵住袋口不湿也不破绽")
	ok(str(D.result(run, res)).contains("猎杀羽"), "结果页写失去的遗物")
	var empty := fresh()
	empty.relics = []
	var pe := open(empty, "leak_pouch")
	ok(pe[idx(pe, "按进遗物")].off and not pe[idx(pe, "踢翻")].off, "没有遗物不能按,踢翻仍可走")
	ok(line(empty, idx(pe, "按进遗物")).contains("没有可按进去的遗物"), "空袋写明按不进去")

func t_leak_kick() -> void:
	var run := fresh()
	run.relics = ["anvil"]
	var plan := open(run, "leak_pouch")
	var i := idx(plan, "踢翻")
	var shown := line(run, i)
	ok(shown.contains("湿身") and shown.contains("破绽"), "踢翻写湿和破绽 " + shown)
	Rw.choose_event(run, i)
	ok("anvil" in run.relics, "遗物还在")
	ok(run.mark.wet.size() == run.party.size() and run.mark.expose[0] == "hero", "全队湿,领队破绽")
	var s := battle(run)
	for u in s.units:
		if u.team == "player":
			ok(C.has(s, u, "wet"), u.name + " 进场湿身")
	var hero = unit(s, "hero")
	ok(C.has(s, hero, "exposed"), "领队进场破绽")
	var other := false
	for u2 in s.units:
		if u2.team == "player" and u2.id != "hero" and C.has(s, u2, "exposed"):
			other = true
	ok(not other, "只有领队破绽")

func t_peel_layer() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["leather", "plate"]
	run.party[0].dented = {"plate": true}
	var plan := open(run, "peel_stall")
	var i := idx(plan, "撬外层")
	ok(plan[i].peeled.equip == "plate" and str(plan[i].inner) == "leather" and plan[i].expose[0] == "hero", "撬板甲,里层是皮甲,本人破绽")
	var shown := line(run, i)
	ok(shown.contains("板甲") and shown.contains("外层脱落") and shown.contains("皮甲") and shown.contains("破绽") and shown.contains("裸露"), "按钮写外层、里层和破绽 " + shown)
	var res: Dictionary = Rw.choose_event(run, i)
	ok(run.party[0].broken.has("plate") and not run.party[0].broken.has("leather"), "外层脱落,里层还在")
	ok(C.armor(db, run.party[0], "torso") == 2 and "arm" in C.bare_parts(db, run.party[0]), "躯干还有皮甲,手裸露")
	ok(str(D.result(run, res)).contains("外层脱落") and str(D.result(run, res)).contains("皮甲") and str(D.result(run, res)).contains("破绽"), "结果页写脱落、里层和破绽")
	var s := battle(run)
	var hero = unit(s, "hero")
	ok(C.has(s, hero, "exposed") and C.armor(db, hero, "torso") == 2, "进场破绽,躯干甲还在")
	ok("torso" in C.aim_parts(s, db, hero) and "arm" in C.aim_parts(s, db, hero), "破绽时躯干和手都能瞄")
	hero.st.erase("exposed")
	ok(not "torso" in C.aim_parts(s, db, hero) and "arm" in C.aim_parts(s, db, hero), "破绽一过,有甲的躯干瞄不到,裸露的手还在")
	var mate := fresh()
	strip(mate)
	mate.party[1].equip = ["leather", "plate"]
	mate.party[1].dented = {"plate": true}
	var pm := open(mate, "peel_stall")
	var j := idx(pm, "撬外层")
	ok(pm[j].peeled.uid == mate.party[1].id and pm[j].expose[0] == mate.party[1].id, "外层在同伴身上,破绽也打在他身上")
	ok(line(mate, j).contains(mate.party[1].name), "按钮写同伴的名字")

func t_peel_pay() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	run.party[0].dented = {"plate": true}
	var plan := open(run, "peel_stall")
	ok(plan[idx(plan, "撬外层")].off, "只有一层凹甲,没有里层,不能撬")
	var i := idx(plan, "不撬")
	var shown := line(run, i)
	ok(shown.contains("金币-12") and shown.contains("冰"), "不撬写金币和冰 " + shown)
	var g0 := int(run.gold)
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 - 12 and not run.party[0].broken.has("plate"), "付 12 金,甲还在")
	ok(C.armor(db, run.party[0], "torso") > 0, "没撬的甲继续护身")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "ice") == 3, "前方 3 格冰")
	var poor := fresh()
	poor.gold = 5
	strip(poor)
	var pp := open(poor, "peel_stall")
	ok(pp[idx(pp, "不撬")].off, "金币不够不能泼冰")
	ok(line(poor, idx(pp, "不撬")).contains("金币不足"), "按钮写金币不足")
