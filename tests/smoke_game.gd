## 一局模式冒烟:开局 -> 节点图 -> 进战斗 -> 选第二个单位移动/撤回 -> 结束回合 -> 各界面渲染不报错。
extends SceneTree

func _init() -> void:
	preload("res://core/unlock.gd").path = "user://smoke_progress.json"
	var g = load("res://view/game.tscn").instantiate()
	root.add_child(g)
	for i in 3:
		await process_frame
	g._on_choice("c:hero")
	g._on_choice("d:normal")
	g.new_run(5)
	await process_frame
	g._on_node(preload("res://core/run.gd").available(g.run)[0])
	await process_frame
	var m = g.main
	assert(m.s.get("pace") == "early", "开局是简化战场")
	assert(m.s.units.filter(func(u): return u.team == "enemy").size() == 1, "开局少敌人")
	assert(m.s.units.filter(func(u): return u.team == "player").size() == 1, "开局只上主角")
	assert(m.hud.skill_box.get_child_count() == 2, "开局一攻一防两个按钮")
	assert(not m.hud.bag_btn.visible and not m.hud.detail_btn.visible, "开局隐藏物品/详细")
	assert(not g.map_bag.visible, "开局地图不显示物品")
	var ally = m.hero()
	m._tap(ally.pos)
	assert(m.sel_id == ally.id)
	var step: Vector2i = _adjacent(m, ally)
	var p0: Vector2i = ally.pos
	m._tap(step)
	assert(ally.pos == p0 and m.route.size() == 1, "点一下只是规划路线,不自动走")
	m._tap(step)
	while m.busy: await process_frame
	assert(ally.pos == step, "再点终点才移动")
	var left0: int = m.Rules.move_left(m.s, ally)
	assert(left0 > 0, "走1格后还有剩余移动")
	var preview_sk := "strike"
	var planned: Array = m.route.duplicate()
	m._on_skill(preview_sk)
	assert(m.skill == preview_sk and m.Rules.move_left(m.s, ally) == left0 and ally.pos == step, "预览技能范围不吞剩余移动")
	assert(m.route == planned, "预览不抹未确认路线")
	m._on_skill(preview_sk)
	assert(m.skill == "" and not m._next_steps(ally).is_empty(), "关掉预览后仍可继续移动")
	m.undo()
	assert(ally.pos == p0, "撤回")
	preload("res://core/pace.gd").open_all(g.run)
	m._apply_pace_chrome()
	await process_frame
	await _map_overlay_battle(g, m)
	m._on_end()
	while m.busy: await process_frame
	var Sc = preload("res://view/screens.gd")
	var r: Dictionary = g.run
	r.pending = {"stock": preload("res://core/rewards.gd").shop_stock(r, "s"), "id": "altar", "drops": preload("res://core/rewards.gd").drop_options(r),
		"recruits": ["ally_mage"], "gold": 5, "relic": "", "plan": preload("res://core/events.gd").plan(r, "junk")}
	for a in [Sc.shop(r), Sc.event(r), Sc.drop(r), Sc.recruit(r), Sc.chest(r), Sc.camp(r), Sc.cleared(r), Sc.lost(r), Sc.recipient(r, "x"), Sc.start("hero", "normal"),
			Sc.outcome(r, "x", {"gold": [1, 2], "hp": {"hero": [3, 4]}, "relics": ["leaf"]}), Sc.shop(r, "已购买")]:
		g._screen(a)
		await process_frame
	var info := "round=%d sel=%s" % [m.s.round, m.sel_id]
	await _map_overlay_panel(g)
	g._on_choice("mend_sandbox")
	await process_frame
	assert(g.run.phase == "shop", "修理沙盒进商店")
	var mend_u: Dictionary = g.run.party[0]
	assert(mend_u.broken.has("leather") and mend_u.broken.has("helm"), "修理沙盒带着破损甲")
	var mend_shop: Array = Sc.shop(g.run)
	var mend_blob := str(mend_shop)
	assert("部分修理" in mend_blob and "皮甲" in mend_blob and "凹痕还在" in mend_blob, "商店有按件修价签")
	assert("贪金袋" in mend_blob and "店价×1.5" in mend_blob and "12金" in mend_blob, "修理沙盒修价吃贪金袋")
	print("SMOKE MEND SHOP OK")
	print("SMOKE GAME OK " + info)
	quit()

## headless 窗口很小且有拉伸,事件用视口本地坐标注入(push_input(..., true))。
func _click(p: Vector2) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = p
	mv.global_position = p
	root.push_input(mv, true)
	await process_frame
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p
		e.global_position = p
		root.push_input(e, true)
		await process_frame

