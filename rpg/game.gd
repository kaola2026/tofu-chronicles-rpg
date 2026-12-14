extends Node

const Session = preload("res://rpg/session.gd")
const Skills = preload("res://rpg/skills.gd")
const Growth = preload("res://rpg/growth.gd")
const Store = preload("res://rpg/store.gd")
const Db = preload("res://core/db.gd")
const Desc = preload("res://view/desc.gd")
const RpgPanel = preload("res://rpg/panel.gd")
const Continuous = preload("res://rpg/continuous.gd")
const Zones = preload("res://rpg/zones.gd")

var profile := {}
var panel: CanvasLayer
var main: Node2D
var run := {"pace_all": true}
var screen := ""
var message := ""
var loaded := {}
var transition := false
var skill_filter := "all"
var radial_edit := ""


func _ready() -> void:
	panel = RpgPanel.new()
	add_child(panel)
	panel.chosen.connect(_on_choice)
	loaded = Store.load_profile()
	if loaded.ok and loaded.exists:
		profile = loaded.profile
	if loaded.get("recovered", false):
		message = "旧地图位置无效，已安全恢复到营地。其他成长保留。"
	show_title()

func _show(heading: String, body: String, opts: Array) -> void:
	if main != null:
		main.input_blocked = true
		main.hud.visible = false
	panel.show_screen(heading, body + (("\n" + message) if message != "" else ""), opts)
	message = ""

func show_title() -> void:
	screen = "title"
	var opts := []
	if not loaded.ok:
		_show("RPG 存档异常", loaded.error, [{"key": "quit", "text": "退出，不改文件"}])
		return
	if profile.is_empty():
		opts.append({"key": "new", "text": "新建 RPG 档案"})
	else:
		opts.append({"key": "continue", "text": "继续 RPG 档案 · 已通关 %d/4" % profile.cleared.size()})
		opts.append({"key": "new_confirm", "text": "另起新档，会清空本 RPG 成长"})
	opts.append({"info": true, "text": "独立 RPG · 析构铭刻\n消耗装备学永久印记。受cost预算限制，战前可换。\n皮甲护身还是换风推，由你决定。\n失败保留成长与世界损伤；显式救援回营地。首胜只领一次。"})
	opts.append({"key": "quit", "text": "退出"})
	_show("超时空编年史 · RPG", "连续战斗世界 v6 · 地上连续、地下城为异空间，旧档缺门则无入口 · 独立存档，不读取原肉鸽。", opts)

func _ensure_world() -> void:
	if main != null:
		return
	main = Continuous.new()
	main.profile = profile
	main.persist = _persist
	main.run_mode = true
	add_child(main)
	main.map_requested.connect(show_camp)
	main.start_battle(Session.decode(profile.continuum))
	# 配装页读 profile.slots，世界栏读 hero.skills。继续游戏时必须再同步，否则只写了 slots 的档会只剩重击/格挡。
	Session.sync_build(main.s, profile)

func show_world() -> void:
	if int(profile.pending_reward) >= 0:
		show_reward()
		return
	_ensure_world()
	panel.visible = false
	main.hud.visible = true
	main.input_blocked = false
	main._refresh()
	main.follow()
	screen = "world"

