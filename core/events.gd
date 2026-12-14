## 事件:进入时先把随机内容定下来(plan),选项明确写出得失;选择后返回结果明细。
## plan 每项 = {text, ops(原始), relics:[id], sell:{uid,equip,gold}, equip:{uid,id}, one:uid, off:bool,
##   dent:{uid,equip}, wet:[uid], shed:{uid,equip}, bare:[part], expose:[uid], temp:{uid,power,skill},
##   low:uid, disable:{uid,part}, dry:bool, fire:n, ice:n, broke:{uid,equip}, wear:n, linger:n}
## linger:这次破绽在原持续上再多留的回合,记在 run.mark.linger。
## inner 钉里层,rods 避雷针,keep/drop_egg 蛋保管,都记在 plan 上,下场由 run_battle.apply_mark 放桩。
## eye_wide/eye_shut/seam_wide/wrap 记在 mark 上,人上场才消耗;没上场就留到他上场。eye_aim 与 hot_extra 记在 boon,这一场就用掉。
## 下场才生效的记在 run.mark,由 run_battle.apply_mark 消耗。风推、变轻、土墙、全队湿、自燃、处决加时、敌方湿、起晚、烬石记在 run.boon。
## 斥候弱点写在结果里,不写在按钮上。火抗镀层记在队员 plated。失速记在队员 slow。本层店价记在 run.shop_tax。
## 毒记在队员 poison,进营地才消。跳过普通战记在 run.skip_battle。试学记在 trial,本层智力精神记在 mind。上一战新学的招记在队员 learned。
extends RefCounted

const Db = preload("res://core/db.gd")
const Rng = preload("res://core/rng.gd")
const Xp = preload("res://core/xp.gd")
const C = preload("res://core/combat.gd")

static func _member(run: Dictionary, id: String):
	for u in run.party:
		if u.id == id:
			return u
	return null

## 下一场会上场的人:队伍里第一个还活着的。开局缩编也是他先上。
static func _lead(run: Dictionary) -> String:
	for u in run.party:
		if int(u.hp) > 0:
			return str(u.id)
	return ""

static func _mark(run: Dictionary) -> Dictionary:
	if not run.has("mark"):
		run.mark = {"wet": [], "expose": [], "temp": {}, "dry": false, "fire": 0, "ice": 0}
	return run.mark

## 可卖的装备:可掉落、未碎。返回 {uid, equip} 或 {}(选价值最高=重量最大的一件)。
static func sellable(run: Dictionary) -> Dictionary:
	var db := Db.get_data()
	var best := {}
	var bw := -999
	for u in run.party:
		for e in u.equip:
			var eq: Dictionary = db.equipment[e]
			if eq.get("drops", true) and not u.broken.has(e) and int(eq.get("weight", 0)) > bw:
				bw = int(eq.get("weight", 0))
				best = {"uid": u.id, "equip": e}
	return best

## 可献耐久:未破、还没凹。最重的一件。
static func dentable(run: Dictionary) -> Dictionary:
	var db := Db.get_data()
	var best := {}
	var bw := -999
	for u in run.party:
		for e in u.equip:
			if u.broken.has(e) or u.get("dented", {}).has(e):
				continue
			var w := int(db.equipment[e].get("weight", 0))
			if w > bw:
				bw = w
				best = {"uid": u.id, "equip": e}
	return best

## 可卸的甲:未破、slot=armor、盖得住部位。最重的一件。
static func armor_piece(run: Dictionary) -> Dictionary:
	var db := Db.get_data()
	var best := {}
	var bw := -999
	for u in run.party:
		for e in u.equip:
			var eq: Dictionary = db.equipment[e]
			if u.broken.has(e) or str(eq.get("slot", "")) != "armor" or eq.get("cover", {}).is_empty():
				continue
			var w := int(eq.get("weight", 0))
			if w > bw:
				bw = w
				best = {"uid": u.id, "equip": e}
	return best

## 这件甲卸掉(记破损)后会裸露的部位。别的完好甲还盖着就不算。
static func _would_bare(run: Dictionary, uid: String, equip_id: String) -> Array:
	var db := Db.get_data()
	var u = _member(run, uid)
	var eq: Dictionary = db.equipment[equip_id]
	var out := []
	for p in eq.get("cover", {}):
		if int(eq.cover[p]) <= 0:
			continue
		var left := 0
		for e in u.equip:
			if str(e) == equip_id or u.broken.has(e):
				continue
			left += int(db.equipment[e].get("cover", {}).get(p, 0))
		if left <= 0 and not p in out:
			out.append(p)
	return out

## 这件甲碎掉或撬掉之后:会裸露的部位,以及还有别的甲挡着的部位。
static func _after_cover(run: Dictionary, uid: String, equip_id: String) -> Dictionary:
	var bare: Array = _would_bare(run, uid, equip_id)
	var eq: Dictionary = Db.get_data().equipment[equip_id]
	var hold := []
	for part in eq.get("cover", {}):
		if int(eq.cover[part]) <= 0 or part in bare or part in hold:
			continue
		hold.append(part)
	return {"bare": bare, "hold": hold}

## 可被砸碎的甲:未碎,且是护甲槽或盖住部位。选最重的一件。
static func breakable(run: Dictionary) -> Dictionary:
	var db := Db.get_data()
	var best := {}
	var bw := -1
	for u in run.party:
		for e in u.equip:
			if u.broken.has(e):
				continue
			var eq: Dictionary = db.equipment[e]
			if str(eq.get("slot", "")) != "armor" and eq.get("cover", {}).is_empty():
				continue
			var w := int(eq.get("weight", 0))
			if w > bw:
				bw = w
				best = {"uid": u.id, "equip": str(e)}
	return best

## 可被砸或削耐久的武器:未碎、slot=weapon。选最重的一把。
static func weapon_piece(run: Dictionary) -> Dictionary:
	var db := Db.get_data()
	var best := {}
	var bw := -1
	for u in run.party:
		for e in u.equip:
			if u.broken.has(e):
				continue
			var eq: Dictionary = db.equipment[e]
			if str(eq.get("slot", "")) != "weapon":
				continue
			var w := int(eq.get("weight", 0))
			if w > bw:
				bw = w
				best = {"uid": u.id, "equip": str(e)}
	return best

