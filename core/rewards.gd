## 非战斗节点与奖励:宝箱/营地/商店/事件/Boss 掉落/招募/通关(孵蛋、解锁)。全部读 data/run.json 等。
extends RefCounted

const Db = preload("res://core/db.gd")
const Rng = preload("res://core/rng.gd")
const Run = preload("res://core/run.gd")
const Xp = preload("res://core/xp.gd")

static func _member(run: Dictionary, id: String):
	for u in run.party:
		if u.id == id:
			return u
	return null

static func relic_pool(run: Dictionary) -> Array:
	var db := Db.get_data()
	return db.relics.keys().filter(func(k): return not k.begins_with("_") and not k in run.relics and not db.relics[k].get("event_only", false))

## 带组队偏置的遗物抽取。已有同系 tags 时硬保证抽到同 tags（与商店第一件对齐，宝箱/战掉续拼图）。
static func give_random_relic(run: Dictionary, tag: String) -> String:
	var Bias = load("res://core/relic_bias.gd")
	var Pace = load("res://core/pace.gd")
	var db := Db.get_data()
	var w: Dictionary = Pace.filter_relic_weights(run, Bias.weights(run))
	if w.is_empty():
		return ""
	var owned_tags: Dictionary = Bias.owned_relic_tags(run)
	var pool: Dictionary = Bias.prefer_match(w, owned_tags)
	# 再滤一道:有同系候选时绝不回退全池(防 prefer_match 回归)。
	if not owned_tags.is_empty():
		var strict := {}
		for id in pool.keys():
			var ot: Array = db.relics.get(id, {}).get("tags", [])
			if ot.any(func(t): return int(owned_tags.get(t, 0)) > 0):
				strict[id] = pool[id]
		if not strict.is_empty():
			pool = strict
	var r = Rng.weighted(Rng.make(run.seed, "relic_" + tag), pool)
	if r == null or r == "":
		return ""
	run.relics.append(r)
	Run.note_relic(run, r)
	return r

## 进入非战斗节点:返回该节点的待选内容并设 phase。
static func enter(run: Dictionary, id: int) -> Dictionary:
	var prev := int(run.get("at", -1))
	if prev >= 0 and int(Run.node(run, prev).get("bait_to", -1)) == int(id):
		run.lane = str(Run.node(run, prev).get("bait_kind", "puddle"))
	var n: Dictionary = Run.node(run, id)
	run.at = id
	run.visited.append(id)
	var db := Db.get_data()
	var tag := "%d_%d" % [run.floor, id]
	match n.type:
		"battle", "elite", "boss":
			if str(n.type) == "battle" and int(run.get("skip_battle", 0)) > 0:
				run.skip_battle = int(run.skip_battle) - 1
				if int(run.skip_battle) <= 0:
					run.erase("skip_battle")
				run.pending = {}
				run.phase = "map"
				return {"skipped": id}
			return preload("res://core/run_battle.gd").build(run, n)
		"chest":
			var r := Rng.make(run.seed, "chest" + tag)
			var g: Array = db.run.gold.chest
			var gold := Run.gold_gain(run, r.randi_range(int(g[0]), int(g[1])))
			run.gold += gold
			var relic := give_random_relic(run, "chest" + tag) if r.randf() < float(db.run.chest_relic_chance) else ""
			run.pending = {"type": "chest", "gold": gold, "relic": relic}
			run.phase = "chest"
		"camp":
			for u in run.party:
				u.erase("poison")
			var tax := _blood_tax(run)
			run.pending = {"type": "camp"}
			if not tax.is_empty():
				run.pending.tax_hp = tax.hp
				run.pending.tax_cap = tax.cap
			run.phase = "camp"
		"shop":
			run.pending = {"type": "shop", "stock": shop_stock(run, tag)}
			run.phase = "shop"
		"event":
			var evs: Array = db.events.keys().filter(func(k): return not k.begins_with("_"))
			var eid: String = Rng.pick(Rng.make(run.seed, "event" + tag), evs)
			run.pending = {"type": "event", "id": eid, "plan": preload("res://core/events.gd").plan(run, eid)}
			run.phase = "event"
	return run.pending

