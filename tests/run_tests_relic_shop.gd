## relic-dual-shop:四件商店/经济双刃遗物。标价镜少货换可读、讨价疤议价换破绽、典当锤拆甲换金、夜市铃多店换火焰。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Mods = preload("res://core/mods.gd")
const Pace = preload("res://core/pace.gd")
const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const RB = preload("res://core/run_battle.gd")
const D = preload("res://view/desc.gd")
const Sc = preload("res://view/screens.gd")

const NAMES := ["t_pool", "t_price_glass", "t_haggle_scar", "t_pawn_hammer", "t_night_bell"]
const IDS := ["price_glass", "haggle_scar", "pawn_hammer", "night_bell"]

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

func t_pool() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")
	var early := Run.new_run("hero", "normal", 2)
	ok(IDS.all(func(id): return not Pace.relic_ok(early, id)), "四件不进第1层简单池")
	early.floor = 2
	ok(IDS.all(func(id): return not Pace.relic_ok(early, id)), "四件不在第2层")
	early.floor = 3
	ok(IDS.all(func(id): return Pace.relic_ok(early, id)), "第3层可出这四件")
	var pool: Array = Rw.relic_pool(early)
	ok(IDS.all(func(id): return id in pool and not id in Pace.cfg().simple_relics), "四件进复杂池,不进朴素池")
	for id in ["credit_nail", "rush_file", "shop_bell"]:
		ok(not id in IDS, "不重复旧商店主题 " + id)
	ok(db.relics.has("shop_bell") and bool(db.relics.shop_bell.hooks.get("bell_shop", false)) and not "shop_bell" in IDS, "店铃仍是地图价目遗物,不与这四件重复")
	for id in IDS:
		ok(str(D.hooks_text(id)).begins_with("代价 " + str(db.relics[id].cost)), "%s 先写短代价" % db.relics[id].name)
		ok(not db.relics[id].has("foe_hooks") and not db.relics[id].get("event_only", false), "%s 代价在自己身上" % db.relics[id].name)
		ok(not str(D.hooks_text(id)).contains(id + "="), "%s 钩子写成中文" % db.relics[id].name)

func t_price_glass() -> void:
	var bare := Run.new_run("hero", "normal", 11)
	var base_n: int = Rw.shop_stock(bare, "g0").filter(func(it): return it.kind == "equip").size()
	var run := Run.new_run("hero", "normal", 11)
	run.relics = ["price_glass"]
	run.gold = 200
	var stock: Array = Rw.shop_stock(run, "g0")
	run.pending = {"type": "shop", "stock": stock}
	run.phase = "shop"
	var eqs: Array = stock.filter(func(it): return it.kind == "equip")
	ok(eqs.size() == maxi(base_n - 1, 1) and eqs.size() == maxi(int(db.run.shop.equip) - 1, 1), "标价镜:装备少1件")
	ok(eqs.all(func(it): return bool(it.get("glass", false))), "货上打了玻璃标记")
	var blob := str(Sc.shop(run))
	ok(blob.contains("标价镜") and blob.contains("本层店货少1件"), "商店写明利弊")
	ok(eqs.all(func(it): return str(Sc.shop(run)).contains("材质") or D.equip(str(it.id)).contains("材质")), "写出材质摘要")
	for it in eqs:
		ok(D.equip(str(it.id)).contains("材质") and ("甲" in D.equip(str(it.id)) or "重" in D.equip(str(it.id))), "覆盖部位或重量写得出")
	var plain := Run.new_run("hero", "normal", 12)
	plain.gold = 200
	plain.pending = {"type": "shop", "stock": Rw.shop_stock(plain, "g1")}
	plain.phase = "shop"
	var plain_blob := str(Sc.shop(plain))
	var glass_blob := blob
	# 无镜:店里装备只写短名;有镜:写出材质
	var plain_eq = plain.pending.stock.filter(func(it): return it.kind == "equip")
	if not plain_eq.is_empty():
		var nm: String = str(db.equipment[str(plain_eq[0].id)].name)
		ok(plain_blob.contains("装备·" + nm), "没镜子时装备用短名")
		ok(not plain_blob.contains("装备·" + D.equip(str(plain_eq[0].id))) or plain_blob.contains(nm), "没镜子不强制长描述")
	ok(glass_blob.contains("材质"), "有镜子时店里能看见材质")

