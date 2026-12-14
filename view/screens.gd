## 一局模式各界面的文字与选项(纯函数,读 run + db)。按钮 key 由 game.gd 解释。
extends RefCounted

const Db = preload("res://core/db.gd")
const Rw = preload("res://core/rewards.gd")
const Run = preload("res://core/run.gd")
const Unlock = preload("res://core/unlock.gd")
const Pace = preload("res://core/pace.gd")
const Bias = preload("res://core/relic_bias.gd")
const Tags = preload("res://view/tags.gd")
const D = preload("res://view/desc.gd")

const Sign = preload("res://core/sign.gd")
const Spawn = preload("res://core/spawn.gd")

const DIFF := {"easy": "简单", "normal": "普通", "hard": "困难"}

static func item_name(kind: String, id: String) -> String:
	var db := Db.get_data()
	match kind:
		"equip":
			return "装备·" + D.equip(id)
		"relic":
			return "遗物" + D.relic(id)
		"scroll":
			return "技能书·" + D.skill(id)
		"egg":
			return "蛋·" + db.units[id].name + "(下一层通关时孵化为幼体,不占名额;持蛋者被撞墙会掉蛋,敌人优先追杀)"
		"heal":
			return "治疗(全队回复%d%%HP)" % roundi(float(db.run.shop.heal_ratio) * 100)
		"repair":
			var nm: String = db.equipment.get(id, {}).get("name", "")
			return ("部分修理·%s(去掉破损,凹痕还在)" % nm) if nm != "" else "部分修理(去掉破损,凹痕还在)"
		"gem":
			return "宝石·%s(%s;镶进装备的孔)" % [db.run.gems[id].name, db.run.gems[id].desc]
	return id

static func member_line(u: Dictionary, run: Dictionary = {}) -> String:
	var db := Db.get_data()
	var C = preload("res://core/combat.gd")
	var intel := (" 智%d" % C.stat(db, u, "intellect")) if Pace.open(run, "triads") else ""
	var now := Sign.triad_text(db, u)
	var tree_bit := ""
	var SkTree = preload("res://core/tree.gd")
	if SkTree.has_tree(db, str(u.get("tpl", ""))) and u.has("tree"):
		var bits: Array = []
		for k in db.skill_trees[u.tpl].attrs:
			bits.append("%s%d" % [SkTree.CN[str(k)], SkTree.attr(u, str(k))])
		tree_bit = " 分配:" + " ".join(bits)
		if int(u.tree.get("points", 0)) > 0:
			tree_bit += " 待分%d" % int(u.tree.points)
	return "%s Lv%d HP%d/%d%s%s%s%s%s%s%s" % [u.name, u.level, u.hp, u.max_hp, intel,
		(" " + now) if now != "" else "", tree_bit,
		"(上限-%d)" % (u.base_hp - u.max_hp) if u.max_hp < u.base_hp else "",
		" 持蛋" if u.get("egg") != null else (" 幼体" if db.units[u.tpl].get("pet", false) else ""),
		(" 破损:" + ",".join(u.get("broken", {}).keys().map(func(e): return db.equipment[e].name))) if not u.get("broken", {}).is_empty() else "",
		_dent_bit(u)] + (_sockets_line(u) if Pace.open(run, "sockets") else "")

## 有孔的装备:"孔 板甲1/2 皮甲0/1"。
static func _sockets_line(u: Dictionary) -> String:
	var bits := []
	for e in u.equip:
		var cap := Rw.socket_cap(e)
		if cap > 0:
			bits.append("%s%d/%d" % [Db.get_data().equipment[e].name, u.get("sockets", {}).get(e, []).size(), cap])
	return (" 孔:" + " ".join(bits)) if not bits.is_empty() else ""

