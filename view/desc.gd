## 具体描述:装备/技能/遗物的数值说明,事件选项的得失,结果明细。纯函数。
extends RefCounted

const Db = preload("res://core/db.gd")
const Aim = preload("res://core/aim.gd")
const PART := {"head": "头", "torso": "躯干", "arm": "手", "leg": "脚"}

static func _name(run: Dictionary, id: String) -> String:
	for u in run.party:
		if u.id == id:
			return u.name
	return id

static func equip(id: String) -> String:
	var e: Dictionary = Db.get_data().equipment[id]
	var bits := []
	if e.get("material", "") != "":
		bits.append("材质" + {"leather":"皮","iron":"铁","wood":"木","cloth":"布","chitin":"甲壳","stone":"石","rubber":"橡胶","copper":"铜"}.get(e.material, e.material))
	for p in e.cover:
		bits.append("%s甲%d" % [PART[p], e.cover[p]])
	if int(e.get("mdef", 0)) > 0:
		bits.append("魔防%d" % e.mdef)
	bits.append("重%d" % e.get("weight", 0))
	for sk in e.get("skills", []):
		bits.append("附技·" + Db.get_data().skills[sk].name)
	if e.has("bind_guard"):
		bits.append("%s防失能" % "".join(e.bind_guard.map(func(p): return PART[p])))
	if e.has("evade"):
		bits.append("闪避+%d" % e.evade)
	if e.has("heal_bonus"):
		bits.append("治疗+%d" % e.heal_bonus)
	var stn := {"skill": "技巧", "control": "操控", "intellect": "智力", "power": "力量", "spirit": "精神"}
	for k in e.get("stats", {}):
		bits.append("%s+%d" % [stn.get(k, k), int(e.stats[k])])
	if e.get("block_front", false):
		bits.append("挡正面近战")
	var tags: Array = e.get("tags", []) + preload("res://core/combat.gd").MAT_TAGS.get(e.get("material", ""), [])
	var covers: bool = not e.get("cover", {}).is_empty()
	for t in [["conductive", "导电(挨雷破绽%s)" % (",盖住处引雷无视魔防" if covers else "")], ["insulated", "绝缘(雷减半,湿身或落点有金属则失效)"], ["wet_absorb", "吸水(湿得更久)"], ["flammable_gear", "可燃(木怕火先烧凹,油皮闷烧)"]]:
		if t[0] in tags:
			bits.append(t[1])
	return "%s(%s)" % [e.name, " ".join(bits)]

static func needs_text(sk: Dictionary) -> String:
	var n: Array = preload("res://core/binds.gd").needs(Db.get_data(), sk)
	return ("需" + "".join(n.map(func(p): return PART[p]))) if not n.is_empty() else "无需部位"

static func _normal_bits(sk: Dictionary) -> Array:
	var bits := ["射程%d" % sk.get("range", 0) if sk.kind != "melee" else "近战"]
	if int(sk.get("power", 0)) > 0:
		bits.append("威力%d" % sk.power)
	var shape: String = str(sk.get("shape", ""))
	if shape == "line":
		bits.append("直线%d" % int(sk.get("length", sk.get("range", 1))))
	elif shape == "cross":
		bits.append("十字r%d" % int(sk.get("radius", 1)))
	elif shape == "row":
		bits.append("横%d" % int(sk.get("width", 3)))
	elif shape == "square" or sk.has("radius"):
		bits.append("方r%d" % int(sk.get("radius", 0)))
	if sk.get("strip_armor", false):
		bits.append("破甲")
	if int(sk.get("focus_cost", 0)) > 0:
		bits.append("耗专%d" % int(sk.focus_cost))
	if int(sk.get("cooldown", 0)) > 0:
		bits.append("冷却%d" % int(sk.cooldown))
	if sk.get("strike_shape", "") != "":
		bits.append({"slash": "斜斩", "thrust": "突刺", "thrust_5": "五连突刺", "twin_slash": "双排斜斩",
			"smash": "砸", "line": "线", "cross": "十字", "row": "横排", "square": "方阵"}.get(sk.strike_shape, sk.strike_shape))
	elif sk.get("strike_style", "") != "":
		bits.append({"slash": "斩", "thrust": "刺", "smash": "砸"}.get(sk.strike_style, sk.strike_style))
	if int(sk.get("min_intellect", 0)) > 0:
		bits.append("需智力%d" % int(sk.min_intellect))
	if int(sk.get("parallel", 1)) > 1:
		bits.append("平行%d斩" % int(sk.parallel))
	if sk.get("fire_floor", false):
		bits.append("火焰地板")
	if sk.get("ignite", false):
		bits.append("引燃")
	if sk.get("parry_expose", false) or sk.get("block_front", 0):
		bits.append("正面减伤")
	if sk.get("ward_parts", []).size() > 0:
		bits.append("防处决")
	if sk.get("cover", false):
		bits.append("替挡")
	if sk.get("patch", false):
		bits.append("修甲")
	if sk.get("step", false):
		bits.append("闪一步")
	return bits

static func modes(id: String) -> String:
	var sk: Dictionary = Db.get_data().skills[id]
	if not Aim.can_execute(sk) and not sk.has("execute"):
		return ""
	var nrm: String = " ".join(_normal_bits(sk))
	return "普通:%s\n处决:%s" % [nrm, Aim.execute_label(sk, Db.get_data())]

static func skill(id: String) -> String:
	var sk: Dictionary = Db.get_data().skills[id]
	var bits: Array = _normal_bits(sk)
	bits.append(needs_text(sk))
	if sk.get("desc", "") != "":
		bits.append(sk.desc)
	var head := "%s(%s)" % [sk.name, " ".join(bits)]
	var both: String = modes(id)
	return head if both == "" else head + "\n" + both

