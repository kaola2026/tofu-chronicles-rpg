## shop-piece-mend:商店按件部分修理。去掉破损、留下凹痕;价吃已有店价倍率。
extends RefCounted

const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Sc = preload("res://view/screens.gd")
const D = preload("res://view/desc.gd")

const NAMES := ["t_piece_mend", "t_no_mend_without_break", "t_mend_price_relics", "t_mend_sandbox"]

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

func _offers(stock: Array) -> Array:
	var out := []
	for i in stock.size():
		if stock[i].kind == "repair":
			out.append(i)
	return out

func t_piece_mend() -> void:
	var run := Run.new_run("hero", "normal", 5)
	var u: Dictionary = run.party[0]
	u.equip = ["leather", "helm"]
	u.broken = {"leather": true, "helm": true}
	u.dented = {"plate": true}
	run.gold = 100
	ok(C.armor(db, u, "torso") == 0 and C.armor(db, u, "head") == 0, "破损甲不护身")
	var stock := Rw.shop_stock(run, "mend1")
	run.pending = {"type": "shop", "stock": stock}
	var reps := _offers(stock)
	ok(reps.size() == 2, "两件破损各一条修理")
	var each := int(db.run.shop.price.repair_each)
	ok(reps.all(func(i): return int(stock[i].price) == each and stock[i].uid == u.id), "无遗物时每件 %d 金" % each)
	var leather := -1
	for i in reps:
		if stock[i].id == "leather":
			leather = i
	var shown: Array = Sc.shop(run)
	var blob := str(shown)
	ok("部分修理" in blob and "皮甲" in blob and "铁盔" in blob and "去掉破损,凹痕还在" in blob, "价签写明按件部分修")
	ok("破损:皮甲,铁盔" in blob, "商店能看见破损")
	var g0: int = run.gold
	ok(leather >= 0 and Rw.buy(run, leather), "买得下皮甲这一件")
	ok(not u.broken.has("leather") and u.dented.has("leather") and u.broken.has("helm") and u.dented.has("plate"), "皮甲去破损留凹痕,铁盔和别的凹痕不动")
	ok(C.armor(db, u, "torso") == 2 and C.armor(db, u, "head") == 0, "修好的皮甲重新护住躯干,破损铁盔仍不护头")
	ok(run.gold == g0 - each, "只扣这一件的钱")
	var msg := Sc.mend_result(run, stock[leather], g0)
	ok("皮甲" in msg and "凹痕还在" in msg and "破损已去掉" in msg, "结果文案写明凹痕还在")
	var after: Array = Sc.shop(run, msg)
	var after_blob := str(after)
	ok("凹痕:板甲,皮甲" in after_blob and "破损:铁盔" in after_blob, "买完当场能看见甲状态")
	ok(after[2].any(func(o): return str(o.text).contains("铁盔") and str(o.text).contains("%d金" % each) and not bool(o.get("off", false))), "铁盔仍可买")
	ok(after[2].any(func(o): return str(o.text).begins_with("已售") and str(o.text).contains("皮甲")), "买过的皮甲标成已售")
	var ev := []
	ok(C.pry(db, ev, u, "torso") == "leather" and u.broken.has("leather") and C.armor(db, u, "torso") == 0, "留下的凹痕仍能被撬,甲又不再护身")
	var camp := Run.new_run("hero", "normal", 5)
	camp.party[0].broken = {"leather": true}
	camp.pending = {"type": "camp"}
	camp.phase = "camp"
	var line := D.result(camp, Rw.camp(camp, "repair"))
	ok("留下凹痕" in line and "敲平" not in line, "营地文案不再把商店说成敲平凹痕")

func t_no_mend_without_break() -> void:
	var run := Run.new_run("hero", "normal", 5)
	var u: Dictionary = run.party[0]
	u.equip = ["leather", "helm"]
	u.broken = {}
	u.dented = {"leather": true}
	ok(not Rw.shop_stock(run, "dent").any(func(it): return it.kind == "repair"), "只有凹痕、没有破损时不卖修")
	run.gold = 40
	run.pending = {"type": "shop", "stock": [{"kind": "repair", "id": "leather", "uid": u.id, "price": 8}]}
	ok(not Rw.buy(run, 0) and run.gold == 40 and u.dented.has("leather") and u.broken.is_empty(), "已经不破损时买修失败,不扣钱")
	ok(not Sc.shop(run)[2].any(func(o): return str(o.text).contains("部分修理")), "下架后界面不再列出这件修")
	u.broken = {"helm": true}
	var stock := Rw.shop_stock(run, "one")
	var reps := _offers(stock)
	ok(reps.size() == 1 and stock[reps[0]].id == "helm", "只给破损的铁盔上架,凹痕皮甲不卖修")

func t_mend_price_relics() -> void:
	var base := int(db.run.shop.price.repair_each)
	var run := Run.new_run("hero", "normal", 5)
	var u: Dictionary = run.party[0]
	u.broken = {"leather": true}
	ok(Rw.piece_mend_price(run) == base, "无遗物按 repair_each")
	run.relics = ["mend_ring"]
	ok(Rw.piece_mend_price(run) == base, "勤修戒不改商店修价")
	ok(Rw.repair_cap(run) == int(db.run.camp.repair_pieces) + 1, "勤修戒仍只加营地手工件数")
	var up := roundi(float(base) * float(db.relics.greedy_purse.hooks.shop_price_mult))
	run.relics = ["greedy_purse"]
	ok(Rw.piece_mend_price(run) == up and up > base, "贪金袋把修价打成 %d" % up)
	var stock := Rw.shop_stock(run, "gp")
	run.pending = {"type": "shop", "stock": stock}
	var reps := _offers(stock)
	ok(reps.size() == 1 and int(stock[reps[0]].price) == up, "货架上的修价就是涨过后的")
	var blob := str(Sc.shop(run))
	ok(("%d金" % up) in blob and "贪金袋" in blob and "店价×1.5" in blob and "部分修理" in blob, "价签和店价代价写在一起")
	run.relics = ["greedy_purse", "mend_ring"]
	ok(Rw.piece_mend_price(run) == up, "两件都在时修价仍只吃贪金袋")

func t_mend_sandbox() -> void:
	ok(str(db.config.version) == "dent-tell", "版本是 dent-tell")
	var start: Array = Sc.start("hero", "normal")
	ok(start[2].any(func(o): return str(o.get("key", "")) == "mend_sandbox" and str(o.text).contains("修理沙盒")), "开局有修理沙盒")
	ok(str(start[1]).contains("dent-tell"), "开局写出版本")
	var run := Run.new_run("hero", "normal", 7)
	Run.apply_relic_kit(run, "relic_sandbox_kit")
	Rw.open_mend_shop(run)
	var u: Dictionary = run.party[0]
	ok(run.phase == "shop" and u.broken.has("leather") and u.broken.has("helm") and "leather" in u.equip and "helm" in u.equip, "沙盒直接带着两件破损甲")
	var up := Rw.piece_mend_price(run)
	var reps := _offers(run.pending.stock)
	ok(reps.size() == 2 and reps.all(func(i): return int(run.pending.stock[i].price) == up), "沙盒两条修,价都是遗物后的 %d" % up)
	var blob := str(Sc.shop(run, "皮甲和铁盔是破的。按件修只去掉破损,凹痕还在。价签已吃遗物店价。"))
	ok("部分修理" in blob and "皮甲" in blob and "铁盔" in blob and "凹痕还在" in blob, "沙盒商店看得到按件修")
	ok("贪金袋" in blob and "店价×1.5" in blob and ("%d金" % up) in blob, "沙盒价签吃贪金袋")
