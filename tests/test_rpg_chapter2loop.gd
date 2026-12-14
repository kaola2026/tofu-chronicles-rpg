extends SceneTree

const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Climate = preload("res://rpg/climate.gd")
const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const Combat = preload("res://core/combat.gd")
const Aim = preload("res://core/aim.gd")
const Clock = preload("res://rpg/clock.gd")
const Runtime = preload("res://rpg/runtime.gd")
const Chapters = preload("res://rpg/chapters.gd")
const Controls = preload("res://rpg/controls.gd")
const Skills = preload("res://rpg/skills.gd")
const Zones = preload("res://rpg/zones.gd")
const Scenery = preload("res://rpg/scenery.gd")
const Db = preload("res://core/db.gd")

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1

func _init() -> void:
	_foes_tougher()
	_nearby_setups()
	_tree_fire_loosens()
	_tree_wall_strip_loop()
	_dwarf_ice_wall_strip_loop()
	_chapter2_has_no_strip_courtesy()
	_chapter2_etch_routes()
	_old_saves()
	_soft_gate_and_start()
	print("RPG CHAPTER2LOOP " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func _fresh() -> Dictionary:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	Climate.ensure(s)
	Scenery.ensure_field(s)
	return {"p": p, "s": s}

func _tick(s: Dictionary, p: Dictionary) -> Array:
	var ev: Array = []
	ev.append_array(Climate.tick(s))
	ev.append_array(Rules.end_round(s))
	Runtime.round_start(s)
	ev.append_array(Climate.soak(s))
	Clock.sync_after_round(s)
	Session.detect(s)
	Session.settle(s, p)
	return ev

func _strike(s: Dictionary, p: Dictionary, at: Vector2i, part: String = "", aim: String = "") -> Dictionary:
	var h: Dictionary = Rules.unit(s, "hero")
	h.ready_at = Clock.time_of(s)
	h.acted = false
	var a := {"type": "skill", "id": "hero", "skill": "strike", "target": at}
	if part != "":
		a.part = part
	if aim != "":
		a.aim = aim
	return Session.apply(s, p, a)

func _has_tell(s: Dictionary, u: Dictionary, word: String) -> bool:
	for mark in Climate.unit_tells(s, u):
		var m := str(mark)
		if m == word or (word in ["手残", "脚残", "头残"] and m.begins_with(word)):
			return true
	return false

func _has_text(ev: Array, uid: String, needle: String) -> bool:
	for e in ev:
		if e is Dictionary and e.get("t") == "text" and str(e.get("id", "")) == uid:
			if needle in str(e.get("s", "")):
				return true
	return false

func _park_others(s: Dictionary, keep: Dictionary) -> void:
	var park := Vector2i(18, 1)
	for u in s.units:
		if u is Dictionary and u != keep and u.get("team") == "enemy" and int(u.get("hp", 0)) > 0 and str(u.get("id", "")) != keep.get("id", ""):
			while Board.inside(s, park) and (Board.solid(s, db(), park) or Board.unit_at(s, park) != null):
				park += Vector2i.LEFT
			if Board.inside(s, park) and not Board.solid(s, db(), park):
				u.pos = park
				park += Vector2i.LEFT

func _tough(u: Dictionary, n: int = 40) -> void:
	u.max_hp = maxi(int(u.get("max_hp", 1)), n)
	u.hp = u.max_hp
	u.base_hp = u.max_hp

func _hold_foe(s: Dictionary, u: Dictionary) -> void:
	u.ready_at = Clock.time_of(s) + 10000
	u.acted = true
	u.moved = true

func _open_chapter2(s: Dictionary) -> void:
	Chapters.open(s, 2)
	s.continuity.phase = "explore"
	s.continuity.engaged.clear()

func _free_beside(s: Dictionary, u: Dictionary, n: Vector2i) -> bool:
	if not Board.inside(s, n) or Board.solid(s, db(), n):
		return false
	if n == Scenery.DWARF_WALL or n == Scenery.TREE_WALL:
		return false
	var there = Board.unit_at(s, n)
	return there == null or there == u

func _stand_by(s: Dictionary, u: Dictionary, target: Vector2i) -> void:
	if Board.dist(u.pos, target) == 1 and _free_beside(s, u, u.pos):
		u.facing = target - u.pos
		return
	# 优先站在西、北、南，避开可能被撞碎后还能踩上去的东墙格。
	for d in [Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN, Vector2i.RIGHT]:
		var n: Vector2i = target + d
		if _free_beside(s, u, n):
			u.pos = n
			u.facing = target - n
			return

func db() -> Dictionary:
	return Db.get_data()

func _tree(s: Dictionary) -> Dictionary:
	var u = Rules.unit(s, "world_foe_2")
	return u if u != null else {}

func _dwarf(s: Dictionary) -> Dictionary:
	var u = Rules.unit(s, "world_foe_3")
	return u if u != null else {}

func _foes_tougher() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var copper: Dictionary = Rules.unit(s, "world_foe_0")
	var shell: Dictionary = Rules.unit(s, "world_foe_1")
	var tree: Dictionary = _tree(s)
	var dwarf: Dictionary = _dwarf(s)
	check(copper != null and shell != null and tree != {} and dwarf != {}, "新档有第一章哨兵、树精和矮人卫士")
	if tree == {} or dwarf == {} or copper == null or shell == null:
		return
	check(tree.pos == Scenery.TREE_AT and dwarf.pos == Scenery.DWARF_AT, "枯木工坊树精和断墙试炼矮人仍在中图原位")
	check(str(tree.get("tpl", "")) == "tree" and "bark" in tree.equip, "树精仍穿真正的树皮")
	check(str(dwarf.get("tpl", "")) == "dwarf" and "iron" in dwarf.equip and "shield" in dwarf.equip, "矮人仍穿铁甲并持盾")
	check(str(db().equipment.bark.get("material", "")) == "wood" and "flammable_gear" in db().equipment.bark.get("tags", []), "树皮仍是可燃木甲")
	check(int(db().equipment.bark.get("cover", {}).get("torso", 0)) > 0 and int(db().equipment.bark.get("cover", {}).get("head", 0)) > 0, "树皮挡住躯干和头")
	check(str(db().equipment.iron.get("material", "")) == "iron" and "conductive" in db().equipment.iron.get("tags", []), "铁甲仍是导电铁")
	check(int(db().equipment.iron.get("weight", 0)) >= 25, "铁甲仍然很重")
	check(int(db().equipment.iron.get("cover", {}).get("torso", 0)) > 0 and int(db().equipment.iron.get("cover", {}).get("arm", 0)) > 0 and int(db().equipment.iron.get("cover", {}).get("leg", 0)) > 0, "铁甲挡住躯干、手臂和腿")
	check(str(db().equipment.shield.get("material", "")) == "wood" and bool(db().equipment.shield.get("block_front", false)), "木盾仍可挡正面，没有另造拆盾技")
	check(Combat.armor(db(), tree, "torso") > 0 and Combat.armor(db(), tree, "head") > 0, "开口前树皮仍在挡")
	check(Combat.armor(db(), dwarf, "torso") > 0 and Combat.armor(db(), dwarf, "arm") > 0, "开口前铁甲仍在挡")
	check(int(tree.hp) > int(copper.hp) and int(tree.hp) > int(shell.hp), "树精生命高于第一章哨兵")
	check(int(dwarf.hp) > int(copper.hp) and int(dwarf.hp) > int(shell.hp), "矮人生命高于第一章哨兵")
	check("entangle" in tree.skills and "lash" in tree.skills and "cover_ally" in tree.skills and "anchor" in tree.skills, "树精技能没有被削掉")
	check("strike" in dwarf.skills and "patch_gear" in dwarf.skills and "throw" in dwarf.skills, "矮人技能没有被削掉，补甲仍在")
	check(int(copper.hp) == 12 and int(shell.hp) == 12, "第一章哨兵生命没有被这次改动削平")

func _nearby_setups() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var d: Dictionary = db()
	check(s.tiles[Scenery.TREE_HEARTH.y][Scenery.TREE_HEARTH.x].type == "wood", "树精南面是埋着的木火")
	check("fire" in Board.tile_tags(s, d, Scenery.TREE_HEARTH), "南面木火上点着可用的火")
	check(not Board.solid(s, d, Scenery.TREE_HEARTH), "余火格可走上去")
	check(Board.dist(Scenery.TREE_AT, Scenery.TREE_HEARTH) == 1, "余火就在树精身旁")
	check(Board.solid(s, d, Scenery.TREE_WALL) and Board.dist(Scenery.TREE_AT, Scenery.TREE_WALL) == 1, "树精东侧有可撞的墙")
	check(s.tiles[Scenery.DWARF_ICE.y][Scenery.DWARF_ICE.x].type == "ice", "矮人东侧是冰面")
	check("slippery" in Board.tile_tags(s, d, Scenery.DWARF_ICE), "冰面仍按原规则打滑")
	check(Board.dist(Scenery.DWARF_AT, Scenery.DWARF_ICE) == 1, "冰面就在矮人身旁")
	check(Board.solid(s, d, Scenery.DWARF_WALL) and Board.dist(Scenery.DWARF_ICE, Scenery.DWARF_WALL) == 1, "冰面再往东就是可撞的墙")
	check(s.tiles[Scenery.HEARTH.y][Scenery.HEARTH.x].type == "wood" and "fire" in Board.tile_tags(s, d, Scenery.HEARTH), "第一章余火位没有被改掉")
	check(s.tiles[Scenery.COPPER_WET.y][Scenery.COPPER_WET.x].type == "puddle", "第一章铜哨旁水洼还在")
	check(s.tiles[Scenery.SHELL_WET.y][Scenery.SHELL_WET.x].type == "puddle" and Board.solid(s, d, Scenery.SHELL_WALL), "第一章甲壳旁水洼和墙还在")
	check(not Board.solid(s, d, Vector2i(15, 8)) and not Board.solid(s, d, Vector2i(15, 12)), "走进第二章的路没有被墙堵住")
	check(not Board.solid(s, d, Session.HOME) and Rules.unit(s, "hero").pos == Session.HOME, "营地格没有被堵住")
	var l4 = Rules.unit(s, "world_foe_4")
	var l5 = Rules.unit(s, "world_foe_5")
	var l6 = Rules.unit(s, "world_foe_6")
	check(l4 != null and l4.pos == Vector2i(5, 7), "刃之课仍在原位")
	check(l5 != null and l5.pos == Vector2i(5, 12), "术之课仍在原位")
	check(l6 != null and l6.pos == Vector2i(13, 12), "协作课仍在原位")
	check(str(db().units.slime.get("equip", [1])) == "[]" or db().units.slime.equip.is_empty(), "裂隙史莱姆仍然不穿甲")
	check(Zones.gate_at(s, Vector2i(4, 9)) != null, "入口仍只在(4,9)")
	check(Vector2i(4, 9) in Zones.gate_cells(s) and not Vector2i(4, 10) in Zones.gate_cells(s), "仍只把(4,9)标成裂隙")
	check(Chapters.blocked(s, Vector2i(4, 9)) != "" and Chapters.blocked(s, Vector2i(15, 8)) != "", "序章时裂隙和第二章格子仍被软门挡住")
	_open_chapter2(s)
	check(Chapters.blocked(s, Vector2i(4, 9)) == "" and Chapters.blocked(s, Vector2i(15, 8)) == "", "第二章打开后可以走到入口和中图东侧")

func _tree_fire_loosens() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _tree(s)
	check("strike" in h.skills and h.skills.size() == 1, "用余火时开局仍只有重击")
	_open_chapter2(s)
	_park_others(s, foe)
	check("fire" in Board.tile_tags(s, db(), Scenery.TREE_HEARTH), "走到树精旁时南面余火还在")
	h.pos = Vector2i(16, 10)
	h.facing = Vector2i.UP
	foe.pos = Scenery.TREE_HEARTH
	foe.broken = {}
	foe.dented = {}
	foe.st.erase("burning")
	foe.st.erase("exposed")
	_tough(foe)
	_hold_foe(s, foe)
	var ev: Array = []
	Combat.enter_cell(s, db(), ev, foe)
	check(ev.any(func(e): return e is Dictionary and str(e.get("s", "")).contains("木怕火")) or foe.get("dented", {}).has("bark") or Combat.has(s, foe, "burning"), "树皮踏进余火会被火打松")
	check(not foe.get("broken", {}).has("bark"), "走进余火本身不会直接把树皮烧掉到脱落")
	check(h.skills == ["strike"], "用余火时仍然不必另学火焰")

func _tree_wall_strip_loop() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _tree(s)
	check(h.skills == ["strike"], "打树精时开局仍只有重击")
	_open_chapter2(s)
	_park_others(s, foe)
	foe.pos = Scenery.TREE_AT
	foe.facing = Vector2i.LEFT
	foe.broken = {}
	foe.dented = {}
	foe.st.erase("exposed")
	_tough(foe)
	_hold_foe(s, foe)
	h.pos = Vector2i(15, 8)
	h.facing = Vector2i.RIGHT
	Session.detect(s)
	Session.settle(s, p)
	var push: Dictionary = _strike(s, p, foe.pos)
	check(push.ok, "只用重击就能把树精推向东侧的墙")
	if not Combat.has(s, foe, "exposed"):
		h.pos = foe.pos + Vector2i.LEFT
		h.facing = Vector2i.RIGHT
		push = _strike(s, p, foe.pos)
	check(Combat.has(s, foe, "exposed"), "撞墙后出现破绽")
	check(foe.get("dented", {}).has("bark") or _has_tell(s, foe, "松") or _has_tell(s, foe, "破"), "撞墙这一击能把树皮打松或露出破绽")
	check(_has_tell(s, foe, "破"), "撞墙后能看见破绽")
	check(not foe.get("broken", {}).has("bark"), "撞墙的空重击不会自动剥甲")
	check(not _has_tell(s, foe, "裸"), "还没剥掉时不标「裸」")
	check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "撞墙破绽走进原瞄准入口")
	_stand_by(s, h, foe.pos)
	h.facing = foe.pos - h.pos
	var follow: Dictionary = _strike(s, p, foe.pos, "torso", "outer")
	check(follow.ok and foe.get("broken", {}).has("bark"), "撞墙开口后可以瞄准把树皮剥掉")
	check(_has_text(follow.ev, str(foe.id), "甲脱落了"), "树皮脱落时也有短报「甲脱落了」")
	check(int(foe.hp) > 0 and "torso" in Combat.bare_parts(db(), foe) and "head" in Combat.bare_parts(db(), foe), "剥掉树皮后躯干和头都裸露")
	check(_has_tell(s, foe, "裸"), "剥掉树皮后场上能看见「裸」")
	check(Combat.armor(db(), foe, "torso") == 0 and Combat.armor(db(), foe, "head") == 0, "裸露部位失去这件树皮的防护")
	check(not Combat.crippled(s, foe, "head"), "剥甲这一击不会把头致残")
	foe.st.erase("exposed")
	check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "甲落后下一次重击仍走进瞄准")
	check(Aim.should_aim(s, db(), h, db().skills.strike, foe), "裸露部位可进原处决瞄准")
	_stand_by(s, h, foe.pos)
	h.facing = foe.pos - h.pos
	_hold_foe(s, foe)
	var chase: Dictionary = _strike(s, p, foe.pos, "head", "head")
	check(chase.ok and Combat.crippled(s, foe, "head"), "瞄准追击裸露的头会致残")
	check(_has_text(chase.ev, str(foe.id), "头残!"), "追击头部时场上有短报「头残!」")
	check(_has_tell(s, foe, "头残") and _has_tell(s, foe, "裸"), "致残后可以同时看见「裸」和「头残」")
	check(int(foe.hp) > 0, "追击致残不会直接打死树精")
	check(h.skills == ["strike"], "走完循环后仍没有新技能")