static func relic(id: String) -> String:
	var r: Dictionary = Db.get_data().relics[id]
	var Tags = preload("res://view/tags.gd")
	var labs: Array = []
	for tg in r.get("tags", []):
		labs.append(Tags.RELIC_TAG.get(str(tg), str(tg)))
	var mark := ("「" + "/".join(labs) + "」") if not labs.is_empty() else ""
	return "【%s】%s%s" % [r.name, mark, r.desc]

const HOOK := {
	"collide_mult": "受到的碰撞伤害×%s", "chain_lightning": "雷击额外连锁%s个敌人",
	"knock_bonus": "造成的击退+%s格", "collide_ignite": "把敌人撞墙或撞人时点燃对方",
	"water_freezes": "造成的水立刻结冰(湿身即冻结)", "freeze_rounds": "造成的冻结多持续%s回合", "start_enemy_status": "开战时敌人获得: %s", "egg_no_expose": "持蛋者不会进入破绽", "focus_on_kill": "击杀回复%s专注", "focus_loss_extra": "单次受伤≥3时多掉%s专注",
	"fire_ignores_wet": "火无视潮湿减伤与防火", "trail_fire": "走过的草地点燃",
	"ignore_cost": "无视这些地块的额外移动消耗: %s", "start_status": "战斗开始时全场获得: %s",
	"bind_rounds": "造成的部位失能多持续%s回合", "bind_expose": "打得敌人部位失能时同时使其进入破绽",
	"heal_bonus": "治疗量+%s", "melee_lifesteal": "近战命中回复%sHP", "run_bonus": "助跑每格威力+%s",
	"power": "威力+%s", "focus": "专注上限+%s",
	"power_if_full_hp": "满血时威力+%s", "taken_if_full": "满血时受到的伤害+%s",
	"power_if_hurt_melee": "残血时近战威力+%s", "hurt_heal_mult": "残血时受到的治疗×%s",
	"power_vs_conductive": "对导电目标威力+%s",
	"power_if_wet_lightning": "自己潮湿时雷击威力+%s",
	"gold_gain_mult": "战斗与宝箱金币×%s", "shop_price_mult": "商店标价×%s",
	"repair_bonus": "营地手工修理+%s件", "camp_heal_mult": "营地休息回血×%s",
	"skill": "技巧+%s", "control": "操控+%s", "intellect": "智力+%s",
	"skill_if_exposed": "自己破绽时技巧+%s",
	"after_battle_heal": "每场战后全队回复%sHP", "after_battle_mend": "每场战后全队恢复%s点重伤扣掉的上限",
	"ember_spread": "全场燃烧的木/皮装备闷烧:每回合破绽并引燃相邻", "steam_burst": "火打湿身目标→蒸汽爆,半径1全体致盲",
	"soak_armor": "物理攻击湿身目标无视其皮/布甲", "wet_slow": "我方湿身时移动-%s", "frost_brittle": "物理打冻结目标必碎其金属甲;冰技伤害减半",
	"wind_carry": "风技吹动目标格的火与水1格", "wind_lock": "风向锁定为面朝方向", "rubble_no_evade": "站在碎石上闪避为0",
	"no_walls": "无法立土墙",
	"wet_discount": "湿格进入消耗-%s(最低0)", "easy_freeze": "干燥时一发冰也会冻结", "easy_shock": "雷击即使不湿也触电并破绽",
	"floor_extra": "留下的火焰地板多%s回合", "scorch_allies": "火焰地板那格和四邻的友军被烫到",
	"strip_fresh": "物理命中直接拆掉外层甲", "brittle_self": "自己被物理命中时外层甲裂开",
	"ice_slide_bonus": "造成的冰面滑行再多%s格", "self_slip": "走上冰面时沿迈步方向同样滑出去",
	"knocked_extra": "被击退时多退%s格",
	"shield_hold": "正面的盾多扛一次砸击", "flank_open": "持盾时侧面或背后挨物理:甲不算,并进入破绽",
	"wind_bonus": "风技多推%s格", "wind_allies": "风也会推开目标旁的友军",
	"wall_brace": "我方立的土墙多扛%s次撞击", "rubble_mud": "我方踩上碎土会把它踩成泥",
	"wood_conducts": "露在外面的木甲、木盾也引雷",
	"kill_heal": "击杀回复%sHP", "kill_pay": "击杀凹自己一件甲,已凹则裂开,没有甲则永久扣上限",
	"kill_cap": "没有甲可付时上限-%s", "camp_repair_half": "营地修理按商店半价修到完好,且不限件数",
	"bench_xp": "上场者经验的%s挪给未上场替补", "dealt_cut": "造成的伤害-%s",
	"open_full": "打在破绽上不减伤", "heal_wet": "治疗使目标湿身",
	"aim_time": "瞄准窗口+%s秒", "aim_ease": "准星跟手×%s", "miss_expose": "打空或擦过时自己进入破绽",
	"hot_extra": "处决热区放大+%s", "hit_nick": "命中后正用的武器或盾凹一档,已凹则裂开",
	"hunt_bonus": "打在破绽上的伤害+%s", "late_riposte": "敌人的破绽超时后,其下一次命中反咬",
	"riposte_bonus": "反咬伤害+%s", "eye_scale": "头盔眼孔放大×%s", "head_frail": "自己的头挨一次重击就残疾",
	"evap_spark": "雷击蒸发水后留下火花地板", "wet_live": "自己踩上湿格会触电并破绽",
	"flame_cling": "我方留下的火焰挨一次水还咬着", "douse_focus": "被水泼到或踩进水里时专注-%s",
	"slick_ice": "我方冻出的冰多滑1格,落地进入破绽",
	"mud_free": "在泥里不再减速", "mud_stall": "离开泥的下一回合失速",
	"crack_back": "被物理打中护甲时,该部位的甲全部脱落并裸露,攻击者进入破绽",
	"stud_guard": "完好甲挨的第一下物理不留凹痕",
	"once_survive": "每场首次致命伤保留1HP",
	"move_bonus": "移动+%s", "start_lag": "开战时我方失速1回合",
	"wait_focus": "待机回复+%s专注", "wait_mute": "待机当回合不能弹反",
	"first_move": "首回合移动再+%s", "adj_lag": "敌人移动结束时相邻则失速",
	"stud_tax": "营地修理按商店修理价×%s,曾经凹过的再翻倍,修完仍凹",
	"seam_scale": "自己的甲缝放大×%s,有甲的部位也会裂开甲缝",
	"armor_pad": "护甲还在时物理减伤+%s,甲缝照样绕过",
	"bare_lunge": "头上没有甲时近战冲刺+%s格",
	"bare_head": "头上没有甲时,头挨一次重击就残疾",
	"self_disable": "开战时我方这些部位受伤残疾,战后消退: %s",
	"self_bind": "开战时我方这些部位失能到战斗结束: %s",
	"melee_break": "手臂残疾时近战命中拆掉受击部位外层甲",
	"hunt_range": "腿残疾或失能时远程射程+%s",
	"trade_bind": "近战打伤敌人时双方该部位失能",
	"self_expose": "开战时我方进入破绽",
	"expose_rounds": "造成的破绽多持续%s回合",
	"rush_file": "休息或疗伤时免费修好%s件破损,修完必留凹",
	"repair_half": "商店按件修理价格减半,买修的人下场开战破绽",
	"tar_pot": "营地给最重的一件甲涂防火,涂过的人下场湿身",
	"camp_sip": "进入营地回复%s点生命",
	"camp_tax": "进入营地永久上限-%s,疗伤补不回",
	"egg_shell": "持蛋撞墙时完好躯干甲裂开,蛋留在身上",
	"egg_mark": "持蛋的近战命中使目标进入破绽",
	"egg_chase": "敌人追持蛋者再近%s格",
	"egg_trail": "持蛋离开空地或土时那格变成泥",
	"egg_slow": "持蛋时移动-%s",
	"egg_brace": "持蛋时破绽不把护甲减半",
	"egg_open": "持蛋挨到物理就进入破绽",
	"fog_sight": "没走过的下一步能看清节点类型",
	"danger_tax": "走进火焰、积水或泥多耗%s步",
	"nail_skip": "一次选路可跳过1格危险,落地变泥并湿身",
	"bell_shop": "商店写出价目,修理少收一档",
	"early_elite": "还能走的岔路上精英提前出现",
	"fork_bait": "事件节点多一条岔,岔上的下一战有水洼或火焰地板",
	"label_glass": "商店装备写出材质和覆盖部位",
	"shop_equip_cut": "本层商店装备少上架%s件",
	"haggle": "买装备可议一次价少付一档,议完领队下场破绽",
	"pawn_camp": "营地可拆外层甲换钱,拆的人下场破绽",
	"night_shop": "地图上多1个商店节点",
	"shop_fire": "离开商店后下一战铺%s格火焰地板",
}
const STNAME := {"wet": "湿身", "burning": "燃烧", "shocked": "触电"}

