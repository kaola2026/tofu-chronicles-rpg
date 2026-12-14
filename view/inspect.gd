## 查看:点敌人 -> 移动范围(绿)/技能威胁区(红)/【解析】;点空地 -> 地块信息。只读 core,写 board 叠加层与 hud。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const Ranges = preload("res://core/ranges.gd")
const Intel = preload("res://core/intel.gd")
const Board = preload("res://core/board.gd")
const Fmt = preload("res://view/fmt.gd")

## 设置叠加层与敌人技能按钮;返回信息栏文字("" = 无查看对象)。m = main 控制器。
static func apply(m: Node) -> String:
	var s: Dictionary = m.s
	var db: Dictionary = m.db
	var iu = Rules.unit(s, m.inspect_id) if m.inspect_id != "" else null
	if iu != null and iu.hp <= 0:
		iu = null
		m.inspect_id = ""
	var esk := []
	var txt := ""
	if iu != null and not m.busy:
		m.board.move_cells = []
		m.board.green_cells = Ranges.move_range(s, iu)
		for id in iu.skills:
			if db.skills[id].kind != "passive":
				esk.append({"id": id, "name": db.skills[id].name})
		if m.inspect_skill != "":
			var th := Ranges.threat(s, iu, m.inspect_skill)
			m.board.threat_all = th.all
			m.board.threat_now = th.now
		txt = "%s HP%d/%d  点「装备」看人体轮廓" % [iu.name, iu.hp, iu.max_hp]
		txt += "  " + ("绿移动 红威胁 深红原地" if m.inspect_skill != "" else "绿=移动 点下方技能看范围")
	elif m.inspect_tile != null:
		if not Board.inside(s, m.inspect_tile):
			m.inspect_tile = null
		else:
			txt = tile_text(s, db, m.inspect_tile)
	m.hud.set_enemy_skills(esk, m.inspect_skill)
	return txt

## 被动【解析】:敌人情报;无被动/非敌人返回 ""。
static func intel(s: Dictionary, db: Dictionary, viewer: Dictionary, t, short := false) -> String:
	if t == null or t.team == "player":
		return ""
	var info := Intel.inspect(s, db, viewer, t)
	return "" if info.is_empty() else Fmt.intel(db, t, info, short)

## 地块信息:名称、标签、移动消耗、可能的反应提示(来自 reactions.json 的 text)。
static func tile_text(s: Dictionary, db: Dictionary, c: Vector2i) -> String:
	if not Board.inside(s, c):
		return ""
	var t: Dictionary = Board.tile(s, c)
	var tags := []
	for x in Board.tile_tags(s, db, c):
		if not x in tags:
			tags.append(x)
	var hints := []
	for r in db.reactions.rules:
		if r.get("target", "") == "tile" and r.effects.has("into") and r.all.all(func(x): return x in tags):
			hints.append("%s→%s" % [db.reactions.elements[r.event].name, db.tiles[r.effects.into].name])
	return "【地块】%s  移动消耗%d\n标签:%s\n%s" % [db.tiles[t.type].name, Board.cost(s, db, c),
		" ".join(tags.map(func(x): return Fmt.TILE_TAGS.get(x, x))) if not tags.is_empty() else "无",
		("反应:" + " ".join(hints)) if not hints.is_empty() else ""]