## 还活着、身上最轻的人。一样轻时留队伍里更靠前的。
static func _lightest(run: Dictionary) -> String:
	var db := Db.get_data()
	var Body = load("res://core/body.gd")
	var best := ""
	var bw := 0
	for u in run.party:
		if int(u.hp) <= 0:
			continue
		var w := int(Body.weight(db, u))
		if best == "" or w < bw:
			bw = w
			best = str(u.id)
	return best

## 能敲回完好的甲:先最重的破甲,否则最重的凹甲。完好的不动。
static func mendable(run: Dictionary) -> Dictionary:
	var db := Db.get_data()
	var broken := {}
	var dented := {}
	var bw := -1
	var dw := -1
	for u in run.party:
		if int(u.hp) <= 0:
			continue
		for e in u.equip:
			var eq: Dictionary = db.equipment[e]
			if str(eq.get("slot", "")) != "armor" and eq.get("cover", {}).is_empty():
				continue
			var w := int(eq.get("weight", 0))
			if u.broken.has(e) and w > bw:
				bw = w
				broken = {"uid": u.id, "equip": str(e)}
			elif u.get("dented", {}).has(e) and not u.broken.has(e) and w > dw:
				dw = w
				dented = {"uid": u.id, "equip": str(e)}
	return broken if not broken.is_empty() else dented

## 可撬的外层:已凹、未碎,而且同一部位下面还有一件没碎的甲。选最重的一件。
static func peelable(run: Dictionary) -> Dictionary:
	var db := Db.get_data()
	var best := {}
	var bw := -1
	for u in run.party:
		if int(u.hp) <= 0:
			continue
		for e in u.equip:
			if u.broken.has(e) or not u.get("dented", {}).has(e):
				continue
			var eq: Dictionary = db.equipment[e]
			if eq.get("cover", {}).is_empty():
				continue
			var inner_id := ""
			var outer := false
			for part in eq.cover:
				if int(eq.cover[part]) <= 0:
					continue
				var stack: Array = []
				for e2 in u.equip:
					if u.broken.has(e2):
						continue
					if int(db.equipment[e2].get("cover", {}).get(part, 0)) > 0:
						stack.append(str(e2))
				if stack.size() >= 2 and str(stack[stack.size() - 1]) == str(e):
					outer = true
					if inner_id == "":
						inner_id = str(stack[stack.size() - 2])
			if not outer or inner_id == "":
				continue
			var w := int(eq.get("weight", 0))
			if w > bw:
				bw = w
				best = {"uid": u.id, "equip": str(e), "inner": inner_id}
	return best

## 可钉的里层:未破未凹,而且同一部位上面还有一件没碎的甲。选最重的一件。
static func inner_piece(run: Dictionary) -> Dictionary:
	var db := Db.get_data()
	var best := {}
	var bw := -1
	for u in run.party:
		if int(u.hp) <= 0:
			continue
		var seen := {}
		for e in u.equip:
			if u.broken.has(e) or u.get("dented", {}).has(e):
				continue
			var eq: Dictionary = db.equipment[e]
			if eq.get("cover", {}).is_empty():
				continue
			var outer_id := ""
			for part in eq.cover:
				if int(eq.cover[part]) <= 0:
					continue
				var stack: Array = []
				for e2 in u.equip:
					if u.broken.has(e2):
						continue
					if int(db.equipment[e2].get("cover", {}).get(part, 0)) > 0:
						stack.append(str(e2))
				if stack.size() >= 2 and str(e) != str(stack[stack.size() - 1]):
					outer_id = str(stack[stack.size() - 1])
					break
			if outer_id == "" or seen.has(str(e)):
				continue
			seen[str(e)] = true
			var w := int(eq.get("weight", 0))
			if w > bw:
				bw = w
				best = {"uid": u.id, "equip": str(e), "outer": outer_id}
	return best

static func _armor_sum(u: Dictionary) -> int:
	var db := Db.get_data()
	var n := 0
	for part in db.parts.order:
		n += C.armor(db, u, str(part))
	return n

## 护甲最厚的活人。一样厚时留队伍里更靠前的。没甲也能抱。
static func keeper(run: Dictionary) -> String:
	var best := ""
	var bw := -1
	for u in run.party:
		if int(u.hp) <= 0:
			continue
		var w := _armor_sum(u)
		if best == "" or w > bw:
			bw = w
			best = str(u.id)
	return best

static func held_egg(run: Dictionary):
	for u in run.party:
		if int(u.hp) > 0 and u.get("egg") != null:
			return u
	return null

## 还没碎、壳上开着眼孔的最重一件(铁盔/护颈盔/石面)。
static func eye_piece(run: Dictionary) -> Dictionary:
	var db := Db.get_data()
	var best := {}
	var bw := -1
	for u in run.party:
		if int(u.hp) <= 0:
			continue
		for e in u.equip:
			if u.broken.has(e):
				continue
			var gaps: Array = db.aim.get("shells", {}).get(e, {}).get("gaps", [])
			if not "eye" in gaps:
				continue
			var w := int(db.equipment[e].get("weight", 0))
			if w > bw:
				bw = w
				best = {"uid": str(u.id), "equip": str(e)}
	return best

## 还没碎的最重甲,凹了也算。缝口剖的是这一件。
static func seam_host(run: Dictionary) -> Dictionary:
	var db := Db.get_data()
	var best := {}
	var bw := -1
	for u in run.party:
		if int(u.hp) <= 0:
			continue
		for e in u.equip:
			if u.broken.has(e):
				continue
			var eq: Dictionary = db.equipment[e]
			if str(eq.get("slot", "")) != "armor" and eq.get("cover", {}).is_empty():
				continue
			var w := int(eq.get("weight", 0))
			if w > bw:
				bw = w
				best = {"uid": str(u.id), "equip": str(e)}
	return best