static func _fmt_hook(k: String, v) -> String:
	var shown: String = ",".join(v.map(func(x): return STNAME.get(x, PART.get(x, Db.get_data().tiles.get(x, {}).get("name", str(x)))))) if v is Array else str(v)
	var fmt: String = HOOK.get(k, "")
	return (fmt % shown) if fmt.contains("%") else (fmt if fmt != "" else k + "=" + shown)

## 把遗物 hooks/stats 译成一句中文(与 desc 对照,数值来自数据)。有 cost 时先写短代价。
static func hooks_text(id: String) -> String:
	var r: Dictionary = Db.get_data().relics[id]
	var bits := []
	var bag: Dictionary = {}
	bag.merge(r.get("hooks", {}))
	bag.merge(r.get("stats", {}))
	for k in ["after_battle_heal", "after_battle_mend"]:
		if r.has(k):
			bag[k] = r[k]
	for k in bag:
		bits.append(_fmt_hook(k, bag[k]))
	for k in r.get("foe_hooks", {}):
		bits.append("敌方同样·" + _fmt_hook(k, r.foe_hooks[k]))
	var body: String = "；".join(bits) if not bits.is_empty() else str(r.desc)
	var cost := str(r.get("cost", ""))
	if cost != "":
		body = "代价 %s。%s" % [cost, body]
	return body

## 技能侧面标签:用来和遗物 hook 对上(宁缺勿滥,常见战斗加成要盖到)。
static func skill_facets(skill_id: String) -> PackedStringArray:
	var db := Db.get_data()
	if not db.skills.has(skill_id):
		return PackedStringArray()
	var sk: Dictionary = db.skills[skill_id]
	var out: Dictionary = {}
	var kind := str(sk.get("kind", ""))
	if kind == "passive":
		return PackedStringArray()
	if kind == "melee":
		out["melee"] = true
	if kind in ["heal", "cleanse", "mend"]:
		out["heal"] = true
	if kind in ["quake", "terrain"] or str(skill_id) in ["earthwall", "raise", "quake", "sweep", "sprout"]:
		out["earth"] = true
	var el := str(sk.get("element", ""))
	if el != "":
		out[el] = true
	if sk.get("wind", false):
		out["wind"] = true
	if int(sk.get("push", 0)) > 0 or int(sk.get("push_speed", 0)) > 0 or sk.get("wind", false):
		out["knock"] = true
	var cat := str(sk.get("category", ""))
	if cat == "physical" or Aim.stat_key(sk) == "skill":
		out["physical"] = true
	if cat == "magic" or Aim.stat_key(sk) == "control":
		out["magic"] = true
	# 治疗/净化等有 power 但不算进攻伤害钩子
	if kind in ["melee", "ranged", "area", "quake"]:
		out["damage"] = true
	elif int(sk.get("power", 0)) > 0 and kind not in ["heal", "cleanse", "mend", "self", "ally", "step", "passive", "terrain"]:
		out["damage"] = true
	if Aim.can_execute(sk) or sk.has("execute"):
		out["aim"] = true
	if sk.get("ignite", false) or sk.get("fire_floor", false):
		out["fire"] = true
	return PackedStringArray(out.keys())

