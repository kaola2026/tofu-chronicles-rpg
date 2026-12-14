## 战斗结算:状态、伤害(部位/护甲/重伤/残疾/免疫/碎冰)、击退碰撞、元素作用。敌我同一规则。
## 所有函数改 state 并向 ev(事件数组)追加表现层可读的事件。
extends RefCounted

const Board = preload("res://core/board.gd")
const React = preload("res://core/react.gd")
const Body = preload("res://core/body.gd")
const Split = preload("res://core/split.gd")
const Track = preload("res://core/track.gd")
const Mods = preload("res://core/mods.gd")
const Binds = preload("res://core/binds.gd")
const SkTree = preload("res://core/tree.gd")

static func has(s: Dictionary, u: Dictionary, name: String) -> bool:
	return Board.active(u.st, name, s.round)

## 单位标签 = 种族 tags + 露在最外层的完好装备 tags + 脚下地块 grants + 生效状态。
## 同部位叠了多层时,被盖住的里层先不算材质;外层脱落、里层露出来才按里层算。
const MAT_TAGS := {"iron": ["conductive"], "copper": ["conductive"], "wood": ["flammable_gear"],
	"cloth": ["wet_absorb"], "rubber": ["insulated"]}
const MAT_SHORT := {"leather": "皮", "iron": "铁", "wood": "木", "cloth": "布", "chitin": "甲壳", "stone": "石", "rubber": "橡胶", "copper": "铜"}

static func mat_short(mat: String) -> String:
	return MAT_SHORT.get(mat, mat)

static func tags(s: Dictionary, db: Dictionary, u: Dictionary) -> Array:
	var t: Array = db.races[u.race].tags.duplicate()
	for e in u.equip:
		if u.broken.has(e) or not surfaced(db, u, e):
			continue
		var eq: Dictionary = db.equipment[e]
		t += eq.get("tags", [])
		t += MAT_TAGS.get(eq.get("material", ""), [])
		if eq.get("material", "") == "leather" and Mods.any_mod(s, "ember_spread"):
			t.append("flammable_gear")
		if str(eq.get("material", "")) == "wood" and Mods.any_mod(s, "wood_conducts"):
			t.append("conductive")
	if Board.inside(s, u.pos):
		t += db.tiles[Board.tile(s, u.pos).type].get("grants", [])
		if Track.rod_at(s, db, u.pos):
			t.append("conductive")
	for k in u.st:
		if has(s, u, k):
			t.append(k)
	var plated := str(u.get("plated", ""))
	if plated != "" and u.get("equip", []).has(plated) and not u.get("broken", {}).has(plated) and not "resist_fire" in t:
		t.append("resist_fire")
	# 胶铜岔:这一场披上的橡胶或铜皮。橡胶绝缘,湿身或金属落点仍按原反应失效;铜皮导电。
	if str(u.get("wrap", "")) == "rubber":
		t.append("insulated")
	elif str(u.get("wrap", "")) == "copper":
		t.append("conductive")
	return t

static func set_status(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, name: String) -> void:
	var rounds: int = int(db.config.status_rounds.get(name, 1))
	if name == "exposed":
		rounds += int(Mods.actor_mod(s, "expose_rounds", 0))
	if name == "frozen":
		rounds += int(Mods.actor_mod(s, "freeze_rounds", 0))
	# 0=本回合:玩家放到敌方阶段结束;敌人放到下一回合我方阶段结束
	if rounds == 0 and str(u.get("team", "")) == "enemy":
		rounds = 1
	u.st[name] = s.round + rounds
	ev.append({"t": "status", "id": u.id, "s": name})

## 治疗(不超过上限),发 heal 事件。返回实际回复量。
## s 可选:血契 hurt_heal_mult 在残血(HP×2≤上限)时把治疗量乘上去(向下取整)。
static func heal(ev: Array, u: Dictionary, n: int, s: Dictionary = {}) -> int:
	if u.hp <= 0:
		return 0
	if not s.is_empty() and int(u.hp) * 2 <= int(u.max_hp):
		var m := float(Mods.get_mod(s, str(u.get("team", "")), "hurt_heal_mult", 1.0))
		if m < 0.999:
			var cut := floori(float(n) * m)
			if cut < n:
				ev.append({"t": "text", "id": u.id, "s": "残血减疗"})
			n = cut
	n = clampi(n, 0, u.max_hp - u.hp)
	u.hp += n
	ev.append({"t": "heal", "id": u.id, "n": n})
	return n

## key 的点数:种族 + 残疾 + 状态 + 升级 bonus + 模板 stats + 完好装备 stats。
## 可选 s:遗物条件加成(如自己破绽时技巧+N)。精神暂不接失明/头部残疾施法。
static func stat(db: Dictionary, u: Dictionary, key: String, s: Dictionary = {}) -> int:
	var v: int = Body.base_move(db, u) if key == "move" else int(db.races[u.race].get(key, 0))
	for p in u.disabled:
		v += int(db.parts[p].disable.get(key, 0))
	for k in u.st:
		v += int(db.config.status_stats.get(k, {}).get(key, 0))
	v += int(u.get("bonus", {}).get(key, 0)) + int(u.get("stats", {}).get(key, 0))
	for e in u.get("equip", []):
		if u.get("broken", {}).has(e):
			continue
		v += int(db.equipment.get(e, {}).get("stats", {}).get(key, 0))
	v += SkTree.stat_add(u, key)
	v += int(u.get("mind", {}).get(key, 0))
	if key == "move":
		v += SkTree.move_add(u)
	if not s.is_empty() and key == "skill" and has(s, u, "exposed"):
		v += int(Mods.get_mod(s, u.team, "skill_if_exposed", 0))
	if key == "move" and u.st.has("wet"):
		v -= int(u.get("wet_slow", 0))
	if key == "move" and bool(u.get("slow", false)):
		v -= 1
	# 滞泥:离开泥的下一回合才失速。lag_round 记的是生效的那个回合。
	if key == "move" and not s.is_empty() and int(u.get("lag_round", -1)) == int(s.get("round", 0)):
		v -= 1
	# 窝径:抱着蛋走不快。没蛋不减。
	if key == "move" and not s.is_empty() and u.get("egg") != null:
		v -= int(Mods.get_mod(s, u.team, "egg_slow", 0))
	# 急步钉:常驻移速。抢先徽:首回合再加一截(先手序未接)。
	if key == "move" and not s.is_empty():
		v += int(Mods.get_mod(s, u.team, "move_bonus", 0))
		if int(s.get("round", 0)) == 1:
			v += int(Mods.get_mod(s, u.team, "first_move", 0))
	if key == "move":
		v = maxi(v, int(db.config.move_floor))
	return v

## 标签/状态的规则含义(config.status_flags),如 no_move / no_knock / no_act。
static func flag(s: Dictionary, db: Dictionary, u: Dictionary, f: String) -> bool:
	var t := tags(s, db, u)
	return db.config.status_flags[f].any(func(n): return n in t)

static func partless(db: Dictionary, u: Dictionary) -> bool:
	return db.races[u.race].get("partless", false)

static func magic_def(db: Dictionary, u: Dictionary) -> int:
	var a := int(db.races[u.race].get("mdef_bonus", 0))
	for e in u.equip:
		if not u.broken.has(e):
			a += int(db.equipment[e].get("mdef", 0))
	return a

## 深渊印记:湿透的皮/布甲失去物防。
const SOAK_MATS := ["leather", "cloth"]

## skip_mats:这些材质的装备本次不计(浸透)。
static func armor(db: Dictionary, u: Dictionary, part: String, skip_mats: Array = []) -> int:
	var a := 0
	for e in u.equip:
		if not u.broken.has(e) and not db.equipment[e].get("material", "") in skip_mats:
			a += int(db.equipment[e].cover.get(part, 0))
	return roundi(a * float(db.races[u.race].get("armor_mult", 1.0)))

## 出手者这个部位是不是已经残疾。
static func _actor_disabled(s: Dictionary, part: String) -> bool:
	for v in s.units:
		if v.id == s.get("actor", ""):
			return v.get("disabled", {}).has(part)
	return false

## 部位遗物的开场代价:残疾写进 disabled(战后抹掉,除非伤已经够阈值),失能用现成 bind 状态撑到本场结束。不是新的封印标签。
static func open_relics(s: Dictionary, db: Dictionary) -> void:
	var mods: Dictionary = s.get("team_mods", {}).get("player", {})
	var off: Array = mods.get("self_disable", [])
	var lock: Array = mods.get("self_bind", [])
	var show: bool = bool(mods.get("self_expose", false))
	for u in s.units:
		if str(u.get("team", "")) != "player" or int(u.get("hp", 0)) <= 0:
			continue
		if not u.has("relic_maim"):
			u.relic_maim = []
		for p in off:
			var part := str(p)
			if part == "" or u.disabled.has(part):
				continue
			u.disabled[part] = true
			u.relic_maim.append(part)
		for p in lock:
			var st := Binds.status_of(db, str(p))
			if st != "":
				u.st[st] = 99
		if show and not has(s, u, "exposed"):
			set_status(s, db, [], u, "exposed")
		if bool(mods.get("start_lag", false)):
			u.lag_round = int(s.get("round", 1))

## 本场遗物加上的残疾,伤没堆到阈值就消退。真正打残的留下。
static func clear_relic_maim(s: Dictionary, db: Dictionary) -> void:
	var need := int(db.config.wound.threshold)
	for u in s.units:
		for p in u.get("relic_maim", []):
			if int(u.get("wounds", {}).get(p, 0)) >= need:
				continue
			u.disabled.erase(p)

## 弃盔冲锋:近战直线冲刺在头上没有完好护甲时多出几格。远程直线不加。
static func line_reach(s: Dictionary, db: Dictionary, u: Dictionary, sk: Dictionary) -> int:
	var n := int(sk.get("length", sk.get("range", 1)))
	if str(sk.get("kind", "")) != "melee" or str(sk.get("shape", "")) != "line":
		return n
	if armor(db, u, "head") > 0:
		return n
	return n + int(Mods.get_mod(s, str(u.get("team", "")), "bare_lunge", 0))