## 还没凹、还没碎的最重甲。
static func fresh_armor(run: Dictionary) -> Dictionary:
	var db := Db.get_data()
	var best := {}
	var bw := -1
	for u in run.party:
		if int(u.hp) <= 0:
			continue
		for e in u.equip:
			if u.broken.has(e) or u.get("dented", {}).has(e):
				continue
			var eq: Dictionary = db.equipment[e]
			if str(eq.get("slot", "")) != "armor" and eq.get("cover", {}).is_empty():
				continue
			var w := int(eq.get("weight", 0))
			if w > bw:
				bw = w
				best = {"uid": str(u.id), "equip": str(e)}
	return best

static func _fresh_on(run: Dictionary, uid: String) -> Dictionary:
	var db := Db.get_data()
	var u = _member(run, uid)
	if u == null:
		return {}
	var best := ""
	var bw := -1
	for e in u.equip:
		if u.broken.has(e) or u.get("dented", {}).has(e):
			continue
		var eq: Dictionary = db.equipment[e]
		if str(eq.get("slot", "")) != "armor" and eq.get("cover", {}).is_empty():
			continue
		var w := int(eq.get("weight", 0))
		if w > bw:
			bw = w
			best = str(e)
	if best == "":
		return {}
	return {"uid": uid, "equip": best}

## 除最轻的人以外,护甲最厚的活人。只有一个人时就是他。
static func _tank(run: Dictionary) -> String:
	var light := _lightest(run)
	var best := ""
	var bw := -1
	for u in run.party:
		if int(u.hp) <= 0 or str(u.id) == light:
			continue
		var w := _armor_sum(u)
		if best == "" or w > bw:
			bw = w
			best = str(u.id)
	return best if best != "" else light

## 眼孔盔交给头甲最薄的另一个活人。没有盔或没有同伴则 {}。
static func helm_pass(run: Dictionary) -> Dictionary:
	var piece := eye_piece(run)
	if piece.is_empty():
		return {}
	var db := Db.get_data()
	var best := ""
	var ba := 9999
	for u in run.party:
		if int(u.hp) <= 0 or str(u.id) == str(piece.uid):
			continue
		var a := C.armor(db, u, "head")
		if best == "" or a < ba:
			ba = a
			best = str(u.id)
	if best == "":
		return {}
	return {"from": str(piece.uid), "to": best, "equip": str(piece.equip)}

static func _head_left(run: Dictionary, uid: String, equip_id: String) -> int:
	var db := Db.get_data()
	var u = _member(run, uid)
	var n := 0
	for e in u.equip:
		if str(e) == equip_id or u.broken.has(e):
			continue
		n += int(db.equipment[e].get("cover", {}).get("head", 0))
	return n

static func _able(run: Dictionary, part: String) -> String:
	var by_hp: Array = run.party.duplicate()
	by_hp.sort_custom(func(a, b): return int(a.hp) < int(b.hp))
	for k in range(by_hp.size() - 1, -1, -1):
		if int(by_hp[k].hp) <= 0:
			continue
		if not by_hp[k].get("disabled", {}).has(part):
			return str(by_hp[k].id)
	return ""

static func _socket_free(u: Dictionary, e: String) -> int:
	var cap := int(Db.get_data().equipment[e].get("sockets", 0))
	return cap - u.get("sockets", {}).get(e, []).size()

## 有空孔的最重甲。没有则 {}。
static func open_socket(run: Dictionary) -> Dictionary:
	var db := Db.get_data()
	var best := {}
	var bw := -1
	for u in run.party:
		if int(u.hp) <= 0:
			continue
		for e in u.equip:
			var eq: Dictionary = db.equipment[e]
			if str(eq.get("slot", "")) != "armor" or _socket_free(u, str(e)) <= 0:
				continue
			var w := int(eq.get("weight", 0))
			if w > bw:
				bw = w
				best = {"uid": u.id, "equip": str(e)}
	return best

## 上一战新学会招的人。开战结算开头会清掉,所以只留到下一次开战前。
static func learner(run: Dictionary):
	for u in run.party:
		if int(u.hp) > 0 and str(u.get("learned", "")) != "" and Db.get_data().skills.has(str(u.learned)):
			return u
	return null

## 把那一招试给一个还不会的活人。都会了就没有可试的人。
static func echo_target(run: Dictionary) -> Dictionary:
	var src = learner(run)
	if src == null:
		return {}
	var sk := str(src.learned)
	for u in run.party:
		if int(u.hp) <= 0 or sk in u.skills:
			continue
		return {"uid": str(u.id), "skill": sk, "from": str(src.id)}
	return {}

## 从当前节点往前走,先碰到的精英;没有就用本层首领。
static func next_mark(run: Dictionary) -> Dictionary:
	var nodes: Array = run.get("map", {}).get("nodes", [])
	if nodes.is_empty():
		return {}
	var by_id := {}
	for n in nodes:
		by_id[int(n.id)] = n
	var q: Array = []
	var at := int(run.get("at", -1))
	if at >= 0 and by_id.has(at):
		q = by_id[at].get("next", []).duplicate()
	else:
		for n2 in nodes:
			if int(n2.row) == 0:
				q.append(int(n2.id))
	var seen := {}
	var elite := {}
	var elite_row := 9999
	var boss := {}
	while not q.is_empty():
		var id := int(q.pop_front())
		if seen.has(id) or not by_id.has(id):
			continue
		seen[id] = true
		var n3: Dictionary = by_id[id]
		if str(n3.type) == "elite":
			if elite.is_empty() or int(n3.row) < elite_row or (int(n3.row) == elite_row and int(n3.id) < int(elite.id)):
				elite = n3
				elite_row = int(n3.row)
		elif str(n3.type) == "boss" and boss.is_empty():
			boss = n3
		for nx in n3.get("next", []):
			q.append(int(nx))
	return elite if not elite.is_empty() else boss