## hook/stat 键 → 技能侧面。未列出的 hook(营地/商店/地图/开战自残等)不认作「对技能有效」。
const HOOK_FACETS := {
	"melee_lifesteal": ["melee"], "melee_break": ["melee"], "power_if_hurt_melee": ["melee"],
	"bare_lunge": ["melee"], "run_bonus": ["melee"], "run_expose": ["melee"], "trade_bind": ["melee"],
	"egg_mark": ["melee"],
	"heal_bonus": ["heal"], "heal_sprout": ["heal"], "heal_wet": ["heal"], "hurt_heal_mult": ["heal"],
	"chain_lightning": ["lightning"], "power_if_wet_lightning": ["lightning"],
	"power_vs_conductive": ["lightning"], "easy_shock": ["lightning"], "wood_conducts": ["lightning"],
	"evap_spark": ["lightning"], "wet_live": ["lightning"],
	"fire_ignores_wet": ["fire"], "ember_spread": ["fire"], "trail_fire": ["fire"],
	"floor_extra": ["fire"], "scorch_allies": ["fire"], "flame_cling": ["fire"],
	"kill_burn_splash": ["fire"], "collide_ignite": ["fire", "knock"],
	"steam_burst": ["fire", "water"],
	"water_freezes": ["ice", "water"], "freeze_rounds": ["ice"], "frost_brittle": ["ice"],
	"easy_freeze": ["ice"], "ice_slide_bonus": ["ice"], "slick_ice": ["ice"], "self_slip": ["ice"],
	"soak_armor": ["water"], "wet_slow": ["water"], "wet_discount": ["water"],
	"wind_bonus": ["wind"], "wind_allies": ["wind"], "wind_carry": ["wind"], "wind_lock": ["wind"],
	"knock_bonus": ["knock"], "knocked_extra": ["knock"], "collide_mult": ["knock"],
	"collide_reflect": ["knock"],
	"power_if_full_hp": ["damage"], "first_hit_power": ["damage"], "dealt_cut": ["damage"],
	"hunt_bonus": ["damage"], "open_full": ["damage"], "strip_fresh": ["damage"],
	"riposte_bonus": ["damage"], "late_riposte": ["damage"],
	"expose_rounds": ["damage"], "bind_expose": ["damage"], "bind_rounds": ["damage"],
	"bind_ignore_guard": ["damage"], "focus_on_kill": ["damage"],
	"kill_heal": ["damage"], "kill_pay": ["damage"], "kill_cap": ["damage"],
	"aim_time": ["aim"], "aim_ease": ["aim"], "miss_expose": ["aim"], "hot_extra": ["aim"],
	"eye_scale": ["aim"], "hit_nick": ["aim"],
	"skill": ["physical"], "skill_if_exposed": ["physical"],
	"control": ["magic"], "intellect": ["magic"],
	"no_walls": ["earth"], "wall_brace": ["earth"], "rubble_mud": ["earth"], "rubble_no_evade": ["earth"],
	"hunt_range": ["damage"],
}

## 遗物是否改动该技能的结算/瞄准/元素副作用(按 hook 侧面过滤,不含营地商店地图全局)。
static func relic_affects_skill(relic_id: String, skill_id: String) -> bool:
	var facets := skill_facets(skill_id)
	if facets.is_empty():
		return false
	var db := Db.get_data()
	if not db.relics.has(relic_id):
		return false
	var r: Dictionary = db.relics[relic_id]
	var keys: Dictionary = {}
	for k in r.get("hooks", {}):
		keys[k] = true
	for k in r.get("stats", {}):
		keys[k] = true
	for k in r.get("foe_hooks", {}):
		keys[k] = true
	for k in keys:
		var need: Array = HOOK_FACETS.get(k, [])
		for f in need:
			if str(f) in facets:
				return true
	return false

## 从持有遗物里筛出影响该技能的,按持有顺序。
static func relics_for_skill(owned: Array, skill_id: String) -> Array:
	var out: Array = []
	for rid in owned:
		if relic_affects_skill(str(rid), skill_id):
			out.append(str(rid))
	return out

## 队伍装备与遗物清单。战斗中用战场上的实时装备(破损可见)。
static func inventory(run: Dictionary) -> String:
	var lines := ["金币 %d    遗物 %d 件" % [run.gold, run.relics.size()], "— 装备(谁穿、效果、重量) —"]
	var members: Array = run.party
	if str(run.get("phase", "")) == "battle" and run.has("battle"):
		members = run.battle.units.filter(func(u): return u.team == "player" and u.hp > 0)
	for u in members:
		if u.equip.is_empty():
			lines.append("%s: 无装备" % u.name)
		for eid in u.equip:
			lines.append("%s: %s%s" % [u.name, equip(eid), " 已损坏" if u.broken.has(eid) else ""])
	lines.append("— 遗物(效果与规则钩子) —")
	if run.relics.is_empty():
		lines.append("无")
	for rid in run.relics:
		lines.append("%s\n  钩子: %s" % [relic(rid), hooks_text(rid)])
	return "\n".join(lines)