static func leave(run: Dictionary) -> void:
	if str(run.get("phase", "")) == "shop":
		var fire_n := Run.hook_sum(run, "shop_fire")
		if fire_n > 0:
			var m := _mark(run)
			m.fire = maxi(int(m.get("fire", 0)), fire_n)
	run.pending = {}
	run.phase = "map"

## 全队破损装备件数(拆甲/碎裂/烧毁都记在 broken,战后不会自动修好)。
static func broken_count(run: Dictionary) -> int:
	var n := 0
	for u in run.party:
		n += u.broken.size()
	return n

## 修好全队破损装备(顺带敲平受损凹痕),返回 {uid: [装备id...]}。
static func repair_all(run: Dictionary) -> Dictionary:
	var out := {}
	for u in run.party:
		u.dented = {}
		u.dent_scar = {}
		if not u.broken.is_empty():
			out[u.id] = u.broken.keys()
			u.broken = {}
	return out

## 营地手工修理:按队伍顺序最多修 n 件破损装备;修好的仍是受损(凹痕,可被撬)。
## price>0 时每件先扣金币,不够就停。clear_dent 时敲平凹痕,甲恢复完好。
## free:急修锉,这一次不收铆钉加固的修理费,凹痕照留。
static func repair_some(run: Dictionary, n: int, price: int = 0, clear_dent: bool = false, free: bool = false) -> Dictionary:
	var out := {}
	for u in run.party:
		for e in u.broken.keys():
			if n <= 0:
				return out
			var piece := price
			if piece == 0 and not clear_dent and not free and Run.hook_flag(run, "stud_guard"):
				piece = stud_repair_price(run, u, str(e))
			if piece > 0 and int(run.gold) < piece:
				return out
			if piece > 0:
				run.gold = int(run.gold) - piece
			u.broken.erase(e)
			if not u.has("dented"):
				u.dented = {}
			if not u.has("dent_scar") or not (u.dent_scar is Dictionary):
				u.dent_scar = {}
			if clear_dent:
				u.dented.erase(e)
				u.dent_scar.erase(e)
			else:
				u.dented[e] = true
				u.dent_scar[e] = true
			if not out.has(u.id):
				out[u.id] = []
			out[u.id].append(e)
			n -= 1
	return out

## 铆钉加固:营地修理按商店 repair_each × stud_tax。这件曾经凹过则再翻倍。
static func stud_repair_price(run: Dictionary, u: Dictionary, eid: String) -> int:
	var base := int(Db.get_data().run.shop.price.get("repair_each", 8))
	var mult := maxi(Run.hook_sum(run, "stud_tax"), 1)
	var scar = u.get("dent_scar", {})
	if scar is Dictionary and scar.get(eid, false):
		mult *= 2
	return base * mult

## 俭修秤:营地每件修理价 = 商店 repair_each 的一半。没带遗物则营地仍免费。
static func camp_repair_piece_price(run: Dictionary) -> int:
	if not Run.hook_flag(run, "camp_repair_half"):
		return 0
	return floori(float(Db.get_data().run.shop.price.get("repair_each", 8)) * 0.5)

## 残血(HP×2≤上限)时把治疗量乘 hurt_heal_mult,向下取整。
static func hurt_heal_amount(run: Dictionary, u: Dictionary, n: int) -> int:
	if int(u.hp) * 2 <= int(u.max_hp):
		n = floori(float(n) * Run.hook_mult(run, "hurt_heal_mult"))
	return maxi(n, 0)

## 营地休息实际回复:先乘 camp_heal_mult,残血再乘 hurt_heal_mult,不超过缺口。
static func camp_heal_gain(run: Dictionary, u: Dictionary) -> int:
	var ratio := float(Db.get_data().run.camp.heal_ratio) * Run.hook_mult(run, "camp_heal_mult")
	var gain := hurt_heal_amount(run, u, ceili(float(u.max_hp) * ratio))
	return mini(gain, maxi(int(u.max_hp) - int(u.hp), 0))