## 这个人此刻最该被点破的一点:怕火、甲缝、头裸、导电、躯干裸。
static func fault_of(db: Dictionary, u: Dictionary) -> String:
	var tags: Array = db.races[u.race].get("tags", [])
	if "weak_fire" in tags:
		return "怕火"
	var shells: Dictionary = db.get("aim", {}).get("shells", {})
	var broken: Dictionary = u.get("broken", {})
	for e in u.get("equip", []):
		if broken.has(e):
			continue
		var gaps: Array = shells.get(e, {}).get("gaps", [])
		if not gaps.is_empty():
			return "甲缝"
	var Binds = load("res://core/binds.gd")
	if Binds.has_part(db, u, "head") and C.armor(db, u, "head") <= 0:
		return "头裸"
	if "conductive" in tags:
		return "导电"
	for e2 in u.get("equip", []):
		if broken.has(e2):
			continue
		var eq: Dictionary = db.equipment[e2]
		var mat := str(eq.get("material", ""))
		var metal: bool = mat in ["iron", "copper"] or "conductive" in eq.get("tags", [])
		if metal and C.surfaced(db, u, str(e2)):
			return "导电"
	if Binds.has_part(db, u, "torso") and C.armor(db, u, "torso") <= 0:
		return "躯干裸"
	return "无缝"

## 用和开战相同的抽法看下一场精英或首领,返回 {kind,fault,name,text,node}。
static func peek_fault(run: Dictionary, n: Dictionary) -> Dictionary:
	if n.is_empty() or str(run.get("theme", "")) == "":
		return {}
	var db := Db.get_data()
	if not db.themes.has(run.theme):
		return {}
	var th: Dictionary = db.themes[run.theme]
	var r := Rng.make(run.seed, "battle%d_%d" % [int(run.floor), int(n.id)])
	var Pace = load("res://core/pace.gd")
	var foes: Array = []
	if str(n.type) == "boss":
		foes = [str(run.get("boss", ""))] + th.get("boss_adds", [])
	elif str(n.type) == "elite":
		foes = Pace.pick_foes(run, n, th, r, Rng.pick(r, th.elites))
	if foes.is_empty() or not db.units.has(str(foes[0])):
		return {}
	var tpl := str(foes[0])
	var src: Dictionary = db.units[tpl]
	var u := {"id": "peek", "tpl": tpl, "team": "enemy", "race": src.race, "equip": src.equip.duplicate(),
		"broken": {}, "dented": {}, "hp": 1, "skills": src.get("skills", []).duplicate(), "disabled": {}, "st": {}}
	Pace.apply_foe(run, n, u)
	var kind := "精英" if str(n.type) == "elite" else "首领"
	var fault := fault_of(db, u)
	return {"kind": kind, "fault": fault, "name": str(src.name), "node": int(n.id),
		"text": "下一%s弱点:%s(%s)" % [kind, fault, src.name]}