## live = 战斗中用战场上的实时 HP(只读拷贝,不改 run)。
static func status(run: Dictionary, live := false) -> String:
	var db := Db.get_data()
	var rl: Array = run.relics.map(func(r): return db.relics[r].name)
	var party: Array = run.party
	if live and run.phase == "battle" and run.has("battle"):
		party = []
		for u in run.party:
			var v: Dictionary = u.duplicate()
			for b in run.battle.units:
				if b.id == u.id:
					v.hp = maxi(b.hp, 0)
			party.append(v)
	var costs := []
	for rid in run.relics:
		var c := str(db.relics[rid].get("cost", ""))
		if c != "":
			costs.append(c)
	var cost_line := ("\n代价 " + " ".join(costs)) if not costs.is_empty() else ""
	return "第%d层 %s · %s   金币 %d\n遗物(%d):%s%s\n%s" % [run.floor, db.themes[run.theme].name, DIFF[run.difficulty], run.gold,
		rl.size(), " ".join(rl) if not rl.is_empty() else "无", cost_line, "\n".join(party.map(func(u): return member_line(u, run)))]

## 主动技能名,空格拼接。被动(解析)不占按钮,不写进开局选项。
static func active_names(ids: Array) -> String:
	var db := Db.get_data()
	var names := []
	for k in ids:
		if db.skills[k].kind == "passive":
			continue
		names.append(db.skills[k].name)
	return " ".join(names)

static func kit_ids(run: Dictionary, tpl: String) -> Array:
	var kit: Array = Pace.starter_skills(run, tpl)
	return kit if not kit.is_empty() else Db.get_data().units[tpl].skills

static func start(sel: String, diff: String) -> Array:
	var db := Db.get_data()
	var opts := []
	var shown := Spawn.spawn({"units": []}, db, sel, Vector2i.ZERO)
	var bars: Array = Sign.triad(db, shown)
	opts.append({"kind": "radar", "text": "", "passive": Sign.name_of(db, sel), "effect": Sign.effect_of(db, sel), "bars": bars, "max": 6})
	for o in Unlock.start_options():
		var nm: String = db.units[o.tpl].name
		var kit := active_names(kit_ids({}, o.tpl))
		var sig := Sign.name_of(db, o.tpl)
		var line: String = nm if kit == "" else "%s · %s" % [nm, kit]
		if sig != "":
			line += " · " + sig
		opts.append({"key": "c:" + o.tpl, "off": o.locked, "h": 40,
			"text": ("🔒 %s(通关解锁)" % nm) if o.locked else (("[%s]" % line) if o.tpl == sel else line)})
	for d in ["easy", "normal", "hard"]:
		opts.append({"key": "d:" + d, "h": 46, "text": ("[%s]" if d == diff else "%s") % (DIFF[d] + _death(d))})
	opts.append({"key": "go", "text": "出发"})
	opts.append({"key": "sandbox", "h": 46, "text": "单人试玩场"})
	opts.append({"key": "relic_sandbox", "h": 46, "text": "遗物沙盒(带代价套)"})
	opts.append({"key": "mend_sandbox", "h": 46, "text": "修理沙盒(破损甲进商店)"})
	var hint := str(db.run.get("debug", {}).get("relic_sandbox_hint", ""))
	var body := "开局一攻一防:普攻加一招职业招(防御)。其余技能靠升级加点点亮。\n选角色与难度后出发(%d层)。版本 %s。" % [Run.floor_count(), str(db.config.get("version", ""))]
	if hint != "":
		body += "\n" + hint
	## 竖屏 480×800:正文约 153px,列表从 236 起才写得下版本和沙盒提示。
	return ["开局", body, opts, 236.0]

## 持有的遗物里,钩子命中 keys 的,拼成「名字·短代价」。
static func _relic_notes(run: Dictionary, keys: Array) -> String:
	var db := Db.get_data()
	var bits := []
	for rid in run.get("relics", []):
		var rel: Dictionary = db.relics.get(rid, {})
		var h: Dictionary = rel.get("hooks", {})
		var foe: Dictionary = rel.get("foe_hooks", {})
		var hit := false
		for k in keys:
			if h.has(k) or foe.has(k):
				hit = true
				break
		if hit:
			var c := str(rel.get("cost", ""))
			bits.append("%s·%s" % [rel.name, c if c != "" else rid])
	return " ".join(bits)

