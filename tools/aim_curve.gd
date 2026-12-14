## 瞄准曲线:模拟玩家在各技巧/操控点数下打心口/裸头/躯干的落点分布。
## godot --headless --path . -s tools/aim_curve.gd -- [次数]
extends SceneTree

const Db = preload("res://core/db.gd")
const Aim = preload("res://core/aim.gd")

func _init() -> void:
	var db := Db.get_data()
	var args := OS.get_cmdline_user_args()
	var n: int = int(args[0]) if args.size() > 0 else 400
	for a in args.slice(1):
		var kv: PackedStringArray = a.split("=")
		if db.aim.sway.has(kv[0]):
			db.aim.sway[kv[0]] = float(kv[1])
		elif db.aim.sim.has(kv[0]):
			db.aim.sim[kv[0]] = float(kv[1])
	var fl := {"live": ["head", "torso", "arm", "leg"], "has": {"head": true, "torso": true, "arm": true, "leg": true},
		"vital_torso": true, "vital_head": true}
	for want in ["core", "head", "torso"]:
		for k in range(0, 7):
			var pr := Aim.params(db, k)
			var cnt := {}
			for i in n:
				var z := Aim.sim_zone(db, pr, fl, want, i * 7919 + k)
				cnt[z] = int(cnt.get(z, 0)) + 1
			var bits := []
			for z in ["core", "head", "outer", "arm", "leg", "miss"]:
				bits.append("%s=%d%%" % [z, roundi(100.0 * cnt.get(z, 0) / n)])
			print("AIMCURVE want=%s pts=%d time=%.2f speed=%.2f hot=%.2f %s" % [want, k, pr.time, pr.speed, pr.hot, " ".join(bits)])
	quit()