func show_camp() -> void:
	if int(profile.pending_reward) >= 0:
		show_reward()
		return
	_ensure_world()
	screen = "camp"
	var phase: String = main.s.continuity.phase
	var opts := [{"key": "world", "text": "返回世界 · 视野归中，不移动角色"}]
	if phase == "explore":
		opts.append_array([{"key": "equipment", "text": "装备与析构铭刻"}, {"key": "tree", "text": "技能树"}, {"key": "marks", "text": "技能配装 · cost %d/%d" % [Skills.used(profile), profile.skill_budget]}, {"key": "radials", "text": "四向技能槽"}, {"key": "playstyles", "text": "打法偏好 · " + _playstyle_label()}, {"key": "mentor", "text": "导师学习、训练与晋升融合"}, {"key": "rest", "text": "营地休整 · 限(2,3)邻接、周围6格无敌"}])
	elif phase == "combat":
		opts.append({"info": true, "text": "战中配装锁定；重启精确恢复当前回合。击败已卷入敌群原地继续探索。远敌不参与。"})
		opts.append({"key": "escape", "text": "尝试脱战 · 全部参战敌距你超过6格"})
	else:
		opts.append({"key": "rescue_confirm", "text": "倒下了 · 查看救援代价"})
	opts.append({"key": "title", "text": "保存并回标题（再次继续不重置世界）"})
	_show("随行营地", "%s %d×%d · %s · 首胜%d/4 · 研习点%d\n保存位置、敌我生命/甲损、地形与回合。脱战不补分身/并列预算；胜利或安全休整才恢复召唤。胜后若已行动，先按等待推进下一轮。移动和成功探索动作各推进原规则一轮；进入战斗不重置资源。倒下救援一律送回地上营地。\n拖动地图浏览，键盘C归中；三课位于(5,7)(5,12)(13,12)，首次各12点，不重生不刷点。首胜装备为每敌固定一件，自动入库。" % [Zones.title(main.s), main.s.w, main.s.h, {"explore": "探索", "combat": "交战", "downed": "倒下"}[phase], profile.cleared.size(), profile.insight], opts)

func _persist() -> bool:
	profile.continuum = Session.encode(main.s)
	var error := Store.save_profile(profile)
	if error != OK:
		screen = "save_error"
		_show("世界未保存，已暂停输入", "改动保留在内存，请重试；不要退出以免丢失。错误%d" % error, [{"key": "retry_save", "text": "重试保存世界"}])
		return false
	return true

func show_equipment() -> void:
	screen = "equipment"
	var opts := [{"key": "camp", "text": "返回营地"}]
	for it in profile.inventory:
		var spec: Dictionary = Growth.gear_spec(it.kind)
		var equipped: bool = int(it.uid) in profile.equipped
		var item_name := str(Db.get_data().equipment.get(it.kind, {}).get("name", it.kind))
		var line := "%s #%d · cost%d%s\n%s" % [item_name, int(it.uid), int(spec.get("cost", 0)), " · 已穿戴" if equipped else " · 库存", Desc.equip(it.kind)]
		if str(spec.get("mark", "")) != "":
			line += "\n析构可得【%s】。%s" % [Skills.display_name(str(spec.mark)), spec.route]
		opts.append({"info": true, "text": line})
		opts.append({"key": "equip:%d" % int(it.uid), "text": "卸下" if equipped else "穿戴 · cost %d，同部位替换" % int(spec.get("cost", 0))})
		if str(spec.get("mark", "")) != "":
			var blocked := Growth.etch_block(profile, it.kind)
			var label := "析构此装备，永久消耗"
			if blocked != "":
				label = blocked
			opts.append({"key": "confirm_etch:%d" % int(it.uid), "text": label, "off": blocked != ""})
	if profile.inventory.is_empty():
		opts.append({"info": true, "text": "库存为空。首胜选择装备奖励。已铭刻的技能可在印记装配中选择。"})
	_show("装备与析构", "装备cost %d/%d。同部位只穿一件。\n析构失去防护；所得技能预算足则自动装配。" % [Growth.gear_used(profile), profile.gear_budget], opts)

