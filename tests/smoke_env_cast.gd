extends SceneTree
const Growth = preload("res://rpg/growth.gd")
const Store = preload("res://rpg/store.gd")
const Session = preload("res://rpg/session.gd")
const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
var app: Node
var failures := 0

func check(ok: bool, text: String) -> void:
	if not ok:
		printerr("FAIL " + text)
		failures += 1

func frames(n := 4) -> void:
	for i in n:
		await process_frame

func idle() -> void:
	await frames()
	for i in 400:
		if app == null or app.main == null or not app.main.busy:
			await frames()
			return
		await process_frame
	check(false, "动画不能锁死")

func choice(key: String) -> void:
	check(app.panel.buttons.has(key), "正式界面入口 " + key)
	if app.panel.buttons.has(key):
		app.panel.buttons[key].pressed.emit()
		await frames()

func press_skill(id: String) -> void:
	app.main._on_skill(id)
	await frames()

func info_head() -> String:
	return str(app.main.hud.info.text)

func _init() -> void:
	call_deferred("run")

func run() -> void:
	var p := Growth.fresh()
	for id in ["earthwall", "wind_clear", "light_ray", "dark_veil"]:
		check(Growth.command(p, "study:" + id) == "" and Growth.command(p, "slot:" + id) == "", "学习并装配 " + id)
	var world: Dictionary = Session.decode(p.continuum)
	Session.sync_build(world, p)
	# 走到与当前验收档相同的(5,3)，经正式移动结算，不改数值。
	check(Session.apply(world, p, {"type": "move", "id": "hero", "path": [Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3)]}).ok, "先走到(5,3)")
	p.continuum = Session.encode(world)
	check(Store.save_profile(p) == OK, "写入隔离测试档")
	root.size = Vector2i(480, 800)
	app = load("res://rpg/game.tscn").instantiate()
	root.add_child(app)
	await frames()
	await choice("continue")
	check(app.screen == "world" and app.main != null, "继续进入世界")
	if app.main == null:
		print("RPG ENV CAST UI FAIL")
		quit(1)
		return
	await frames(6)
	var hero: Dictionary = Rules.unit(app.main.s, "hero")
	check(hero.pos == Vector2i(5, 3) and app.main.s.continuity.phase == "explore", "开局在(5,3)探索")
	check(not hero.acted and int(hero.focus) >= 1 and int(hero.spent_move) == 0, "开局可行动、有专注")

	await press_skill("earthwall")
	check(app.main.skill == "earthwall", "选中土墙进入瞄准")
	check(info_head().find("点红框") < info_head().find("轻点屏幕") or info_head().find("点红框") < info_head().find("虚拟摇杆"), "选中技能后确认说明在通用帮助之前")
	app.main._tap(Vector2i(9, 3))
	await frames()
	check(app.main.skill == "earthwall" and app.main.picked == null, "超射程点击仍保持选中土墙")
	check(info_head().begins_with("超出射程"), "土墙超射程有明确原因")

	app.main._tap(Vector2i(4, 5))
	await frames()
	check(app.main.skill == "earthwall" and app.main.picked == Vector2i(4, 5), "从(5,3)点(4,5)进入土墙预览")
	check(info_head().find("再点确认") >= 0 or info_head().find("预览") >= 0, "合法目标保留预览确认")
	app.main._tap(Vector2i(4, 5))
	await idle()
	check(app.main.s.tiles[5][4].type == "wall" and app.main.s.continuity.phase == "explore", "二次确认后(4,5)立墙且仍探索")

	await press_skill("light_ray")
	check(app.main.skill == "light_ray", "选中光射进入瞄准")
	app.main._tap(Vector2i(6, 5))
	await frames()
	check(app.main.skill == "light_ray" and info_head().find("须沿") >= 0, "光射非直线目标保留选择并说明原因")
	app.main._tap(Vector2i(6, 3))
	await frames()
	check(app.main.picked == Vector2i(6, 3), "光射点高亮空地进入预览")
	check(info_head().find("再点确认") >= 0, "光射预览提示再点确认")
	app.main._tap(Vector2i(6, 3))
	await idle()
	check(app.main.s.continuity.phase == "explore" and app.main.skill == "", "光射空地二次确认后仍探索")

	await press_skill("dark_veil")
	check(app.main.skill == "dark_veil", "选中暗蔽进入瞄准")
	check(Vector2i(9, 3) in app.main.skill_targets(Rules.unit(app.main.s, "hero"), "dark_veil"), "暗蔽高亮东侧敌人")
	app.main._tap(Vector2i(6, 3))
	await frames()
	check(app.main.skill == "dark_veil" and info_head().begins_with("须指定单位"), "暗蔽点空地给出原因并保持选择")
	app.main._tap(Vector2i(9, 3))
	await frames()
	check(app.main.picked == Vector2i(9, 3), "暗蔽点敌人进入预览")
	app.main._tap(Vector2i(9, 3))
	await idle()
	check(app.main.s.continuity.phase == "combat" and "world_foe_0" in app.main.s.continuity.engaged, "暗蔽二次确认后与该敌开战")

	print("RPG ENV CAST UI " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
