## 格子与地块:坐标、标签、寻路。只操作 state 字典。
extends RefCounted

const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

static func inside(s: Dictionary, c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < s.w and c.y < s.h

static func tile(s: Dictionary, c: Vector2i) -> Dictionary:
	return s.tiles[c.y][c.x]

static func active(st: Dictionary, name: String, rnd: int) -> bool:
	return st.has(name) and int(st[name]) >= rnd

static func tile_tags(s: Dictionary, db: Dictionary, c: Vector2i) -> Array:
	var t := tile(s, c)
	var tags: Array = db.tiles[t.type].tags.duplicate()
	for k in t.st:
		if active(t.st, k, s.round):
			tags.append(k)
	return tags

static func solid(s: Dictionary, db: Dictionary, c: Vector2i) -> bool:
	return not inside(s, c) or "solid" in db.tiles[tile(s, c).type].tags

static func unit_at(s: Dictionary, c: Vector2i):
	for u in s.units:
		if u.hp > 0 and u.pos == c:
			return u
	return null

static func dist(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

## 火焰地板、积水/湿、泥。路线文字里的危险格,冰和雪不算。
static func is_danger(s: Dictionary, db: Dictionary, c: Vector2i) -> bool:
	if not inside(s, c):
		return false
	var tags := tile_tags(s, db, c)
	return "fire" in tags or "wet" in tags or "mud" in tags

## 进入格子的移动消耗(tiles.json move_cost,默认1)。wet_off:湿格再减这么多,最低 0。rubble_as_mud:碎石按泥地消耗。
## mud_free:泥地不再加那一档消耗(回到 1),湿格折扣仍可再减。danger_tax:危险格再加这么多。
static func cost(s: Dictionary, db: Dictionary, c: Vector2i, ignore: Array = [], wet_off: int = 0, rubble_as_mud: bool = false, mud_free: bool = false, danger_tax: int = 0) -> int:
	var t: String = tile(s, c).type
	var n := 1 if t in ignore else int(db.tiles[t].get("move_cost", 1))
	if mud_free and t == "mud":
		n = mini(n, 1)
	if wet_off > 0 and "wet" in tile_tags(s, db, c):
		n = maxi(n - wet_off, 0)
	if rubble_as_mud and "rubble" in tile_tags(s, db, c):
		n = maxi(n, int(db.tiles.mud.get("move_cost", 2)))
	if danger_tax > 0 and is_danger(s, db, c):
		n += danger_tax
	return n

## 可到达格 -> 路径(不含起点)。按移动消耗做最短路(泥地更贵)。湿格折扣见 wet_off。
static func reachable(s: Dictionary, db: Dictionary, from: Vector2i, steps: int, ignore: Array = [], wet_off: int = 0, rubble_as_mud: bool = false, mud_free: bool = false, danger_tax: int = 0) -> Dictionary:
	var best := {from: 0}
	var paths := {from: []}
	var q := [from]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		for d in DIRS:
			var n: Vector2i = c + d
			if solid(s, db, n) or unit_at(s, n) != null:
				continue
			var g: int = best[c] + cost(s, db, n, ignore, wet_off, rubble_as_mud, mud_free, danger_tax)
			if g > steps or (best.has(n) and best[n] <= g):
				continue
			best[n] = g
			paths[n] = paths[c] + [n]
			q.append(n)
	paths.erase(from)
	return paths

## 从起点出发的直线方向(非直线返回 ZERO)。
static func line_dir(a: Vector2i, b: Vector2i) -> Vector2i:
	if a == b or (a.x != b.x and a.y != b.y):
		return Vector2i.ZERO
	return Vector2i(signi(b.x - a.x), signi(b.y - a.y))

## 预览事件里单位真的走上去的格(手选路线之外的助跑/闪避步)。击退滑行不算踩。
static func step_cells(ev: Array) -> Array:
	var out: Array = []
	for e in ev:
		if str(e.get("t", "")) != "move":
			continue
		for c in e.get("path", []):
			if c is Vector2i and not c in out:
				out.append(c)
	return out

## 选中预告:这些格里已经有的火焰地板、泥地,以及积水/湿地。干地、雪、没选中的邻格不进。
## 剩余回合只读 turns 字段。规则把火记成到期回合 st.fire,没有 turns 时只写「火」,不另算倒计时。
## 湿 = 地块标签里的 wet(水洼、泥,或还没过期的湿状态)。不改消耗。
static func ground_marks(s: Dictionary, db: Dictionary, cells: Array) -> Dictionary:
	var burn: Array = []
	var mud: Array = []
	var wet: Array = []
	var seen := {}
	for c in cells:
		if not c is Vector2i or seen.has(c) or not inside(s, c):
			continue
		seen[c] = true
		var t: Dictionary = tile(s, c)
		if "fire" in tile_tags(s, db, c):
			burn.append({"c": c, "text": _fire_badge(t)})
		if "mud" in db.tiles[t.type].get("tags", []):
			mud.append(c)
		if "wet" in tile_tags(s, db, c):
			wet.append(c)
	return {"burn": burn, "mud": mud, "wet": wet}

static func _fire_badge(t: Dictionary) -> String:
	var n = _turns_field(t)
	if n == null:
		return "火"
	return "火%d" % int(n)

static func _turns_field(t: Dictionary):
	if t.has("turns"):
		return t.turns
	var st: Dictionary = t.get("st", {})
	if st.has("turns"):
		return st.turns
	var f = st.get("fire", null)
	if f is Dictionary and f.has("turns"):
		return f.turns
	return null

## 从 a 指向 b 的主方向(四向,按较大轴;同格返回 ZERO)。用于面朝/盾/风推。
static func toward(a: Vector2i, b: Vector2i) -> Vector2i:
	var d := b - a
	if d == Vector2i.ZERO:
		return d
	return Vector2i(signi(d.x), 0) if absi(d.x) >= absi(d.y) else Vector2i(0, signi(d.y))