static func _death(d: String) -> String:
	return {"easy": "·敌威力-1 倒下复活", "normal": "·倒下复活但扣上限", "hard": "·敌HP×1.2 精英多 敌AI更聪明 永久死亡"}[d]

## 升级学技能。pending.learn[0] = {id, choices=全可学池, need_forget}；试装角色 mode=tree。
static func learn(run: Dictionary, picked := "", reveal_forget := false) -> Array:
	var item0: Dictionary = run.pending.learn[0]
	if str(item0.get("mode", "")) == "tree":
		return _learn_tree(run, item0, str(picked), reveal_forget)
	var db := Db.get_data()
	var Learn = preload("res://core/learn.gd")
	var item: Dictionary = item0
	var u = null
	for m in run.party:
		if m.id == item.id:
			u = m
	var body := "%s Lv%d 从可学池自选 1 个(容量 %d/%d,共 %d 候选)。装备附带技不占容量。" % [u.name, u.level, u.skills.size(), Learn.cap(db), item.choices.size()]
	if Pace.open(run, "triads"):
		body = "%s Lv%d 智力%d 从可学池自选 1 个(容量 %d/%d,共 %d 候选)。\n装备附带技不占容量。上层咒文看智力。" % [u.name, u.level, preload("res://core/combat.gd").stat(db, u, "intellect"), u.skills.size(), Learn.cap(db), item.choices.size()]
	var opts := []
	if item.get("need_forget", false) or u.skills.size() >= Learn.cap(db):
		body += "\n已达上限,先点要遗忘的技能,再选新技能。"
		for sk in Learn.forgettable(db, u):
			opts.append({"key": "forget:%s" % sk, "kind": "card", "title": "遗忘 " + db.skills[sk].name,
				"action": "遗忘", "detail": "peek:%s" % sk, "normal": Tags.normal_tags(sk), "execute": Tags.execute_tags(sk), "h": 128})
	for sk in item.choices:
		opts.append({"key": "learn:%s" % sk, "kind": "card", "title": "学会 " + db.skills[sk].name,
			"action": "学会", "detail": "peek:%s" % sk, "normal": Tags.normal_tags(sk), "execute": Tags.execute_tags(sk), "h": 136})
	for sk in item.get("locked", []):
		opts.append({"key": "locked:%s" % sk, "kind": "card", "title": "🔒需智力%d %s" % [Learn.min_intellect(db, sk), db.skills[sk].name],
			"action": "锁", "off": true, "detail": "peek:%s" % sk, "normal": Tags.normal_tags(sk), "execute": Tags.execute_tags(sk), "h": 128})
	opts.append({"key": "learn_skip", "text": "放弃本次学习"})
	return ["升级·学技能", body, opts, 148.0]