func _dwarf_ice_wall_strip_loop() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _dwarf(s)
	check(h.skills == ["strike"], "打矮人时开局仍只有重击")
	_open_chapter2(s)
	_park_others(s, foe)
	foe.pos = Scenery.DWARF_AT
	# 盾挡正面，从西侧推到东侧冰墙时让它面朝南，避免这一击被盾挡住。
	foe.facing = Vector2i.DOWN
	foe.broken = {}
	foe.dented = {}
	foe.st.erase("exposed")
	_tough(foe)
	_hold_foe(s, foe)
	h.pos = Vector2i(16, 12)
	h.facing = Vector2i.RIGHT
	Session.detect(s)
	Session.settle(s, p)
	var stand: Dictionary = _strike(s, p, foe.pos)
	check(stand.ok, "原地重击仍打得到矮人")
	check(foe.pos == Scenery.DWARF_AT, "铁甲很重，原地重击撞不走")
	check(not foe.get("broken", {}).has("iron"), "原地空重击不会自动剥铁甲")
	_hold_foe(s, foe)
	h.pos = Vector2i(15, 12)
	h.facing = Vector2i.RIGHT
	h.acted = false
	h.moved = false
	h.spent_move = 0
	h.ready_at = Clock.time_of(s)
	var push: Dictionary = _strike(s, p, foe.pos)
	check(push.ok, "助跑一格的重击能打到矮人")
	check(_has_text(push.ev, str(foe.id), "滑!") or foe.pos == Scenery.DWARF_ICE or Combat.has(s, foe, "exposed"), "助跑后能被冰面延长击退或撞上东墙")
	if not Combat.has(s, foe, "exposed"):
		_stand_by(s, h, foe.pos)
		h.facing = Vector2i.RIGHT
		push = _strike(s, p, foe.pos)
	check(Combat.has(s, foe, "exposed"), "冰面送去撞墙后出现破绽")
	check(not foe.get("broken", {}).has("iron"), "撞墙的空重击不会自动剥铁甲")
	check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "撞墙破绽走进原瞄准入口")
	_stand_by(s, h, foe.pos)
	h.facing = foe.pos - h.pos
	# 木盾挡正面。站到身旁后让矮人背对英雄，再拆只覆盖四肢的铁甲，避免这一击被盾吃掉。
	var toward: Vector2i = h.pos - foe.pos
	foe.facing = -toward if toward != Vector2i.ZERO else Vector2i.DOWN
	var follow: Dictionary = _strike(s, p, foe.pos, "torso", "outer")
	# 木盾挡在躯干外层时，原瞄准会先剥盾；再瞄一次才剥铁甲。不另造拆盾技。
	if follow.ok and not foe.get("broken", {}).has("iron"):
		_stand_by(s, h, foe.pos)
		var away: Vector2i = h.pos - foe.pos
		foe.facing = -away if away != Vector2i.ZERO else Vector2i.DOWN
		_hold_foe(s, foe)
		follow = _strike(s, p, foe.pos, "torso", "outer")
		if follow.ok and not foe.get("broken", {}).has("iron") and Combat.has(s, foe, "exposed"):
			_stand_by(s, h, foe.pos)
			away = h.pos - foe.pos
			foe.facing = -away if away != Vector2i.ZERO else Vector2i.DOWN
			follow = _strike(s, p, foe.pos, "arm", "outer")
	check(follow.ok and foe.get("broken", {}).has("iron"), "撞墙开口后可以瞄准把铁甲剥掉")
	check(_has_text(follow.ev, str(foe.id), "甲脱落了"), "铁甲脱落时也有短报「甲脱落了」")
	check(int(foe.hp) > 0 and "arm" in Combat.bare_parts(db(), foe) and "leg" in Combat.bare_parts(db(), foe), "剥掉铁甲后手臂和腿裸露")
	check(_has_tell(s, foe, "裸"), "剥掉铁甲后场上能看见「裸」")
	check(Combat.armor(db(), foe, "arm") == 0 and Combat.armor(db(), foe, "leg") == 0, "裸露四肢失去这件铁甲的防护")
	check(not Combat.crippled(s, foe, "arm") and not Combat.crippled(s, foe, "leg"), "剥甲这一击不会把手脚致残")
	foe.st.erase("exposed")
	check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "甲落后下一次重击仍走进瞄准")
	check(Aim.should_aim(s, db(), h, db().skills.strike, foe), "裸露部位可进原处决瞄准")
	_stand_by(s, h, foe.pos)
	h.facing = foe.pos - h.pos
	toward = h.pos - foe.pos
	foe.facing = -toward if toward != Vector2i.ZERO else Vector2i.DOWN
	_hold_foe(s, foe)
	var chase: Dictionary = _strike(s, p, foe.pos, "arm", "arm")
	check(chase.ok and Combat.crippled(s, foe, "arm"), "瞄准追击裸露手臂会致残")
	check(_has_text(chase.ev, str(foe.id), "手残!"), "追击手臂时场上有短报「手残!」")
	check(_has_tell(s, foe, "手残") and _has_tell(s, foe, "裸"), "致残后可以同时看见「裸」和「手残」")
	check(int(foe.hp) > 0, "追击致残不会直接打死矮人")
	check(h.skills == ["strike"], "走完循环后仍没有新技能")
	# 补甲会修凹痕，这是硬度的一部分，不是要删的漏洞。
	check("patch_gear" in foe.skills, "矮人仍会补甲")

