## 非战斗顶栏:营地/地图/加点都有角色·装备·遗物入口。
extends RefCounted

const Run = preload("res://core/run.gd")
const Rw = preload("res://core/rewards.gd")
const Sc = preload("res://view/screens.gd")
const Game = preload("res://view/game.gd")

func measure(t: SceneTree) -> void:
	var g = Game.new()
	t.get_root().add_child(g)
	await t.process_frame
	await t.process_frame
	g._on_choice("c:hero")
	g._on_choice("d:normal")
	g.new_run(11)
	await t.process_frame
	await t.process_frame
	t.check(g.map_char != null and g.map_char.visible, "地图屏有角色按钮")
	t.check(g.map_equip.visible and g.map_relic.visible, "地图屏有装备/遗物按钮")
	t.check(g.map_char.text == "角色" and g.map_equip.text == "装备" and g.map_relic.text == "遗物", "地图按钮文案")
	# 左上只留简讯,不再刷遗物名单/队员长行(细节走角色·装备·遗物)
	var brief := str(g.map_info.text)
	t.check(brief.contains("第") and brief.contains("金币"), "地图左上仍有层数金币")
	t.check(not brief.contains("遗物("), "地图左上不再列遗物名单")
	t.check(not brief.contains("分配:"), "地图左上不再刷队员分配行")
	# 营地
	var camp_id := -1
	for n in g.run.map.nodes:
		if n.type == "camp":
			camp_id = n.id
			break
	t.check(camp_id >= 0, "地图有营地节点")
	if camp_id >= 0:
		g.run.at = -1
		g.run.visited = []
		g.run.phase = "map"
		Rw.enter(g.run, camp_id)
		g.show_phase()
		await t.process_frame
		await t.process_frame
		t.check(g.panel.visible, "营地 panel 可见")
		t.check(g.panel.char_btn.visible and g.panel.equip_btn.visible and g.panel.relic_btn.visible and g.panel.map_btn.visible, "营地顶栏 角色/装备/遗物/地图")
		t.check(not g.map_char.visible, "营地时地图顶栏隐藏")
		g.open_equip_view()
		await t.process_frame
		t.check(g.bag.visible and str(g.bag.mode) == "equip", "营地可开装备")
		g.bag.close()
		await t.process_frame
		g.open_char()
		await t.process_frame
		t.check(g.bag.visible and str(g.bag.mode) == "char", "营地可开角色")
		g.bag.close()
		await t.process_frame
		g.open_relics()
		await t.process_frame
		t.check(g.bag.visible and str(g.bag.mode) == "relic", "营地可开遗物")
		g.bag.close()
		await t.process_frame
	# 加点/学技能屏(直接 _screen,不依赖 pending 完备)
	g._screen(Sc.aim_tip())
	await t.process_frame
	t.check(g.panel.char_btn.visible and g.panel.equip_btn.visible and g.panel.relic_btn.visible and g.panel.map_btn.visible, "其他非战斗屏也有三角色+地图")
	# 开局屏不应显示(无 run phase)
	g.run = {}
	g.show_start()
	await t.process_frame
	t.check(not g.panel.char_btn.visible and not g.panel.map_btn.visible, "开局屏不显示查看顶栏")
	g.queue_free()