func show_marks() -> void:
	screen = "marks"
	var opts := [{"key": "camp", "text": "返回营地"}]
	for kind in ["all", "active", "passive", "aura", "sustain"]:
		opts.append({"key": "filter:" + kind, "text": ("[已选] " if skill_filter == kind else "") + ("全部技能" if kind == "all" else Skills.TYPES[kind])})
	var specs := Skills.catalog()
	for id in profile.marks:
		var spec: Dictionary = specs[id]
		if skill_filter != "all" and spec.type != skill_filter:
			continue
		var equipped: bool = id in profile.slots
		var lv := Skills.level(profile, id)
		opts.append({"info": true, "text": "%s · %s Lv%d · cost%d%s\n%s" % [spec.name, Skills.TYPES[spec.type], lv, Skills.cost(profile, id), " · 已装配" if equipped else " · 未生效", spec.desc]})
		opts.append({"key": "slot:" + id, "text": "卸下技能" if equipped else "装配技能", "off": not equipped and Skills.used(profile) + Skills.cost(profile, id) > int(profile.skill_budget)})
		if lv < 10:
			opts.append({"key": "train:" + id, "text": "训练到Lv%d · 1研习点" % (lv + 1), "off": int(profile.insight) < 1})
			opts.append({"key": "confirm_train:" + id, "text": "连训到Lv10 · %d研习点" % (10 - lv), "off": int(profile.insight) < 10 - lv})
		else:
			opts.append({"info": true, "text": "Lv10已满。本批剑术可晋升，剑圣与魔法可融合，其他技能本批封顶。"})
	if profile.marks.is_empty():
		opts.append({"info": true, "text": "尚未学习技能。可去导师学习，或析构装备获得印记。"})
	opts.append({"key": "mentor", "text": "前往导师与晋升融合"})
	_show("技能配装", "技能cost %d/%d · 研习点 %d\n只装配才生效。基础动作免cost。" % [Skills.used(profile), profile.skill_budget, profile.insight], opts)

func show_mentor() -> void:
	screen = "mentor"
	var opts := [{"key": "camp", "text": "返回营地"}, {"key": "marks", "text": "技能装配与训练"}, {"key": "recipes", "text": "查看晋升与融合"}]
	for id in Skills.catalog():
		var spec: Dictionary = Skills.catalog()[id]
		if not spec.study or id in profile.marks or profile.retired.has(id):
			continue
		var locked := Skills.require_error(profile, id)
		opts.append({"info": true, "text": "%s · %s · Lv1 cost%d\n%s%s" % [spec.name, Skills.TYPES[spec.type], spec.cost, spec.desc, "" if locked == "" else "\n" + locked]})
		if locked == "":
			opts.append({"key": "study:" + id, "text": "学习%s Lv1 · 1研习点" % spec.name, "off": int(profile.insight) < 1})
		else:
			opts.append({"info": true, "text": "锁定 · " + locked})
	_show("导师", "研习点 %d。学习后须手动装配。可在技能树查看分支与前置。\n三课在世界(5,7)、(5,12)、(13,12)，首胜各12点；不重生、不重复发点。初始6点。" % profile.insight, opts)

func show_recipes() -> void:
	screen = "recipes"
	var opts := [{"key": "mentor", "text": "返回导师"}, {"key": "marks", "text": "技能装配与训练"}]
	for target in Skills.RECIPES:
		var recipe: Dictionary = Skills.RECIPES[target]
		var sources := []
		for id in recipe.sources:
			sources.append("%s Lv%d，当前%s" % [Skills.catalog()[id].name, recipe.sources[id], "Lv%d" % Skills.level(profile, id) if id in profile.marks else "未持有"])
		var error := Skills.recipe_error(profile, target)
		opts.append({"info": true, "text": "%s\n前置 %s\n消耗上述源技能和%d研习点，产出%s Lv1。源等级留在传承记录，原技能卸下。\n%s" % [recipe.name, "；".join(sources), recipe.points, Skills.catalog()[target].name, Skills.catalog()[target].desc]})
		opts.append({"key": "confirm_evolve:" + target, "text": recipe.name if error == "" else error, "off": error != ""})
	for id in profile.retired:
		opts.append({"info": true, "text": "传承记录 · %s Lv%d，已用于上位技能，不能再装备或复领。" % [Skills.catalog()[id].name, profile.retired[id]]})
	_show("晋升与融合", "研习点 %d。满足等级后才可确认。\n不可逆消耗，输出Lv1，继承动作但需重新装配。" % profile.insight, opts)