## 同部位多件完好甲时,装备列表靠后的是外层(后穿上的盖在外面)。没有则 ""。
static func outer_gear(db: Dictionary, u: Dictionary, part: String) -> String:
	var pick := ""
	for e in u.equip:
		if not u.broken.has(e) and int(db.equipment[e].get("cover", {}).get(part, 0)) > 0:
			pick = str(e)
	return pick

## 这件还露在某个部位的最外层。没盖部位的(盾/武器)算露在外面;整件被外层盖住则先不算。
static func surfaced(db: Dictionary, u: Dictionary, e: String) -> bool:
	if u.broken.has(e):
		return false
	var covers := false
	for p in db.equipment[e].get("cover", {}):
		if int(db.equipment[e].cover[p]) <= 0:
			continue
		covers = true
		if outer_gear(db, u, p) == e:
			return true
	return not covers

## 裸露部位:曾被某件已破损/被撬掉的装备覆盖,且现在没有完好装备覆盖(护甲 0、失去该装备的材质标签)。
static func bare_parts(db: Dictionary, u: Dictionary) -> Array:
	var out := []
	for e in u.broken:
		for p in db.equipment[e].cover:
			if int(db.equipment[e].cover[p]) > 0 and not p in out and armor(db, u, p) == 0:
				out.append(p)
	return out

## 外层已脱落、里层还在挡的部位(护甲 > 0,不算裸露)。
static func inner_parts(db: Dictionary, u: Dictionary) -> Array:
	var out: Array = []
	for p in db.parts.order:
		if not Binds.has_part(db, u, p) or armor(db, u, p) <= 0:
			continue
		for e in u.broken:
			if int(db.equipment[e].get("cover", {}).get(p, 0)) > 0:
				out.append(p)
				break
	return out

## 解析用:凹了的外层、还完好的里层、外层脱落后仍在挡的表面。
static func layer_read(db: Dictionary, u: Dictionary) -> Dictionary:
	var dented_outer: Array = []
	var intact_inner: Array = []
	var holding: Array = []
	for p in db.parts.order:
		var stack: Array = []
		var broke := false
		for e in u.broken:
			if int(db.equipment[e].get("cover", {}).get(p, 0)) > 0:
				broke = true
				break
		for e in u.equip:
			if u.broken.has(e):
				continue
			if int(db.equipment[e].get("cover", {}).get(p, 0)) > 0:
				stack.append(e)
		if stack.size() >= 2:
			var outer: String = str(stack[stack.size() - 1])
			if u.get("dented", {}).has(outer) and not outer in dented_outer:
				dented_outer.append(outer)
			for i in range(stack.size() - 1):
				var inn: String = str(stack[i])
				if not inn in intact_inner:
					intact_inner.append(inn)
		if broke and not stack.is_empty():
			var surf: String = str(stack[stack.size() - 1])
			if not surf in holding:
				holding.append(surf)
	return {"dented_outer": dented_outer, "intact_inner": intact_inner, "holding": holding}

## 给人体视图/词条:outer=可撬外层,inner=外层还在时的完好里层,holding=外层脱落后仍在挡。
static func layer_role(db: Dictionary, u: Dictionary, eid: String) -> String:
	var info: Dictionary = layer_read(db, u)
	if eid in info.dented_outer:
		return "outer"
	if eid in info.holding:
		return "holding"
	if eid in info.intact_inner and not info.dented_outer.is_empty():
		return "inner"
	return ""

## 棋盘短标。只看还有甲的部位的当前外层:凹=这层被打凹;撬=凹的是外层、底下还有甲;破=这层还挡着但再挨一下就脱落,或临时加固着的破甲。
## 盖住的里层、已经脱落的、没甲的部位都不标。不改护甲数值和何时碎。
static func outer_tell(db: Dictionary, u: Dictionary, part: String) -> String:
	if not Binds.has_part(db, u, part) or armor(db, u, part) <= 0:
		return ""
	var e := outer_gear(db, u, part)
	if e == "" or u.get("broken", {}).has(e):
		return ""
	if u.get("patch", {}).has(e) or int(u.get("wear", {}).get(e, 0)) == 1:
		return "破"
	if not u.get("dented", {}).has(e):
		return ""
	for o in u.equip:
		if str(o) == e or u.get("broken", {}).has(o):
			continue
		if int(db.equipment[o].get("cover", {}).get(part, 0)) > 0:
			return "撬"
	return "凹"

static func tell_map(db: Dictionary, u: Dictionary) -> Dictionary:
	var out := {"凹": [], "撬": [], "破": []}
	for p in db.parts.order:
		var w := outer_tell(db, u, str(p))
		if out.has(w):
			out[w].append(p)
	return out

## 点选时的一行:盔:撬 / 胸:凹。没有阶段则空。
static func tell_line(db: Dictionary, u: Dictionary) -> String:
	var nm := {"head": "盔", "torso": "胸", "arm": "手", "leg": "脚"}
	var bits: Array = []
	for p in db.parts.order:
		var w := outer_tell(db, u, str(p))
		if w == "":
			continue
		bits.append("%s:%s" % [nm.get(str(p), str(p)), w])
	return " / ".join(bits)

## 可瞄准的部位:破绽中 = 全部部位;否则只有裸露部位(装备碎了,缺口一目了然)。
static func aim_parts(s: Dictionary, db: Dictionary, u: Dictionary) -> Array:
	if partless(db, u):
		return []
	var src: Array = db.parts.order if has(s, u, "exposed") else bare_parts(db, u)
	return src.filter(func(p): return Binds.has_part(db, u, p))

## 物理命中被护甲吸收:该部位最外层完好装备记为受损(撬甲撬外层,里层先不动)。
## 甲壳只吃砸(s.blow==smash)。斩和刺先不凹。
## 铆钉加固:完好甲的第一下不留凹。返回 "stud" / "dent" / ""。
static func _dent(db: Dictionary, u: Dictionary, p: String, s: Dictionary = {}) -> String:
	if not u.has("dented"):
		u.dented = {}
	var e := outer_gear(db, u, p)
	if e == "":
		return ""
	if str(db.equipment[e].get("material", "")) == "chitin" and str(s.get("blow", "")) != "smash":
		return ""
	var stud: bool = not s.is_empty() and Mods.get_mod(s, str(u.get("team", "")), "stud_guard", false) and not Mods.get_mod(s, str(u.get("team", "")), "crack_back", false)
	if stud and not u.dented.has(e) and not u.get("stud_used", {}).has(e):
		if not u.has("stud_used"):
			u.stud_used = {}
		u.stud_used[e] = true
		return "stud"
	u.dented[e] = true
	if not u.has("dent_scar"):
		u.dent_scar = {}
	u.dent_scar[e] = true
	return "dent"

## 装备碎裂/烧毁/被撬:记为破损。shatter 用 bare 报新裸露,用 inner 报外层脱了但里层还在挡。
## 可选 s:躯干甲从有到无时,精英/Boss 喊一次「甲破!」并给现有破绽窗口。
static func break_gear(db: Dictionary, ev: Array, u: Dictionary, e: String, extra: Dictionary = {}, s: Dictionary = {}) -> void:
	var torso0 := armor(db, u, "torso")
	var before := bare_parts(db, u)
	var was_outer := {}
	var eq: Dictionary = db.equipment[e]
	for p in db.parts.order:
		if int(eq.get("cover", {}).get(p, 0)) <= 0 or not Binds.has_part(db, u, p):
			continue
		was_outer[p] = outer_gear(db, u, p) == e
	u.broken[e] = true
	u.get("dented", {}).erase(e)
	var now: Array = bare_parts(db, u).filter(func(p): return not p in before and Binds.has_part(db, u, p))
	var inner: Array = []
	var mat := ""
	for p in was_outer:
		if not was_outer[p] or p in now or armor(db, u, p) <= 0:
			continue
		inner.append(p)
		if mat == "":
			var surf := outer_gear(db, u, p)
			if surf != "":
				mat = str(db.equipment[surf].get("material", ""))
	inner.sort_custom(func(a, b): return db.parts.order.find(a) < db.parts.order.find(b))
	var x := {"t": "shatter", "id": u.id, "equip": e, "bare": now}
	if not inner.is_empty():
		x.inner = inner
		x.inner_mat = mat
	x.merge(extra)
	ev.append(x)
	_torso_break(s, db, ev, u, torso0)

## 盾挡下一击:盾记为受损(撬甲可撬掉)。
static func dent_shield(db: Dictionary, u: Dictionary) -> void:
	var e := front_shield(db, u)
	if e == "":
		return
	if not u.has("dented"):
		u.dented = {}
	u.dented[e] = true

## 第一面未破的盾。
static func front_shield(db: Dictionary, u: Dictionary) -> String:
	for e in u.equip:
		if not u.broken.has(e) and db.equipment[e].get("block_front", false):
			return str(e)
	return ""

## 正面这一下会把盾砸破:破甲技直接破;已经凹了的盾再吃到砸。刺和斩继续被挡住。
## 偏面 shield_hold:凹过一次还挡得住,厚面用掉之后再砸才破。
static func shield_yields(db: Dictionary, u: Dictionary, sk: Dictionary, s: Dictionary = {}) -> bool:
	var e := front_shield(db, u)
	if e == "" or sk.get("kind", "") != "melee":
		return false
	if sk.get("strip_armor", false):
		return true
	if str(sk.get("strike_style", "")) != "smash":
		return false
	if not u.get("dented", {}).has(e):
		return false
	if not s.is_empty() and Mods.get_mod(s, u.team, "shield_hold", false) and not u.get("shield_firm", {}).has(e):
		return false
	return true