func _chapter2_has_no_strip_courtesy() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var tree: Dictionary = _tree(s)
	tree.hp = 0
	tree.broken = {"bark": true}
	var ev: Array = [{"t": "shatter", "id": tree.id, "bare": ["torso", "head"]}, {"t": "death", "id": tree.id}]
	s.over = "win"
	Chapters.hold_first_strip(s, ev)
	check(int(tree.hp) <= 0, "第一次剥甲优待不会把已死的树精救活")
	check(ev.any(func(e): return e is Dictionary and str(e.get("t", "")) == "death" and str(e.get("id", "")) == tree.id), "也不会抹掉树精的死亡")
	check(str(s.get("over", "")) == "win", "也不会清掉这一次击倒")
	var dwarf: Dictionary = _dwarf(s)
	dwarf.hp = 0
	dwarf.broken = {"iron": true}
	var ev2: Array = [{"t": "shatter", "id": dwarf.id, "bare": ["arm"]}, {"t": "death", "id": dwarf.id}]
	Chapters.hold_first_strip(s, ev2)
	check(int(dwarf.hp) <= 0 and ev2.any(func(e): return e is Dictionary and str(e.get("t", "")) == "death"), "矮人同样没有剥甲不死的优待")

func _chapter2_etch_routes() -> void:
	var p := Growth.fresh()
	check(str(Growth.gear_spec("cloth_robe").mark) == "spring_trail", "布袍析构成涌泉")
	check(str(Growth.gear_spec("bark").mark) == "residual_favor", "树皮析构成余烬亲地")
	check(str(Growth.gear_spec("iron").mark) == "wall_sense", "铁甲析构成撞墙识破")
	check(str(Growth.gear_spec("iron").mark) != "heat_conduct", "铁甲不走铜甲的导热路线")
	check(str(Growth.gear_spec("shield").mark) == "guard_flow", "木盾析构成守势")
	check(str(Growth.gear_spec("copper_mail").mark) == "heat_conduct", "铜甲原有导热路线还在")
	check(str(Growth.gear_spec("chitin").mark) == "tide_open", "甲壳原有潮热开甲路线还在")
	check(Growth.etch_block(p, "cloth_robe") == "", "布袍无额外前置，开局即可析构")
	check(Growth.etch_block(p, "bark") == "需先学会涌泉", "未会涌泉时树皮析构锁定")
	check(Growth.etch_block(p, "iron") == "", "铁甲无额外前置，开局即可析构")
	check(Growth.etch_block(p, "shield") == "需先学会撞墙识破", "未会撞墙识破时木盾析构锁定")