## 加点:属性按钮 + 两棵竖着的链。连线和缩进表示前置,名字单独一行,避免被门槛挤出屏幕。
## 技能满额时遗忘卡收成一条,放在树后面,避免把灰节点顶出视口。
static func _learn_tree(run: Dictionary, item: Dictionary, picked: String = "", reveal_forget: bool = false) -> Array:
	var db := Db.get_data()
	var SkTree = preload("res://core/tree.gd")
	var Learn = preload("res://core/learn.gd")
	var u = null
	for m in run.party:
		if m.id == item.id:
			u = m
	SkTree.ensure(db, u)
	var spec: Dictionary = db.skill_trees[u.tpl]
	var bits: Array = []
	for k in spec.attrs:
		bits.append("%s%d" % [SkTree.CN[str(k)], SkTree.attr(u, str(k))])
	var body := "%s  未分配 %d\n%s\n主动 %d/%d" % [u.name, int(u.tree.points), " ".join(bits), u.skills.size(), Learn.cap(db)]
	var opts: Array = []
	var items: Array = []
	for k in spec.attrs:
		items.append({"key": "attr:%s" % str(k), "text": "+%s" % SkTree.CN[str(k)], "off": int(u.tree.points) <= 0})
	opts.append({"kind": "attrrow", "items": items})
	var branches: Array = []
	for b in spec.branches:
		var nodes: Array = []
		for n in b.nodes:
			nodes.append(_node_row(db, u, str(n.id)))
		branches.append({"name": str(b.get("name", "")), "nodes": nodes})
	opts.append({"kind": "tree", "branches": branches})
	if u.skills.size() >= Learn.cap(db):
		body += "\n已满。先展开遗忘选一个,再点亮。"
		if reveal_forget:
			body += "\n请先选择要遗忘的技能"
		var cards: Array = []
		var picked_name := ""
		for sk in Learn.forgettable(db, u):
			var chosen_forget: bool = str(sk) == picked
			if chosen_forget:
				picked_name = db.skills[sk].name
			cards.append({"key": "forget:%s" % sk, "kind": "card", "title": "遗忘 " + db.skills[sk].name,
				"action": "已选" if chosen_forget else "遗忘", "detail": "peek:%s" % sk, "normal": Tags.normal_tags(sk), "execute": Tags.execute_tags(sk), "h": 112})
		opts.append({"kind": "forgetfold", "open": reveal_forget, "picked": picked_name, "items": cards})
	opts.append({"key": "learn_skip", "text": "完成加点"})
	return ["升级·加点", body, opts, 150.0]

static func _node_row(db: Dictionary, u: Dictionary, id: String) -> Dictionary:
	var SkTree = preload("res://core/tree.gd")
	var n: Dictionary = SkTree.node_of(db, u.tpl, id)
	var why: String = SkTree.why(db, u, id)
	var sk_id := str(n.skill)
	return {"key": "node:%s" % id, "nid": id, "depth": n.get("requires", []).size(),
		"name": db.skills[sk_id].name, "req": SkTree.req_line(n.get("req", {})),
		"action": "点亮" if why == "" else why, "off": why != "",
		"detail": "peek:%s" % sk_id}

## 精英/Boss 战前的一次性教程:他们也会瞄准裸露/破绽部位。
static func aim_tip() -> Array:
	return ["破绽与处决",
		"敌人露出破绽(撞墙、湿身中雷等)时,可以瞄准要害处决。\n\n按住拖动准星,对准高亮部位后松手。打空不伤、仍耗行动。\n这是第一场精英:对方也会瞄你的破绽。杂兵不会瞄准。",
		[{"key": "tip_ok", "text": "知道了,开战"}]]

static func result(run: Dictionary, out: Dictionary) -> Array:
	var db := Db.get_data()
	var lines := ["金币 +%d" % out.gold]
	for u in run.party:
		if out.xp.has(u.id):
			lines.append("%s 经验+%d%s" % [u.name, out.xp[u.id], ("  升到 Lv%d!" % u.level) if out.ups.get(u.id, 0) > 0 else ""])
	for id in out.dead:
		lines.append("%s 倒下了 → %s" % [out.names.get(id, id), {"revive": "已复活", "wound": "复活,上限-%d" % int(db.config.wound.cap_loss), "permadeath": "永久死亡"}[db.difficulty[run.difficulty].death]])
	if out.get("relic", "") != "":
		if out.get("relic2", "") != "":
			lines.append("精英掉落:" + item_name("relic", out.relic))
		else:
			lines.append("战利遗物:" + item_name("relic", out.relic))
	if out.get("relic2", "") != "":
		lines.append("额外遗物:" + item_name("relic", out.relic2))
	return ["胜利!", "\n".join(lines), [{"key": "ok", "text": "继续"}]]

static func chest(run: Dictionary) -> Array:
	var p: Dictionary = run.pending
	return ["宝箱", "金币 +%d%s" % [p.gold, ("\n" + item_name("relic", p.relic)) if p.relic != "" else ""], [{"key": "ok", "text": "继续"}]]

