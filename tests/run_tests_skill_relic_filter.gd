## 角色页:遗物按 hook 侧面过滤到技能(纯函数)。
extends RefCounted

const Db = preload("res://core/db.gd")
const D = preload("res://view/desc.gd")

const NAMES := ["t_bolt_lightning", "t_heal_leaf", "t_strike_melee", "t_shop_excluded", "t_owned_filter"]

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

func t_bolt_lightning() -> void:
	ok(D.relic_affects_skill("chain", "bolt"), "连锁避雷针影响雷击")
	ok(D.relic_affects_skill("storm_glass", "bolt"), "风暴玻璃影响雷击")
	ok(not D.relic_affects_skill("chain", "heal"), "连锁避雷针不影响治愈")
	ok(not D.relic_affects_skill("chain", "strike"), "连锁避雷针不影响重击")

func t_heal_leaf() -> void:
	ok(D.relic_affects_skill("leaf", "heal"), "生命之叶影响治愈")
	ok(not D.relic_affects_skill("leaf", "bolt"), "生命之叶不影响雷击")
	ok(not D.relic_affects_skill("leaf", "strike"), "生命之叶不影响重击")

func t_strike_melee() -> void:
	ok(D.relic_affects_skill("fang", "strike"), "吸血牙影响近战")
	ok(D.relic_affects_skill("drum", "strike"), "战鼓助跑影响近战")
	ok(D.relic_affects_skill("caliper", "strike"), "破绽卡尺技巧影响物理技")
	ok(not D.relic_affects_skill("fang", "bolt"), "吸血牙不影响雷击")
	ok(D.relic_affects_skill("ram", "strike"), "攻城锤击退影响近战推")
	ok(D.relic_affects_skill("shear", "wind"), "裂风影响风推")
	ok(not D.relic_affects_skill("shear", "heal"), "裂风不影响治愈")

func t_shop_excluded() -> void:
	# 商店/营地类不该挂在技能上
	var shop_ids: Array = []
	for rid in db.relics:
		if rid.begins_with("_"):
			continue
		var h: Dictionary = db.relics[rid].get("hooks", {})
		if h.has("shop_price_mult") or h.has("bell_shop") or h.has("gold_gain_mult") or h.has("camp_sip"):
			shop_ids.append(rid)
	ok(not shop_ids.is_empty(), "有商店/营地遗物样本")
	for rid in shop_ids:
		ok(not D.relic_affects_skill(str(rid), "strike"), "%s 不应影响重击" % db.relics[rid].name)
		ok(not D.relic_affects_skill(str(rid), "bolt"), "%s 不应影响雷击" % db.relics[rid].name)
		ok(not D.relic_affects_skill(str(rid), "heal"), "%s 不应影响治愈" % db.relics[rid].name)

func t_owned_filter() -> void:
	var owned: Array = ["chain", "leaf", "greedy_purse", "fang", "caliper"]
	# greed_bag may not exist - filter existing
	owned = owned.filter(func(id): return db.relics.has(id))
	var for_bolt: Array = D.relics_for_skill(owned, "bolt")
	ok("chain" in for_bolt, "雷击相关含连锁")
	ok(not ("leaf" in for_bolt), "雷击相关不含叶")
	ok(not ("fang" in for_bolt), "雷击相关不含牙")
	var for_heal: Array = D.relics_for_skill(owned, "heal")
	ok("leaf" in for_heal and for_heal.size() == 1, "治愈只剩叶")
	var for_strike: Array = D.relics_for_skill(owned, "strike")
	ok("fang" in for_strike and "caliper" in for_strike, "重击含牙与卡尺")
	ok(not ("chain" in for_strike), "重击不含连锁")