## 事件选项:标题 + 具体得失。
static func plan(run: Dictionary, p: Dictionary) -> String:
	var o: Dictionary = p.ops
	var bits := []
	if int(o.get("gold", 0)) != 0:
		bits.append("金币%+d" % int(o.gold))
	if int(o.get("hp_all", 0)) != 0:
		bits.append("全队HP%+d" % int(o.hp_all))
	if o.has("heal_ratio"):
		bits.append("全队回复%d%%HP(%s)" % [roundi(float(o.heal_ratio) * 100), " ".join(run.party.map(func(u): return "%s+%d" % [u.name, mini(ceili(u.max_hp * float(o.heal_ratio)), u.max_hp - u.hp)]))])
	if int(o.get("cap_all", 0)) != 0:
		bits.append("全队HP上限%+d" % int(o.cap_all))
	if int(o.get("xp_all", 0)) != 0:
		bits.append("全队经验+%d" % int(o.xp_all))
	for r in p.relics:
		bits.append("获得遗物" + relic(r))
	if p.has("sell"):
		bits.append("卖掉%s的%s,金币+%d" % [_name(run, p.sell.uid), Db.get_data().equipment[p.sell.equip].name, p.sell.gold])
	elif o.has("sell"):
		bits.append("(没有可卖的装备)")
	if p.has("equip"):
		bits.append("%s获得%s" % [_name(run, p.equip.uid), equip(p.equip.id)])
	if p.has("one"):
		if o.has("hp_one"):
			bits.append("%s HP%+d" % [_name(run, p.one), int(o.hp_one)])
		if o.has("xp_one"):
			bits.append("%s 经验+%d" % [_name(run, p.one), int(o.xp_one)])
	if p.get("inner_nail", false) and p.has("dent"):
		var outer_nm: String = Db.get_data().equipment[str(p.inner_outer)].name if str(p.get("inner_outer", "")) != "" else "外层"
		bits.append("钉进%s的里层%s,外层%s还在挡" % [_name(run, p.dent.uid), Db.get_data().equipment[p.dent.equip].name, outer_nm])
	elif p.has("dent"):
		bits.append("%s的%s受损" % [_name(run, p.dent.uid), Db.get_data().equipment[p.dent.equip].name])
	elif int(o.get("inner", 0)) > 0:
		bits.append("(没有可钉的里层)")
	elif o.has("dent"):
		bits.append("(没有可献的完好装备)")
	if p.has("wet"):
		var names := []
		for id in p.wet:
			names.append(_name(run, id))
		if o.has("wet_all"):
			bits.append("全队下场湿身(%s)" % "、".join(names))
		else:
			bits.append("%s下场湿身" % "、".join(names))
	if p.get("dry", false):
		bits.append("下场烤干前方泥与水")
	if int(p.get("fire", 0)) > 0:
		bits.append("下场前方%d格火焰地板" % int(p.fire))
	if int(p.get("ice", 0)) > 0:
		bits.append("下场前方%d格冰" % int(p.ice))
	if p.has("shed"):
		var gaps := []
		for part in p.get("bare", []):
			gaps.append(PART.get(part, str(part)))
		var gap := ("裸露" + "、".join(gaps)) if not gaps.is_empty() else "护甲失效"
		bits.append("卸下%s的%s,%s" % [_name(run, p.shed.uid), Db.get_data().equipment[p.shed.equip].name, gap])
	elif o.has("shed"):
		bits.append("(没有可卸的甲)")
	if p.has("expose"):
		var en := []
		for id in p.expose:
			en.append(_name(run, id))
		bits.append("%s下场开局破绽" % "、".join(en))
	if int(p.get("linger", 0)) > 0 and p.has("expose"):
		var ln := []
		for lid in p.expose:
			ln.append(_name(run, lid))
		bits.append("%s下场破绽多留%d回合" % ["、".join(ln), int(p.linger)])
	if p.has("temp"):
		var tb := []
		if int(p.temp.power) != 0:
			tb.append("力量%+d" % int(p.temp.power))
		if int(p.temp.skill) != 0:
			tb.append("技巧%+d" % int(p.temp.skill))
		bits.append("%s下一战%s" % [_name(run, p.temp.uid), "、".join(tb)])
	if p.has("low") and o.has("hp_low"):
		bits.append("%s HP%+d" % [_name(run, p.low), int(o.hp_low)])
	if int(o.get("wind", 0)) > 0:
		bits.append("下场风推%d次" % int(o.wind))
	if int(o.get("light", 0)) > 0:
		bits.append("下场全队轻%d(更易被推)" % int(o.light))
	if int(o.get("walls", 0)) > 0:
		bits.append("下战开局土墙×%d" % int(o.walls))
	if int(o.get("wet_next", 0)) > 0:
		bits.append("下场全队湿")
	if p.has("broke"):
		bits.append("碎掉%s的%s,甲脱落" % [_name(run, p.broke.uid), Db.get_data().equipment[p.broke.equip].name])
		if not p.get("hold", []).is_empty():
			var hn := []
			for part in p.hold:
				hn.append(PART.get(part, str(part)))
			bits.append("里层还在挡:" + "、".join(hn))
		if not p.get("bare", []).is_empty():
			var bn2 := []
			for part2 in p.bare:
				bn2.append(PART.get(part2, str(part2)))
			bits.append("脱落裸露" + "、".join(bn2))
	elif int(o.get("break_armor", 0)) > 0:
		bits.append("(没有可碎的甲)")
	if p.has("peeled"):
		bits.append("撬掉%s的%s,外层脱落" % [_name(run, p.peeled.uid), Db.get_data().equipment[p.peeled.equip].name])
		if str(p.get("inner", "")) != "":
			var hold_names := []
			for part3 in p.get("hold", []):
				hold_names.append(PART.get(part3, str(part3)))
			var hold_txt := "" if hold_names.is_empty() else ("、".join(hold_names))
			bits.append("里层%s还在挡:%s" % [Db.get_data().equipment[str(p.inner)].name, hold_txt])
		if not p.get("bare", []).is_empty() and not p.has("broke"):
			var pn := []
			for part4 in p.bare:
				pn.append(PART.get(part4, str(part4)))
			bits.append("裸露" + "、".join(pn))
	elif int(o.get("peel", 0)) > 0:
		bits.append("(没有可撬的凹外层)")
	if int(p.get("wear", 0)) > 0:
		bits.append("耐久%d" % int(p.wear))
	if p.has("disable"):
		bits.append("%s%s残疾" % [_name(run, p.disable.uid), PART.get(p.disable.part, str(p.disable.part))])
	elif o.has("disable"):
		bits.append("(没有能残的%s)" % Db.get_data().parts[str(o.disable)].name)
	if o.has("relic_id") and str(o.relic_id) in run.relics:
		bits.append("(已经拿过)")
	if str(p.get("drop_relic", "")) != "":
		bits.append("失去遗物" + relic(str(p.drop_relic)))
	elif int(o.get("drop_relic", 0)) > 0:
		bits.append("(没有可按进去的遗物)")
	if float(o.get("shop_mult", 0)) > 0.0:
		if p.has("scout"):
			bits.append("看清下一%s弱点" % str(p.scout.kind))
		else:
			bits.append("(没有可看的敌人)")
		bits.append("本层商店×%.1f" % float(o.shop_mult))
	if p.has("plate"):
		bits.append("镀上%s的%s(火抗)" % [_name(run, p.plate.uid), Db.get_data().equipment[p.plate.equip].name])
	elif int(o.get("plate", 0)) > 0:
		bits.append("(没有可镀的甲)")
	if int(o.get("kindle", 0)) > 0:
		bits.append("下场易燃物旁自燃")
	if p.has("smashed"):
		bits.append("砸掉%s的%s" % [_name(run, p.smashed.uid), Db.get_data().equipment[p.smashed.equip].name])
	elif int(o.get("break_weapon", 0)) > 0:
		bits.append("(没有可砸的武器)")
	if float(o.get("exec", 0)) > 0.0:
		bits.append("下场破绽窗口+%.1f秒" % float(o.exec))
	if p.has("nicked"):
		bits.append("留下%s的%s,耐久1" % [_name(run, p.nicked.uid), Db.get_data().equipment[p.nicked.equip].name])
	elif p.get("nick_bare", false):
		bits.append("没有武器")
	if int(o.get("wet_foe", 0)) > 0:
		bits.append("下场敌人也湿")
	if p.has("slow"):
		bits.append("%s失速" % _name(run, str(p.slow)))
	if p.has("mended"):
		bits.append("%s的%s敲回完好" % [_name(run, p.mended.uid), Db.get_data().equipment[p.mended.equip].name])
		if int(o.get("late", 0)) > 0:
			bits.append("%s下场第一击威力-1" % _name(run, p.mended.uid))
	elif int(o.get("mend", 0)) > 0:
		bits.append("(没有可修的甲)")
	if str(p.get("face", "")) == "win":
		if p.has("gem"):
			bits.append("给%s的%s镶%s" % [_name(run, p.gem.uid), Db.get_data().equipment[p.gem.equip].name, Db.get_data().run.gems[p.gem.id].name])
		else:
			bits.append("临时烬石(没有空孔)")
		bits.append("%s下场近战留火,挨着草或木头自燃" % _name(run, str(p.hot_uid)))
	elif str(p.get("face", "")) == "lose":
		if int(p.get("die_gold", 0)) != 0:
			bits.append("金币%+d" % int(p.die_gold))
		if str(p.get("die_why", "")) != "":
			bits.append(str(p.die_why))
	if int(o.get("skip", 0)) > 0:
		bits.append("跳过下一场普通战斗")
	if p.has("poison"):
		bits.append("全队中毒,直到营地(每回合伤1,不会倒)")
	if int(p.get("mud", 0)) > 0:
		bits.append("下场前方%d格泥" % int(p.mud))
	if int(p.get("puddle", 0)) > 0:
		bits.append("下场前方%d格水洼" % int(p.puddle))
	if str(p.get("eye_mode", "")) == "wide" and p.has("eye"):
		bits.append("%s的%s眼孔放大,你瞄别人的眼孔也更大" % [_name(run, str(p.eye.uid)), Db.get_data().equipment[str(p.eye.equip)].name])
	elif str(p.get("eye_mode", "")) == "shut" and p.has("eye"):
		bits.append("%s的%s眼孔焊死,盔还在挡" % [_name(run, str(p.eye.uid)), Db.get_data().equipment[str(p.eye.equip)].name])
	elif str(p.get("eye_fail", "")) == "ice":
		bits.append("没有开眼孔的盔")
	elif str(p.get("eye_fail", "")) == "none":
		bits.append("(没有能处理的眼孔盔)")
	if str(p.get("seam_who", "")) != "":
		bits.append("%s的%s裂开甲缝,甲还在挡,处决热区变大" % [_name(run, str(p.seam_who)), Db.get_data().equipment[str(p.seam_equip)].name])
	elif p.get("seam_fail", false):
		bits.append("(没有可剖的甲)")
	if p.get("armor_keep", false):
		bits.append("甲缝不裂")
	elif p.get("armor_fail", false):
		bits.append("没有可留的甲,甲缝不裂")
	if p.has("wrap"):
		if str(p.wrap.kind) == "rubber":
			bits.append("%s披上橡胶,绝缘,踩湿就失效" % _name(run, str(p.wrap.uid)))
		else:
			bits.append("%s披上铜,导电" % _name(run, str(p.wrap.uid)))
	if p.has("passed"):
		var head_txt := "头不再被甲护住" if int(p.get("head_left", 0)) <= 0 else "头上还有别的甲"
		bits.append("%s的%s交给%s,%s,接到的人眼孔还在、盔还在挡" % [_name(run, str(p.passed.from)), Db.get_data().equipment[str(p.passed.equip)].name, _name(run, str(p.passed.to)), head_txt])
	elif p.get("pass_fail", false):
		bits.append("(没有可换的盔或同伴)")
	if p.get("helm_keep", false) and p.has("helm"):
		bits.append("%s的%s眼孔仍在,盔还在挡" % [_name(run, str(p.helm.uid)), Db.get_data().equipment[str(p.helm.equip)].name])
	elif p.get("helm_fail", false):
		bits.append("没有可留的盔")
	if int(p.get("rods", 0)) > 0:
		bits.append("下场前方%d个避雷针" % int(p.rods))
	if str(p.get("keep", "")) != "":
		var egg_nm: String = str(Db.get_data().units[str(p.egg.tpl)].name)
		var from := ""
		if str(p.get("egg_from", "")) != "" and str(p.egg_from) != str(p.keep):
			from = "从%s接过," % _name(run, str(p.egg_from))
		bits.append("%s%s保管蛋·%s" % [from, _name(run, str(p.keep)), egg_nm])
	elif int(o.get("keep", 0)) > 0:
		bits.append("(没有能抱蛋的人)")
	if p.has("drop_egg"):
		bits.append("丢掉%s的蛋·%s" % [_name(run, p.drop_egg.uid), Db.get_data().units[str(p.drop_egg.tpl)].name])
	elif p.get("egg_none", false):
		bits.append("(没有蛋可丢)")
	if p.has("echo"):
		bits.append("%s试学%s一次,本层智力-1、精神-1" % [_name(run, p.echo.uid), Db.get_data().skills[p.echo.skill].name])
	elif int(o.get("echo", 0)) > 0:
		bits.append("(上一战没有可试的新招)")
	if p.off and int(o.get("gold", 0)) < 0 and run.gold + int(o.gold) < 0:
		bits.append("(金币不足)")
	return p.text + ":" + ("什么也不发生" if bits.is_empty() else ",".join(bits))