static func camp(run: Dictionary) -> Array:
	var c: Dictionary = Db.get_data().run.camp
	var heal: Array = run.party.map(func(u): return "%s+%d" % [u.name, Rw.camp_heal_gain(run, u)])
	var cap: Array = run.party.filter(func(u): return u.max_hp < u.base_hp or not u.disabled.is_empty()).map(func(u): return "%s上限+%d" % [u.name, u.base_hp - u.max_hp])
	var rush_n := Run.hook_sum(run, "rush_file")
	var rush_bit := ""
	if rush_n > 0 and Rw.broken_count(run) > 0:
		rush_bit = "；急修锉免费修%d件,必留凹" % rush_n
	var opts := [{"key": "rest", "h": 64, "text": "休息:" + " ".join(heal) + rush_bit},
		{"key": "mend", "h": 64, "text": "疗伤:" + (" ".join(cap) + " 并治好残疾" if not cap.is_empty() else "(没有重伤)") + rush_bit}]
	if c.get("repair", false):
		var nb := Rw.broken_count(run)
		var line := "(没有破损装备)"
		if nb > 0 and Run.hook_flag(run, "camp_repair_half"):
			var price := Rw.camp_repair_piece_price(run)
			var afford := nb if price <= 0 else mini(nb, floori(float(run.gold) / float(price)))
			line = "半价%d金/件,能修%d/%d件到完好(凹痕敲平;这次不能休息回血)" % [price, afford, nb]
		elif nb > 0 and Run.hook_flag(run, "stud_guard"):
			var each := int(Db.get_data().run.shop.price.get("repair_each", 8))
			var tax := maxi(Run.hook_sum(run, "stud_tax"), 1)
			line = "铆钉加固:%d金/件,凹过的%d金/件,本次最多%d件(修完仍凹,不能休息)" % [each * tax, each * tax * 2, mini(nb, Rw.repair_cap(run))]
		elif nb > 0:
			line = "修好%d/%d件破损装备(仍有凹痕可被撬;这次不能休息回血)" % [mini(nb, Rw.repair_cap(run)), nb]
		opts.append({"key": "repair", "h": 64, "text": "手工修理:" + line})
	if c.get("relic_swap", false) and not run.get("relics", []).is_empty():
		var last := str(run.relics[-1])
		var nm := last
		if Db.get_data().relics.has(last):
			nm = str(Db.get_data().relics[last].name)
		opts.append({"key": "swap", "h": 64, "text": "换遗物:丢掉「%s」免费抽一件新的(本次不休息)" % nm})
	if Run.hook_flag(run, "pawn_camp"):
		var piece: Dictionary = Rw.pawnable(run)
		if piece.is_empty():
			opts.append({"key": "pawn", "h": 64, "off": true, "text": "典当锤:没有可拆的外层甲"})
		else:
			var eq: Dictionary = Db.get_data().equipment[str(piece.equip)]
			var who := ""
			for u in run.party:
				if u.id == str(piece.uid):
					who = str(u.name)
			var gold := Rw.pawn_price(run, str(piece.equip))
			var dent := "凹甲也半价" if (run.party.filter(func(u): return u.id == str(piece.uid) and u.get("dented", {}).has(str(piece.equip))).size() > 0) else "半价换金"
			opts.append({"key": "pawn", "h": 64, "text": "典当锤:拆%s的%s +%d金(%s;下场破绽)" % [who, eq.name, gold, dent]})
	var note := _relic_notes(run, ["camp_heal_mult", "repair_bonus", "hurt_heal_mult", "camp_repair_half", "stud_guard", "rush_file", "tar_pot", "camp_sip", "camp_tax", "pawn_camp"])
	var head := "%s选一。" % {2: "二", 3: "三", 4: "四", 5: "五"}.get(opts.size(), str(opts.size()))
	if note != "":
		head += "\n" + note
	var tax_cap = run.get("pending", {}).get("tax_cap", {})
	if tax_cap is Dictionary and not tax_cap.is_empty():
		head += "\n血税袋:进来回了血,上限永久少了一点。"
	return ["营地", head + "\n" + "\n".join(run.party.map(func(u): return member_line(u, run))), opts]

