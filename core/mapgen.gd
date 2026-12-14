## 战斗地图生成:按主题 map.p(地块概率)随机铺地;我方出生区(下两行中部)与敌方出生区(上两行)保持空地。
extends RefCounted

const Rng = preload("res://core/rng.gd")

static func tiles(db: Dictionary, theme: Dictionary, r: RandomNumberGenerator, p = null) -> Array:
	var m: Dictionary = theme.map
	var probs: Dictionary = p if p is Dictionary else m.p
	var out := []
	for y in int(m.h):
		var row := []
		for x in int(m.w):
			var t := "floor"
			var roll := r.randf()
			for k in probs:
				roll -= float(probs[k])
				if roll < 0:
					t = k
					break
			if y <= 1 or y >= int(m.h) - 2:
				t = "floor" if db.tiles[t].tags.has("solid") else t
			row.append({"type": t, "st": {}})
		out.append(row)
	return out

## 出生格:我方从下往上、敌方从上往下,中间优先。
static func spawn_cells(w: int, h: int, enemy: bool, n: int) -> Array:
	var out := []
	var rows := [0, 1] if enemy else [h - 1, h - 2]
	var cols := []
	for i in w:
		@warning_ignore("integer_division")
		cols.append(w / 2 + (i / 2 if i % 2 == 0 else -(i / 2 + 1)))
	for y in rows:
		for x in cols:
			if x >= 0 and x < w and out.size() < n:
				out.append(Vector2i(x, y))
	return out
