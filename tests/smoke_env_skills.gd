extends SceneTree
const Growth = preload("res://rpg/growth.gd")
const Store = preload("res://rpg/store.gd")
const Session = preload("res://rpg/session.gd")
const Rules = preload("res://core/rules.gd")
const Skills = preload("res://rpg/skills.gd")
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
	if not app.panel.buttons.has(key):
		return
	app.panel.buttons[key].pressed.emit()
	await frames()

func press_skill(id: String) -> void:
	app.main._on_skill(id)
	await frames()
	check(app.main.skill != "", "已选中技能 " + id)

func _init() -> void:
	call_deferred("run")

func run() -> void:
	# 复现桌面阻断：只改了 marks/slots，未把动作写进 continuum。
	var p := Growth.fresh()
	for id in ["earthwall", "wind_clear", "light_ray", "dark_veil"]:
		check(Growth.command(p, "study:" + id) == "" and Growth.command(p, "slot:" + id) == "", "预置学习并装配 " + id)
	check("earthwall" in p.slots and "earthwall" in Skills.actions(p), "配装列表已有土墙")
	check(not "earthwall" in Rules.unit(Session.decode(p.continuum), "hero").skills, "该测试档的 continuum 尚未同步 hero.skills")
	check(Store.save_profile(p) == OK, "写入隔离测试档")
	root.size = Vector2i(360, 640)
	app = load("res://rpg/game.tscn").instantiate()
	root.add_child(app)
	await frames()
	await choice("continue")
	check(app.screen == "world" and app.main != null, "继续进入世界")
	if app.main == null:
		print("RPG ENV SKILLS UI FAIL")
		quit(1)
		return
	await frames(6)
	check(not app.main.hud.skill_box.visible and not app.main.hud.end_btn.visible, "环境技能不再占用底部技能栏")
	for id in ["earthwall", "wind_clear", "light_ray", "dark_veil"]:
		check(id in app.main.hero().skills, "同步后英雄拥有 " + id)
	await press_skill("light_ray")
	app.main._tap(Vector2i(4, 3))
	app.main._tap(Vector2i(4, 3))
	await idle()
	check(app.main.s.continuity.phase == "explore" and "light_ray" in app.main.hero().skills, "正式入口能选出并施放光射")
	await app.main._on_end()
	await idle()
	await press_skill("earthwall")
	app.main._tap(Vector2i(3, 3))
	app.main._tap(Vector2i(3, 3))
	await idle()
	check(app.main.s.tiles[3][3].type == "wall" and app.main.s.continuity.phase == "explore", "正式入口能放出土墙且仍在探索")
	print("RPG ENV SKILLS UI " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