## 营地手工修理件数:基础 repair_pieces + 遗物 repair_bonus。
static func repair_cap(run: Dictionary) -> int:
	return int(Db.get_data().run.camp.get("repair_pieces", 2)) + Run.hook_sum(run, "repair_bonus")

## 商店标价 × shop_price_mult,一次取整。贪金袋走这里;勤修戒不改店价。
static func scaled_price(run: Dictionary, base: int) -> int:
	var tax := 1.0
	var st: Dictionary = run.get("shop_tax", {})
	if int(st.get("floor", -999)) == int(run.get("floor", -1)):
		tax = float(st.get("mult", 1.0))
	return maxi(roundi(float(base) * Run.hook_mult(run, "shop_price_mult") * tax), 0)

## 按件部分修理的单价:repair_each 再吃商店标价倍率。
## 店铃先少收一档(镶嵌顺带修理的那一档),赊账钉再把这一项减半。
static func piece_mend_price(run: Dictionary) -> int:
	var base := scaled_price(run, int(Db.get_data().run.shop.price.get("repair_each", 8)))
	if Run.hook_flag(run, "bell_shop"):
		base = maxi(base - int(Db.get_data().run.socket.get("repair_add", 2)), 1)
	if Run.hook_flag(run, "repair_half"):
		return floori(float(base) * 0.5)
	return base

## 店铃价目:装备、遗物、修理、治疗各多少金。没带遗物则空。
static func bell_line(run: Dictionary) -> String:
	if not Run.hook_flag(run, "bell_shop"):
		return ""
	var sh: Dictionary = Db.get_data().run.shop.price
	return "价目 装备%d金 遗物%d金 修理%d金 治疗%d金" % [scaled_price(run, int(sh.equip)), scaled_price(run, int(sh.relic)), piece_mend_price(run), scaled_price(run, int(sh.heal))]

## 去掉这一件的破损,凹痕留下(可被撬)。没破损则不动。
static func mend_piece(run: Dictionary, uid: String, eid: String) -> bool:
	var u = _member(run, uid)
	if u == null or not u.get("broken", {}).has(eid):
		return false
	u.broken.erase(eid)
	if not u.has("dented"):
		u.dented = {}
	u.dented[eid] = true
	if not u.has("dent_scar") or not (u.dent_scar is Dictionary):
		u.dent_scar = {}
	u.dent_scar[eid] = true
	return true

## 试玩:主角带着破损皮甲和铁盔直接进商店。
static func open_mend_shop(run: Dictionary) -> void:
	var u: Dictionary = run.party[0]
	for e in ["leather", "helm"]:
		if not u.equip.has(e):
			u.equip.append(e)
	u.broken = {"leather": true, "helm": true}
	if not u.has("dented"):
		u.dented = {}
	u.dented.erase("leather")
	u.dented.erase("helm")
	run.gold = maxi(int(run.gold), 80)
	run.pending = {"type": "shop", "stock": shop_stock(run, "mend")}
	run.phase = "shop"

## 下场印记。跟事件用同一张表,没有就建一张空的。
static func _mark(run: Dictionary) -> Dictionary:
	if not run.has("mark") or not (run.mark is Dictionary):
		run.mark = {"wet": [], "expose": [], "temp": {}, "dry": false, "fire": 0, "ice": 0}
	return run.mark

static func _owe(run: Dictionary, key: String, uid: String) -> void:
	if uid == "":
		return
	var m := _mark(run)
	if not m.has(key) or not (m[key] is Array):
		m[key] = []
	if not uid in m[key]:
		m[key].append(uid)

## 血税袋:进营地先回 camp_sip,再把上限和基地血量一起减去 camp_tax。死人不动。
static func _blood_tax(run: Dictionary) -> Dictionary:
	var sip := Run.hook_sum(run, "camp_sip")
	var tax := Run.hook_sum(run, "camp_tax")
	if sip <= 0 and tax <= 0:
		return {}
	var hp := {}
	var cap := {}
	for u in run.party:
		if int(u.hp) <= 0:
			continue
		if sip > 0:
			var b0 := int(u.hp)
			u.hp = mini(int(u.max_hp), int(u.hp) + sip)
			if int(u.hp) != b0:
				hp[u.id] = [b0, int(u.hp)]
		if tax > 0:
			var c0 := int(u.max_hp)
			u.base_hp = maxi(int(u.base_hp) - tax, 1)
			u.max_hp = maxi(int(u.max_hp) - tax, 1)
			if int(u.hp) > int(u.max_hp):
				u.hp = int(u.max_hp)
			if int(u.max_hp) != c0:
				cap[u.id] = [c0, int(u.max_hp)]
	return {"hp": hp, "cap": cap}

