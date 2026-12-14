## 元素反应:事件名 + 标签 -> 合并后的效果(纯函数,规则全在 reactions.json)。
extends RefCounted

static func resolve(db: Dictionary, event: String, target: String, tags: Array) -> Dictionary:
	var out := {"mult": 1.0, "add": [], "remove": [], "expose": false, "texts": [], "into": "", "temp": 0, "temp_reset": false, "mass": 0, "pierce": false, "heal": false}
	for r in db.reactions.rules:
		if r.event != event or r.get("target", "unit") != target:
			continue
		if not r.get("all", []).all(func(t): return t in tags):
			continue
		if r.get("none", []).any(func(t): return t in tags):
			continue
		var e: Dictionary = r.effects
		out.mult *= float(e.get("mult", 1))
		out.add += e.get("add", [])
		out.remove += e.get("remove", [])
		out.expose = out.expose or e.get("expose", false)
		out.temp += int(e.get("temp", 0))
		out.pierce = out.pierce or e.get("pierce", false)
		out.heal = out.heal or e.get("heal", false)
		out.mass += int(e.get("mass", 0))
		out.temp_reset = out.temp_reset or e.get("temp_reset", false)
		if e.has("into"):
			out.into = e.into
		if e.has("text"):
			out.texts.append(e.text)
	return out