static func plan(run: Dictionary, id: String) -> Array:
	var db := Db.get_data()
	var out := []
	var taken := []
	var by_hp: Array = run.party.duplicate()
	by_hp.sort_custom(func(a, b): return a.hp < b.hp)
	for i in db.events[id].choices.size():
		var ch: Dictionary = db.events[id].choices[i]
		var o: Dictionary = ch.ops
		var p := {"text": ch.text, "ops": o, "relics": [], "off": run.gold + int(o.get("gold", 0)) < 0}
		var Bias = load("res://core/relic_bias.gd")
		var Pace = load("res://core/pace.gd")
		var ww: Dictionary = Pace.filter_relic_weights(run, Bias.weights(run))
		for t in taken:
			ww.erase(t)
		var owned_tags: Dictionary = Bias.owned_relic_tags(run)
		var rr := Rng.make(run.seed, "ev%d_%d_%d" % [run.floor, run.at, i])
		for _j in int(o.get("relic", 0)):
			if ww.is_empty():
				break
			var pool: Dictionary = Bias.prefer_match(ww, owned_tags)
			var r = Rng.weighted(rr, pool)
			if r == null or r == "":
				break
			p.relics.append(r)
			taken.append(r)
			ww.erase(r)
		if o.has("relic_id"):
			var rid := str(o.relic_id)
			if rid in run.relics or not db.relics.has(rid):
				p.off = true
			else:
				p.relics.append(rid)
				taken.append(rid)
		if int(o.get("drop_relic", 0)) > 0:
			if run.relics.is_empty():
				p.off = true
			else:
				p.drop_relic = str(run.relics[run.relics.size() - 1])
		if o.has("sell"):
			var sl := sellable(run)
			p.off = p.off or sl.is_empty()
			if not sl.is_empty():
				p.sell = {"uid": sl.uid, "equip": sl.equip, "gold": int(o.sell)}
		if int(o.get("break_armor", 0)) > 0:
			var br := breakable(run)
			p.off = p.off or br.is_empty()
			if not br.is_empty():
				p.broke = br
				var cover := _after_cover(run, br.uid, br.equip)
				p.bare = cover.bare
				p.hold = cover.hold
		if o.has("equip") and not by_hp.is_empty():
			var uid := ""
			if int(o.get("wear", 0)) > 0:
				for u2 in by_hp:
					if not u2.equip.has(str(o.equip)):
						uid = u2.id
						break
				if uid == "":
					p.off = true
			else:
				uid = by_hp[0].id
			if uid != "":
				p.equip = {"uid": uid, "id": str(o.equip)}
				if int(o.get("wear", 0)) > 0:
					p.wear = int(o.wear)
		if (o.has("hp_one") or o.has("xp_one")) and not by_hp.is_empty():
			p.one = by_hp[-1].id
		if int(o.get("hp_low", 0)) != 0 and not by_hp.is_empty():
			p.low = by_hp[0].id
		if int(o.get("dent", 0)) > 0:
			var dn := dentable(run)
			p.off = p.off or dn.is_empty()
			if not dn.is_empty():
				p.dent = dn
		if int(o.get("wet_all", 0)) > 0:
			var ids := []
			for u in run.party:
				if int(u.hp) > 0:
					ids.append(u.id)
			p.wet = ids
		elif int(o.get("wet_one", 0)) > 0:
			var lead := _lead(run)
			if lead != "":
				p.wet = [lead]
		if int(o.get("shed", 0)) > 0:
			var ar := armor_piece(run)
			p.off = p.off or ar.is_empty()
			if not ar.is_empty():
				p.shed = ar
				p.bare = _would_bare(run, ar.uid, ar.equip)
		if o.has("disable") and str(o.disable) != "":
			var part := str(o.disable)
			if p.has("low") or p.has("one"):
				var did := str(p.low) if p.has("low") else str(p.one)
				if did != "":
					p.disable = {"uid": did, "part": part}
			else:
				var who2 := ""
				for k in range(by_hp.size() - 1, -1, -1):
					if not by_hp[k].get("disabled", {}).has(part):
						who2 = by_hp[k].id
						break
				if who2 == "":
					p.off = true
				else:
					p.disable = {"uid": who2, "part": part, "wounds": true}
		if int(o.get("dry", 0)) > 0:
			p.dry = true
		if int(o.get("fire", 0)) > 0:
			p.fire = int(o.fire)
		if int(o.get("ice", 0)) > 0:
			p.ice = int(o.ice)
		if int(o.get("peel", 0)) > 0:
			var pe := peelable(run)
			p.off = p.off or pe.is_empty()
			if not pe.is_empty():
				p.peeled = {"uid": pe.uid, "equip": pe.equip}
				p.inner = str(pe.inner)
				var cover2 := _after_cover(run, pe.uid, pe.equip)
				p.bare = cover2.bare
				p.hold = cover2.hold
		if int(o.get("inner", 0)) > 0:
			var inn := inner_piece(run)
			p.off = p.off or inn.is_empty()
			if not inn.is_empty():
				p.dent = {"uid": inn.uid, "equip": inn.equip}
				p.inner_nail = true
				p.inner_outer = str(inn.outer)
		if int(o.get("rods", 0)) > 0:
			p.rods = int(o.rods)
		if int(o.get("keep", 0)) > 0:
			var kid := keeper(run)
			if kid == "":
				p.off = true
			else:
				p.keep = kid
				var src = held_egg(run)
				if src != null:
					p.egg_from = str(src.id)
					if typeof(src.egg) == TYPE_DICTIONARY:
						p.egg = src.egg.duplicate(true)
					else:
						p.egg = {"tpl": str(src.egg), "floor": int(run.floor)}
				else:
					p.egg = {"tpl": "brigand_juv", "floor": int(run.floor)}
		if int(o.get("drop_egg", 0)) > 0:
			var src3 = held_egg(run)
			if src3 == null:
				p.egg_none = true
			else:
				var tpl := str(src3.egg.tpl) if typeof(src3.egg) == TYPE_DICTIONARY else str(src3.egg)
				p.drop_egg = {"uid": str(src3.id), "tpl": tpl}
		var who := ""
		if p.has("shed"):
			who = str(p.shed.uid)
		elif p.has("peeled"):
			who = str(p.peeled.uid)
		elif p.has("one"):
			who = str(p.one)
		elif p.has("low"):
			who = str(p.low)
		elif p.has("dent"):
			who = str(p.dent.uid)
		elif str(p.get("keep", "")) != "":
			who = str(p.keep)
		else:
			who = _lead(run)
		var skip := false
		if int(o.get("peel", 0)) > 0 and not p.has("peeled"):
			skip = true
		if int(o.get("inner", 0)) > 0 and not p.get("inner_nail", false):
			skip = true
		if int(o.get("dent", 0)) > 0 and not p.has("dent") and (int(o.get("expose", 0)) > 0 or int(o.get("linger", 0)) > 0):
			skip = true
		if int(o.get("keep", 0)) > 0 and str(p.get("keep", "")) == "":
			skip = true
		if int(o.get("expose", 0)) > 0 and who != "" and not skip:
			p.expose = [who]
		if int(o.get("linger", 0)) > 0 and who != "" and not skip:
			if not p.has("expose"):
				p.expose = [who]
			p.linger = int(o.linger)
		var tp := int(o.get("temp_power", 0))
		var ts := int(o.get("temp_skill", 0))
		if (tp != 0 or ts != 0) and who != "":
			p.temp = {"uid": who, "power": tp, "skill": ts}
		if float(o.get("shop_mult", 0)) > 0.0:
			var peek := peek_fault(run, next_mark(run))
			if peek.is_empty():
				p.off = true
			else:
				p.scout = peek
		if int(o.get("plate", 0)) > 0:
			var pl := armor_piece(run)
			p.off = p.off or pl.is_empty()
			if not pl.is_empty():
				p.plate = pl
		if int(o.get("break_weapon", 0)) > 0:
			var wp := weapon_piece(run)
			p.off = p.off or wp.is_empty()
			if not wp.is_empty():
				p.smashed = wp
		if int(o.get("nick", 0)) > 0:
			var nw := weapon_piece(run)
			if nw.is_empty():
				var lead := _lead(run)
				if lead == "":
					p.off = true
				else:
					p.expose = [lead]
					p.nick_bare = true
			else:
				p.nicked = nw
		if int(o.get("slow", 0)) > 0:
			var lg := _lightest(run)
			if lg == "":
				p.off = true
			else:
				p.slow = lg
		if int(o.get("mend", 0)) > 0:
			var md := mendable(run)
			p.off = p.off or md.is_empty()
			if not md.is_empty():
				p.mended = md
		if int(o.get("die", 0)) > 0:
			var face := Rng.make(run.seed, "die%d_%d" % [run.floor, run.at]).randf() < 0.5
			if face:
				var hole := open_socket(run)
				var who_hot := _lead(run)
				if not hole.is_empty():
					who_hot = str(hole.uid)
				if who_hot == "":
					p.off = true
				else:
					p.face = "win"
					p.hot_uid = who_hot
					if not hole.is_empty():
						p.gem = {"uid": hole.uid, "equip": hole.equip, "id": "cinder"}
			else:
				var dn := dentable(run)
				var stake := int(o.get("stake", 0))
				p.face = "lose"
				if dn.is_empty():
					p.off = true
					p.die_why = "(没有可凹的甲)"
				elif run.gold < stake:
					p.off = true
					p.die_why = "(金币不足)"
				else:
					p.dent = dn
					p.die_gold = -stake
		if int(o.get("poison", 0)) > 0:
			var poisoned := []
			for u3 in run.party:
				if int(u3.hp) > 0:
					poisoned.append(u3.id)
			if poisoned.is_empty():
				p.off = true
			else:
				p.poison = poisoned
		if int(o.get("mud", 0)) > 0:
			p.mud = int(o.mud)
		if int(o.get("puddle", 0)) > 0:
			p.puddle = int(o.puddle)
		if int(o.get("echo", 0)) > 0:
			var ec := echo_target(run)
			p.off = p.off or ec.is_empty()
			if not ec.is_empty():
				p.echo = ec
		if int(o.get("hush", 0)) > 0:
			var src2 = learner(run)
			var hid := str(src2.id) if src2 != null else _lead(run)
			if hid == "":
				p.off = true
			else:
				p.expose = [hid]
		if str(o.get("eye", "")) == "wide":
			var wide := eye_piece(run)
			if wide.is_empty():
				p.off = true
				p.eye_fail = "none"
			else:
				p.eye = wide
				p.eye_mode = "wide"
				p.expose = [str(wide.uid)]
				p.eye_aim = 1.6
		elif str(o.get("eye", "")) == "shut":
			var shut := eye_piece(run)
			if not shut.is_empty():
				p.eye = shut
				p.eye_mode = "shut"
				p.dent = shut
			else:
				var hid2 := _able(run, "head")
				if hid2 == "":
					p.off = true
					p.erase("ice")
					p.eye_fail = "none"
				else:
					p.disable = {"uid": hid2, "part": "head", "wounds": true}
					p.eye_fail = "ice"
		if int(o.get("seam", 0)) > 0:
			var host := seam_host(run)
			if host.is_empty():
				p.off = true
				p.seam_fail = true
			else:
				p.seam_who = str(host.uid)
				p.seam_equip = str(host.equip)
				p.expose = [str(host.uid)]
		if int(o.get("keep_armor", 0)) > 0:
			var kept := fresh_armor(run)
			if kept.is_empty():
				var lead2 := _lead(run)
				if lead2 == "":
					p.off = true
					p.erase("mud")
				else:
					p.expose = [lead2]
					p.armor_fail = true
			else:
				p.dent = kept
				p.armor_keep = true
		if str(o.get("wrap", "")) == "rubber":
			var lid := _lightest(run)
			if lid == "":
				p.off = true
				p.erase("mud")
			else:
				p.wrap = {"uid": lid, "kind": "rubber"}
				var on := _fresh_on(run, lid)
				if on.is_empty():
					p.expose = [lid]
				else:
					p.dent = on
		elif str(o.get("wrap", "")) == "copper":
			var tid := _tank(run)
			if tid == "":
				p.off = true
				p.erase("puddle")
			else:
				p.wrap = {"uid": tid, "kind": "copper"}
				p.wet = [tid]
				p.expose = [tid]
		if int(o.get("pass_helm", 0)) > 0:
			var mv := helm_pass(run)
			if mv.is_empty():
				p.off = true
				p.pass_fail = true
			else:
				p.passed = mv
				p.expose = [str(mv.from)]
				p.head_left = _head_left(run, str(mv.from), str(mv.equip))
		if int(o.get("keep_helm", 0)) > 0:
			var stay := eye_piece(run)
			if stay.is_empty():
				var lead3 := _lead(run)
				if lead3 == "":
					p.off = true
				else:
					p.expose = [lead3]
					p.puddle = 2
					p.helm_fail = true
			else:
				p.helm = stay
				p.dent = stay
				p.expose = [str(stay.uid)]
				p.helm_keep = true
		out.append(p)
	return out