## 焦油罐:给最重的一件未破甲涂防火。已经涂在这件上就不再涂,也不再湿。
static func _tar_coat(run: Dictionary, res: Dictionary) -> void:
	if not Run.hook_flag(run, "tar_pot"):
		return
	var piece: Dictionary = preload("res://core/events.gd").armor_piece(run)
	if piece.is_empty():
		return
	var u = _member(run, str(piece.uid))
	if u == null:
		return
	var eid := str(piece.equip)
	if str(u.get("plated", "")) == eid and not u.get("broken", {}).has(eid):
		return
	u.plated = eid
	_owe(run, "wet", str(u.id))
	res.plate = {"uid": str(u.id), "equip": eid}
	res.wet = [str(u.id)]

## 营地免费换遗物:丢掉最近一件再抽新(不扣金)。池空则退回原遗物。
static func swap_camp_relic(run: Dictionary) -> Dictionary:
	if run.get("relics", []).is_empty():
		return {"swapped": false, "why": "没有遗物可换"}
	var dropped := str(run.relics.pop_back())
	var gained := give_random_relic(run, "camp_swap_%d_%d" % [int(run.get("floor", 1)), int(run.get("at", 0))])
	if gained == "":
		run.relics.append(dropped)
		return {"swapped": false, "why": "没有可换的遗物", "dropped": dropped}
	return {"swapped": true, "dropped": dropped, "gained": gained, "drop_relic": dropped, "relics": [gained]}

## ---- 营地:rest / mend / repair / pawn / swap。repair 与 swap 本次都不回血。
static func camp(run: Dictionary, choice: String) -> Dictionary:
	var c: Dictionary = Db.get_data().run.camp
	var res := {"hp": {}, "cap": {}}
	if choice == "pawn":
		var sold: Dictionary = pawn_strip(run)
		if sold.get("ok", false):
			res.pawn = sold
			res.gold = [int(run.gold) - int(sold.gold), int(run.gold)]
			res.bare = sold.get("bare", [])
			res.expose = [str(sold.uid)]
		leave(run)
		return res
	if choice == "swap" and c.get("relic_swap", false):
		var sw: Dictionary = swap_camp_relic(run)
		for k in sw:
			res[k] = sw[k]
	elif choice == "repair" and c.get("repair", false):
		var g0 := int(run.gold)
		if Run.hook_flag(run, "camp_repair_half"):
			res.fixed = repair_some(run, broken_count(run), camp_repair_piece_price(run), true)
			res.clean = true
		else:
			res.fixed = repair_some(run, repair_cap(run))
			res.patched = true
		if int(run.gold) != g0:
			res.gold = [g0, int(run.gold)]
	for u in run.party:
		var b := [u.hp, u.max_hp]
		if choice == "rest":
			u.hp = mini(u.max_hp, u.hp + camp_heal_gain(run, u))
		elif choice == "mend" and c.restore_cap:
			u.max_hp = u.base_hp
			u.wounds = {}
			u.disabled = {}
		if u.hp != b[0]:
			res.hp[u.id] = [b[0], u.hp]
		if u.max_hp != b[1]:
			res.cap[u.id] = [b[1], u.max_hp]
	if choice == "rest" or choice == "mend":
		var n := Run.hook_sum(run, "rush_file")
		if n > 0:
			var rushed := repair_some(run, n, 0, false, true)
			if not rushed.is_empty():
				res.fixed = rushed
				res.rushed = true
	_tar_coat(run, res)
	leave(run)
	return res