static func shop(run: Dictionary, msg := "") -> Array:
	var opts := []
	Rw.refresh_stock(run)
	var st: Array = run.pending.stock
	for i in st.size():
		var it: Dictionary = st[i]
		if it.get("none", false):
			continue
		var heal_note := "(残血减半)" if it.kind == "heal" and Run.hook_mult(run, "hurt_heal_mult") < 0.999 else ""
		var label := repair_label(run, it) if it.kind == "repair" else item_name(it.kind, it.id)
		if it.kind == "relic" and it.get("match", false):
			label += "·同系" + _match_tag_mark(run, it)
		if it.kind == "equip":
			if Run.hook_flag(run, "label_glass") or bool(it.get("glass", false)):
				label = "装备·" + D.equip(str(it.id))
			else:
				label = "装备·" + str(Db.get_data().equipment.get(str(it.id), {}).get("name", str(it.id)))
		var pay := int(it.price)
		var hag := ""
		if it.kind == "equip" and not it.get("sold", false):
			var off := Rw.haggle_off(run)
			if off > 0:
				pay = maxi(pay - off, 1)
				hag = "(可议-%d)" % off
		opts.append({"key": "b:%d" % i, "h": 56, "off": it.get("sold", false) or run.gold < pay,
			"text": ("已售 " if it.get("sold", false) else "%d金  " % pay) + label + hag + heal_note})
	if Pace.open(run, "sockets"):
		opts += socket_opts(run)
	opts.append({"key": "leave", "text": "离开"})
	var gems: Array = run.get("gems", []).map(func(g): return Db.get_data().run.gems[g].name)
	var head := "金币 %d" % run.gold
	var relic_prices: Array = st.filter(func(it): return it.kind == "relic" and not it.get("sold", false)).map(func(it): return int(it.price))
	if not relic_prices.is_empty():
		var cheap: int = relic_prices.min()
		if run.gold >= cheap:
			head += " · 遗物买得起"
		else:
			head += " · 差%d金买遗物" % (cheap - int(run.gold))
	var match_n := _match_count(run, st)
	if match_n > 0:
		head += " · 货架有同系×%d" % match_n
	if not run.relics.is_empty():
		var names: Array = run.relics.map(func(rid): return str(Db.get_data().relics.get(rid, {}).get("name", rid)))
		head += "\n已有遗物:" + "、".join(names)
		var own_tags := _owned_tag_names(run)
		if not own_tags.is_empty():
			head += "\n拼图标:" + "、".join(own_tags)
	if Pace.open(run, "sockets"):
		head += "  背包宝石:%s" % (" ".join(gems) if not gems.is_empty() else "无")
	var note := _relic_notes(run, ["shop_price_mult", "hurt_heal_mult", "repair_half", "bell_shop", "label_glass", "shop_equip_cut", "haggle", "night_shop", "shop_fire"])
	if note != "":
		head += "\n" + note
	if Run.hook_flag(run, "haggle") and not bool(run.pending.get("haggled", false)):
		head += "\n讨价疤:买装备可议一次,少付一档;议完领队下场破绽"
	elif Run.hook_flag(run, "haggle") and bool(run.pending.get("haggled", false)):
		head += "\n讨价疤:这店已议过"
	if Run.hook_flag(run, "shop_fire"):
		head += "\n夜市铃:离开后下一战有火焰地板"
	var bell := Rw.bell_line(run)
	if bell != "":
		head += "\n" + bell
	var state := _mend_state(run)
	if state != "":
		head += "\n" + state
	return ["商店", head + (("\n" + msg) if msg != "" else ""), opts, 130.0]