func _old_saves() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var tree: Dictionary = _tree(s)
	var dwarf: Dictionary = _dwarf(s)
	var tree_hp := int(tree.hp)
	var dwarf_hp := int(dwarf.hp)
	# 模拟旧湿地档：第二章格子还是改之前的空地/草，敌人还活着。
	s.tiles[Scenery.TREE_HEARTH.y][Scenery.TREE_HEARTH.x] = {"type": "dirt", "st": {}, "heat": 0, "damp": 0}
	s.tiles[Scenery.TREE_WALL.y][Scenery.TREE_WALL.x] = {"type": "dirt", "st": {}, "heat": 0, "damp": 0}
	s.tiles[Scenery.DWARF_ICE.y][Scenery.DWARF_ICE.x] = {"type": "dirt", "st": {}, "heat": 0, "damp": 0}
	s.tiles[Scenery.DWARF_WALL.y][Scenery.DWARF_WALL.x] = {"type": "grass", "st": {}, "heat": 0, "damp": 0}
	p.continuum = Session.encode(s)
	var loaded_world: Dictionary = Session.decode(p.continuum)
	check(loaded_world.tiles[Scenery.TREE_HEARTH.y][Scenery.TREE_HEARTH.x].type == "dirt", "读档本身不改格子")
	Session.sync_build(loaded_world, p)
	check(Session.valid(loaded_world), "补地形后旧湿地档仍有效")
	var lt: Dictionary = Rules.unit(loaded_world, "world_foe_2")
	var ld: Dictionary = Rules.unit(loaded_world, "world_foe_3")
	check(lt != null and ld != null and int(lt.hp) == tree_hp and int(ld.hp) == dwarf_hp, "活着的第二章敌人保留，不重刷")
	check(lt.pos == tree.pos and ld.pos == dwarf.pos, "旧档里的树精和矮人位置不变")
	check(loaded_world.tiles[Scenery.TREE_HEARTH.y][Scenery.TREE_HEARTH.x].type == "wood", "旧湿地会补上树精旁的木柴")
	check("fire" in Board.tile_tags(loaded_world, db(), Scenery.TREE_HEARTH), "旧湿地会点着树精旁的余火")
	check(loaded_world.tiles[Scenery.TREE_WALL.y][Scenery.TREE_WALL.x].type == "wall", "旧湿地会补上树精旁的墙")
	check(loaded_world.tiles[Scenery.DWARF_ICE.y][Scenery.DWARF_ICE.x].type == "ice", "旧湿地会补上矮人身旁的冰面")
	check(loaded_world.tiles[Scenery.DWARF_WALL.y][Scenery.DWARF_WALL.x].type == "wall", "旧湿地会补上矮人身旁的墙")
	check(loaded_world.tiles[Scenery.HEARTH.y][Scenery.HEARTH.x].type == "wood", "补第二章地形时不会改掉第一章余火")
	# 玩家已经改过的格子不覆盖；站人的墙位不补墙。
	var busy: Dictionary = _fresh()
	var bs: Dictionary = busy.s
	bs.tiles[Scenery.TREE_HEARTH.y][Scenery.TREE_HEARTH.x].type = "puddle"
	bs.tiles[Scenery.DWARF_ICE.y][Scenery.DWARF_ICE.x].type = "mud"
	var hero: Dictionary = Rules.unit(bs, "hero")
	var wall_spot := Scenery.TREE_WALL
	Rules.unit(bs, "world_foe_2").pos = Vector2i(16, 8)
	hero.pos = wall_spot
	bs.tiles[wall_spot.y][wall_spot.x] = {"type": "dirt", "st": {}, "heat": 0, "damp": 0}
	Scenery.ensure_field(bs)
	check(bs.tiles[Scenery.TREE_HEARTH.y][Scenery.TREE_HEARTH.x].type == "puddle", "已经改过的格子不会被覆盖")
	check(bs.tiles[Scenery.DWARF_ICE.y][Scenery.DWARF_ICE.x].type == "mud", "已经改过的冰面位也不会被覆盖")
	check(bs.tiles[wall_spot.y][wall_spot.x].type != "wall", "有人站着时不把格子改成墙")
	check(Rules.unit(bs, "hero").pos == wall_spot and Session.valid(bs), "补地形不会把人卡进墙里")
	var raw := FileAccess.get_file_as_string("res://tests/fixtures/v4_exact_profile.json")
	var old: Dictionary = JSON.parse_string(raw)
	check(Growth.validate(old) and old.schema == 4, "既有 schema4 夹具仍通过校验")
	var world: Dictionary = Session.decode(old.continuum)
	Session.sync_build(world, old)
	check(Session.valid(world) and Rules.unit(world, Chapters.ID) == null, "既有夹具没有序章单位，也不会补兵")
	check(Chapters.current(world) == 2, "既有夹具不挡路")
	var missing := Growth.fresh()
	var ms: Dictionary = Session.decode(missing.continuum)
	ms.units = ms.units.filter(func(u): return u.id != "world_foe_2" and u.id != "world_foe_3" and u.id != Chapters.ID)
	missing.continuum = Session.encode(ms)
	var again: Dictionary = Session.decode(missing.continuum)
	Session.sync_build(again, missing)
	check(Rules.unit(again, "world_foe_2") == null and Rules.unit(again, "world_foe_3") == null, "没有第二章敌人的旧档不会突然补出一个挡路敌人")

