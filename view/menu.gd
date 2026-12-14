## 重开菜单:选角色/关卡(数据来自 levels.json 的 chars 与关卡列表)。
extends RefCounted

## 重开菜单:角色/关卡选择(数据来自 levels.json chars 与关卡列表)。
static func open(m: Node) -> void:
	var db: Dictionary = m.db
	var opts := []
	var cur_c: String = m.character if m.character != "" else db.levels.player
	var cur_l: String = m.level if m.level != "" else db.levels.default
	for ch in db.levels.chars:
		opts.append({"key": "c:" + ch, "text": "角色:" + db.units[ch].name, "on": ch == cur_c})
	for k in db.levels:
		if db.levels[k] is Dictionary and db.levels[k].has("map"):
			opts.append({"key": "l:" + k, "text": "关卡:" + db.levels[k].name, "on": k == cur_l})
	opts.append({"key": "go", "text": "开始"})
	opts.append({"key": "_cancel", "text": "取消"})
	m.hud.show_menu(opts)

static func pressed(m: Node, key: String) -> void:
	if key == "go":
		m.hud.show_parts([])
		m.restart()
		return
	if key == "_cancel":
		m.hud.show_parts([])
		return
	if key.begins_with("c:"):
		m.character = key.substr(2)
	else:
		m.level = key.substr(2)
	open(m)