static func _add_unique(arr: Array, id: String) -> void:
	if id != "" and not id in arr:
		arr.append(id)

static func _boon_add(run: Dictionary, o: Dictionary) -> Dictionary:
	var add := {}
	if int(o.get("wind", 0)) > 0:
		add.wind = int(o.wind)
	if int(o.get("light", 0)) > 0:
		add.light = int(o.light)
	if int(o.get("walls", 0)) > 0:
		add.walls = int(o.walls)
	if int(o.get("wet_next", 0)) > 0:
		add.wet = true
	if int(o.get("kindle", 0)) > 0:
		add.kindle = true
	if float(o.get("exec", 0)) > 0.0:
		add.exec = float(o.exec)
	if float(o.get("hot_extra", 0)) > 0.0:
		add.hot_extra = float(o.hot_extra)
	if int(o.get("wet_foe", 0)) > 0:
		add.wet_foe = true
	if add.is_empty():
		return {}
	var b: Dictionary = run.get("boon", {})
	for k in add:
		if k in ["wet", "kindle", "wet_foe"]:
			b[k] = true
		elif k == "exec":
			b.exec = float(b.get("exec", 0.0)) + float(add.exec)
		elif k == "hot_extra":
			b.hot_extra = float(b.get("hot_extra", 0.0)) + float(add.hot_extra)
		else:
			b[k] = int(b.get(k, 0)) + int(add[k])
	run.boon = b
	return add