## 讨价疤:这一次买装备能少付多少。已议过或没带遗物则 0。
static func haggle_off(run: Dictionary) -> int:
	if not Run.hook_flag(run, "haggle") or bool(run.pending.get("haggled", false)):
		return 0
	return int(Db.get_data().run.shop.price.get("repair_each", 8))

## 典当锤:可拆的外层甲(含凹甲,不含已破损)。最重一件。
static func pawnable(run: Dictionary) -> Dictionary:
	var db := Db.get_data()
	var best := {}
	var bw := -999
	for u in run.party:
		for e in u.equip:
			var eq: Dictionary = db.equipment[e]
			if u.get("broken", {}).has(e) or str(eq.get("slot", "")) != "armor" or eq.get("cover", {}).is_empty():
				continue
			var w := int(eq.get("weight", 0))
			if w > bw:
				bw = w
				best = {"uid": u.id, "equip": e}
	return best

## 典当价:商店装备标价一半;凹甲也按这个半价(不因凹再砍)。
static func pawn_price(run: Dictionary, _eid: String = "") -> int:
	var base := scaled_price(run, int(Db.get_data().run.shop.price.get("equip", 30)))
	return maxi(floori(float(base) * 0.5), 1)

## 营地拆甲换钱。成功返回 {ok,uid,equip,gold,bare};失败 {ok:false}。
static func pawn_strip(run: Dictionary) -> Dictionary:
	if not Run.hook_flag(run, "pawn_camp"):
		return {"ok": false}
	var piece: Dictionary = pawnable(run)
	if piece.is_empty():
		return {"ok": false}
	var u = _member(run, str(piece.uid))
	if u == null:
		return {"ok": false}
	var eid := str(piece.equip)
	var bare: Array = load("res://core/events.gd")._would_bare(run, str(u.id), eid)
	u.equip.erase(eid)
	if u.get("broken", {}) is Dictionary:
		u.broken.erase(eid)
	if u.get("dented", {}) is Dictionary:
		u.dented.erase(eid)
	if u.get("dent_scar", {}) is Dictionary:
		u.dent_scar.erase(eid)
	if str(u.get("plated", "")) == eid:
		u.erase("plated")
	var gold := pawn_price(run, eid)
	run.gold = int(run.gold) + gold
	_owe(run, "expose", str(u.id))
	return {"ok": true, "uid": str(u.id), "equip": eid, "gold": gold, "bare": bare}

## ---- 商店
static func shop_stock(run: Dictionary, tag: String) -> Array:
	var db := Db.get_data()
	var sh: Dictionary = db.run.shop
	var r := Rng.make(run.seed, "shop" + tag)
	var eq := []
	for k in db.themes:
		if not k.begins_with("_"):
			eq += db.themes[k].drops.equip
	var out := []
	var eq_n := maxi(int(sh.equip) - Run.hook_sum(run, "shop_equip_cut"), 1)
	for e in Rng.sample(r, eq, eq_n):
		var row := {"kind": "equip", "id": e, "price": scaled_price(run, int(sh.price.equip))}
		if Run.hook_flag(run, "label_glass"):
			row.glass = true
		out.append(row)
	var Bias = load("res://core/relic_bias.gd")
	var Pace = load("res://core/pace.gd")
	var ww: Dictionary = Pace.filter_relic_weights(run, Bias.weights(run))
	var owned_tags: Dictionary = Bias.owned_relic_tags(run)
	# 已有同系时第一件硬保证同 tags；多件时后一件再软偏同标，跨店凑套。
	for _i in int(sh.relic):
		if ww.is_empty():
			break
		var pool: Dictionary = ww
		if _i == 0:
			pool = Bias.prefer_match(ww, owned_tags)
		var x = Rng.weighted(r, pool)
		if x == null or x == "":
			break
		var price := scaled_price(run, int(sh.price.relic))
		var tags: Array = db.relics.get(x, {}).get("tags", [])
		var is_match := false
		if not tags.is_empty():
			is_match = tags.any(func(t): return int(owned_tags.get(t, 0)) > 0)
			if is_match:
				price = maxi(1, roundi(float(price) * float(sh.get("match_mult", 1.0))))
		out.append({"kind": "relic", "id": x, "price": price, "match": is_match})
		ww.erase(x)
		if tags.is_empty():
			continue
		for id in ww.keys():
			var ot: Array = db.relics.get(id, {}).get("tags", [])
			if ot.any(func(t): return t in tags):
				ww[id] = maxi(int(ww[id]) * 2, 1)
	if Pace.open(run, "scrolls"):
		var scrolls: Array = sh.scrolls.filter(func(sk): return Pace.skill_ok(run, sk))
		for x in Rng.sample(r, scrolls, int(sh.scroll)):
			out.append({"kind": "scroll", "id": x, "price": scaled_price(run, int(sh.price.scroll))})
	out.append({"kind": "heal", "id": "heal", "price": scaled_price(run, int(sh.price.heal))})
	var mend := piece_mend_price(run)
	for u in run.party:
		for e in u.get("broken", {}).keys():
			out.append({"kind": "repair", "id": str(e), "uid": str(u.id), "price": mend})
	if Pace.open(run, "sockets"):
		var gems: Array = db.run.gems.keys().filter(func(k): return not k.begins_with("_") and not db.run.gems[k].get("event", false))
		for x in Rng.sample(r, gems, int(sh.get("gem", 0))):
			out.append({"kind": "gem", "id": x, "price": scaled_price(run, int(sh.price.gem))})
	return out

