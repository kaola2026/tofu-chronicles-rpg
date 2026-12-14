## 升级/加点候选技能可点「详情」:Desc.skill + relics_for_skill,对齐角色栏。
extends RefCounted

const Run = preload("res://core/run.gd")
const Sc = preload("res://view/screens.gd")
const Desc = preload("res://view/desc.gd")
const Game = preload("res://view/game.gd")
const Db = preload("res://core/db.gd")

func measure(t: SceneTree) -> void:
	var db := Db.get_data()
	# 候选卡带 detail=peek:skill
	var run := Run.new_run("hero", "normal", 3)
	run.relics = ["chain", "leaf", "fang"]
	run.relics = run.relics.filter(func(id): return db.relics.has(id))
	run.phase = "learn"
	run.pending = {"learn": [{"id": run.party[0].id, "choices": ["bolt", "heal", "strike"], "locked": []}], "after_learn": "map", "after_payload": {}}
	var screen: Array = Sc.learn(run)
	var opts: Array = screen[2]
	var peek_keys: Array = []
	for o in opts:
		if str(o.get("kind", "")) != "card":
			continue
		var d := str(o.get("detail", ""))
		t.check(d.begins_with("peek:"), "学技能卡有详情键 %s" % o.get("title", ""))
		if d.begins_with("peek:"):
			peek_keys.append(d.substr(5))
	t.check("bolt" in peek_keys and "heal" in peek_keys, "候选含 bolt/heal 详情")
	# 加点树节点也带 detail
	var tree_run := Run.new_run("hero", "normal", 3)
	if db.skill_trees.has("hero"):
		tree_run.phase = "learn"
		tree_run.pending = {"learn": [{"id": tree_run.party[0].id, "mode": "tree"}], "after_learn": "map", "after_payload": {}}
		var tree_screen: Array = Sc.learn(tree_run)
		var found_detail := false
		for o in tree_screen[2]:
			if str(o.get("kind", "")) != "tree":
				continue
			for b in o.get("branches", []):
				for n in b.get("nodes", []):
					if str(n.get("detail", "")).begins_with("peek:"):
						found_detail = true
		t.check(found_detail, "加点树节点有详情键")
	# UI:peek 打开 bag 详情,含说明与相关遗物
	var g = Game.new()
	t.get_root().add_child(g)
	await t.process_frame
	await t.process_frame
	g.run = run
	g.open_skill_peek("bolt")
	await t.process_frame
	await t.process_frame
	t.check(g.bag.visible and g.bag.peek_direct and g.bag.char_skill_id == "bolt", "peek 打开技能详情")
	t.check(str(g.bag.title.text).contains(db.skills.bolt.name), "标题含技能名")
	# 正文里应有 Desc.skill 片段 + 相关遗物头
	var blob := ""
	for c in g.bag.box.get_children():
		if c is Label:
			blob += c.text + "\n"
	var desc := Desc.skill("bolt")
	t.check(desc != "" and blob.contains(desc.split("\n")[0]), "详情含技能说明首行")
	t.check(blob.contains("对这招有效的遗物"), "详情含相关遗物区")
	var related: Array = Desc.relics_for_skill(run.relics, "bolt")
	if related.is_empty():
		t.check(blob.contains("没有改这招"), "无相关遗物时有空态文案")
	else:
		var hit := false
		for c in g.bag.box.get_children():
			if "title_s" in c and str(c.title_s) == db.relics[related[0]].name:
				hit = true
		t.check(hit or blob.contains(db.relics[related[0]].name), "相关遗物出现在详情")
	g.bag.close()
	await t.process_frame
	t.check(not g.bag.visible, "peek 返回即关")
	g.queue_free()
