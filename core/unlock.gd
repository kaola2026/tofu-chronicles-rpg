## 开局角色解锁(data/unlocks.json)。进度存 user://progress.json:{"unlocked": [...]};测试可传入 path。
extends RefCounted

const Db = preload("res://core/db.gd")

static var path := "user://progress.json"

static func load_progress() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"unlocked": []}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {"unlocked": []}

static func save_progress(p: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(p))

## 开局可选角色:[{tpl, locked}]。只列 unlocks.start,顺序与数据一致,两项都可直接点。
static func start_options() -> Array:
	var db := Db.get_data()
	var out := []
	for k in db.unlocks.start:
		if db.units.has(k):
			out.append({"tpl": str(k), "locked": false})
	return out

## 通关某主题 -> 新解锁的角色列表(写入进度)。
static func on_clear(run: Dictionary) -> Array:
	var db := Db.get_data()
	var p := load_progress()
	var got := []
	for t in db.unlocks.on_clear.get("any", []) + db.unlocks.on_clear.get(run.theme, []):
		if not t in p.unlocked and not t in db.unlocks.start and not t in got:
			got.append(t)
	p.unlocked += got
	save_progress(p)
	return got