func _soft_gate_and_start() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	check("strike" in h.skills and h.skills.size() == 1, "新档开局只有重击")
	check(Skills.actions(p) == ["strike"], "新档技能列表只有重击")
	check(p.marks.is_empty(), "新档不赠送导师技能")
	check(p.schema == 4, "schema 仍是 4")
	check(Chapters.current(s) == 0, "新档仍从序章开始")
	h.pos = Vector2i(14, 8)
	h.acted = false
	h.spent_move = 0
	h.moved = false
	h.ready_at = Clock.time_of(s)
	var blocked := Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(15, 8)]})
	check(not blocked.ok, "序章不能走进第二章")
	Chapters.open(s, 1)
	h.acted = false
	h.spent_move = 0
	h.moved = false
	h.ready_at = Clock.time_of(s)
	var still := Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(15, 8)]})
	check(not still.ok, "只开第一章仍不能走进第二章")
	Chapters.open(s, 2)
	h.acted = false
	h.spent_move = 0
	h.moved = false
	h.ready_at = Clock.time_of(s)
	check(Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(15, 8)]}).ok, "第二章打开后可以走进树精这边")
	h.pos = Vector2i(4, 10)
	h.acted = false
	h.spent_move = 0
	h.moved = false
	h.ready_at = Clock.time_of(s)
	check(Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(4, 9)]}).ok, "第二章打开后可以走到裂隙入口")