func _cell_pos(m, c: Vector2i) -> Vector2:
	return m.board.to_global(Vector2(c) * m.board.CELL + Vector2(m.board.CELL, m.board.CELL) / 2.0)

## 战斗中打开只读地图:状态不变、点击不漏到棋盘、关闭后可继续操作。
func _map_overlay_battle(g, m) -> void:
	var u = m.hero()
	var cells: Array = [_adjacent(m, u)]
	assert(m.hud.map_btn.visible, "一局模式战斗显示地图按钮")
	var before := var_to_str(m.s)
	var run_before := var_to_str(g.run)
	m.hud.map_btn.pressed.emit()
	await process_frame
	assert(g.overlay.visible and m.input_blocked, "地图浮层打开")
	assert(g.overlay.view.readonly and g.overlay.view.avail == g.run.map.nodes[int(g.run.at)].next, "浮层高亮下一步节点")
	assert(g.overlay.header.text.contains("金币") and g.overlay.header.text.contains("遗物"), "浮层显示队伍摘要")
	await _click(_cell_pos(m, cells[0]))   # 点浮层下的棋盘格
	await _click(m.hud.end_btn.global_position + Vector2(20, 20))   # 点浮层下的结束回合按钮
	while m.busy: await process_frame
	assert(var_to_str(m.s) == before and var_to_str(g.run) == run_before and m.route.is_empty(), "浮层打开时战场与局状态不变、输入不泄漏")
	await _click(g.overlay.close_btn.global_position + Vector2(10, 10))
	assert(not g.overlay.visible and not m.input_blocked, "关闭浮层")
	await _click(_cell_pos(m, cells[0]))
	await _click(_cell_pos(m, cells[0]))   # 规划后再点终点确认
	while m.busy: await process_frame
	assert(u.pos == cells[0], "关闭后棋盘输入恢复")
	m.undo()
	print("SMOKE MAP OVERLAY battle OK")

## 商店界面打开地图:浮层挡住下面的购买按钮。
func _map_overlay_panel(g) -> void:
	var Rw = preload("res://core/rewards.gd")
	var r: Dictionary = g.run
	r.phase = "shop"
	r.gold = 999
	r.pending = {"stock": Rw.shop_stock(r, "smoke")}
	g.main.queue_free()
	g.main = null
	g.show_phase()
	await process_frame
	assert(g.panel.map_btn.visible, "商店界面显示地图按钮")
	var gold: int = r.gold
	await _click(g.panel.map_btn.global_position + Vector2(10, 10))
	assert(g.overlay.visible, "商店里打开地图")
	var b: Button = g.panel.box.get_child(0)
	await _click(b.global_position + Vector2(30, 20))
	assert(r.gold == gold and r.phase == "shop" and g.overlay.visible, "浮层下的商店按钮点不到")
	g.overlay.close()
	await process_frame
	assert(g.panel.visible and r.phase == "shop", "关闭后回到商店")
	g._on_choice("bag")
	await process_frame
	assert(g.bag.visible and g.bag.body.text.contains("皮甲") and g.bag.body.text.contains("重"), "物品清单显示装备与重量")
	await _click(g.panel.box.get_child(0).global_position + Vector2(30, 20))
	assert(r.gold == gold, "物品浮层挡住商店按钮")
	g.bag.close()
	var pend := {"event": {"id": "junk", "plan": preload("res://core/events.gd").plan(r, "junk")}, "camp": {},
		"chest": {"gold": 5, "relic": ""}, "drop": {"drops": Rw.drop_options(r)}, "recruit": {"recruits": ["ally_mage"]}}
	for ph in pend:
		r.phase = ph
		r.pending = pend[ph]
		g.show_phase()
		await process_frame
		assert(g.panel.visible and g.panel.map_btn.visible, "%s 界面有地图按钮" % ph)
		g.open_map()
		await process_frame
		assert(g.overlay.visible and r.phase == ph, "%s 界面打开地图" % ph)
		g.overlay.close()
	r.phase = "victory"
	g._screen(preload("res://view/screens.gd").cleared(r))
	assert(not g.panel.map_btn.visible, "通关界面不显示地图按钮")
	print("SMOKE MAP OVERLAY shop OK")

func _adjacent(m, u) -> Vector2i:
	for d in m.Board.DIRS:
		var n: Vector2i = u.pos + d
		if m.Rules.move_cells(m.s, u).has(n):
			return n
	return u.pos