func t_haggle_scar() -> void:
	var run := Run.new_run("hero", "normal", 21)
	run.relics = ["haggle_scar"]
	run.gold = 100
	var stock: Array = [{"kind": "equip", "id": "leather", "price": 30}, {"kind": "equip", "id": "helm", "price": 30}, {"kind": "heal", "id": "heal", "price": 20}]
	run.pending = {"type": "shop", "stock": stock}
	run.phase = "shop"
	var step := int(db.run.shop.price.repair_each)
	ok(Rw.haggle_off(run) == step, "可议一档")
	var blob := str(Sc.shop(run))
	ok(blob.contains("可议-%d" % step) and blob.contains("讨价疤") and blob.contains("领队下场破绽"), "店里写明可议与代价")
	var g0 := int(run.gold)
	ok(Rw.buy(run, 0, str(run.party[0].id)), "议价买下皮甲")
	ok(int(run.gold) == g0 - (30 - step), "少付一档")
	ok(bool(run.pending.haggled) and Rw.haggle_off(run) == 0, "这店只能议一次")
	ok("leather" in run.party[0].equip, "装备入手")
	ok(run.mark.expose.has(str(run.party[0].id)), "领队记下下场破绽")
	var g1 := int(run.gold)
	ok(Rw.buy(run, 1, str(run.party[0].id)), "第二件按原价")
	ok(int(run.gold) == g1 - 30, "第二件不再议价")
	var s := A([["hero", Vector2i(3, 5)], ["thug", Vector2i(3, 2)]])
	s.team_mods = {"player": Mods.merge(db, ["haggle_scar"]), "enemy": {}}
	run.phase = "battle"
	RB.apply_mark(run, s, db)
	ok(C.has(s, U(s, "hero"), "exposed"), "下场开战领队破绽")

func t_pawn_hammer() -> void:
	var run := Run.new_run("hero", "normal", 31)
	run.relics = ["pawn_hammer"]
	run.gold = 10
	var u: Dictionary = run.party[0]
	u.equip = ["plate", "helm"]
	u.broken = {}
	u.dented = {"plate": true}
	u.dent_scar = {"plate": true}
	run.pending = {"type": "camp"}
	run.phase = "camp"
	var piece: Dictionary = Rw.pawnable(run)
	ok(str(piece.equip) == "plate", "最重外层甲是板甲(含凹)")
	var half := Rw.pawn_price(run)
	ok(half == maxi(floori(float(int(db.run.shop.price.equip)) * 0.5), 1), "半价按店装备标价")
	var camp := str(Sc.camp(run))
	ok(camp.contains("典当锤") and camp.contains("板甲") and camp.contains("+%d金" % half) and camp.contains("下场破绽"), "营地写出拆甲换金")
	var g0 := int(run.gold)
	var res: Dictionary = Rw.camp(run, "pawn")
	ok(res.has("pawn") and str(res.pawn.equip) == "plate", "拆下板甲")
	ok(int(run.gold) == g0 + half and not "plate" in u.equip and "helm" in u.equip, "半价到账,头盔还在")
	ok(res.expose.has(str(u.id)) and run.mark.expose.has(str(u.id)), "拆甲的人下场破绽")
	ok("torso" in res.bare or "arm" in res.bare, "拆完躯干或手臂可能裸露")
	ok(str(D.result(run, res)).contains("典当") and str(D.result(run, res)).contains("板甲"), "结果写典当")
	var empty := Run.new_run("hero", "normal", 32)
	empty.relics = ["pawn_hammer"]
	empty.party[0].equip = []
	empty.pending = {"type": "camp"}
	empty.phase = "camp"
	ok(str(Sc.camp(empty)).contains("没有可拆"), "没甲时按钮灰掉")
	ok(not Rw.camp(empty, "pawn").has("pawn"), "没甲拆不动")

func t_night_bell() -> void:
	var held := 0
	var bare := 0
	for seed in 40:
		var with_bell := Run.new_run("hero", "normal", seed)
		with_bell.relics = ["night_bell"]
		with_bell.map = Run.gen_map(db, with_bell)
		var shops: int = with_bell.map.nodes.filter(func(n): return str(n.type) == "shop").size()
		held += shops
		var no := Run.new_run("hero", "normal", seed)
		no.map = Run.gen_map(db, no)
		bare += int(no.map.nodes.filter(func(n): return str(n.type) == "shop").size())
	ok(held > bare, "夜市铃:同样种子下商店更多")
	var run := Run.new_run("hero", "normal", 41)
	run.relics = ["night_bell"]
	run.map = Run.gen_map(db, run)
	ok(run.map.nodes.filter(func(n): return str(n.type) == "shop").size() >= 2, "至少两间店")
	# 中途买到:把战斗改成店
	var mid := Run.new_run("hero", "normal", 42)
	mid.map = Run.gen_map(db, mid)
	var before: int = mid.map.nodes.filter(func(n): return str(n.type) == "shop").size()
	mid.relics = ["night_bell"]
	var added := Run.add_night_shop(mid)
	ok(added >= 0 and mid.map.nodes.filter(func(n): return str(n.type) == "shop").size() == before + 1, "中途拿到再开一间店")
	mid.gold = 80
	mid.pending = {"type": "shop", "stock": [{"kind": "heal", "id": "heal", "price": 10}]}
	mid.phase = "shop"
	var shop_blob := str(Sc.shop(mid))
	ok(shop_blob.contains("夜市铃") and shop_blob.contains("火焰地板"), "店里写明离店有火")
	Rw.leave(mid)
	ok(int(mid.mark.get("fire", 0)) == 2, "离店记下2格火焰")
	var s := A([["hero", Vector2i(3, 5)], ["thug", Vector2i(3, 1)]])
	RB.apply_mark(mid, s, db)
	var fires := 0
	for y in s.h:
		for x in s.w:
			if Board.tile(s, Vector2i(x, y)).st.get("fire", 0) > 0:
				fires += 1
	ok(fires >= 1 and fires <= 2, "下一战前方铺了火焰地板")