func show_reward() -> void:
	screen = "reward"
	var stage := int(profile.pending_reward)
	var encounter: Dictionary = Growth.catalog().stages[stage]
	var opts := []
	for gear in encounter.rewards:
		var spec: Dictionary = Growth.catalog().gear[gear]
		opts.append({"info": true, "text": Desc.equip(gear) + "\n析构路线 · " + Db.get_data().skills[spec.mark].name + "\n" + spec.route})
		opts.append({"key": "reward:" + gear, "text": "选择 " + Db.get_data().equipment[gear].name})
	_show("首胜战利品 · 二选一", "%s首胜已保存。选后立即入库，不能重复领。\n退出重启仍回到这个选择。" % encounter.name, opts)



func show_tree() -> void:
	screen = "tree"
	var opts := [{"key": "camp", "text": "返回营地"}, {"key": "mentor", "text": "前往导师"}, {"key": "marks", "text": "技能装配与训练"}]
	for branch in Skills.TREE:
		opts.append({"info": true, "text": "—— " + str(branch.name) + " ——"})
		for id in branch.nodes:
			if not Skills.catalog().has(id):
				continue
			var spec: Dictionary = Skills.catalog()[id]
			var state := Skills.node_state(profile, id)
			var tag: String = {"learned": "已学", "open": "可学", "locked": "锁定"}[state]
			if id in profile.slots:
				tag += " · 已装配"
			elif id in profile.marks:
				tag += " · 未装配"
			var req := []
			for source in spec.get("requires", []):
				req.append(Skills.display_name(str(source)))
			if Skills.RECIPES.has(id):
				for source in Skills.RECIPES[id].sources:
					req.append("%s Lv%d" % [Skills.display_name(str(source)), Skills.RECIPES[id].sources[source]])
			var req_text := "" if req.is_empty() else "前置：" + "、".join(req)
			opts.append({"info": true, "text": "%s · %s · %s\n%s%s" % [spec.name, Skills.TYPES[spec.type], tag, spec.desc, "" if req_text == "" else "\n" + req_text]})
			if state == "learned" and id in profile.marks:
				var equipped: bool = id in profile.slots
				opts.append({"key": "slot:" + id, "text": "卸下%s" % spec.name if equipped else "装配%s" % spec.name, "off": not equipped and Skills.used(profile) + Skills.cost(profile, id) > int(profile.skill_budget)})
			elif state == "open" and spec.get("study", false):
				opts.append({"key": "study:" + id, "text": "学习%s Lv1 · 1研习点" % spec.name, "off": int(profile.insight) < 1})
			elif state == "open" and Skills.RECIPES.has(id):
				opts.append({"key": "confirm_evolve:" + id, "text": Skills.RECIPES[id].name})
			elif state == "locked":
				var why := Skills.require_error(profile, id) if not Skills.RECIPES.has(id) else Skills.recipe_error(profile, id)
				opts.append({"info": true, "text": "锁定 · " + (why if why != "" else "尚未满足前置")})
	_show("技能树", "研习点 %d · 技能cost %d/%d\n分支按体术、环境、术法展开。锁定节点需先完成前置。新档开局只有重击，其他技能稍后学习。持续技能装入四向槽后开关。" % [profile.insight, Skills.used(profile), profile.skill_budget], opts)


func show_radials() -> void:
	screen = "radials"
	var slots: Dictionary = Growth.radial_of(profile)
	var opts := [{"key": "camp", "text": "返回营地"}]
	opts.append({"info": true, "text": "长按地图0.5秒弹出上下左右四个方向；滑向哪边就释放该槽技能。轻点屏幕出重击，不必占槽。持续技能也可装进四向槽开关。只能装配已学会并生效的技能。"})
	var names := {"up": "上", "down": "下", "left": "左", "right": "右"}
	for key in ["up", "down", "left", "right"]:
		var skill: String = slots[key]
		var label: String = "空槽" if skill == "" else Skills.display_name(skill)
		opts.append({"key": "radial_edit:" + key, "text": "%s：%s" % [names[key], label]})
	_show("四向技能槽", "按住屏幕静止0.5秒打开轮盘，滑向方向松手释放。轻点出重击。", opts)