## 执行第 i 个选项,返回结果明细 {gold:[前,后], hp:{id:[前,后]}, cap:{id:[前,后]}, xp:{id:n}, ups:{id:等级}, relics, sold, equip, dent, wet, dry, fire, ice, shed, bare, expose, temp, disable, boon, broke, wear}。
static func apply(run: Dictionary, p: Dictionary) -> Dictionary:
	var db := Db.get_data()
	var o: Dictionary = p.ops
	var res := {"gold": [run.gold, run.gold], "hp": {}, "cap": {}, "xp": {}, "ups": {}, "relics": p.relics, "sold": p.get("sold", {}), "equip": {}}
	var before := {}
	for u in run.party:
		before[u.id] = [u.hp, u.max_hp]
	run.gold += int(o.get("gold", 0))
	if p.has("sell"):
		var seller = _member(run, p.sell.uid)
		seller.equip.erase(p.sell.equip)
		run.gold += int(p.sell.gold)
		res.sold = p.sell
	if p.has("broke"):
		var smashed = _member(run, p.broke.uid)
		smashed.broken[p.broke.equip] = true
		if smashed.has("dented"):
			smashed.dented.erase(p.broke.equip)
		res.broke = p.broke
		res.bare = C.bare_parts(db, smashed)
		if not p.get("hold", []).is_empty():
			res.hold = p.hold
	if p.has("equip"):
		var wearer = _member(run, p.equip.uid)
		wearer.equip.append(p.equip.id)
		res.equip = p.equip
		if int(p.get("wear", 0)) > 0:
			if not wearer.has("wear"):
				wearer.wear = {}
			wearer.wear[p.equip.id] = int(p.wear)
			res.wear = {"uid": p.equip.uid, "id": p.equip.id, "n": int(p.wear)}
	if p.has("dent"):
		var du = _member(run, p.dent.uid)
		if not du.has("dented"):
			du.dented = {}
		du.dented[p.dent.equip] = true
		res.dent = p.dent
		if p.get("inner_nail", false):
			res.inner_nail = true
			res.inner_outer = str(p.get("inner_outer", ""))
	if p.has("shed"):
		var su = _member(run, p.shed.uid)
		su.broken[p.shed.equip] = true
		su.get("dented", {}).erase(p.shed.equip)
		res.shed = p.shed
		res.bare = C.bare_parts(db, su)
	if p.has("disable"):
		var hurt = _member(run, p.disable.uid)
		var part := str(p.disable.part)
		if not hurt.has("disabled"):
			hurt.disabled = {}
		hurt.disabled[part] = true
		if p.disable.get("wounds", false):
			var th := int(db.config.wound.threshold)
			if not hurt.has("wounds"):
				hurt.wounds = {}
			hurt.wounds[part] = maxi(int(hurt.wounds.get(part, 0)), th)
		res.disable = {"uid": p.disable.uid, "part": part}
	for u in run.party:
		var one: bool = u.id == p.get("one", "")
		var low: bool = u.id == p.get("low", "")
		u.max_hp = maxi(1, u.max_hp + int(o.get("cap_all", 0)))
		var d: int = int(o.get("hp_all", 0)) + (int(o.get("hp_one", 0)) if one else 0) + (int(o.get("hp_low", 0)) if low else 0) + ceili(u.max_hp * float(o.get("heal_ratio", 0)))
		u.hp = clampi(u.hp + d, 1, u.max_hp)
		var x: int = int(o.get("xp_all", 0)) + (int(o.get("xp_one", 0)) if one else 0)
		if x > 0:
			res.xp[u.id] = x
			if Xp.gain(db, u, x) > 0:
				res.ups[u.id] = u.level
		if u.hp != before[u.id][0]:
			res.hp[u.id] = [before[u.id][0], u.hp]
		if u.max_hp != before[u.id][1]:
			res.cap[u.id] = [before[u.id][1], u.max_hp]
	if p.has("wet") or p.get("dry", false) or int(p.get("fire", 0)) > 0 or int(p.get("ice", 0)) > 0 or p.has("expose") or p.has("temp") or int(p.get("mud", 0)) > 0 or int(p.get("rods", 0)) > 0 or int(p.get("puddle", 0)) > 0 or str(p.get("eye_mode", "")) != "" or str(p.get("seam_who", "")) != "" or p.has("wrap"):
		var m := _mark(run)
		for id in p.get("wet", []):
			_add_unique(m.wet, str(id))
		if p.get("dry", false):
			m.dry = true
		m.fire = int(m.fire) + int(p.get("fire", 0))
		m.ice = int(m.ice) + int(p.get("ice", 0))
		m.mud = int(m.get("mud", 0)) + int(p.get("mud", 0))
		for id in p.get("expose", []):
			_add_unique(m.expose, str(id))
		if p.has("temp"):
			var tid := str(p.temp.uid)
			if not m.temp.has(tid):
				m.temp[tid] = {"power": 0, "skill": 0}
			m.temp[tid].power = int(m.temp[tid].power) + int(p.temp.power)
			m.temp[tid].skill = int(m.temp[tid].skill) + int(p.temp.skill)
			res.temp = {"uid": tid, "power": int(p.temp.power), "skill": int(p.temp.skill)}
		if p.has("wet"):
			res.wet = p.wet.duplicate()
		if p.get("dry", false):
			res.dry = true
		if int(p.get("fire", 0)) > 0:
			res.fire = int(p.fire)
		if int(p.get("ice", 0)) > 0:
			res.ice = int(p.ice)
		if int(p.get("mud", 0)) > 0:
			res.mud = int(p.mud)
		m.rods = int(m.get("rods", 0)) + int(p.get("rods", 0))
		if int(p.get("rods", 0)) > 0:
			res.rods = int(p.rods)
		m.puddle = int(m.get("puddle", 0)) + int(p.get("puddle", 0))
		if int(p.get("puddle", 0)) > 0:
			res.puddle = int(p.puddle)
		if str(p.get("eye_mode", "")) == "wide":
			m.eye_wide = str(p.eye.uid)
			res.eye = {"mode": "wide", "uid": str(p.eye.uid), "equip": str(p.eye.equip)}
		elif str(p.get("eye_mode", "")) == "shut":
			m.eye_shut = str(p.eye.uid)
			res.eye = {"mode": "shut", "uid": str(p.eye.uid), "equip": str(p.eye.equip)}
		if str(p.get("seam_who", "")) != "":
			m.seam_wide = str(p.seam_who)
			res.seam = {"uid": str(p.seam_who), "equip": str(p.get("seam_equip", ""))}
		if p.has("wrap"):
			m.wrap = {"uid": str(p.wrap.uid), "kind": str(p.wrap.kind)}
			res.wrap = m.wrap
		if p.has("expose"):
			res.expose = p.expose.duplicate()
		if int(p.get("linger", 0)) > 0 and p.has("expose"):
			if not m.has("linger"):
				m.linger = {}
			for lid in p.expose:
				m.linger[str(lid)] = int(m.linger.get(str(lid), 0)) + int(p.linger)
			res.linger = int(p.linger)
	if p.has("peeled"):
		var peeled = _member(run, p.peeled.uid)
		peeled.broken[p.peeled.equip] = true
		if peeled.has("dented"):
			peeled.dented.erase(p.peeled.equip)
		if peeled.has("wear"):
			peeled.wear.erase(p.peeled.equip)
		res.peeled = p.peeled
		res.bare = C.bare_parts(db, peeled)
		if not p.get("hold", []).is_empty():
			res.hold = p.hold
		if str(p.get("inner", "")) != "":
			res.inner_id = str(p.inner)
	if p.has("drop_egg"):
		var eg = _member(run, p.drop_egg.uid)
		if eg != null:
			eg.egg = null
		res.drop_egg = p.drop_egg
	if p.has("passed"):
		var giver = _member(run, str(p.passed.from))
		var recv = _member(run, str(p.passed.to))
		var eid := str(p.passed.equip)
		var was_dent: bool = giver.get("dented", {}).has(eid)
		var wear_n := int(giver.get("wear", {}).get(eid, 0))
		var socks: Array = giver.get("sockets", {}).get(eid, []).duplicate()
		giver.equip.erase(eid)
		if giver.has("dented"):
			giver.dented.erase(eid)
		if giver.has("wear"):
			giver.wear.erase(eid)
		if giver.has("sockets"):
			giver.sockets.erase(eid)
		recv.equip.append(eid)
		if was_dent:
			if not recv.has("dented"):
				recv.dented = {}
			recv.dented[eid] = true
		if wear_n > 0:
			if not recv.has("wear"):
				recv.wear = {}
			recv.wear[eid] = wear_n
		if not socks.is_empty():
			if not recv.has("sockets"):
				recv.sockets = {}
			recv.sockets[eid] = socks
		res.passed = p.passed
		res.head_left = int(p.get("head_left", 0))
	if str(p.get("keep", "")) != "":
		var kid := str(p.keep)
		if str(p.get("egg_from", "")) != "" and str(p.egg_from) != kid:
			var src = _member(run, str(p.egg_from))
			if src != null:
				src.egg = null
		_member(run, kid).egg = p.egg
		res.keep = {"uid": kid, "tpl": str(p.egg.tpl) if typeof(p.egg) == TYPE_DICTIONARY else str(p.egg), "from": str(p.get("egg_from", ""))}
	if str(p.get("drop_relic", "")) != "":
		run.relics.erase(str(p.drop_relic))
		res.drop_relic = str(p.drop_relic)
	if p.has("plate"):
		var plated = _member(run, p.plate.uid)
		plated.plated = str(p.plate.equip)
		res.plate = p.plate
	if p.has("smashed"):
		var smashed = _member(run, p.smashed.uid)
		smashed.broken[p.smashed.equip] = true
		if smashed.has("dented"):
			smashed.dented.erase(p.smashed.equip)
		if smashed.has("wear"):
			smashed.wear.erase(p.smashed.equip)
		res.smashed = p.smashed
	if p.has("nicked"):
		var nicked = _member(run, p.nicked.uid)
		if not nicked.has("wear"):
			nicked.wear = {}
		nicked.wear[p.nicked.equip] = 1
		res.nicked = {"uid": p.nicked.uid, "id": p.nicked.equip, "n": 1}
	if p.has("slow"):
		var slowed = _member(run, str(p.slow))
		slowed.slow = true
		res.slow = str(p.slow)
	if p.has("mended"):
		var fixed = _member(run, p.mended.uid)
		fixed.broken.erase(p.mended.equip)
		if fixed.has("dented"):
			fixed.dented.erase(p.mended.equip)
		if fixed.has("wear"):
			fixed.wear.erase(p.mended.equip)
		res.mended = p.mended
	if p.has("gem"):
		var host = _member(run, p.gem.uid)
		if not host.has("sockets"):
			host.sockets = {}
		if not host.sockets.has(p.gem.equip):
			host.sockets[p.gem.equip] = []
		host.sockets[p.gem.equip].append(str(p.gem.id))
		res.gem = p.gem
	if int(p.get("die_gold", 0)) != 0:
		run.gold += int(p.die_gold)
	if p.has("poison"):
		for pid in p.poison:
			var pu = _member(run, str(pid))
			if pu != null:
				pu.poison = true
		res.poison = p.poison.duplicate()
	if int(o.get("skip", 0)) > 0:
		run.skip_battle = int(run.get("skip_battle", 0)) + int(o.skip)
		res.skip = int(o.skip)
	if p.has("echo"):
		var pupil = _member(run, p.echo.uid)
		if not str(p.echo.skill) in pupil.skills:
			pupil.skills.append(str(p.echo.skill))
		if not pupil.has("trial"):
			pupil.trial = {}
		pupil.trial[str(p.echo.skill)] = 1
		pupil.mind = {"intellect": -1, "spirit": -1}
		res.echo = p.echo
	if p.has("scout"):
		res.scout = str(p.scout.text)
	if float(o.get("shop_mult", 0)) > 0.0:
		run.shop_tax = {"floor": int(run.floor), "mult": float(o.shop_mult)}
		res.shop = float(o.shop_mult)
	run.relics += p.relics
	load("res://core/run.gd").note_relics(run, p.relics)
	var bn := _boon_add(run, o)
	if str(p.get("eye_mode", "")) == "wide":
		if not run.has("boon"):
			run.boon = {}
		run.boon.eye_aim = 1.6
		bn.eye_aim = 1.6
	if p.has("mended") and int(o.get("late", 0)) > 0:
		if not run.has("boon"):
			run.boon = {}
		run.boon.late = str(p.mended.uid)
		bn.late = str(p.mended.uid)
	if str(p.get("hot_uid", "")) != "":
		if not run.has("boon"):
			run.boon = {}
		run.boon.hot = str(p.hot_uid)
		bn.hot = str(p.hot_uid)
	if not bn.is_empty():
		res.boon = bn
	res.gold[1] = run.gold
	return res