## 击破正面的盾。覆盖部位走现有碎甲:没人接则裸露,还有里层则露里层。这一击本身不掉血。
static func crack_shield(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> void:
	var e := front_shield(db, u)
	if e == "":
		return
	ev.append({"t": "text", "id": u.id, "s": "盾破了!"})
	break_gear(db, ev, u, e, {"smashed": true}, s)

## 撬甲:撬掉一件受损装备(优先覆盖 p 的),该部位裸露。返回被撬掉的装备 id 或 ""。
static func pry(db: Dictionary, ev: Array, u: Dictionary, p: String, s: Dictionary = {}) -> String:
	var cand: Array = u.equip.filter(func(e): return u.get("dented", {}).has(e) and not u.broken.has(e))
	if cand.is_empty():
		ev.append({"t": "text", "id": u.id, "s": "没有受损的装备"})
		return ""
	var pick := ""
	for e in cand:
		if int(db.equipment[e].get("cover", {}).get(p, 0)) > 0:
			pick = str(e)
	if pick == "":
		pick = str(cand[0])
	break_gear(db, ev, u, pick, {"pried": true}, s)
	return pick

## 冻脆:该部位最外层是金属甲时,物理命中前先碎外层(里层还在就不算裸露)。
static func _brittle(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, p: String) -> void:
	var e := outer_gear(db, u, p)
	if e != "" and _has_tag(db.equipment[e], "conductive"):
		ev.append({"t": "text", "id": u.id, "s": "冻脆碎甲!"})
		break_gear(db, ev, u, e, {}, s)

## 加固到期:临时修好的装备重新裂开。
static func tick_patch(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> void:
	if not u.has("patch"):
		return
	for e in u.patch.keys():
		if int(u.patch[e]) >= s.round:
			continue
		u.patch.erase(e)
		if e in u.equip:
			var torso0 := armor(db, u, "torso")
			u.broken[e] = true
			ev.append({"t": "text", "id": u.id, "s": "加固消退"})
			_torso_break(s, db, ev, u, torso0)

static func expose(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> void:
	if u.get("egg") != null and Mods.get_mod(s, u.team, "egg_no_expose", false):
		ev.append({"t": "text", "id": u.id, "s": "护蛋!"})
		return
	set_status(s, db, ev, u, "exposed")

## 追隙:持有方让对方的破绽超时后,那个敌人获得一次反咬。自己的破绽超时不反咬。
static func arm_riposte(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> void:
	var holder := ""
	if Mods.get_mod(s, "player", "late_riposte", false):
		holder = "player"
	elif Mods.get_mod(s, "enemy", "late_riposte", false):
		holder = "enemy"
	if holder == "" or str(u.get("team", "")) == holder or u.hp <= 0 or u.st.has("riposte"):
		return
	var rounds: int = int(db.config.status_rounds.get("riposte", 2))
	u.st["riposte"] = s.round + rounds
	ev.append({"t": "status", "id": u.id, "s": "riposte"})
	ev.append({"t": "text", "id": u.id, "s": "破绽过了!"})

## 凹锋:这一击打实了,正用的武器凹一档;盾撞凹盾。已凹则裂开脱落。打空不付。
static func nick_used(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, sk: Dictionary) -> void:
	if not Mods.get_mod(s, u.team, "hit_nick", false):
		return
	var connected := false
	for e in ev:
		if str(e.get("t", "")) == "dmg" and str(e.get("id", "")) != str(u.id) and int(e.get("n", 0)) > 0 and not e.get("blocked", false):
			connected = true
			break
	if not connected:
		return
	var piece := ""
	if sk.get("need_shield", false):
		piece = front_shield(db, u)
	else:
		for e in u.equip:
			if u.broken.has(e):
				continue
			if str(db.equipment[e].get("slot", "")) == "weapon":
				piece = str(e)
				break
	if piece == "":
		return
	if not u.has("dented"):
		u.dented = {}
	if u.dented.has(piece):
		ev.append({"t": "text", "id": u.id, "s": "刃凹裂了!"})
		break_gear(db, ev, u, piece, {}, s)
		return
	u.dented[piece] = true
	ev.append({"t": "text", "id": u.id, "s": "刃凹了!"})

## 盾(通用,石面/盾/树皮盾一样):只挡来自面朝方向的物理近战单体攻击;远程/魔法/元素都穿过。
static func blocked(db: Dictionary, u: Dictionary, from: Vector2i, sk: Dictionary = {"kind": "melee", "category": "physical"}) -> bool:
	if from == u.pos or sk.get("category", "") != "physical" or sk.get("pry", false):
		return false
	if u.st.has("opened"):
		return false
	var front: bool = Board.toward(u.pos, from) == u.facing
	if front and sk.get("kind", "") == "melee" and bool(load("res://core/sign.gd").hook(db, u, "block_front", false)):
		return true
	return front and u.equip.any(func(e): return not u.broken.has(e) and _blocks(db.equipment[e], sk))

static func _blocks(eq: Dictionary, sk: Dictionary) -> bool:
	return eq.get("block_front", false) and sk.get("kind", "") == "melee"

## 单位是否持有未破损的盾(棋盘画正面弧线用)。
static func has_shield(db: Dictionary, u: Dictionary) -> bool:
	return u.equip.any(func(e): return not u.broken.has(e) and db.equipment[e].get("block_front", false))

## 暂时致残:没甲的头/手/脚挨到有效命中。回合结束徽章减1。不是 disabled,也不是技能栏封印。
const CRIP_WORD := {"head": "头残", "arm": "手残", "leg": "脚残"}

static func cripple_key(part: String) -> String:
	return "crip_" + part if part in CRIP_WORD else ""

static func crippled(s: Dictionary, u: Dictionary, part: String) -> bool:
	var k := cripple_key(part)
	return k != "" and has(s, u, k)

static func cripple_left(s: Dictionary, u: Dictionary, part: String) -> int:
	var k := cripple_key(part)
	if k == "" or not has(s, u, k):
		return 0
	return int(u.st[k]) - int(s.round) + 1

static func cripple_badges(s: Dictionary, u: Dictionary) -> Array:
	var out: Array = []
	for p in ["head", "arm", "leg"]:
		var n := cripple_left(s, u, p)
		if n > 0:
			out.append(str(CRIP_WORD[p]) + str(n))
	return out

static func apply_cripple(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, part: String) -> void:
	var k := cripple_key(part)
	if k == "" or int(u.hp) <= 0:
		return
	var rounds: int = maxi(int(db.config.get("cripple", {}).get("rounds", 2)), 1)
	u.st[k] = int(s.round) + rounds - 1
	ev.append({"t": "text", "id": u.id, "s": str(CRIP_WORD[part]) + "!"})

## 头残:下一次魔法/反击出手失败。技能仍留在栏里,失败这一次后头残消退。
static func cripple_stops_cast(s: Dictionary, u: Dictionary, sk: Dictionary) -> bool:
	return crippled(s, u, "head") and str(sk.get("category", "")) in ["magic", "counter"]

## 伤害。part 为空=非瞄准(躯干,不重伤)。mult=元素倍率。src=来源(phys 物理 / 元素名),用于免疫与碎冰。
## force_vital = 踩踏追击:必定算要害(仍要有该部位;护甲照扣)。
static func coverer(s: Dictionary, u: Dictionary) -> Variant:
	for v in s.units:
		if v.hp <= 0 or v.team != u.team or v.id == u.id:
			continue
		if not has(s, v, "covering") or str(v.get("cover_for", "")) != u.id:
			continue
		if Board.dist(v.pos, u.pos) != 1:
			continue
		return v
	return null

static func hit(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, base: int, part: String = "", mult: float = 1.0, src: String = "phys", pierce: bool = false, force_vital: bool = false) -> void:
	if u.hp <= 0:
		return
	if not s.get("_covering", false):
		var cov = coverer(s, u)
		if cov != null:
			ev.append({"t": "text", "id": u.id, "s": "掩护!"})
			ev.append({"t": "text", "id": cov.id, "s": "替挡!"})
			s._covering = true
			hit(s, db, ev, cov, base, part, mult, src, pierce, force_vital)
			s.erase("_covering")
			return
	var race: Dictionary = db.races[u.race]
	if src in race.get("immune", []):
		ev.append({"t": "dmg", "id": u.id, "n": 0, "mult": 0.0, "part": "torso", "armor": 0, "severe": false, "immune": true})
		return
	var w: Dictionary = db.config.wound
	if partless(db, u) or (part != "" and not Binds.has_part(db, u, part)):
		part = ""
	var foe_hit: bool = Mods.actor_team(s) != "" and Mods.actor_team(s) != u.team
	if foe_hit and has(s, u, "dodge_next"):
		u.st.erase("dodge_next")
		ev.append({"t": "text", "id": u.id, "s": "闪避步!"})
		ev.append({"t": "dmg", "id": u.id, "n": 0, "mult": 0.0, "part": part if part != "" else "torso", "armor": 0, "severe": false, "evade": base, "mdef": 0, "bare": false})
		return
	if src == "phys" and has(s, u, "frozen") and foe_hit and Mods.actor_mod(s, "frost_brittle", false):
		_brittle(s, db, ev, u, part if part != "" else "torso")
	var bare := bare_parts(db, u)
	var hot := _aim_hot(s, db, u, part)
	var pierced := hot in ["eye", "seam"]
	var p0 := part if part != "" else "torso"
	var ward := has(s, u, "ward_vitals") and p0 in ["head", "torso"]
	if ward and (hot != "" or (force_vital and part != "") or Binds.vital(db, u, part, s)):
		ev.append({"t": "text", "id": u.id, "s": "护住要害!"})
		hot = ""
		force_vital = false
	var vital := (force_vital and part != "") or Binds.vital(db, u, part, s) or hot != ""
	if vital:
		var hot_m := float(db.aim.hot_mult)
		var sid: String = str(s.get("aim", {}).get("skill", ""))
		if hot != "" and sid != "" and db.skills.has(sid):
			var ex_cfg: Dictionary = db.skills[sid].get("execute", {})
			if ex_cfg.has("mult"):
				hot_m = float(ex_cfg.mult)
		mult *= hot_m if hot != "" else float(db.config.vitals.mult)
		ev.append({"t": "text", "id": u.id, "s": db.aim.texts[hot] if hot != "" and db.aim.texts.has(hot) else "要害!"})
		# 残血要害:处决窗口(物理/元素都算);瞄准打中心口/裸头时窗口更宽
		var ex_thr: float = float(db.aim.hot_execute_below) if hot != "" else float(db.config.vitals.get("execute_below", 0.0))
		if ex_thr > 0.0 and float(u.hp) <= float(u.max_hp) * ex_thr and not ward:
			mult = maxf(mult, 99.0)
			ev.append({"t": "text", "id": u.id, "s": "处决!"})
	var exposed := has(s, u, "exposed")
	var p := part if part != "" else "torso"
	var raw := roundi(base * mult * float(db.parts[p].dmg_mult) * float(race.get("part_mult", {}).get(p, 1.0)))
	if src == "fire":
		var fire_cut := int(load("res://core/sign.gd").hook(db, u, "fire_flat", 0))
		if fire_cut > 0 and raw > 0:
			raw = maxi(raw - fire_cut, 0)
			ev.append({"t": "text", "id": u.id, "s": "鳞甲"})
	if foe_hit and has(s, u, "guard_stance") and src == "phys":
		var actor = null
		for v in s.units:
			if v.id == s.get("actor", ""):
				actor = v
				break
		if actor != null and Board.toward(u.pos, actor.pos) == u.facing:
			raw = maxi(roundi(float(raw) * float(db.config.get("defense", {}).get("guard_mult", 0.5))), 0)
			ev.append({"t": "text", "id": u.id, "s": "格挡!"})
			if Board.dist(actor.pos, u.pos) <= 1 and actor.hp > 0 and not bool(u.get("wait_mute", false)):
				ev.append({"t": "text", "id": actor.id, "s": "弹反!"})
				expose(s, db, ev, actor)
	# 部位甲只挡物理;魔法与元素只吃魔防
	var soak: bool = src == "phys" and foe_hit and has(s, u, "wet") and Mods.actor_mod(s, "soak_armor", false)
	if soak and armor(db, u, p, SOAK_MATS) < armor(db, u, p):
		ev.append({"t": "text", "id": u.id, "s": "浸透:皮/布甲失效"})
	var arm := 0 if pierce or src != "phys" else armor(db, u, p, SOAK_MATS if soak else [])
	# 眼孔/甲缝绕过这一片的甲(护甲按 0),甲本身不掉。四肢缝也算甲缝。
	if pierced:
		arm = 0
	if exposed:
		# 壳撑:蛋还在身上时,破绽不把这片甲减半。没蛋照旧减。
		if arm > 0 and u.get("egg") != null and Mods.get_mod(s, u.team, "egg_brace", false):
			ev.append({"t": "text", "id": u.id, "s": "壳撑住甲!"})
		else:
			arm = floori(arm * float(race.get("exposed_armor_mult", w.exposed_armor_mult)))
	if has(s, u, "opened"):
		arm = floori(arm * float(db.config.get("opened_armor_mult", 0.5)))
	# 偏面:持盾时,不是正面来的物理甲不算,并且进入破绽。这一击仍不拆甲。
	if src == "phys" and foe_hit and has_shield(db, u) and Mods.get_mod(s, u.team, "flank_open", false):
		var actor = null
		for v in s.units:
			if v.id == s.get("actor", ""):
				actor = v
				break
		if actor != null and Board.toward(u.pos, actor.pos) != u.facing:
			if arm > 0:
				ev.append({"t": "text", "id": u.id, "s": "侧面甲不挡!"})
			arm = 0
			ev.append({"t": "text", "id": u.id, "s": "侧面露了!"})
			expose(s, db, ev, u)
	# 薄刃缝:甲还在才加这一点减伤。眼孔/甲缝已经把甲按 0,不加。
	var pad: int = int(Mods.get_mod(s, u.team, "armor_pad", 0))
	if pad > 0 and arm > 0 and src == "phys":
		arm += pad
		ev.append({"t": "text", "id": u.id, "s": "缝甲更厚!"})
	# 这一下落下时头上还有没有甲。后面的拆甲不能把「戴着盔挨的这一下」改判成弃盔。
	var head_armored: bool = p == "head" and armor(db, u, "head") > 0
	# 这一下动手之前,头/手/脚是不是已经没甲。同一下把甲打掉不算,下一击才致残。
	var open_flesh := p in ["head", "arm", "leg"] and Binds.has_part(db, u, p) and armor(db, u, p) == 0
	var mdef := 0
	if src != "phys" and not pierce:
		mdef = magic_def(db, u)
	var dew: int = int(Mods.get_mod(s, u.team, "elem_resist_if_full", 0))
	if dew > 0 and src != "phys" and raw > 0:
		var full: bool = u.hp >= u.max_hp
		raw = maxi(raw + (-dew if full else dew), 0)
		ev.append({"t": "text", "id": u.id, "s": "镜露挡元素!" if full else "镜露碎:元素加伤"})
	var shatter_ice: bool = src == "phys" and has(s, u, "frozen")
	if shatter_ice:
		raw += int(db.config.frozen.shatter_bonus)
		u.st.erase("frozen")
		ev.append({"t": "text", "id": u.id, "s": "碎冰!"})
	var dmg := maxi(raw - arm - mdef, 0 if raw <= 0 else 1)
	var ev_n := 0
	if src == "phys" and dmg > 0:
		ev_n = mini(Binds.evade(s, db, u), dmg)
		dmg -= ev_n
		if dmg == 0:
			ev.append({"t": "text", "id": u.id, "s": "闪避!"})
	# 满血铁砧:持有方满血且这一击打实了,再多吃 taken_if_full。闪避到 0 不加。
	var full_tax: int = int(Mods.get_mod(s, u.team, "taken_if_full", 0))
	if full_tax > 0 and dmg > 0 and int(u.hp) >= int(u.max_hp):
		dmg += full_tax
		ev.append({"t": "text", "id": u.id, "s": "满血承伤!"})
	# 候补簿:上场者这一击少 1。打在破绽上不减,逼你去找开口。
	var cut: int = int(Mods.actor_mod(s, "dealt_cut", 0))
	if cut > 0 and dmg > 0 and foe_hit and not (exposed and Mods.actor_mod(s, "open_full", false)):
		var next: int = maxi(dmg - cut, 0)
		if next < dmg:
			ev.append({"t": "text", "id": s.get("actor", ""), "s": "候补手软!"})
		dmg = next
	# 追隙:只有破绽上的这一击更重。反咬是超时后的下一次命中,打实了就把破绽甩回去。
	var riposte_open := false
	if foe_hit and dmg > 0:
		var hunt: int = int(Mods.actor_mod(s, "hunt_bonus", 0))
		if hunt > 0 and exposed:
			dmg += hunt
			ev.append({"t": "text", "id": s.get("actor", ""), "s": "追隙!"})
		var actor = null
		for v in s.units:
			if v.id == s.get("actor", ""):
				actor = v
				break
		if actor != null and has(s, actor, "riposte"):
			var other := "player" if str(actor.team) != "player" else "enemy"
			var back: int = int(Mods.get_mod(s, other, "riposte_bonus", 0))
			if back <= 0:
				back = int(Mods.get_mod(s, str(actor.team), "riposte_bonus", 0))
			actor.st.erase("riposte")
			if back > 0:
				dmg += back
				ev.append({"t": "text", "id": actor.id, "s": "反咬!"})
				riposte_open = true
	var severe: bool = not partless(db, u) and dmg > 0 and (shatter_ice or vital or (part != "" and raw > arm + mdef and (exposed or not w.requires_exposed)))
	var remain: int = int(u.hp) - dmg
	if remain <= 0 and Mods.get_mod(s, u.team, "once_survive", false) and not s.get("survived", {}).get(u.id, false):
		dmg = maxi(u.hp - 1, 0)
		remain = 1
		if not s.has("survived"):
			s.survived = {}
		s.survived[u.id] = true
		ev.append({"t": "text", "id": u.id, "s": "临终守护!"})
	dmg = mini(dmg, int(u.hp))
	u.hp = maxi(remain, 0)
	Track.damage(s, u, dmg)
	ev.append({"t": "dmg", "id": u.id, "n": dmg, "mult": mult, "part": p, "armor": arm, "severe": severe, "evade": ev_n, "mdef": mdef if src != "phys" else 0, "bare": part != "" and p in bare})
	var struck_plate := src == "phys" and foe_hit and arm > 0
	var dent_how := ""
	if src == "phys" and arm > 0:
		var worn := outer_gear(db, u, p)
		if worn != "" and int(u.get("wear", {}).get(worn, 0)) > 0:
			u.wear[worn] = int(u.wear[worn]) - 1
			if int(u.wear[worn]) <= 0:
				u.wear.erase(worn)
				break_gear(db, ev, u, worn, {"worn_out": true}, s)
			else:
				dent_how = _dent(db, u, p, s)
		else:
			dent_how = _dent(db, u, p, s)
	if dent_how == "stud":
		ev.append({"t": "text", "id": u.id, "s": "铆钉扛住!"})
	if dmg >= int(db.config.focus.get("min_dmg", 1)):
		@warning_ignore("integer_division")
		var resist: int = stat(db, u, "spirit") / maxi(int(db.config.focus.get("spirit_resist", 99)), 1)
		var loss: int = maxi(int(db.config.focus.loss) + int(Mods.get_mod(s, u.team, "focus_loss_extra", 0)) - resist, 0)
		u.focus = maxi(int(u.focus) - loss, 0)
	# 破绽+物理命中有甲部位:拆掉一件护甲(近战拆甲→要害),不要求打穿重伤阈值。
	# 裂铆:我方打中直接拆外层(不必破绽);我方挨打时自己的外层也裂。
	var fresh: bool = foe_hit and Mods.actor_mod(s, "strip_fresh", false)
	var brittle: bool = foe_hit and Mods.get_mod(s, u.team, "brittle_self", false)
	var old_strip: bool = exposed and part != "" and db.config.vitals.get("armor_break", false)
	# 断臂契:只有近战,而且出手者的手确实残疾,才拆外层。远程和手还完好时不拆。
	var stub: bool = foe_hit and src == "phys" and str(s.get("swing", "")) == "melee" and Mods.actor_mod(s, "melee_break", false) and _actor_disabled(s, "arm")
	if dmg > 0 and src == "phys" and armor(db, u, p) > 0 and (old_strip or fresh or brittle or stub):
		if fresh or brittle:
			ev.append({"t": "text", "id": u.id, "s": "裂甲!"})
		elif stub:
			ev.append({"t": "text", "id": u.id, "s": "断臂破甲!"})
		_break_armor(s, db, ev, u, p)
	elif severe:
		_shatter(s, db, ev, u, p)
	if struck_plate and Mods.get_mod(s, u.team, "crack_back", false):
		_crack_back(s, db, ev, u, p)
	if severe:
		_wound(s, db, ev, u, p, head_armored)
	if u.hp <= 0:
		ev.append({"t": "death", "id": u.id})
		Track.death(s, db, u)
		_on_death(s, db, ev, u)
	else:
		if open_flesh and dmg > 0:
			apply_cripple(s, db, ev, u, p)
		# 壳撑的代价:抱着蛋挨到物理就破绽。这一击的甲已经算完,下一击才吃到破绽。
		if src == "phys" and foe_hit and dmg > 0 and u.get("egg") != null and Mods.get_mod(s, u.team, "egg_open", false):
			ev.append({"t": "text", "id": u.id, "s": "抱蛋露了!"})
			expose(s, db, ev, u)
		if riposte_open:
			expose(s, db, ev, u)
		Split.check(s, db, ev, u)

## 这件完好甲是否开着这个缝(眼孔/甲缝)。碎了、被撬、被烧毁就关。
static func _gap_part_of(gid: String) -> String:
	if gid == "seam":
		return "torso"
	if gid.begins_with("arm_seam"):
		return "arm"
	if gid.begins_with("leg_seam"):
		return "leg"
	return ""

static func _gap_open(db: Dictionary, u: Dictionary, gid: String, s: Dictionary = {}) -> bool:
	# 焊死眼孔:盔还在时眼孔关上,头面不再是落点。盔脱了这条就停。
	if gid == "eye" and u.get("eye_shut", false) and armor(db, u, "head") > 0:
		return false
	for e in u.get("equip", []):
		if u.get("broken", {}).has(e):
			continue
		if gid in db.aim.get("shells", {}).get(e, {}).get("gaps", []):
			return true
	if gid == "eye":
		return false
	# 薄刃缝或缝口:有甲的部位自己裂开甲缝(皮甲这类一体甲也算)。
	var seam := 1.0
	if not s.is_empty():
		seam = float(Mods.get_mod(s, str(u.get("team", "")), "seam_scale", 1.0))
	if float(u.get("seam_wide", 0.0)) > seam:
		seam = float(u.seam_wide)
	if seam <= 1.001:
		return false
	var part := _gap_part_of(gid)
	return part != "" and armor(db, u, part) > 0

## 瞄准落点是不是热区。盔还在时大头不算爆头,只有眼孔算。甲缝要这件甲真有缝。
static func _aim_hot(s: Dictionary, db: Dictionary, u: Dictionary, part: String) -> String:
	var a: Dictionary = s.get("aim", {})
	if a.get("id", "") != u.id:
		return ""
	var z: String = str(a.get("zone", ""))
	if z == "eye" and part == "head" and _gap_open(db, u, "eye", s):
		return "eye"
	if z == "head" and part == "head":
		if _gap_open(db, u, "eye", s):
			return ""
		return "head"
	if z == "core" and part == "torso":
		return "core"
	if z == "seam" and part == "torso" and _gap_open(db, u, "seam", s):
		return "seam"
	if z in ["arm_seam_l", "arm_seam_r"] and part == "arm" and _gap_open(db, u, z, s):
		return "seam"
	if z in ["leg_seam_l", "leg_seam_r"] and part == "leg" and _gap_open(db, u, z, s):
		return "seam"
	return ""

## 眼孔/甲缝是完好甲上的落点:部位还没裸露,魔法也打在这个部位,不改判成躯干。
static func _gap_part(s: Dictionary, db: Dictionary, u: Dictionary, part: String) -> bool:
	var z: String = str(s.get("aim", {}).get("zone", ""))
	if part == "" or not _gap_open(db, u, z, s):
		return false
	if z == "eye":
		return part == "head"
	if z == "seam":
		return part == "torso"
	if z in ["arm_seam_l", "arm_seam_r"]:
		return part == "arm"
	if z in ["leg_seam_l", "leg_seam_r"]:
		return part == "leg"
	return false

## 击杀类遗物:猎杀羽(击杀者回专注)、灰烬戒(燃烧单位死亡时爆裂,波及相邻所有单位与地块)。
static func _on_death(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> void:
	var fk: int = int(Mods.actor_mod(s, "focus_on_kill", 0))
	if fk > 0 and Mods.actor_team(s) != u.team:
		for v in s.units:
			if v.id == s.get("actor", "") and v.hp > 0:
				v.focus = mini(int(v.focus) + fk, Body.focus_max(db, v))
				ev.append({"t": "text", "id": v.id, "s": "猎杀:专注+%d" % fk})
	# 血锈钉:击杀回血,但凹自己的甲;甲已经凹过就裂开;没有甲就永久扣上限。
	if Mods.actor_mod(s, "kill_pay", false) and Mods.actor_team(s) != u.team:
		for v in s.units:
			if v.id == s.get("actor", "") and v.hp > 0:
				var leech: int = int(Mods.actor_mod(s, "kill_heal", 0))
				if leech > 0:
					heal(ev, v, leech, s)
				_pay_kill_gear(s, db, ev, v)
				break
	var foe_team := "enemy" if u.team == "player" else "player"
	var splash: int = int(Mods.get_mod(s, foe_team, "kill_burn_splash", 0))
	if splash > 0 and has(s, u, "burning"):
		ev.append({"t": "text", "id": u.id, "s": "灰烬爆裂!"})
		for d in Board.DIRS:
			var c: Vector2i = u.pos + d
			if not Board.inside(s, c):
				continue
			element_tile(s, db, ev, c, "fire")
			var v = Board.unit_at(s, c)
			if v != null:
				element_unit(s, db, ev, v, "fire", splash)

## 血锈钉的代价:优先凹一件完好甲;只剩已凹的甲就裂开;没有甲则上限和基地血量一起 -kill_cap。
static func _pay_kill_gear(s: Dictionary, db: Dictionary, ev: Array, killer: Dictionary) -> void:
	if not killer.has("dented"):
		killer.dented = {}
	var fresh := ""
	var worn := ""
	for e in killer.equip:
		if killer.broken.has(e):
			continue
		if killer.dented.has(e):
			if worn == "":
				worn = str(e)
		elif fresh == "":
			fresh = str(e)
	if fresh != "":
		killer.dented[fresh] = true
		ev.append({"t": "text", "id": killer.id, "s": "血锈凹甲!"})
		return
	if worn != "":
		ev.append({"t": "text", "id": killer.id, "s": "血锈裂甲!"})
		break_gear(db, ev, killer, worn, {}, s)
		return
	var loss: int = maxi(int(Mods.actor_mod(s, "kill_cap", 1)), 1)
	killer.base_hp = maxi(int(killer.base_hp) - loss, 1)
	killer.max_hp = maxi(int(killer.max_hp) - loss, 1)
	killer.hp = mini(int(killer.hp), int(killer.max_hp))
	ev.append({"t": "text", "id": killer.id, "s": "上限磨损!"})
	ev.append({"t": "wound", "id": killer.id, "part": "", "cap": killer.max_hp})

## 该部位最外层完好甲是否金属(导电)。里层金属要等外层脱落才引雷。
static func metal_on(db: Dictionary, u: Dictionary, p: String, s: Dictionary = {}) -> bool:
	var e := outer_gear(db, u, p)
	if e == "":
		return false
	if _has_tag(db.equipment[e], "conductive"):
		return true
	return not s.is_empty() and str(db.equipment[e].get("material", "")) == "wood" and Mods.any_mod(s, "wood_conducts")

static func _has_tag(eq: Dictionary, tag: String) -> bool:
	return tag in eq.get("tags", []) or tag in MAT_TAGS.get(eq.get("material", ""), [])

## 蒸汽锅炉:火打湿身目标 → 中心与四邻所有单位(含我方)致盲。
static func _steam(s: Dictionary, db: Dictionary, ev: Array, c: Vector2i) -> void:
	ev.append({"t": "tile_text", "c": c, "s": "蒸汽爆!"})
	for p in [c] + Board.DIRS.map(func(d): return c + d):
		var v = Board.unit_at(s, p)
		if v != null:
			set_status(s, db, ev, v, "blind")

## 余烬之心(全场):燃烧中的木/皮装备不烧毁,改为每回合结束破绽,并点燃相邻的木/皮装备单位与易燃地块。
## 返回本回合被引燃的单位(由 end_round 统一施加,避免同一回合连锁)。
static func ember_tick(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> Array:
	if u.hp <= 0 or has(s, u, "wet") or not "flammable_gear" in tags(s, db, u):
		return []
	ev.append({"t": "text", "id": u.id, "s": "余烬:装备闷烧"})
	expose(s, db, ev, u)
	var out := []
	for d in Board.DIRS:
		var c: Vector2i = u.pos + d
		if not Board.inside(s, c):
			continue
		var v = Board.unit_at(s, c)
		if v != null and not has(s, v, "wet") and not has(s, v, "burning") and "flammable_gear" in tags(s, db, v):
			out.append(v)
		if "flammable" in db.tiles[Board.tile(s, c).type].get("tags", []):
			element_tile(s, db, ev, c, "fire")
	return out

## 可燃且现在烧得到:要么是某部位的最外层,要么根本不盖部位(木盾)。盖在铁甲底下的油皮先不烧。
static func _burnable(db: Dictionary, u: Dictionary, e: String) -> bool:
	if u.broken.has(e) or not _has_tag(db.equipment[e], "flammable_gear"):
		return false
	return surfaced(db, u, e)

## 燃烧中或站在火里、且没湿:烧毁一件烧得到的木/油装备(记为破损,营地/商店可修)。
static func burn_gear(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> void:
	if u.hp <= 0 or has(s, u, "wet"):
		return
	for e in u.equip:
		if _burnable(db, u, e):
			break_gear(db, ev, u, e, {"burnt": true}, s)
			return

## 可碎装备(shatter)只有露在该部位最外层时才碎。里层要等外层掉了再碎。
static func _shatter(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, p: String) -> void:
	var e := outer_gear(db, u, p)
	if e != "" and db.equipment[e].get("shatter", false):
		break_gear(db, ev, u, e, {}, s)

## 公开拆甲(破甲技 / 破绽物理命中共用)。
static func strip_armor(db: Dictionary, ev: Array, u: Dictionary, p: String, s: Dictionary = {}) -> void:
	_break_armor(s, db, ev, u, p)

## 物理重伤拆甲:打掉该部位最外层(里层还在则不裸露)。
static func _break_armor(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, p: String) -> void:
	var e := outer_gear(db, u, p)
	if e != "":
		ev.append({"t": "text", "id": u.id, "s": "护甲破裂!"})
		break_gear(db, ev, u, e, {}, s)
		return
	_shatter(s, db, ev, u, p)

## 裂甲反震:打在甲上的这一下把该部位所有甲都打落,部位直接裸露,攻击者进入破绽。
static func _crack_back(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, p: String) -> void:
	var n := 0
	while armor(db, u, p) > 0 and n < 6:
		var e := outer_gear(db, u, p)
		if e == "":
			break
		n += 1
		break_gear(db, ev, u, e, {"cracked": true}, s)
	if n == 0 and not p in bare_parts(db, u):
		return
	ev.append({"t": "text", "id": u.id, "s": "甲落了!"})
	for v in s.units:
		if v.id != s.get("actor", "") or v.hp <= 0 or str(v.get("team", "")) == str(u.get("team", "")):
			continue
		ev.append({"t": "text", "id": v.id, "s": "反震!"})
		expose(s, db, ev, v)
		break

static func _wound(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, p: String, head_armored: bool = false) -> void:
	var w: Dictionary = db.config.wound
	var diff: Dictionary = db.difficulty[db.config.difficulty]
	var steps := 1
	if p == "head" and Mods.get_mod(s, str(u.get("team", "")), "head_frail", false):
		steps = 2
		ev.append({"t": "text", "id": u.id, "s": "头更脆!"})
	if p == "head" and not head_armored and Mods.get_mod(s, str(u.get("team", "")), "bare_head", false):
		if steps < 2:
			steps = 2
		ev.append({"t": "text", "id": u.id, "s": "弃盔头脆!"})
	u.wounds[p] = int(u.wounds.get(p, 0)) + steps
	if diff["cap_loss_" + u.team]:
		u.max_hp = maxi(u.max_hp - int(w.cap_loss), 1)
		u.hp = mini(u.hp, u.max_hp)
	ev.append({"t": "wound", "id": u.id, "part": p, "cap": u.max_hp})
	if u.wounds[p] >= int(w.threshold) and not u.disabled.has(p):
		u.disabled[p] = true
		ev.append({"t": "disable", "id": u.id, "part": p})

## 击退(实现见 core/knock.gd)。fixed >= 0 时固定推 fixed 格。
static func knock(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, dir: Vector2i, impulse: int, fixed: int = -1) -> void:
	load("res://core/knock.gd").run(s, db, ev, u, dir, impulse, fixed)

## 进入格子时的地形作用(湿地变湿、火焰点燃)。
static func enter_cell(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> void:
	_stamp_mud(s, db, ev, u)
	var tt := Board.tile_tags(s, db, u.pos)
	var ut: Array = tags(s, db, u)
	if not has(s, u, "wet"):
		if "wet" in tt or ("wet_absorb" in ut and ("puddle" in tt or "mud" in tt)):
			element_unit(s, db, ev, u, "water", 0)
	if "fire" in tt:
		if "fire_heal" in ut:
			heal(ev, u, 2)
			ev.append({"t": "text", "id": u.id, "s": "火愈!"})
		else:
			element_unit(s, db, ev, u, "fire", int(db.config.fire.burn_damage))
			try_shed(s, db, ev, u)
	if Mods.get_mod(s, u.team, "trail_fire", false) and "flammable" in db.tiles[Board.tile(s, u.pos).type].get("tags", []):
		Board.tile(s, u.pos).st["fire"] = s.round + int(db.config.fire.tile_rounds)
		ev.append({"t": "tile", "c": u.pos, "into": ""})
	_spark_step(s, db, ev, u)
	_wet_live(s, db, ev, u)
	Track.pick_egg(s, ev, u)
	Track.pick_item(s, ev, u)

## 余电:火花地板踩上去触电并破绽。铁甲会把这一下引进身体。
static func _spark_step(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> void:
	if u.hp <= 0 or not "spark" in Board.tile_tags(s, db, u.pos):
		return
	ev.append({"t": "text", "id": u.id, "s": "踩到火花!"})
	if "conductive" in tags(s, db, u):
		element_unit(s, db, ev, u, "lightning", int(db.config.fire.burn_damage))
	if u.hp <= 0:
		return
	if not has(s, u, "shocked"):
		set_status(s, db, ev, u, "shocked")
	if not has(s, u, "exposed"):
		expose(s, db, ev, u)

## 余电的代价:自己踩上湿格也会触电并破绽。不是潮行靴那种干燥挨雷。
static func _wet_live(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> void:
	if u.hp <= 0 or not Mods.get_mod(s, u.team, "wet_live", false):
		return
	if not "wet" in Board.tile_tags(s, db, u.pos) or has(s, u, "shocked"):
		return
	ev.append({"t": "text", "id": u.id, "s": "踩湿触电!"})
	set_status(s, db, ev, u, "shocked")
	expose(s, db, ev, u)

## 拖泥锚:移动结束时,若与带钩子的敌方相邻,自己下一回合失速。
static func adj_lag(s: Dictionary, _db: Dictionary, ev: Array, u: Dictionary) -> void:
	if u.hp <= 0:
		return
	for v in s.units:
		if int(v.get("hp", 0)) <= 0 or str(v.get("team", "")) == str(u.get("team", "")):
			continue
		if not Mods.get_mod(s, str(v.team), "adj_lag", false):
			continue
		if Board.dist(v.pos, u.pos) != 1:
			continue
		u.lag_round = int(s.round) + 1
		ev.append({"t": "text", "id": u.id, "s": "拖泥失速!"})
		return

## 滞泥:从泥走到不是泥的格子,下一回合失速。还在泥里不记。
static func left_mud(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, from: Vector2i) -> void:
	_egg_trail(s, db, ev, u, from)
	if u.hp <= 0 or not Mods.get_mod(s, u.team, "mud_stall", false):
		return
	if not Board.inside(s, from) or Board.tile(s, from).type != "mud":
		return
	if not Board.inside(s, u.pos) or Board.tile(s, u.pos).type == "mud":
		return
	u.lag_round = int(s.round) + 1
	ev.append({"t": "text", "id": u.id, "s": "离泥失速!"})

## 窝径:抱着蛋离开空地或土,那格变成泥。草、水、冰、已经是泥的不动。
static func _egg_trail(s: Dictionary, _db: Dictionary, ev: Array, u: Dictionary, from: Vector2i) -> void:
	if u.hp <= 0 or u.get("egg") == null or not Mods.get_mod(s, u.team, "egg_trail", false):
		return
	if not Board.inside(s, from):
		return
	var t: Dictionary = Board.tile(s, from)
	if t.type != "floor" and t.type != "dirt":
		return
	t.type = "mud"
	ev.append({"t": "tile_text", "c": from, "s": "窝成泥!"})
	ev.append({"t": "tile", "c": from, "into": "mud"})

## 薄冰:滑行停住就破绽。墙撞已经破绽的也记这一句。
static func slick_land(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> void:
	if u.hp <= 0:
		return
	ev.append({"t": "text", "id": u.id, "s": "落地破绽!"})
	expose(s, db, ev, u)

## 夯泥:踩上碎石时把这格踩成泥。泥本身湿,后面的湿地结算会让自己湿身。
static func _stamp_mud(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> void:
	if u.hp <= 0 or not Mods.get_mod(s, u.team, "rubble_mud", false):
		return
	if not Board.inside(s, u.pos) or not "rubble" in Board.tile_tags(s, db, u.pos):
		return
	var t := Board.tile(s, u.pos)
	t.type = "mud"
	t.st.erase("rubble")
	t.erase("brace")
	ev.append({"t": "tile_text", "c": u.pos, "s": "踩成泥!"})
	ev.append({"t": "tile", "c": u.pos, "into": "mud"})

static func element_unit(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, el: String, base: int, part: String = "", src_mult: float = 1.0) -> void:
	var aim := part if part != "" and (part in aim_parts(s, db, u) or _gap_part(s, db, u, part)) else ""
	var ut := tags(s, db, u)
	var soaked := "wet" in ut
	var steam: bool = el == "fire" and soaked and Mods.actor_mod(s, "steam_burst", false)
	if el == "fire" and soaked and Mods.actor_mod(s, "fire_ignores_wet", false):
		soaked = false
		ut = ut.filter(func(x): return x != "wet")
		u.st.erase("wet")
		ev.append({"t": "text", "id": u.id, "s": "干引信:水压不住火!"})
	# 雷落点 = 瞄准部位(破绽/裸露/眼孔甲缝)或躯干;该处有金属甲则引雷入体
	if el == "lightning" and metal_on(db, u, aim if aim != "" else "torso", s):
		ut.append("conductive_part")
	var r := React.resolve(db, el, "unit", ut)
	r.mult *= src_mult
	if el == "ice" and Mods.actor_mod(s, "frost_brittle", false):
		r.mult *= 0.5
	for t in r.remove:
		u.st.erase(t)
	for t in r.add:
		set_status(s, db, ev, u, t)
	# 潮行靴:干燥也一发冰就到冻结阈值;雷击即使不湿也触电并破绽。
	if el == "ice" and u.hp > 0 and Mods.get_mod(s, u.team, "easy_freeze", false) and not has(s, u, "frozen"):
		ev.append({"t": "text", "id": u.id, "s": "潮冷!"})
		var chill := Body.add_temp(db, u, -1)
		ev.append({"t": "temp", "id": u.id, "v": u.temp})
		if chill != "":
			set_status(s, db, ev, u, chill)
	if el == "lightning" and u.hp > 0 and Mods.get_mod(s, u.team, "easy_shock", false) and not has(s, u, "shocked"):
		ev.append({"t": "text", "id": u.id, "s": "易触电!"})
		set_status(s, db, ev, u, "shocked")
		expose(s, db, ev, u)
	# 长芯:泼到身上的水浇灭专注。已经是 0 就不再扣。
	if el == "water" and u.hp > 0 and int(u.focus) > 0:
		var douse: int = int(Mods.get_mod(s, u.team, "douse_focus", 0))
		if douse > 0:
			u.focus = maxi(int(u.focus) - douse, 0)
			ev.append({"t": "text", "id": u.id, "s": "专注被浇灭!"})
	for t in r.texts:
		ev.append({"t": "text", "id": u.id, "s": t})
	if r.temp_reset and int(u.temp) > 0:
		u.temp = 0
	if r.temp != 0:
		var st := Body.add_temp(db, u, r.temp)
		ev.append({"t": "temp", "id": u.id, "v": u.temp})
		if st != "":
			set_status(s, db, ev, u, st)
	if r.mass != 0:
		@warning_ignore("integer_division")
		u.mass_mod = maxi(int(u.mass_mod) + r.mass, -int(db.races[u.race].mass) / 2)
	if r.heal and base > 0:
		var n := mini(roundi(base * absf(r.mult)), u.max_hp - u.hp)
		u.hp += n
		ev.append({"t": "heal", "id": u.id, "n": n})
		return
	if base > 0:
		hit(s, db, ev, u, base, aim, r.mult, el, r.pierce)
	if r.expose:
		expose(s, db, ev, u)
	if steam:
		_steam(s, db, ev, u.pos)
	# 火/雷/水打在露出来的甲上:短飘字。木会烧凹,要赶在弃甲前面。
	_mat_tell(s, db, ev, u, el, aim, soaked)
	# 火技打在躯干上:树精/苔背可弃甲(自己走进火里由 enter_cell 再判一次)。
	if el == "fire" and u.hp > 0 and (part == "" or part == "torso") and str(s.get("actor", "")) != "" and str(s.get("actor", "")) != u.id:
		try_shed(s, db, ev, u)
	# 雷击中被金属覆盖的瞄准部位:该部位电麻(与近战瞄准同一束缚规则;躯干没有束缚)
	if el == "lightning" and aim != "" and "conductive_part" in ut and u.hp > 0:
		Binds.apply(s, db, ev, u, aim)

## 露在外面、不是武器的这件材质。盖住的里层不算。
static func _open_mat(db: Dictionary, u: Dictionary, mat: String) -> String:
	for e in u.equip:
		if u.broken.has(e):
			continue
		var eq: Dictionary = db.equipment[e]
		if str(eq.get("slot", "")) == "weapon" or str(eq.get("material", "")) != mat:
			continue
		if surfaced(db, u, e):
			return str(e)
	return ""

## 烧得到的木甲/木盾(武器不算)。
static func _open_wood(db: Dictionary, u: Dictionary) -> String:
	for e in u.equip:
		var eq: Dictionary = db.equipment[e]
		if str(eq.get("slot", "")) == "weapon" or str(eq.get("material", "")) != "wood":
			continue
		if _burnable(db, u, e):
			return str(e)
	return ""

## 露在外面的油皮(皮质 + 可燃)。普通皮没有这个标签。
static func _open_oiled(db: Dictionary, u: Dictionary) -> String:
	for e in u.equip:
		if u.broken.has(e):
			continue
		var eq: Dictionary = db.equipment[e]
		if str(eq.get("slot", "")) == "weapon" or str(eq.get("material", "")) != "leather":
			continue
		if _has_tag(eq, "flammable_gear") and surfaced(db, u, e):
			return str(e)
	return ""

static func _outer_mat(db: Dictionary, u: Dictionary, p: String) -> String:
	var e := outer_gear(db, u, p)
	if e == "" or str(db.equipment[e].get("slot", "")) == "weapon":
		return ""
	return str(db.equipment[e].get("material", ""))

## 常见甲在火/雷/水下的一句反馈。木:先烧凹,再挨火就烧毁(裸露或露里层)。
## 铁:火不着;湿了这一下引雷。皮:不走木的快烧。油皮:闷烧,不立刻烧毁。
## 布:踩水或被泼到就吸水,湿比别人多留 1 回合。石:不燃、干的时候不引雷。
## 橡胶:雷减半的飘字在反应表(湿身或落点金属甲会破)。铜:火不着;干铜挨雷可链。
## 甲壳:怕火,和木一样先烧凹再烧毁。砸会凹,斩不凹。
static func _mat_tell(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, el: String, aim: String, soaked: bool) -> void:
	if el == "lightning":
		var mat := _outer_mat(db, u, aim if aim != "" else "torso")
		if soaked and mat == "iron":
			ev.append({"t": "text", "id": u.id, "s": "湿铁引雷!"})
		elif not soaked and mat == "copper":
			ev.append({"t": "text", "id": u.id, "s": "铜引雷!"})
		elif not soaked and mat == "stone" and u.hp > 0 and not "conductive" in tags(s, db, u):
			ev.append({"t": "text", "id": u.id, "s": "石不引雷"})
		return
	if el == "water" and u.hp > 0 and _open_mat(db, u, "cloth") != "":
		ev.append({"t": "text", "id": u.id, "s": "布吸水!"})
		# 湿状态更容易留住:比普通湿多 1 回合。
		if u.st.has("wet"):
			u.st["wet"] = int(u.st["wet"]) + 1
		return
	if u.hp <= 0:
		return
	if el == "fire":
		if soaked:
			return
		var wood := _open_wood(db, u)
		if wood != "":
			ev.append({"t": "text", "id": u.id, "s": "木怕火!"})
			if not u.get("dented", {}).has(wood):
				if not u.has("dented"):
					u.dented = {}
				u.dented[wood] = true
			else:
				break_gear(db, ev, u, wood, {"burnt": true}, s)
			return
		var shell := _open_shell(db, u)
		if shell != "":
			ev.append({"t": "text", "id": u.id, "s": "甲壳怕火!"})
			if not u.get("dented", {}).has(shell):
				if not u.has("dented"):
					u.dented = {}
				u.dented[shell] = true
			else:
				break_gear(db, ev, u, shell, {"burnt": true}, s)
			return
		if _open_oiled(db, u) != "":
			ev.append({"t": "text", "id": u.id, "s": "油皮闷烧"})
			return
		if _open_mat(db, u, "leather") != "":
			ev.append({"t": "text", "id": u.id, "s": "皮耐火"})
			return
		if _open_mat(db, u, "iron") != "":
			ev.append({"t": "text", "id": u.id, "s": "铁不着"})
			return
		if _open_mat(db, u, "copper") != "":
			ev.append({"t": "text", "id": u.id, "s": "铜不着"})
			return
		if _open_mat(db, u, "stone") != "":
			ev.append({"t": "text", "id": u.id, "s": "石不燃"})

## 露在外面的甲壳(武器不算)。盖住的里层先不烧。
static func _open_shell(db: Dictionary, u: Dictionary) -> String:
	for e in u.equip:
		if u.broken.has(e):
			continue
		var eq: Dictionary = db.equipment[e]
		if str(eq.get("slot", "")) == "weapon" or str(eq.get("material", "")) != "chitin":
			continue
		if surfaced(db, u, e):
			return str(e)
	return ""

## 高阶火技能(火球/余烬/烈焰/业火):留火焰地板并尝试引燃。
static func high_fire(sk: Dictionary) -> bool:
	return sk.get("element", "") == "fire" and (sk.get("fire_floor", false) or sk.get("ignite", false))

## 水地形:水洼,或冰/雪融化后的水。泥不是水。
static func is_water_tile(s: Dictionary, db: Dictionary, c: Vector2i) -> bool:
	if not Board.inside(s, c):
		return false
	var t: Dictionary = Board.tile(s, c)
	return t.type == "puddle" or "puddle" in Board.tile_tags(s, db, c)

## 高阶火留火焰地板。水(含融冰水)不留;可燃物(草/木等 flammable)按 fuel 加回合。
static func leave_fire_floor(s: Dictionary, db: Dictionary, ev: Array, c: Vector2i, extra: int = 0) -> void:
	if not Board.inside(s, c) or is_water_tile(s, db, c):
		return
	var t: Dictionary = Board.tile(s, c)
	if t.type == "ice" or "ice" in db.tiles[t.type].get("tags", []):
		return
	var dur: int = int(db.config.fire.get("floor_rounds", 1)) + extra + int(Mods.actor_mod(s, "floor_extra", 0))
	var tile_tags: Array = db.tiles[t.type].get("tags", [])
	if "flammable" in tile_tags:
		dur += int(db.tiles[t.type].get("fuel", db.config.fire.get("fuel_extra", 1)))
	var until: int = s.round + dur
	if t.st.has("fire"):
		until = maxi(int(t.st.fire), until)
	t.st["fire"] = until
	_cling_fire(s, t)
	ev.append({"t": "tile", "c": c, "into": ""})
	_scorch_allies(s, db, ev, c)

## 长芯:这团火是哪一方留下的。水泼上来时用它决定还咬不咬着。
static func _cling_fire(s: Dictionary, t: Dictionary) -> void:
	if not Mods.actor_mod(s, "flame_cling", false):
		return
	var team := Mods.actor_team(s)
	if team != "":
		t.cling = team

## 燎原坛:火焰地板那格和四邻的友军被烫到。干燥则引燃,湿身则吃火伤。
static func _scorch_allies(s: Dictionary, db: Dictionary, ev: Array, c: Vector2i) -> void:
	if not Mods.actor_mod(s, "scorch_allies", false):
		return
	var team := Mods.actor_team(s)
	if team == "":
		return
	var cells: Array = [c]
	for d in Board.DIRS:
		cells.append(c + d)
	for p in cells:
		if not Board.inside(s, p):
			continue
		var v = Board.unit_at(s, p)
		if v == null or v.hp <= 0 or v.team != team:
			continue
		ev.append({"t": "text", "id": v.id, "s": "友军吃烫!"})
		if has(s, v, "wet"):
			element_unit(s, db, ev, v, "fire", int(db.config.fire.burn_damage))
		else:
			try_ignite(s, db, ev, v)

## 熔渣池或烬石:这一场挨着草/木头(不是脚下那一格)会自己烧起来。湿身不燃。
static func kindle_tick(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> bool:
	var hot: bool = bool(u.get("hot", false))
	var slag: bool = bool(s.get("kindle", false)) and str(u.team) == "player"
	if (not hot and not slag) or u.hp <= 0 or u.team != "player":
		return false
	if has(s, u, "wet") or has(s, u, "burning"):
		return false
	var near := false
	for d in Board.DIRS:
		var c: Vector2i = u.pos + d
		if Board.inside(s, c) and "flammable" in db.tiles[Board.tile(s, c).type].get("tags", []):
			near = true
			break
	if not near:
		return false
	ev.append({"t": "text", "id": u.id, "s": "烬石自燃" if hot else "熔渣自燃"})
	set_status(s, db, ev, u, "burning")
	return true

## 毒沼:体内微伤,不吃甲,不会把人打倒。
static func poison_tick(_s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> void:
	if not bool(u.get("poison", false)) or u.hp <= 1:
		return
	var n := mini(int(db.config.poison.chip), int(u.hp) - 1)
	if n <= 0:
		return
	u.hp -= n
	ev.append({"t": "dmg", "id": u.id, "n": n, "mult": 1.0, "part": "", "armor": 0, "severe": false})
	ev.append({"t": "text", "id": u.id, "s": "中毒"})

## 削过的武器:出手一次少 1 点耐久,到 0 就断。甲的耐久仍只在挨打时掉。
static func nick_weapon(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> void:
	var wear = u.get("wear")
	# wear 键存在却是 null(战后误写)时,has("wear") 仍为真;按非字典当缺席。
	if typeof(wear) != TYPE_DICTIONARY:
		if u.has("wear"):
			u.erase("wear")
		return
	var pick := ""
	var best := -1
	for e in u.equip:
		if u.broken.has(e) or str(db.equipment[e].get("slot", "")) != "weapon":
			continue
		if int(wear.get(e, 0)) <= 0:
			continue
		var w := int(db.equipment[e].get("weight", 0))
		if w > best:
			best = w
			pick = str(e)
	if pick == "":
		return
	wear[pick] = int(wear[pick]) - 1
	if int(wear[pick]) > 0:
		return
	wear.erase(pick)
	ev.append({"t": "text", "id": u.id, "s": "刃崩"})
	break_gear(db, ev, u, pick, {"worn_out": true}, s)

## 引燃:未湿身且非火愈种族。湿身本击蒸发后仍不引燃。刷新已有燃烧持续。
static func try_ignite(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, was_wet: bool = false) -> void:
	if u == null or u.hp <= 0:
		return
	if was_wet or has(s, u, "wet"):
		return
	if "fire_heal" in tags(s, db, u):
		return
	if has(s, u, "burning"):
		set_status(s, db, ev, u, "burning")
		return
	set_status(s, db, ev, u, "burning")
	ev.append({"t": "text", "id": u.id, "s": "引燃!"})

static func element_tile(s: Dictionary, db: Dictionary, ev: Array, c: Vector2i, el: String) -> void:
	var t := Board.tile(s, c)
	# 夯泥:我方立的土墙多扛一次撞击,这一下不碎。
	if el == "impact" and int(t.get("brace", 0)) > 0 and "breakable" in db.tiles[t.type].get("tags", []):
		t.brace = int(t.brace) - 1
		if int(t.brace) <= 0:
			t.erase("brace")
		ev.append({"t": "tile_text", "c": c, "s": "夯住!"})
		ev.append({"t": "tile", "c": c, "into": ""})
		return
	var was_type := str(t.type)
	var was_wet := "wet" in Board.tile_tags(s, db, c)
	var clung := str(t.get("cling", ""))
	var had_fire := Board.active(t.st, "fire", s.round)
	var r := React.resolve(db, el, "tile", Board.tile_tags(s, db, c))
	for k in r.remove:
		t.st.erase(k)
	for k in r.add:
		var dur: int = db.config.fire.tile_rounds if k == "fire" else db.config.status_rounds.get(k, 1)
		t.st[k] = s.round + int(dur)
	if r.into != "":
		t.type = r.into
		t.erase("brace")
		t.erase("cling")
		for k in t.st.keys():
			if not k in r.add:
				t.st.erase(k)
	for k in r.texts:
		ev.append({"t": "tile_text", "c": c, "s": k})
	if el == "water" and had_fire and clung != "" and not Board.active(t.st, "fire", s.round) and Mods.get_mod(s, clung, "flame_cling", false):
		t.st["fire"] = s.round + int(db.config.fire.get("floor_rounds", 1))
		t.erase("cling")
		ev.append({"t": "tile_text", "c": c, "s": "焰还咬着!"})
	if el == "fire" and Board.active(t.st, "fire", s.round):
		_cling_fire(s, t)
	if r.into == "ice" and Mods.actor_mod(s, "slick_ice", false):
		t.slick = true
		ev.append({"t": "tile_text", "c": c, "s": "薄冰!"})
	if el == "lightning" and Mods.actor_mod(s, "evap_spark", false) and _evaporated(s, db, c, was_type, was_wet):
		t.st["spark"] = s.round + 1
		ev.append({"t": "tile_text", "c": c, "s": "火花!"})
	if not r.add.is_empty() or not r.remove.is_empty() or r.into != "":
		ev.append({"t": "tile", "c": c, "into": r.into})

## 雷把水蒸发干了(水洼变空地,或非泥地块上的湿没了)。泥还是泥,不留火花。
static func _evaporated(s: Dictionary, db: Dictionary, c: Vector2i, was_type: String, was_wet: bool) -> bool:
	var t := Board.tile(s, c)
	if was_type == "mud" or t.type == "mud" or not was_wet:
		return false
	if was_type == "puddle":
		return t.type == "floor"
	return t.type == was_type and not "wet" in Board.tile_tags(s, db, c)

## 精英/Boss 战里会喊「甲破!」的敌人。普通杂兵(含精英战里的弓手/史莱姆)静默。
static func climax_foe(s: Dictionary, db: Dictionary, u: Dictionary) -> bool:
	if str(u.get("team", "")) != "enemy":
		return false
	if not str(s.get("node", "")) in ["elite", "boss"]:
		return false
	var tpl := str(u.get("tpl", ""))
	if tpl in ["thug", "archer", "slime", "slime_small", "ghost"]:
		return false
	return not bool(db.units.get(tpl, {}).get("pet", false))

## 躯干甲这一下从有变无:大字「甲破!」,并接上现有破绽(status_rounds.exposed)。开局就没甲不会进这里。
static func _torso_break(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary, before: int) -> void:
	if s.is_empty() or before <= 0 or armor(db, u, "torso") > 0:
		return
	if not climax_foe(s, db, u):
		return
	ev.append({"t": "text", "id": u.id, "s": "甲破!", "big": true})
	if not has(s, u, "exposed"):
		expose(s, db, ev, u)

## 躯干上还有未破的木甲(树皮)。
static func wood_torso(db: Dictionary, u: Dictionary) -> bool:
	return _wood_piece(db, u) != ""

static func _wood_piece(db: Dictionary, u: Dictionary) -> String:
	for e in u.equip:
		if u.broken.has(e):
			continue
		var eq: Dictionary = db.equipment[e]
		if eq.get("material", "") == "wood" and int(eq.cover.get("torso", 0)) > 0:
			return str(e)
	return ""

## 树精/苔背在精英或 Boss 战、躯干还有树皮时可以弃甲。
static func can_shed(s: Dictionary, db: Dictionary, u: Dictionary) -> bool:
	if str(u.get("team", "")) != "enemy" or u.hp <= 0:
		return false
	if not str(s.get("node", "")) in ["elite", "boss"]:
		return false
	if not str(u.get("race", "")) in ["treant", "mossback"]:
		return false
	return wood_torso(db, u) and _dry_cell(s, db, u).x >= 0

## 自己着火,或邻格着火。火技打中躯干由 element_unit 直接弃甲。
static func fire_pressure(s: Dictionary, db: Dictionary, u: Dictionary) -> bool:
	if has(s, u, "burning") or "fire" in Board.tile_tags(s, db, u.pos):
		return true
	for d in Board.DIRS:
		var c: Vector2i = u.pos + d
		if Board.inside(s, c) and "fire" in Board.tile_tags(s, db, c):
			return true
	return false

static func wants_shed(s: Dictionary, db: Dictionary, u: Dictionary) -> bool:
	return can_shed(s, db, u) and fire_pressure(s, db, u)

## 失去躯干木甲,把一块木(已是木则改草)落到相邻干格。随后走甲破(破绽 + 近战)。
static func shed_armor(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> bool:
	var piece := _wood_piece(db, u)
	var c := _dry_cell(s, db, u)
	if piece == "" or c.x < 0:
		return false
	ev.append({"t": "text", "id": u.id, "s": "弃甲", "big": true})
	var t := Board.tile(s, c)
	t.type = "grass" if t.type == "wood" else "wood"
	t.st.clear()
	ev.append({"t": "tile", "c": c, "into": t.type})
	break_gear(db, ev, u, piece, {"shed": true}, s)
	return true

static func try_shed(s: Dictionary, db: Dictionary, ev: Array, u: Dictionary) -> bool:
	if not can_shed(s, db, u):
		return false
	return shed_armor(s, db, ev, u)

static func _dry(s: Dictionary, db: Dictionary, c: Vector2i) -> bool:
	if not Board.inside(s, c) or Board.solid(s, db, c):
		return false
	var tile_tags: Array = Board.tile_tags(s, db, c)
	if "wet" in tile_tags or "fire" in tile_tags:
		return false
	return not Board.tile(s, c).type in ["puddle", "mud", "ice", "snow"]

## 优先空着的干格,没有再落到人脚下。没有则 x < 0。
static func _dry_cell(s: Dictionary, db: Dictionary, u: Dictionary) -> Vector2i:
	var fallback := Vector2i(-1, -1)
	for d in Board.DIRS:
		var c: Vector2i = u.pos + d
		if not _dry(s, db, c):
			continue
		if Board.unit_at(s, c) == null:
			return c
		if fallback.x < 0:
			fallback = c
	return fallback
