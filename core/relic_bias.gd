## 遗物组队偏置:队伍 tags(单位 tags + 技能元素)与已有遗物 tags 提高同 tags 遗物权重。玩家不可见。
## 已有遗物计入偏好,商店跨店也能凑同系(拼图感),不只靠货架内软偏置。
extends RefCounted

const Db = preload("res://core/db.gd")

## 队伍偏好 tags → 次数。
static func party_tags(run: Dictionary) -> Dictionary:
	var db := Db.get_data()
	var c := {}
	for u in run.party:
		for t in u.get("tags", []):
			c[t] = int(c.get(t, 0)) + 1
		for t in db.units.get(u.tpl, {}).get("tags", []):
			c[t] = int(c.get(t, 0)) + 1
		for sk in u.skills:
			var el: String = db.skills.get(sk, {}).get("element", "")
			if el != "":
				c[el] = int(c.get(el, 0)) + 1
			if db.skills.get(sk, {}).get("wind", false):
				c["wind"] = int(c.get("wind", 0)) + 1
			if db.skills.get(sk, {}).get("into", "") == "wall":
				c["earth"] = int(c.get("earth", 0)) + 1
			if sk in ["heal", "cleanse", "mend"]:
				c["heal"] = int(c.get("heal", 0)) + 1
			if db.skills.get(sk, {}).has("bind") or sk in ["head_bash", "arm_lock", "leg_sweep"]:
				c["bind"] = int(c.get("bind", 0)) + 1
	return c

## 已持有遗物的 tags → 次数(每件遗物每个 tag +1)。
static func owned_relic_tags(run: Dictionary) -> Dictionary:
	var db := Db.get_data()
	var c := {}
	for id in run.get("relics", []):
		for t in db.relics.get(id, {}).get("tags", []):
			c[t] = int(c.get(t, 0)) + 1
	return c

## 权重表 {relic_id: weight},未拥有的。偏好=队伍 tags + 已有遗物 tags。
static func weights(run: Dictionary) -> Dictionary:
	var db := Db.get_data()
	var pref := party_tags(run)
	var owned := owned_relic_tags(run)
	# 已有遗物 tags 三倍计入偏好，朴素池同系更容易跨店凑齐。
	for t in owned.keys():
		pref[t] = int(pref.get(t, 0)) + int(owned[t]) * 3
	var w := {}
	for id in db.relics.keys():
		if id.begins_with("_") or id in run.relics or db.relics[id].get("event_only", false):
			continue
		var r: Dictionary = db.relics[id]
		var wt := 10
		for t in r.get("tags", []):
			wt += 8 * int(pref.get(t, 0))
		w[id] = wt
	return w

## 已有同系 tags 时把权重池收窄到同 tags；无匹配则原池。
static func prefer_match(w: Dictionary, owned_tags: Dictionary) -> Dictionary:
	if owned_tags.is_empty() or w.is_empty():
		return w
	var db := Db.get_data()
	var match_w := {}
	for id in w.keys():
		var ot: Array = db.relics.get(id, {}).get("tags", [])
		if ot.any(func(t): return int(owned_tags.get(t, 0)) > 0):
			match_w[id] = w[id]
	return match_w if not match_w.is_empty() else w
