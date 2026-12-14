## dent-tell:准星桩 / 负重桩 / 营地砧 / 焦油堆。每个选项都有可见代价。
extends RefCounted

const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Ev = preload("res://core/events.gd")
const RB = preload("res://core/run_battle.gd")
const Sc = preload("res://view/screens.gd")
const D = preload("res://view/desc.gd")

const NEW := ["exec_sight", "weight_post", "camp_anvil", "pitch_pile"]
const NAMES := ["t_version_and_copy", "t_sight_pull", "t_sight_stow", "t_weight_drop", "t_weight_load", "t_camp_mend", "t_camp_leave", "t_pitch_light", "t_pitch_shovel"]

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
		u.plated = null
		u.slow = false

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
		if id == "pitch_pile":
			ok(str(db.events[id].text).contains("湿") and str(db.events[id].text).contains("湿仍标湿"), "焦油正文标湿")
	ok(db.events.exec_sight.name == "准星桩" and db.events.weight_post.name == "负重桩", "准星和负重")
	ok(db.events.camp_anvil.name == "营地砧" and db.events.pitch_pile.name == "焦油堆", "砧和焦油")

func t_sight_pull() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "exec_sight")
	var i := idx(plan, "拉准")
	ok(is_equal_approx(float(plan[i].ops.exec), 0.6) and plan[i].dent.equip == "plate", "窗口+0.6,凹板甲")
	ok(not plan[i].has("expose") and not plan[i].has("mud"), "拉准不破绽不铺泥")
	var shown := line(run, i)
	ok(shown.contains("破绽窗口") and shown.contains("板甲") and shown.contains("受损"), "按钮写窗口和凹甲 " + shown)
	Rw.choose_event(run, i)
	ok(run.party[0].dented.has("plate") and not run.party[0].broken.has("plate"), "板甲凹了还能挡")
	ok(is_equal_approx(float(run.boon.get("exec", 0)), 0.6), "记下处决窗口")
	ok(C.armor(db, run.party[0], "torso") > 0, "凹甲仍护身")
	var fight := battle(run)
	ok(is_equal_approx(float(fight.get("exec_extra", 0)), 0.6), "进场窗口加时")
	var bare := fresh()
	strip(bare)
	var pb := open(bare, "exec_sight")
	ok(pb[idx(pb, "拉准")].off and not pb[idx(pb, "收准")].off, "没有完好甲不能拉,收准仍可")

func t_sight_stow() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "exec_sight")
	var i := idx(plan, "收准")
	ok(int(plan[i].ops.gold) == -13 and int(plan[i].mud) == 3, "付钱,3 格泥")
	ok(not plan[i].has("dent") and float(plan[i].ops.get("exec", 0)) == 0.0, "收准不凹甲不加窗口")
	var shown := line(run, i)
	ok(shown.contains("金币-13") and shown.contains("泥"), "按钮写金和泥 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 - 13 and not run.has("boon"), "扣钱,不加窗口")
	ok(not run.party[0].dented.has("plate"), "甲完好")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 3 and count_fire(s) == 0, "前方泥,没有火")
	var poor := fresh()
	poor.gold = 5
	var pp := open(poor, "exec_sight")
	ok(pp[idx(pp, "收准")].off and not pp[idx(pp, "拉准")].off, "钱不够不能收,拉准仍可")

func t_weight_drop() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "weight_post")
	var i := idx(plan, "卸重")
	ok(int(plan[i].ops.light) == 18 and plan[i].expose[0] == "hero", "变轻 18,领队破绽")
	ok(not plan[i].has("slow"), "卸重不失速")
	var shown := line(run, i)
	ok(shown.contains("轻") and shown.contains("破绽"), "按钮写轻和破绽 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.boon.get("light", 0)) == 18 and run.mark.expose.has("hero"), "记下轻和破绽")
	ok(C.armor(db, run.party[0], "torso") == 4, "卸重不伤甲")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "exposed"), "进场破绽")
	ok(not run.has("boon") or int(run.get("boon", {}).get("light", 0)) == 0, "进场后轻许诺用掉")

func t_weight_load() -> void:
	var run := fresh()
	strip(run)
	# make hero lightest
	for u in run.party:
		u.equip = ["plate", "helm", "iron"]
	run.party[0].equip = []
	var g0: int = run.gold
	var plan := open(run, "weight_post")
	var i := idx(plan, "负重")
	ok(str(plan[i].slow) == "hero" and int(plan[i].ops.gold) == 14, "最轻的人失速,+14金")
	ok(not plan[i].has("expose") and int(plan[i].ops.get("light", 0)) == 0, "负重不破绽不变轻")
	var shown := line(run, i)
	ok(shown.contains("失速") and shown.contains("金币+14"), "按钮写失速和金 " + shown)
	Rw.choose_event(run, i)
	ok(bool(run.party[0].slow) and int(run.gold) == g0 + 14, "失速记下,金币到账")
	var fight := battle(run)
	ok(bool(unit(fight, "hero").get("slow", false)), "进场仍失速")

