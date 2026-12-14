## camp-relic-swap:营地免费换遗物(丢掉最近一件抽新,本次不休息)。
extends RefCounted

const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Sc = preload("res://view/screens.gd")
const D = preload("res://view/desc.gd")

var t: Object
var db: Dictionary

func run(main: Object) -> void:
	t = main
	db = Db.get_data()
	var before: int = t.fails
	t_swap()
	print(("PASS " if t.fails == before else "FAIL ") + "t_swap")

func ok(c: bool, m: String) -> void:
	t.check(c, m)

func t_swap() -> void:
	# 版本仍是 main 的 dent-tell；不在这里改 config.version（大量套件锁着它）。
	ok(db.run.camp.get("relic_swap", false) == true, "camp.relic_swap 开")

	var run := Run.new_run("hero", "normal", 7)
	run.relics = ["rush_file", "blood_bag"]
	run.gold = 99
	run.party[0].hp = 5
	run.pending = {"type": "camp"}
	run.phase = "camp"
	var g0 := int(run.gold)
	var hp0 := int(run.party[0].hp)
	var res: Dictionary = Rw.camp(run, "swap")
	ok(res.get("swapped", false) == true, "换成功")
	ok(str(res.get("dropped", "")) == "blood_bag", "丢掉最近一件 blood_bag")
	ok(str(res.get("gained", "")) != "", "抽到新遗物")
	ok(str(res.get("gained", "")) != "blood_bag" or run.relics.count("blood_bag") == 1, "不是无操作")
	ok(int(run.gold) == g0, "金币不变")
	ok(int(run.party[0].hp) == hp0, "HP不变")
	ok(not ("blood_bag" in run.relics) or str(res.gained) == "blood_bag", "旧 blood_bag 已不在(除非抽回同名)")
	ok(str(res.get("gained", "")) in run.relics, "新遗物在包里")
	ok("rush_file" in run.relics, "更早的遗物仍在")
	var text := D.result(run, res)
	ok(text.contains("换遗物") or text.contains("失去遗物"), "结果文案提到换/失去遗物")

	var empty := Run.new_run("hero", "normal", 8)
	empty.relics = []
	empty.pending = {"type": "camp"}
	empty.phase = "camp"
	var r2: Dictionary = Rw.camp(empty, "swap")
	ok(r2.get("swapped", false) == false, "无遗物换失败")

	var ui := Run.new_run("hero", "normal", 9)
	ui.relics = ["tar_pot"]
	ui.pending = {"type": "camp"}
	ui.phase = "camp"
	var ui_text := str(Sc.camp(ui))
	ok(ui_text.contains("换遗物"), "有遗物时营地列出换遗物")
	ok(ui_text.contains("四选一") or ui_text.contains("三选一"), "选一标题随选项数")

	var bare := Run.new_run("hero", "normal", 10)
	bare.relics = []
	bare.pending = {"type": "camp"}
	bare.phase = "camp"
	ok(not str(Sc.camp(bare)).contains("换遗物"), "无遗物时不列换遗物")