## 价签:谁的哪一件,部分修只去破损。
static func repair_label(run: Dictionary, it: Dictionary) -> String:
	var db := Db.get_data()
	var who := ""
	for u in run.party:
		if u.id == str(it.get("uid", "")):
			who = str(u.name)
	var nm: String = str(db.equipment.get(str(it.get("id", "")), {}).get("name", str(it.get("id", ""))))
	var debt := ""
	if Run.hook_flag(run, "repair_half"):
		debt = ",赊账下场破绽"
	if Run.hook_flag(run, "bell_shop"):
		debt += ",店铃少一档"
	if who == "":
		return "部分修理·%s(去掉破损,凹痕还在%s)" % [nm, debt]
	return "部分修理 %s的%s(去掉破损,凹痕还在%s)" % [who, nm, debt]

## 买下按件修之后的一句结果。
static func mend_result(run: Dictionary, it: Dictionary, g0: int) -> String:
	var nm: String = str(Db.get_data().equipment.get(str(it.get("id", "")), {}).get("name", str(it.get("id", ""))))
	var extra := ""
	if Run.hook_flag(run, "repair_half"):
		extra = "。赊账钉:下场开战破绽"
	return "已部分修理【%s】:破损已去掉,凹痕还在,金币 %d→%d%s" % [nm, g0, int(run.gold), extra]

static func _dent_bit(u: Dictionary) -> String:
	var db := Db.get_data()
	var names: Array = u.get("dented", {}).keys().filter(func(e): return not u.get("broken", {}).has(e)).map(func(e): return db.equipment.get(e, {}).get("name", str(e)))
	return (" 凹痕:" + ",".join(names)) if not names.is_empty() else ""

static func _mend_state(run: Dictionary) -> String:
	var lines := []
	for u in run.party:
		var bits := []
		var br: Dictionary = u.get("broken", {})
		if not br.is_empty():
			bits.append("破损:" + ",".join(br.keys().map(func(e): return Db.get_data().equipment[e].name)))
		var dent := _dent_bit(u).strip_edges()
		if dent != "":
			bits.append(dent)
		if not bits.is_empty():
			lines.append("%s %s" % [u.name, " ".join(bits)])
	return "\n".join(lines)

## 镶嵌/取下(升级):有空孔且背包有宝石 → 镶嵌(破损装备顺带修好);已镶嵌 → 取下。
static func socket_opts(run: Dictionary) -> Array:
	var db := Db.get_data()
	var out := []
	var has_gem: bool = not run.get("gems", []).is_empty()
	for u in run.party:
		for e in u.equip:
			var nm: String = db.equipment[e].name
			if has_gem and Rw.socket_free(u, e) > 0:
				var cost := Rw.insert_price(u, e)
				out.append({"key": "si:%s:%s" % [u.id, e], "h": 50, "off": run.gold < cost,
					"text": "%d金  镶嵌 %s→%s的%s%s" % [cost, db.run.gems[run.gems[0]].name, u.name, nm, "(破损,顺带修好)" if u.broken.has(e) else ""]})
			if not u.get("sockets", {}).get(e, []).is_empty():
				out.append({"key": "sr:%s:%s" % [u.id, e], "h": 50, "text": "取下 %s的%s上的%s" % [u.name, nm, db.run.gems[u.sockets[e].back()].name]})
	return out

static func event(run: Dictionary) -> Array:
	var e: Dictionary = Db.get_data().events[run.pending.id]
	var opts := []
	for i in run.pending.plan.size():
		var p: Dictionary = run.pending.plan[i]
		opts.append({"key": "e:%d" % i, "h": 76, "text": D.plan(run, p), "off": p.off})
	return [e.name, e.text + "\n\n金币 %d" % run.gold, opts, 200.0]

## 事件/营地之后的结果明细。
static func outcome(run: Dictionary, title: String, res: Dictionary) -> Array:
	return [title, D.result(run, res), [{"key": "ok", "text": "继续"}]]