func t_camp_mend() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["leather"]
	run.party[0].broken = {"leather": true}
	run.party[0].dented = {"leather": true}
	var hp0: int = int(run.party[0].hp)
	var plan := open(run, "camp_anvil")
	var i := idx(plan, "营地修")
	ok(plan[i].mended.uid == "hero" and plan[i].mended.equip == "leather" and int(plan[i].mud) == 2, "修皮甲,2 格泥")
	ok(not plan[i].has("expose") and float(plan[i].ops.get("heal_ratio", 0)) == 0.0, "营地修不破绽不回血")
	var shown := line(run, i)
	ok(shown.contains("皮甲") and shown.contains("完好") and shown.contains("泥"), "按钮写完好和泥 " + shown)
	Rw.choose_event(run, i)
	ok(not run.party[0].broken.has("leather") and not run.party[0].dented.has("leather"), "破损和凹痕都敲平")
	ok(int(run.party[0].hp) == hp0, "本格不回血")
	ok(C.armor(db, run.party[0], "torso") == 2, "皮甲又能挡")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "mud") == 2, "前方泥")
	var bare := fresh()
	strip(bare)
	var none := open(bare, "camp_anvil")
	ok(none[idx(none, "营地修")].off and not none[idx(none, "不修走")].off, "没有破甲不能修,不修走仍可")

func t_camp_leave() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	run.party[0].broken = {"plate": true}
	var g0: int = run.gold
	var plan := open(run, "camp_anvil")
	var i := idx(plan, "不修走")
	ok(int(plan[i].ops.gold) == -9 and int(plan[i].ice) == 2, "付钱结冰")
	ok(not plan[i].has("mended") and not plan[i].has("mud"), "不修不敲甲不铺泥")
	var shown := line(run, i)
	ok(shown.contains("金币-9") and shown.contains("冰"), "按钮写金和冰 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 - 9 and run.party[0].broken.has("plate"), "扣钱,甲仍破")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_type(s, "ice") == 2 and count_type(s, "mud") == 0, "前方冰,没有泥")
	var poor := fresh()
	strip(poor)
	poor.gold = 5
	poor.party[0].equip = ["leather"]
	poor.party[0].broken = {"leather": true}
	var pp := open(poor, "camp_anvil")
	ok(pp[idx(pp, "不修走")].off and not pp[idx(pp, "营地修")].off, "钱不够不能走,有破甲仍可修")

func t_pitch_light() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var plan := open(run, "pitch_pile")
	var i := idx(plan, "点焦油")
	ok(int(plan[i].fire) == 5 and int(plan[i].ops.kindle) == 1, "5 格火,自燃")
	ok(not plan[i].has("wet"), "点焦油不湿")
	var shown := line(run, i)
	ok(shown.contains("火焰") and shown.contains("自燃") and not shown.contains("电"), "按钮写火和自燃 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.mark.fire) == 5 and bool(run.boon.get("kindle", false)), "记下火和自燃")
	ok(C.armor(db, run.party[0], "torso") == 4, "点焦油不伤甲")
	var s := grid()
	RB.apply_mark(run, s, db)
	ok(count_fire(s) == 5, "前方 5 格火焰")
	var fight := battle(run)
	ok(bool(fight.get("kindle", false)), "进场会自燃")

func t_pitch_shovel() -> void:
	var run := fresh()
	strip(run)
	run.party[0].equip = ["plate"]
	var g0: int = run.gold
	var plan := open(run, "pitch_pile")
	var i := idx(plan, "铲焦油")
	ok(int(plan[i].ops.gold) == -11 and plan[i].wet[0] == "hero", "付钱,领队湿")
	ok(not plan[i].has("fire") and int(plan[i].ops.get("kindle", 0)) == 0, "铲开不放火不自燃")
	var shown := line(run, i)
	ok(shown.contains("金币-11") and shown.contains("湿身") and not shown.contains("电"), "按钮写金和湿 " + shown)
	Rw.choose_event(run, i)
	ok(int(run.gold) == g0 - 11 and run.mark.wet[0] == "hero", "扣钱,记下湿")
	ok(not run.has("boon") or not bool(run.boon.get("kindle", false)), "不自燃")
	ok(C.armor(db, run.party[0], "torso") == 4, "铲开不伤甲")
	var fight := battle(run)
	ok(C.has(fight, unit(fight, "hero"), "wet") and not bool(fight.get("kindle", false)), "进场湿身,不自燃")
	var poor := fresh()
	poor.gold = 5
	var pp := open(poor, "pitch_pile")
	ok(pp[idx(pp, "铲焦油")].off and not pp[idx(pp, "点焦油")].off, "钱不够不能铲,点仍可")