func show_radial_pick() -> void:
	screen = "radial_pick"
	var key := radial_edit
	var names := {"up": "上", "down": "下", "left": "左", "right": "右"}
	var opts := [{"key": "radials", "text": "返回四向槽"}]
	opts.append({"key": "radial:%s:none" % key, "text": "清空%s槽" % names.get(key, key)})
	var current: String = Growth.radial_of(profile).get(key, "")
	for id in Skills.radial_ids(profile):
		if id == "strike":
			continue
		var name: String = Skills.display_name(id)
		if Skills.is_sustain(id):
			name = "持续·" + name
		opts.append({"key": "radial:%s:%s" % [key, id], "text": ("[已选] " if current == id else "") + name})
	if opts.size() == 2:
		opts.append({"info": true, "text": "还没有可装配的技能。先向导师学习或析构铭刻，并在技能配装中生效。"})
	_show("装配%s槽" % names.get(key, key), "选一个已生效技能，或清空该槽。", opts)


func _playstyle_label() -> String:

	return {"rapid_thought": "高速思考", "auto_cast": "自动释放", "skill_link": "技能连携"}.get(Growth.playstyle_of(profile), "未选择")

func show_playstyles() -> void:
	screen = "playstyles"
	var style := Growth.playstyle_of(profile)
	var opts := [{"key": "camp", "text": "返回营地"}]
	opts.append({"info": true, "text": "三种打法只能选一种，或都不选。选用后另外两种锁定。开局可以不选。"})
	opts.append({"key": "playstyle:none", "text": ("[已选] " if style == "" else "") + "不选用打法"})
	for id in ["rapid_thought", "parallel_thought", "skill_link"]:
		var play: String = {"rapid_thought": "rapid_thought", "parallel_thought": "auto_cast", "skill_link": "skill_link"}[id]
		var title: String = {"rapid_thought": "高速思考 · 选技时子弹时间", "parallel_thought": "自动释放 · 需并列思考", "skill_link": "技能连携 · 条件成立才接下一段"}[id]
		var need: String = {"rapid_thought": "rapid_thought", "parallel_thought": "parallel_thought", "skill_link": "skill_link"}[id]
		var known: bool = need in profile.marks
		var mark: String = "[已选] " if style == play else ""
		opts.append({"info": true, "text": Skills.catalog()[need].desc})
		if known:
			opts.append({"key": "playstyle:" + play, "text": mark + "选用" + title, "off": style == play})
		else:
			opts.append({"key": "mentor", "text": title + " · 需先向导师学会", "off": false})
	if style == "auto_cast":
		opts.append({"info": true, "text": "指定自动技能。自动施放不进处决，有多个目标时也不会优先追破绽。"})
		var current := str(profile.get("auto_skill", ""))
		opts.append({"key": "auto_skill:none", "text": ("[已选] " if current == "" else "") + "不指定自动技能"})
		for id in Skills.actions(profile):
			if id == "analyze" or not Db.get_data().skills.has(id) or Db.get_data().skills[id].kind == "passive":
				continue
			var name: String = Db.get_data().skills[id].name
			opts.append({"key": "auto_skill:" + id, "text": ("[已选] " if current == id else "") + "自动：" + name})
	if style == "skill_link":
		var steps: Array = profile.get("skill_link", {}).get("steps", []) if profile.get("skill_link") is Dictionary else []
		var text := "尚未安排连携。" if steps.is_empty() else "当前连携：" + _link_text(steps)
		opts.append({"info": true, "text": text + "\n先选起手，再选后续技能与条件。条件不成立会中断。"})
		opts.append({"key": "link:clear", "text": "清除连携"})
		var usable := []
		for id in Skills.actions(profile):
			if id == "analyze" or not Db.get_data().skills.has(id) or Db.get_data().skills[id].kind == "passive":
				continue
			usable.append(id)
		if steps.is_empty():
			for id in usable:
				opts.append({"key": "link:" + id, "text": "起手：" + Db.get_data().skills[id].name})
		elif steps.size() < 4:
			var prefix := _link_key(steps)
			for id in usable:
				for cond in ["hit", "wet", "exposed", "armor_opened", "seamed"]:
					var label: String = {"hit": "命中后", "wet": "仍潮湿", "exposed": "仍有破绽", "armor_opened": "甲已打开", "seamed": "甲缝已现"}[cond]
					opts.append({"key": "link:" + prefix + "," + id + ":" + cond, "text": "然后 " + Db.get_data().skills[id].name + " · " + label})
	_show("打法偏好", "当前：%s。三种不能叠加。" % _playstyle_label(), opts)