static func drop(run: Dictionary) -> Array:
	var opts := []
	for i in run.pending.drops.size():
		var d: Dictionary = run.pending.drops[i]
		opts.append({"key": "x:%d" % i, "h": 72, "text": item_name(d.kind, d.id)})
	return ["Boss 掉落", "击败了%s!三选一。" % Db.get_data().units[run.boss].name, opts]

static func recipient(run: Dictionary, what: String) -> Array:
	var opts: Array = run.party.map(func(u): return {"key": "u:" + u.id, "text": member_line(u, run)})
	opts.append({"key": "back", "text": "返回"})
	return ["交给谁?", what, opts]

static func recruit(run: Dictionary) -> Array:
	var db := Db.get_data()
	var opts := []
	for t in run.pending.recruits:
		var u: Dictionary = db.units[t]
		opts.append({"key": "r:" + t, "h": 64, "text": "%s(%s)\n%s" % [u.name, db.races[u.race].name, active_names(kit_ids(run, t))]})
	opts.append({"key": "r:", "text": "不招募"})
	return ["招募同伴", "队伍 %d/%d(幼体不占名额)。新人只带起步套,其余靠之后的升级和节点。" % [Run.party_count(run), int(db.run.party_cap)], opts]

static func cleared(run: Dictionary) -> Array:
	var db := Db.get_data()
	var p: Dictionary = run.pending
	var lines := ["第%d层(%s)通关!" % [run.floor, db.themes[run.theme].name]]
	for id in p.get("hatched", []):
		lines.append("蛋孵化了:" + run.party.filter(func(u): return u.id == id)[0].name + "(幼体,不占名额)")
	for id in p.get("waiting", []):
		lines.append("%s 带着的蛋将在下一层通关时孵化" % run.party.filter(func(u): return u.id == id)[0].name)
	for t in p.get("unlocked", []):
		lines.append("解锁起始角色:" + db.units[t].name)
	lines.append("\n队伍:\n" + "\n".join(run.party.map(func(u): return member_line(u, run))))
	if run.phase == "victory":
		lines.append("\n全部 %d 层通关!" % Run.floor_count())
		return ["整局通关", "\n".join(lines), [{"key": "new", "text": "再来一局"}], 470.0]
	return ["通关", "\n".join(lines), [{"key": "next", "text": "前往第%d层" % (run.floor + 1)}], 470.0]

static func lost(run: Dictionary) -> Array:
	return ["全灭", "队伍在第%d层倒下了。" % run.floor, [{"key": "new", "text": "再来一局"}]]


static func _match_count(_run: Dictionary, st: Array) -> int:
	## 货架上同系遗物件数(展示用)。
	var n := 0
	for it in st:
		if typeof(it) != TYPE_DICTIONARY:
			continue
		if str(it.get("kind", "")) == "relic" and bool(it.get("match", false)):
			n += 1
	return n


static func _RELIC_TAG_ZH() -> Dictionary:
	## 与 #66 背包芯片同一套词：Tags.RELIC_TAG（力/蛋）。
	return Tags.RELIC_TAG


static func _match_tag_mark(run: Dictionary, it: Dictionary) -> String:
	## 货架项旁标出与已有遗物重合的 tags。
	var owned: Dictionary = Bias.owned_relic_tags(run)
	var hit: Array[String] = []
	var zh: Dictionary = _RELIC_TAG_ZH()
	var tags: Array = Db.get_data().relics.get(str(it.get("id", "")), {}).get("tags", [])
	for t in tags:
		var key := str(t)
		if int(owned.get(key, 0)) > 0:
			hit.append(str(zh.get(key, key)))
	if hit.is_empty():
		return ""
	return "·" + "/".join(hit)


static func _owned_tag_names(run: Dictionary) -> Array[String]:
	var owned: Dictionary = Bias.owned_relic_tags(run)
	var zh: Dictionary = _RELIC_TAG_ZH()
	var out: Array[String] = []
	for k in owned.keys():
		out.append(str(zh.get(str(k), str(k))))
	out.sort()
	return out
