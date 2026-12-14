## 数据加载:data/*.json -> 字典。整数值的 float 归一为 int。
extends RefCounted

const FILES := ["config", "difficulty", "parts", "races", "equipment", "skills", "reactions", "tiles", "units", "levels", "themes", "relics", "run", "unlocks", "events", "learnsets", "aim", "pace", "skill_trees"]
static var data: Dictionary = {}

static func get_data() -> Dictionary:
	if data.is_empty():
		for f in FILES:
			var txt := FileAccess.get_file_as_string("res://data/%s.json" % f)
			var parsed = JSON.parse_string(txt)
			assert(parsed != null, "bad json: " + f)
			data[f] = _norm(parsed)
		for k in data.skills:
			if not k.begins_with("_"):
				data.skills[k].id = k
	return data

static func _norm(v):
	if v is float and v == floorf(v):
		return int(v)
	if v is Array:
		return v.map(func(x): return _norm(x))
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = _norm(v[k])
		return d
	return v