func _link_text(steps: Array) -> String:
	var names := []
	for i in steps.size():
		var step: Dictionary = steps[i]
		var name: String = Db.get_data().skills[step.skill].name if Db.get_data().skills.has(step.skill) else str(step.skill)
		var cond := str(step.get("when", ""))
		var label: String = str({"hit": "命中", "wet": "湿", "exposed": "破绽", "armor_opened": "甲开", "seamed": "甲缝", "": "起手"}.get(cond, cond))
		names.append("%s(%s)" % [name, label] if i > 0 else name)
	return " → ".join(names)

func _link_key(steps: Array) -> String:
	var bits := []
	for i in steps.size():
		var step: Dictionary = steps[i]
		if i == 0:
			bits.append(str(step.skill))
		else:
			bits.append("%s:%s" % [step.skill, step.get("when", "hit")])
	return ",".join(bits)

func _commit(next: Dictionary) -> bool:
	var error := Store.save_profile(next)
	if error != OK:
		message = "保存失败，操作未提交。错误 %d。不要清空旧档。" % error
		return false
	profile = next
	loaded = {"ok": true, "exists": true}
	return true

func _command(key: String) -> bool:
	var next := profile.duplicate(true)
	var error := Growth.command(next, key)
	if error != "":
		message = error
		return false
	var state: Dictionary = Session.decode(next.continuum)
	Session.sync_build(state, next)
	next.continuum = Session.encode(state)
	if not _commit(next):
		return false
	if main != null:
		main.profile = profile
		Session.sync_build(main.s, profile)
	return true