## 买遗物后按最新持有 tags 重算货架未售遗物的同系价与标记。
static func _reprice_match_relics(run: Dictionary) -> void:
	var db := Db.get_data()
	var sh: Dictionary = db.run.shop
	var Bias = load("res://core/relic_bias.gd")
	var owned: Dictionary = Bias.owned_relic_tags(run)
	var base := scaled_price(run, int(sh.price.relic))
	var mm := float(sh.get("match_mult", 1.0))
	for it in run.pending.get("stock", []):
		if str(it.get("kind", "")) != "relic" or it.get("sold", false):
			continue
		var tags: Array = db.relics.get(str(it.id), {}).get("tags", [])
		var is_match: bool = tags.any(func(tg): return int(owned.get(tg, 0)) > 0)
		it["match"] = is_match
		var price := base
		if is_match:
			price = maxi(1, roundi(float(base) * mm))
		it.price = price

## 按件修理:这一件已经不破损(例如镶嵌顺带修好)就下架。价随当前店价倍率重算。
static func refresh_stock(run: Dictionary) -> void:
	var mend := piece_mend_price(run)
	for it in run.pending.get("stock", []):
		if str(it.get("kind", "")) != "repair" or it.get("sold", false):
			continue
		var u = _member(run, str(it.get("uid", "")))
		var on: bool = u != null and u.get("broken", {}).has(str(it.get("id", "")))
		it.price = mend
		it.none = not on

## 买第 i 件;装备/技能书需指定队员 uid。返回是否成功。
static func buy(run: Dictionary, i: int, uid: String = "") -> bool:
	refresh_stock(run)
	var it: Dictionary = run.pending.stock[i]
	if it.get("sold", false) or it.get("none", false):
		return false
	var u = _member(run, uid)
	if it.kind in ["equip", "scroll"] and u == null:
		return false
	if it.kind == "scroll" and it.id in u.skills:
		return false
	var pay := int(it.price)
	var did_haggle := false
	if it.kind == "equip" and Run.hook_flag(run, "haggle") and not bool(run.pending.get("haggled", false)):
		var step := int(Db.get_data().run.shop.price.get("repair_each", 8))
		pay = maxi(pay - step, 1)
		did_haggle = true
	if run.gold < pay:
		return false
	if did_haggle:
		run.pending.haggled = true
		run.pending.haggle_saved = int(it.price) - pay
		if run.party.size() > 0:
			_owe(run, "expose", str(run.party[0].id))
	match it.kind:
		"equip":
			u.equip.append(it.id)
		"scroll":
			u.skills.insert(u.skills.size() - 1 if "analyze" in u.skills else u.skills.size(), it.id)
		"relic":
			run.relics.append(it.id)
			Run.note_relic(run, str(it.id))
		"heal":
			var ratio := float(Db.get_data().run.shop.heal_ratio)
			for m in run.party:
				var n := hurt_heal_amount(run, m, ceili(float(m.max_hp) * ratio))
				m.hp = mini(m.max_hp, m.hp + n)
		"repair":
			if not mend_piece(run, str(it.get("uid", "")), str(it.id)):
				return false
			if Run.hook_flag(run, "repair_half"):
				_owe(run, "expose", str(it.get("uid", "")))
		"gem":
			if not run.has("gems"):
				run.gems = []
			run.gems.append(it.id)
	run.gold -= pay
	if it.kind != "heal":
		it.sold = true
	if it.kind == "relic":
		_reprice_match_relics(run)
	return true

