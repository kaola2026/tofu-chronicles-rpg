## 遗物钩子:战斗中按阵营读取规则修正(s.team_mods[team][key])。由 run_battle 在建战场时写入。
extends RefCounted

static func get_mod(s: Dictionary, team: String, key: String, default = null):
	return s.get("team_mods", {}).get(team, {}).get(key, default)

## 任一阵营带有该钩子(全场规则,如余烬之心)。
static func any_mod(s: Dictionary, key: String) -> bool:
	for t in s.get("team_mods", {}):
		if s.team_mods[t].get(key, false):
			return true
	return false

## 当前行动者阵营("" = 非单位造成,如回合结束燃烧)。
static func actor_team(s: Dictionary) -> String:
	var a: String = s.get("actor", "")
	for v in s.units:
		if v.id == a:
			return v.team
	return ""

## 当前行动者阵营的钩子 + 行动者装备 hooks。
static func actor_mod(s: Dictionary, key: String, default = null):
	var t := actor_team(s)
	var v = default if t == "" else get_mod(s, t, key, default)
	var a: String = s.get("actor", "")
	for u in s.units:
		if u.id != a:
			continue
		var db = load("res://core/db.gd").get_data()
		for e in u.equip:
			if u.broken.has(e):
				continue
			var h: Dictionary = db.equipment[e].get("hooks", {})
			if not h.has(key):
				continue
			var hv = h[key]
			if v == null or v == default:
				v = hv.duplicate() if hv is Array else hv
			elif key == "collide_mult":
				v = float(v) * float(hv)
			elif hv is bool:
				v = v or hv
			elif hv is Array:
				v = ((v.duplicate() if v is Array else []) + hv)
			else:
				v = (0 if v == default else v) + hv
		var sh: Dictionary = load("res://core/sign.gd").passive_skill(db, str(u.get("tpl", ""))).get("hooks", {})
		if sh.has(key):
			var sv = sh[key]
			if v == null or v == default:
				v = sv.duplicate() if sv is Array else sv
			elif key == "collide_mult":
				v = float(v) * float(sv)
			elif sv is bool:
				v = v or sv
			elif sv is Array:
				v = ((v.duplicate() if v is Array else []) + sv)
			else:
				v = (0 if v == default else v) + sv
	return v if v != null else default

## 合并 hooks(数值相加/列表合并/布尔或,以 _mult 结尾的倍率相乘)。
static func merge_hooks(out: Dictionary, h: Dictionary) -> void:
	for k in h:
		var v = h[k]
		if not out.has(k):
			out[k] = v.duplicate() if v is Array or v is Dictionary else v
		elif str(k).ends_with("_mult"):
			out[k] = float(out[k]) * float(v)
		elif v is Array:
			out[k] += v
		elif v is Dictionary:
			for kk in v:
				out[k][kk] = int(out[k].get(kk, 0)) + int(v[kk])
		elif v is bool:
			out[k] = out[k] or v
		else:
			out[k] = out[k] + v

## key = "hooks"(持有方)或 "foe_hooks"(同一遗物同时给敌方的效果:双刃剑)。
static func merge(db: Dictionary, relics: Array, key: String = "hooks") -> Dictionary:
	var out := {}
	for r in relics:
		merge_hooks(out, db.relics[r].get(key, {}))
	return out