func _on_choice(key: String) -> void:
	if transition:
		return
	if main != null and main.s.continuity.phase != "explore" and key in ["equipment", "marks", "mentor", "recipes", "playstyles", "radials", "tree"]:
		show_camp()
		return
	if key == "quit":
		get_tree().quit()
		return
	if key == "world":
		show_world()
	elif key == "retry_save":
		if _persist():
			show_camp()
	elif key in ["rest", "escape", "rescue"]:
		var error: String = Session.rest(main.s, profile) if key == "rest" else Session.escape(main.s, profile) if key == "escape" else Session.rescue(main.s, profile)
		message = error if error != "" else {"rest": "休整三轮，恢复生命与护甲。世界未重置。", "escape": "已在原地脱战，损伤与地形保留。", "rescue": "已回地上营地，敌人与奖励未重置；甲损仍保留。"}[key]
		if key == "rescue" and error == "":
			main.camera_ready = false
		if _persist():
			show_camp()
	elif key == "rescue_confirm":
		_show("救援不可逆确认", "扣除至多2研习点，送回地上营地(2,3)附近空地，恢复生命/清除伤势状态；护甲损伤、敌人伤亡与世界地形不重置。若在异空间倒下，也会先回到地上。分身消失；敌人在附近会立即再战。", [{"key": "rescue", "text": "确认救援"}, {"key": "camp", "text": "取消"}])
	elif key == "new_confirm":
		screen = "reset"
		_show("确认另起 RPG 档", "会清空本 RPG 档案的装备、印记和首胜。\n原肉鸽存档不受影响。", [{"key": "new", "text": "确认清空本 RPG 档案"}, {"key": "title", "text": "取消"}])
	elif key == "new":
		if _commit(Growth.fresh()):
			if main != null:
				main.queue_free()
				main = null
			show_world()
		else:
			show_title()
	elif key == "continue":
		show_world()
	elif key == "camp":
		show_camp()
	elif key == "title":
		show_title()
	elif key == "equipment":
		show_equipment()
	elif key == "marks":
		show_marks()
	elif key == "mentor":
		show_mentor()
	elif key == "recipes":
		show_recipes()
	elif key == "playstyles":
		show_playstyles()
	elif key == "tree":
		show_tree()
	elif key == "radials":
		show_radials()
	elif key.begins_with("radial_edit:"):
		radial_edit = key.get_slice(":", 1)
		show_radial_pick()
	elif key.begins_with("radial:"):
		_command(key)
		show_radials()
	elif key.begins_with("filter:"):
		skill_filter = key.get_slice(":", 1)
		show_marks()
	elif key.begins_with("study:"):
		_command(key)
		show_tree() if screen == "tree" else show_mentor()
	elif key.begins_with("train:") or key.begins_with("trainmax:"):
		_command(key)
		show_marks()
	elif key.begins_with("confirm_train:"):
		var id := key.get_slice(":", 1)
		_show("确认连训", "花费%d研习点将%s从Lv%d训至Lv10，资源不会返还。" % [10 - Skills.level(profile, id), Skills.catalog()[id].name, Skills.level(profile, id)], [{"key": "trainmax:" + id, "text": "确认消耗并训练"}, {"key": "marks", "text": "取消"}])

	elif key.begins_with("playstyle:"):
		_command(key)
		show_playstyles()
	elif key.begins_with("auto_skill:"):
		_command(key)
		show_playstyles()
	elif key.begins_with("link:"):
		_command(key)
		show_playstyles()
	elif key.begins_with("confirm_evolve:"):
		var id := key.get_slice(":", 1)
		var recipe: Dictionary = Skills.RECIPES[id]
		var names := []
		for source in recipe.sources:
			names.append("%s Lv%d" % [Skills.catalog()[source].name, recipe.sources[source]])
		_show("不可逆传承确认", "消耗%s与%d研习点。产出%s Lv1，继承动作，源技能卸下且不能复领。新技能必须重新装配。" % ["、".join(names), recipe.points, Skills.catalog()[id].name], [{"key": "evolve:" + id, "text": "确认消耗并传承"}, {"key": "recipes", "text": "取消，保留前置与点数"}])
	elif key.begins_with("evolve:"):
		_command(key)
		show_recipes()
	elif key.begins_with("confirm_etch:"):
		var confirming_uid := int(key.get_slice(":", 1))
		var it := Growth.item(profile, confirming_uid)
		if it.is_empty():
			return
		var spec: Dictionary = Growth.gear_spec(it.kind)
		if str(spec.get("mark", "")) == "" or Growth.etch_block(profile, it.kind) != "":
			show_equipment()
			return
		screen = "etch_confirm"
		var mark := str(spec.mark)
		var item_name := str(Db.get_data().equipment.get(it.kind, {}).get("name", it.kind))
		var mark_desc := str(Skills.catalog()[mark].desc) if Skills.catalog().has(mark) else ""
		if mark_desc == "" and Db.get_data().skills.has(mark):
			mark_desc = Desc.skill(mark)
		_show("确认析构 · 不可撤销", "消耗【%s #%d】，永久学会【%s】。\n%s" % [item_name, confirming_uid, Skills.display_name(mark), "cost预算足则自动装配，否则保留待装。"], [{"info": true, "text": spec.route + "\n" + mark_desc}, {"key": "etch:%d" % confirming_uid, "text": "确认消耗并铭刻"}, {"key": "equipment", "text": "取消，保留装备"}])
	elif key.begins_with("equip:") or key.begins_with("etch:"):
		_command(key)
		show_equipment()
	elif key.begins_with("slot:"):
		_command(key)
		show_tree() if screen == "tree" else show_marks()
	elif key.begins_with("reward:"):
		_command(key)
		show_camp()