## ---- 宝石孔(脚手架:孔效果待定)。u.sockets = {装备id: [宝石id...]},run.gems = 背包里的宝石。
static func socket_cap(e: String) -> int:
	return int(Db.get_data().equipment[e].get("sockets", 0))

static func socket_free(u: Dictionary, e: String) -> int:
	return socket_cap(e) - u.get("sockets", {}).get(e, []).size()

## 镶嵌(=升级)价格:破损装备顺带修好,只多收 repair_add。
static func insert_price(u: Dictionary, e: String) -> int:
	var so: Dictionary = Db.get_data().run.socket
	return int(so.insert) + (int(so.repair_add) if u.broken.has(e) else 0)

## 把背包第 gi 颗宝石镶到队员 uid 的装备 e 上。返回 {ok, cost, repaired} 或 {ok:false, why}。
static func socket_insert(run: Dictionary, uid: String, e: String, gi: int = 0) -> Dictionary:
	var u = _member(run, uid)
	var gems: Array = run.get("gems", [])
	if u == null or not e in u.equip:
		return {"ok": false, "why": "没有这件装备"}
	if socket_free(u, e) <= 0:
		return {"ok": false, "why": "没有空孔"}
	if gi < 0 or gi >= gems.size():
		return {"ok": false, "why": "没有宝石"}
	var cost := insert_price(u, e)
	if run.gold < cost:
		return {"ok": false, "why": "金币不足"}
	run.gold -= cost
	if not u.has("sockets"):
		u.sockets = {}
	if not u.sockets.has(e):
		u.sockets[e] = []
	u.sockets[e].append(gems[gi])
	gems.remove_at(gi)
	var repaired: bool = u.broken.has(e)
	u.broken.erase(e)
	u.get("dented", {}).erase(e)
	if u.get("dent_scar") is Dictionary:
		u.dent_scar.erase(e)
	return {"ok": true, "cost": cost, "repaired": repaired}

## 取下装备 e 上最后一颗宝石放回背包。
static func socket_remove(run: Dictionary, uid: String, e: String) -> Dictionary:
	var u = _member(run, uid)
	if u == null or u.get("sockets", {}).get(e, []).is_empty():
		return {"ok": false, "why": "没有镶嵌宝石"}
	var cost: int = int(Db.get_data().run.socket.remove)
	if run.gold < cost:
		return {"ok": false, "why": "金币不足"}
	run.gold -= cost
	if not run.has("gems"):
		run.gems = []
	run.gems.append(u.sockets[e].pop_back())
	if u.sockets[e].is_empty():
		u.sockets.erase(e)
	return {"ok": true, "cost": cost}

## ---- 事件(见 core/events.gd)
static func can_choose(run: Dictionary, i: int) -> bool:
	return not run.pending.plan[i].off

## 返回结果明细({} = 不可选)。事件经验若升级,走与战后相同的学技能界面,学完回地图。
static func choose_event(run: Dictionary, i: int) -> Dictionary:
	if not can_choose(run, i):
		return {}
	var res: Dictionary = preload("res://core/events.gd").apply(run, run.pending.plan[i])
	var Learn = load("res://core/learn.gd")
	if not Learn.enter(run, res.get("ups", {}), "map", {}):
		leave(run)
	return res