## 结果明细 -> 多行文字。res 来自 events.apply / rewards.camp。
static func result(run: Dictionary, res: Dictionary) -> String:
	var lines := []
	if res.has("gold") and res.gold[0] != res.gold[1]:
		lines.append("金币 %d → %d" % res.gold)
	for id in res.get("hp", {}):
		lines.append("%s HP %d → %d" % [_name(run, id), res.hp[id][0], res.hp[id][1]])
	for id in res.get("cap", {}):
		lines.append("%s HP上限 %d → %d" % [_name(run, id), res.cap[id][0], res.cap[id][1]])
	for id in res.get("xp", {}):
		lines.append("%s 经验+%d%s" % [_name(run, id), res.xp[id], ("  升到Lv%d!" % res.ups[id]) if res.get("ups", {}).has(id) else ""])
	for r in res.get("relics", []):
		lines.append("获得遗物" + relic(r))
	if not res.get("sold", {}).is_empty():
		lines.append("卖出%s的%s" % [_name(run, res.sold.uid), Db.get_data().equipment[res.sold.equip].name])
	if not res.get("pawn", {}).is_empty():
		lines.append("典当%s的%s，金币+%d" % [_name(run, res.pawn.uid), Db.get_data().equipment[res.pawn.equip].name, int(res.pawn.gold)])
	if not res.get("equip", {}).is_empty():
		lines.append("%s获得%s" % [_name(run, res.equip.uid), equip(res.equip.id)])
	if res.get("inner_nail", false) and res.has("dent"):
		var outer_nm: String = Db.get_data().equipment[str(res.inner_outer)].name if str(res.get("inner_outer", "")) != "" else "外层"
		lines.append("钉进%s的里层%s,外层%s还在挡" % [_name(run, res.dent.uid), Db.get_data().equipment[res.dent.equip].name, outer_nm])
	elif res.has("dent"):
		lines.append("%s的%s受损(还能挡,可被撬)" % [_name(run, res.dent.uid), Db.get_data().equipment[res.dent.equip].name])
	if not res.get("wet", []).is_empty():
		var wn := []
		for id in res.wet:
			wn.append(_name(run, id))
		lines.append("下场湿身:" + "、".join(wn))
	if res.get("dry", false):
		lines.append("下一场烤干前方的泥和水洼")
	if int(res.get("fire", 0)) > 0:
		lines.append("下一场前方留下%d格火焰地板" % int(res.fire))
	if int(res.get("ice", 0)) > 0:
		lines.append("下一场前方铺%d格冰" % int(res.ice))
	if int(res.get("mud", 0)) > 0:
		lines.append("下一场前方%d格泥" % int(res.mud))
	if int(res.get("puddle", 0)) > 0:
		lines.append("下一场前方%d格水洼" % int(res.puddle))
	if res.has("eye"):
		var eye_nm: String = Db.get_data().equipment[str(res.eye.equip)].name
		if str(res.eye.mode) == "wide":
			lines.append("%s的%s眼孔放大,你瞄别人的眼孔也更大" % [_name(run, str(res.eye.uid)), eye_nm])
		else:
			lines.append("%s的%s眼孔焊死,盔还在挡" % [_name(run, str(res.eye.uid)), eye_nm])
	if res.has("seam"):
		lines.append("%s的%s裂开甲缝,甲还在挡,处决热区变大" % [_name(run, str(res.seam.uid)), Db.get_data().equipment[str(res.seam.equip)].name])
	if res.has("wrap"):
		if str(res.wrap.kind) == "rubber":
			lines.append("%s披上橡胶,绝缘,踩湿就失效" % _name(run, str(res.wrap.uid)))
		else:
			lines.append("%s披上铜,导电" % _name(run, str(res.wrap.uid)))
	if res.has("passed"):
		var head_ln := "头不再被甲护住" if int(res.get("head_left", 0)) <= 0 else "头上还有别的甲"
		lines.append("%s的%s交给%s,%s" % [_name(run, str(res.passed.from)), Db.get_data().equipment[str(res.passed.equip)].name, _name(run, str(res.passed.to)), head_ln])
	if int(res.get("rods", 0)) > 0:
		lines.append("下一场前方立%d个避雷针" % int(res.rods))
	if res.has("keep"):
		var from_k := ""
		if str(res.keep.from) != "" and str(res.keep.from) != str(res.keep.uid):
			from_k = "从%s接过," % _name(run, str(res.keep.from))
		lines.append("%s%s保管蛋·%s" % [from_k, _name(run, res.keep.uid), Db.get_data().units[str(res.keep.tpl)].name])
	if res.has("drop_egg"):
		lines.append("丢掉%s的蛋·%s" % [_name(run, res.drop_egg.uid), Db.get_data().units[str(res.drop_egg.tpl)].name])
	if res.has("shed"):
		lines.append("卸下%s的%s" % [_name(run, res.shed.uid), Db.get_data().equipment[res.shed.equip].name])
	if not res.get("bare", []).is_empty():
		var bare_names := []
		for part in res.bare:
			bare_names.append(PART.get(part, str(part)))
		lines.append("裸露:" + "、".join(bare_names))
	if not res.get("hold", []).is_empty():
		var hn := []
		for part5 in res.hold:
			hn.append(PART.get(part5, str(part5)))
		var inn := ""
		if str(res.get("inner_id", "")) != "":
			inn = Db.get_data().equipment[str(res.inner_id)].name
		lines.append("里层%s还在挡:%s" % [inn, "、".join(hn)])
	if not res.get("expose", []).is_empty():
		var en := []
		for id in res.expose:
			en.append(_name(run, id))
		lines.append("下场开局破绽:" + "、".join(en))
	if int(res.get("linger", 0)) > 0:
		lines.append("下场破绽多留%d回合" % int(res.linger))
	if res.has("temp"):
		lines.append("%s下一战力量%+d、技巧%+d" % [_name(run, res.temp.uid), int(res.temp.power), int(res.temp.skill)])
	if res.has("disable"):
		lines.append("%s%s残疾" % [_name(run, res.disable.uid), PART.get(res.disable.part, str(res.disable.part))])
	for id in res.get("fixed", {}):
		lines.append("%s 修好:%s" % [_name(run, id), ",".join(res.fixed[id].map(func(e): return Db.get_data().equipment[e].name))])
	if res.get("clean", false):
		lines.append("俭修:破损按半价修到完好(凹痕敲平)。这次营地没有休息,不回血。")
	elif res.get("patched", false):
		lines.append("手工修理:修好的装备仍有凹痕(可被撬甲撬掉)。商店按件部分修理同样只去掉破损、留下凹痕。这次营地没有休息,不回血。")
	if res.get("rushed", false):
		lines.append("急修锉:免费修好,凹痕还在,可被撬。")
	var bn: Dictionary = res.get("boon", {})
	if int(bn.get("wind", 0)) > 0:
		lines.append("下场风推%d次" % int(bn.wind))
	if int(bn.get("light", 0)) > 0:
		lines.append("下场全队轻%d(更易被推)" % int(bn.light))
	if int(bn.get("walls", 0)) > 0:
		lines.append("下战开局土墙×%d" % int(bn.walls))
	if bn.get("wet", false):
		lines.append("下场全队湿")
	if bn.get("kindle", false):
		lines.append("下场易燃物旁自燃")
	if float(bn.get("exec", 0)) > 0.0:
		lines.append("下场破绽窗口+%.1f秒" % float(bn.exec))
	if float(bn.get("hot_extra", 0)) > 0.0:
		lines.append("下场处决热区变大")
	if float(bn.get("eye_aim", 0)) > 1.0:
		lines.append("下场你瞄眼孔更大")
	if bn.get("wet_foe", false):
		lines.append("下场敌人也湿")
	if str(res.get("scout", "")) != "":
		lines.append(str(res.scout))
	if float(res.get("shop", 0)) > 0.0:
		lines.append("本层商店×%.1f" % float(res.shop))
	if res.has("plate"):
		lines.append("%s的%s镀上火抗" % [_name(run, res.plate.uid), Db.get_data().equipment[res.plate.equip].name])
	if res.has("smashed"):
		lines.append("砸掉%s的%s" % [_name(run, res.smashed.uid), Db.get_data().equipment[res.smashed.equip].name])
	if res.has("nicked"):
		lines.append("%s的%s耐久降到1" % [_name(run, res.nicked.uid), Db.get_data().equipment[res.nicked.id].name])
	if str(res.get("slow", "")) != "":
		lines.append("%s失速" % _name(run, str(res.slow)))
	if res.has("mended"):
		lines.append("%s的%s敲回完好" % [_name(run, res.mended.uid), Db.get_data().equipment[res.mended.equip].name])
	if str(bn.get("late", "")) != "":
		lines.append("%s下场第一击威力-1" % _name(run, str(bn.late)))
	if res.has("gem"):
		lines.append("给%s的%s镶上%s" % [_name(run, res.gem.uid), Db.get_data().equipment[res.gem.equip].name, Db.get_data().run.gems[res.gem.id].name])
	if str(bn.get("hot", "")) != "":
		lines.append("%s下场近战留火,挨着草或木头自燃" % _name(run, str(bn.hot)))
	if int(res.get("skip", 0)) > 0:
		lines.append("跳过下一场普通战斗")
	if not res.get("poison", []).is_empty():
		lines.append("全队中毒,直到营地")
	if res.has("echo"):
		lines.append("%s试学%s一次,本层智力-1、精神-1" % [_name(run, res.echo.uid), Db.get_data().skills[res.echo.skill].name])
	if not res.get("broke", {}).is_empty():
		lines.append("碎掉%s的%s,甲脱落" % [_name(run, res.broke.uid), Db.get_data().equipment[res.broke.equip].name])
	if res.has("peeled"):
		lines.append("撬掉%s的%s,外层脱落" % [_name(run, res.peeled.uid), Db.get_data().equipment[res.peeled.equip].name])
	if str(res.get("drop_relic", "")) != "":
		lines.append("失去遗物" + relic(str(res.drop_relic)))
	if res.get("swapped", false):
		lines.append("营地换遗物:丢掉旧的,免费抽了新的。这次营地没有休息,不回血。")
	elif str(res.get("why", "")) != "" and res.has("swapped"):
		lines.append(str(res.why))
	if not res.get("wear", {}).is_empty():
		lines.append("%s的%s耐久%d" % [_name(run, res.wear.uid), Db.get_data().equipment[res.wear.id].name, int(res.wear.n)])
	return "\n".join(lines) if not lines.is_empty() else "什么也没发生。"