## ---- Boss 掉落:装备 / 遗物 / 蛋 三选一
static func drop_options(run: Dictionary) -> Array:
	var db := Db.get_data()
	var r := Rng.make(run.seed, "drop%d" % run.floor)
	var out := [{"kind": "equip", "id": Rng.pick(r, db.themes[run.theme].drops.equip)}]
	var Bias2 = load("res://core/relic_bias.gd")
	var Pace2 = load("res://core/pace.gd")
	var dw: Dictionary = Pace2.filter_relic_weights(run, Bias2.weights(run))
	var owned2: Dictionary = Bias2.owned_relic_tags(run)
	dw = Bias2.prefer_match(dw, owned2)
	if not owned2.is_empty():
		var strict2 := {}
		for id in dw.keys():
			var ot2: Array = db.relics.get(id, {}).get("tags", [])
			if ot2.any(func(t): return int(owned2.get(t, 0)) > 0):
				strict2[id] = dw[id]
		if not strict2.is_empty():
			dw = strict2
	var rl = Rng.weighted(r, dw)
	if rl != null and rl != "":
		out.append({"kind": "relic", "id": rl})
	if run.floor < Run.floor_count():   # 最后一层的蛋来不及孵化,不提供
		out.append({"kind": "egg", "id": db.units[run.boss].juvenile})
	return out

## 选第 i 个掉落;装备/蛋需指定给谁(持有者)。之后进入招募。
static func choose_drop(run: Dictionary, i: int, uid: String = "") -> bool:
	var d: Dictionary = run.pending.drops[i]
	var u = _member(run, uid)
	if d.kind != "relic" and u == null:
		return false
	match d.kind:
		"equip":
			u.equip.append(d.id)
		"relic":
			run.relics.append(d.id)
			Run.note_relic(run, str(d.id))
		"egg":
			u.egg = {"tpl": d.id, "floor": run.floor}
	run.pending = {"recruits": recruit_options(run)}
	run.phase = "recruit" if not run.pending.recruits.is_empty() else "cleared"
	if run.phase == "cleared":
		clear_floor(run)
	return true

## ---- 招募:队伍未满(幼体不占)时给 recruit_choices 个候选
static func recruit_options(run: Dictionary) -> Array:
	var db := Db.get_data()
	if Run.party_count(run) >= int(db.run.party_cap) or run.floor >= Run.floor_count():   # 满员或最终层后不招募
		return []
	return Rng.sample(Rng.make(run.seed, "recruit%d" % run.floor), Run.recruitables(run), int(db.run.recruit_choices))

## tpl = "" 表示放弃。
static func recruit(run: Dictionary, tpl: String) -> void:
	if tpl != "" and tpl in run.pending.get("recruits", []) and Run.party_count(run) < int(Db.get_data().run.party_cap):
		Run.add_member(run, tpl)
	clear_floor(run)

## ---- 通关本层:上一层(或更早)得到的蛋孵化为幼体;记录解锁;final = 最后一层。
static func clear_floor(run: Dictionary) -> Dictionary:
	var out := {"hatched": [], "unlocked": [], "waiting": [], "final": run.floor >= Run.floor_count()}
	for u in run.party.duplicate():
		if u.get("egg") != null:
			if int(u.egg.floor) < int(run.floor):
				var pet := Run.add_member(run, u.egg.tpl)
				out.hatched.append(pet.id)
				u.egg = null
			else:
				out.waiting.append(u.id)
	out.unlocked = preload("res://core/unlock.gd").on_clear(run)
	run.pending = out
	run.phase = "cleared" if not out.final else "victory"
	return out

## 通关界面之后:进入下一层。
## 进入下一层时按 floor_heal_ratio 回复(难度可覆盖)。
static func continue_run(run: Dictionary) -> Dictionary:
	var out := {}
	if run.phase != "cleared":
		return out
	var db := Db.get_data()
	var ratio: float = float(db.difficulty[run.difficulty].get("floor_heal_ratio", db.run.get("floor_heal_ratio", 0.0)))
	for u in run.party:
		var b: int = u.hp
		u.hp = mini(u.max_hp, u.hp + int(ceil(u.max_hp * ratio)))
		if u.hp != b:
			out[u.id] = [b, u.hp]
	Run.next_floor(run)
	return {"hp": out}
