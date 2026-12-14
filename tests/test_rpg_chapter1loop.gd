extends SceneTree

const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Store = preload("res://rpg/store.gd")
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
	_sentries_tougher()
	_nearby_setups()
	_copper_wet_strip_loop()
	_wet_lightning_on_copper()
	_shell_wall_strip_loop()
	_hearth_burns_shell()
	_drill_first_strip_holds()
	_chapter1_has_no_strip_courtesy()
	_wet_never_marked_volt()
	_old_saves()
	_soft_gate_and_rest()
	_starting_skills()
	print("RPG CHAPTER1LOOP " + ("OK" if failures == 0 else "FAIL"))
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
		if u is Dictionary and u != keep and u.get("team") == "enemy" and int(u.get("hp", 0)) > 0 and str(u.get("id", "")) != Chapters.ID:
			while Board.inside(s, park) and (Board.solid(s, Db.get_data(), park) or Board.unit_at(s, park) != null):
				park += Vector2i.LEFT
			if Board.inside(s, park) and not Board.solid(s, Db.get_data(), park):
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

func _open_chapter1(s: Dictionary) -> void:
	Chapters.open(s, 1)
	s.continuity.phase = "explore"
	s.continuity.engaged.clear()

func _copper(s: Dictionary) -> Dictionary:
	var u = Rules.unit(s, "world_foe_0")
	return u if u != null else {}

func _shell(s: Dictionary) -> Dictionary:
	var u = Rules.unit(s, "world_foe_1")
	return u if u != null else {}

func _sentries_tougher() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var drill: Dictionary = Rules.unit(s, Chapters.ID)
	var copper: Dictionary = _copper(s)
	var shell: Dictionary = _shell(s)
	check(copper != {} and shell != {} and drill != null, "新档有序章训练体、铜哨和甲壳哨")
	if copper == {} or shell == {} or drill == null:
		return
	check(copper.pos == Scenery.COPPER_AT and shell.pos == Scenery.SHELL_AT, "第一章铜哨和甲壳哨仍在中图原位")
	check(str(copper.get("tpl", "")) == "copper_sentry" and "copper_mail" in copper.equip, "铜哨仍穿真正的铜甲")
	check(str(shell.get("tpl", "")) == "shell_sentry" and "chitin" in shell.equip, "甲壳哨仍穿真正的甲壳")
	check(str(Db.get_data().equipment.copper_mail.get("material", "")) == "copper", "铜甲材质仍是铜")
	check(str(Db.get_data().equipment.chitin.get("material", "")) == "chitin", "甲壳材质仍是甲壳")
	check(int(Db.get_data().equipment.copper_mail.get("cover", {}).get("torso", 0)) > 0, "铜甲确实挡住躯干")
	check(int(Db.get_data().equipment.chitin.get("cover", {}).get("torso", 0)) > 0, "甲壳确实挡住躯干")
	check(Combat.armor(Db.get_data(), copper, "torso") > 0 and Combat.armor(Db.get_data(), shell, "torso") > 0, "开口前第一章护甲仍在挡")
	check(int(copper.hp) > int(drill.hp) and int(shell.hp) > int(drill.hp), "第一章哨兵生命高于序章训练体")
	check(Combat.stat(Db.get_data(), copper, "power") > Combat.stat(Db.get_data(), drill, "power"), "铜哨力量高于训练体")
	check(Combat.stat(Db.get_data(), shell, "power") > Combat.stat(Db.get_data(), drill, "power"), "甲壳哨力量高于训练体")
	check("guard_stance" in copper.skills and "guard_stance" in shell.skills, "第一章哨兵仍会格挡")
	Chapters.finish_opening_lesson(s)
	check(not "guard_stance" in drill.skills and drill.equip == [Chapters.PIECE], "训练体教学结束后仍只穿弱皮甲、不会格挡")

func _nearby_setups() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var db: Dictionary = Db.get_data()
	check(s.tiles[Scenery.COPPER_WET.y][Scenery.COPPER_WET.x].type == "puddle", "铜哨南侧有水洼")
	check(Board.dist(Scenery.COPPER_AT, Scenery.COPPER_WET) == 1, "铜哨水洼就在身旁")
	check(Board.solid(s, db, Scenery.COPPER_WALL) and Board.dist(Scenery.COPPER_WET, Scenery.COPPER_WALL) == 1, "水洼再往后就是可撞的墙")
	check(s.tiles[Scenery.SHELL_WET.y][Scenery.SHELL_WET.x].type == "puddle", "甲壳哨西侧有水洼")
	check(Board.dist(Scenery.SHELL_AT, Scenery.SHELL_WET) == 1, "甲壳哨水洼就在身旁")
	check(Board.solid(s, db, Scenery.SHELL_WALL) and Board.dist(Scenery.SHELL_AT, Scenery.SHELL_WALL) == 1, "甲壳哨东侧有可撞的墙")
	check(s.tiles[Scenery.HEARTH.y][Scenery.HEARTH.x].type == "wood", "甲壳哨东侧草丛里有木柴余火位")
	check("fire" in Board.tile_tags(s, db, Scenery.HEARTH), "余火位上埋着可用的火")
	check(Board.dist(Scenery.SHELL_AT, Scenery.HEARTH) == 2, "余火离甲壳哨够近，可绕墙过去")
	check(not Board.solid(s, db, Scenery.HEARTH), "余火格可走上去")
	var marks: Dictionary = Climate.marks(s)
	check(Scenery.COPPER_WET in marks.wet and Scenery.SHELL_WET in marks.wet, "新水洼标「湿」")
	check(not marks.has("volt") or marks.get("volt", []).is_empty(), "场上气候标记没有「电」")
	check(s.tiles[2][3].type == "puddle", "营地旁水洼还在")
	check(Board.solid(s, db, Vector2i(4, 2)), "营地旁的墙还在")
	check(Chapters.blocked(s, Vector2i(4, 9)) != "", "序章时裂隙仍被软门挡住")
	Chapters.open(s, 2)
	check(Chapters.blocked(s, Vector2i(4, 9)) == "", "第二章打开后可以走到入口")
	check(Zones.gate_at(s, Vector2i(4, 9)) != null, "入口仍只在(4,9)")
	check(Vector2i(4, 9) in Zones.gate_cells(s) and not Vector2i(4, 10) in Zones.gate_cells(s), "仍只把(4,9)标成裂隙")

func _copper_wet_strip_loop() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _copper(s)
	check("strike" in h.skills and h.skills.size() == 1, "走循环时开局仍只有重击")
	_open_chapter1(s)
	_park_others(s, foe)
	h.pos = Scenery.COPPER_AT
	h.facing = Vector2i.DOWN
	foe.pos = Scenery.COPPER_WET
	foe.facing = Vector2i.UP
	foe.broken = {}
	foe.dented = {}
	foe.st.erase("exposed")
	_tough(foe)
	_hold_foe(s, foe)
	Climate.ensure(s)
	_tick(s, p)
	check(Combat.has(s, foe, "wet") or (foe.get("gear_wet") is Dictionary and bool(foe.gear_wet.get("copper_mail", false))), "铜甲站在身旁水洼上会被打湿")
	check(Combat.armor(Db.get_data(), foe, "torso") > 0, "开口前铜甲仍在挡")
	Session.detect(s)
	Session.settle(s, p)
	var first: Dictionary = _strike(s, p, foe.pos)
	check(first.ok, "只用重击就能打湿铜甲")
	check(foe.get("dented", {}).has("copper_mail") or _has_tell(s, foe, "松"), "潮湿后这一击能把铜甲打松")
	check(Combat.has(s, foe, "exposed"), "潮湿后这一击能露出破绽")
	check(_has_tell(s, foe, "松") or _has_tell(s, foe, "破"), "场上能看见「松」或「破」")
	check(not foe.get("broken", {}).has("copper_mail"), "第一记空重击不会自动剥甲")
	check(not _has_tell(s, foe, "裸"), "还没剥掉时不标「裸」")
	check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "破绽走进原瞄准入口")
	var second: Dictionary = _strike(s, p, foe.pos, "torso", "outer")
	check(second.ok and foe.get("broken", {}).has("copper_mail"), "瞄准追击可以把铜甲剥掉")
	check(_has_text(second.ev, str(foe.id), "甲脱落了"), "甲脱落时场上有短报「甲脱落了」")
	check("torso" in Combat.bare_parts(Db.get_data(), foe), "甲落后躯干裸露")
	check(Combat.armor(Db.get_data(), foe, "torso") == 0, "裸露躯干失去这件铜甲的防护")
	check(_has_tell(s, foe, "裸"), "甲落后场上能看见「裸」")
	check(int(foe.hp) > 0, "剥甲本身不会直接处决第一章铜哨")
	foe.st.erase("exposed")
	check(_has_tell(s, foe, "裸") and not _has_tell(s, foe, "破"), "破绽结束后仍能看见「裸」")
	check("torso" in Combat.aim_parts(s, Db.get_data(), foe), "裸露躯干仍可进入原瞄准部位")
	check(Aim.should_aim(s, Db.get_data(), h, Db.get_data().skills.strike, foe), "裸露部位可进原处决瞄准")
	check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "甲落后下一次重击仍走进瞄准")
	h.pos = foe.pos + Vector2i.UP
	h.facing = Vector2i.DOWN
	var before := int(foe.hp)
	var third: Dictionary = _strike(s, p, foe.pos, "torso")
	check(third.ok and int(foe.hp) > 0 and int(foe.hp) < before, "再瞄准打裸露躯干会受伤，但不会自动处决")
	check(h.skills == ["strike"], "走完循环后仍没有新技能")

func _wet_lightning_on_copper() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	# 开局背包里已有铜匕首，只是还没装备；不赠新技能。
	p.equipped = [1, 2, 3]
	var s: Dictionary = pack.s
	Session.sync_build(s, p)
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _copper(s)
	check("strike" in h.skills and h.skills.size() == 1 and "copper_dagger" in h.equip, "装备铜匕首后仍然只会重击")
	_open_chapter1(s)
	_park_others(s, foe)
	h.pos = Scenery.COPPER_AT
	h.facing = Vector2i.DOWN
	foe.pos = Scenery.COPPER_WET
	foe.broken = {}
	foe.dented = {}
	_tough(foe)
	_hold_foe(s, foe)
	Climate.ensure(s)
	_tick(s, p)
	Session.detect(s)
	Session.settle(s, p)
	var ev: Dictionary = _strike(s, p, foe.pos)
	check(ev.ok, "铜刃仍可打到水洼上的铜哨")
	check(_has_text(ev.ev, str(foe.id), "刃上引雷") or ev.ev.any(func(e): return e is Dictionary and str(e.get("s", "")).contains("触电")), "湿加铜刃仍走原触电路线")
	# 学会雷击后，湿铜仍走触电，且不把水洼标成电。
	var learn: Dictionary = _fresh()
	var lp: Dictionary = learn.p
	lp.insight = 8
	check(Growth.command(lp, "study:magic_art") == "" and Growth.command(lp, "slot:magic_art") == "", "测试里可以另学雷击，不影响新档开局")
	var ls: Dictionary = Session.decode(lp.continuum)
	Session.sync_build(ls, lp)
	var lh: Dictionary = Rules.unit(ls, "hero")
	var lf: Dictionary = _copper(ls)
	_open_chapter1(ls)
	_park_others(ls, lf)
	lh.pos = Scenery.COPPER_AT
	lh.facing = Vector2i.DOWN
	lf.pos = Scenery.COPPER_WET
	_tough(lf)
	_hold_foe(ls, lf)
	Climate.ensure(ls)
	_tick(ls, lp)
	Session.detect(ls)
	Session.settle(ls, lp)
	lh.ready_at = Clock.time_of(ls)
	lh.acted = false
	var bolt: Dictionary = Session.apply(ls, lp, {"type": "skill", "id": "hero", "skill": "bolt", "target": lf.pos})
	check(bolt.ok and bolt.ev.any(func(e): return e is Dictionary and str(e.get("s", "")).contains("触电")), "湿铜甲仍可被雷击触电")
	var marks: Dictionary = Climate.marks(ls)
	check(not marks.has("volt") or marks.get("volt", []).is_empty(), "单纯潮湿仍不会标「电」")
	check(not Scenery.COPPER_WET in marks.get("volt", []), "水洼被雷打过也不会标成「电」")
	var preview: Dictionary = Climate.preview_marks(ls, Db.get_data(), [Scenery.COPPER_WET, Vector2i(3, 2)])
	check(not preview.has("volt") or preview.get("volt", []).is_empty(), "预览也不会把潮湿或被蒸发的水洼标成电")

func _shell_wall_strip_loop() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _shell(s)
	check(h.skills == ["strike"], "打甲壳哨时开局仍只有重击")
	_open_chapter1(s)
	_park_others(s, foe)
	# 从西侧水洼助跑/站打，把轻甲壳推进东侧墙。
	foe.pos = Scenery.SHELL_AT
	foe.facing = Vector2i.LEFT
	foe.broken = {}
	foe.dented = {}
	foe.st.erase("exposed")
	_tough(foe)
	_hold_foe(s, foe)
	h.pos = Scenery.SHELL_WET
	h.facing = Vector2i.RIGHT
	Session.detect(s)
	Session.settle(s, p)
	var push: Dictionary = _strike(s, p, foe.pos)
	check(push.ok, "只用重击就能把甲壳哨推向旁边的墙")
	if not Combat.has(s, foe, "exposed"):
		h.pos = foe.pos + Vector2i.LEFT
		h.facing = Vector2i.RIGHT
		push = _strike(s, p, foe.pos)
	check(Combat.has(s, foe, "exposed"), "撞墙后出现破绽")
	check(foe.get("dented", {}).has("chitin") or _has_tell(s, foe, "松"), "撞墙这一击能把甲壳打松")
	check(_has_tell(s, foe, "破") and (_has_tell(s, foe, "松") or foe.get("dented", {}).has("chitin")), "撞墙后能看见破绽和松动")
	check(not foe.get("broken", {}).has("chitin"), "撞墙的空重击不会自动剥甲")
	check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "撞墙破绽走进原瞄准入口")
	h.pos = foe.pos + Vector2i.LEFT
	h.facing = Vector2i.RIGHT
	var follow: Dictionary = _strike(s, p, foe.pos, "torso", "outer")
	check(follow.ok and foe.get("broken", {}).has("chitin"), "撞墙开口后可以瞄准把甲壳剥掉")
	check(_has_text(follow.ev, str(foe.id), "甲脱落了"), "甲壳脱落时也有短报「甲脱落了」")
	check(int(foe.hp) > 0 and "torso" in Combat.bare_parts(Db.get_data(), foe) and _has_tell(s, foe, "裸"), "剥掉甲壳后躯干标「裸」")
	check(Combat.armor(Db.get_data(), foe, "torso") == 0, "裸露躯干失去这件甲壳的防护")
	foe.st.erase("exposed")
	check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "甲落后下一次重击仍走进瞄准")
	check(Aim.should_aim(s, Db.get_data(), h, Db.get_data().skills.strike, foe), "裸露部位可进原处决瞄准")

func _hearth_burns_shell() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = _shell(s)
	_open_chapter1(s)
	_park_others(s, foe)
	check("fire" in Board.tile_tags(s, Db.get_data(), Scenery.HEARTH), "绕到余火格时火还在")
	h.pos = Vector2i(16, 3)
	h.facing = Vector2i.DOWN
	foe.pos = Scenery.HEARTH
	foe.broken = {}
	foe.dented = {}
	foe.st.erase("burning")
	_tough(foe)
	_hold_foe(s, foe)
	var ev: Array = []
	Combat.enter_cell(s, Db.get_data(), ev, foe)
	check(ev.any(func(e): return e is Dictionary and str(e.get("s", "")).contains("甲壳怕火")) or foe.get("dented", {}).has("chitin") or Combat.has(s, foe, "burning"), "甲壳踏进余火会被火打到")
	check(h.skills == ["strike"], "用余火时仍然不必另学火焰")

func _drill_first_strip_holds() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	_park_others(s, pro)
	h.pos = Vector2i(3, 3)
	h.facing = Vector2i.UP
	pro.pos = Vector2i(3, 2)
	Chapters.finish_opening_lesson(s)
	pro.broken = {}
	pro.dented = {}
	pro.hp = int(pro.get("max_hp", 11))
	Climate.ensure(s)
	_tick(s, p)
	var first: Dictionary = _strike(s, p, pro.pos)
	check(first.ok and int(pro.hp) > 0, "满血时仍可用重击把序章湿甲打松")
	var second: Dictionary = _strike(s, p, pro.pos, "torso", "outer")
	check(second.ok and pro.get("broken", {}).has(Chapters.PIECE), "瞄准可以把序章弱甲剥掉")
	check(int(pro.hp) > 0 and _has_tell(s, pro, "裸"), "v18：第一次剥甲露出部位时训练体不会被这一击打死")
	check(not second.ev.any(func(e): return e is Dictionary and str(e.get("t", "")) == "death" and str(e.get("id", "")) == Chapters.ID), "第一次剥甲不会写下训练体死亡")

func _chapter1_has_no_strip_courtesy() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var foe: Dictionary = _copper(s)
	foe.hp = 0
	foe.broken = {"copper_mail": true}
	var ev: Array = [{"t": "shatter", "id": foe.id, "bare": ["torso"]}, {"t": "death", "id": foe.id}]
	s.over = "win"
	Chapters.hold_first_strip(s, ev)
	check(int(foe.hp) <= 0, "第一次剥甲优待不会把已死的第一章铜哨救活")
	check(ev.any(func(e): return e is Dictionary and str(e.get("t", "")) == "death" and str(e.get("id", "")) == foe.id), "也不会抹掉第一章铜哨的死亡")
	check(str(s.get("over", "")) == "win", "也不会清掉这一次击倒")
	var shell: Dictionary = _shell(s)
	shell.hp = 0
	shell.broken = {"chitin": true}
	var ev2: Array = [{"t": "shatter", "id": shell.id, "bare": ["torso"]}, {"t": "death", "id": shell.id}]
	Chapters.hold_first_strip(s, ev2)
	check(int(shell.hp) <= 0 and ev2.any(func(e): return e is Dictionary and str(e.get("t", "")) == "death"), "甲壳哨同样没有剥甲不死的优待")

func _wet_never_marked_volt() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var copper: Dictionary = _copper(s)
	copper.pos = Scenery.COPPER_WET
	Climate.ensure(s)
	Climate.soak(s)
	var marks: Dictionary = Climate.marks(s)
	check(Scenery.COPPER_WET in marks.wet and Scenery.SHELL_WET in marks.wet, "布置出的水洼标「湿」")
	check(not marks.has("volt") or marks.get("volt", []).is_empty(), "气候标记里没有电")
	check(_has_tell(s, copper, "湿") and not _has_tell(s, copper, "电"), "湿铜甲标「湿」而不标「电」")
	var preview: Dictionary = Climate.preview_marks(s, Db.get_data(), [Scenery.COPPER_WET, Scenery.SHELL_WET, Vector2i(3, 2)])
	check(Scenery.COPPER_WET in preview.wet, "预览里新水洼也标「湿」")
	check(not preview.has("volt") or preview.get("volt", []).is_empty(), "预览也不会把潮湿标成电")

func _old_saves() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var copper: Dictionary = _copper(s)
	var shell: Dictionary = _shell(s)
	var copper_hp := int(copper.hp)
	var shell_hp := int(shell.hp)
	# 模拟旧湿地档：第一章格子还是改之前的空地/草，哨兵还活着。
	s.tiles[Scenery.COPPER_WET.y][Scenery.COPPER_WET.x] = {"type": "floor", "st": {}, "heat": 0, "damp": 0}
	s.tiles[Scenery.SHELL_WET.y][Scenery.SHELL_WET.x] = {"type": "grass", "st": {}, "heat": 0, "damp": 0}
	s.tiles[Scenery.SHELL_WALL.y][Scenery.SHELL_WALL.x] = {"type": "grass", "st": {}, "heat": 0, "damp": 0}
	s.tiles[Scenery.HEARTH.y][Scenery.HEARTH.x] = {"type": "grass", "st": {}, "heat": 0, "damp": 0}
	p.continuum = Session.encode(s)
	var loaded_world: Dictionary = Session.decode(p.continuum)
	check(loaded_world.tiles[Scenery.COPPER_WET.y][Scenery.COPPER_WET.x].type == "floor", "读档本身不改格子")
	Session.sync_build(loaded_world, p)
	check(Session.valid(loaded_world), "补地形后旧湿地档仍有效")
	var lc: Dictionary = Rules.unit(loaded_world, "world_foe_0")
	var ls: Dictionary = Rules.unit(loaded_world, "world_foe_1")
	check(lc != null and ls != null and int(lc.hp) == copper_hp and int(ls.hp) == shell_hp, "活着的第一章哨兵保留，不重刷")
	check(lc.pos == copper.pos and ls.pos == shell.pos, "旧档里的哨兵位置不变")
	check(loaded_world.tiles[Scenery.COPPER_WET.y][Scenery.COPPER_WET.x].type == "puddle", "旧湿地会补上铜哨旁的水洼")
	check(loaded_world.tiles[Scenery.SHELL_WET.y][Scenery.SHELL_WET.x].type == "puddle", "旧湿地会补上甲壳旁的水洼")
	check(loaded_world.tiles[Scenery.SHELL_WALL.y][Scenery.SHELL_WALL.x].type == "wall", "旧湿地会补上甲壳旁的墙")
	check("fire" in Board.tile_tags(loaded_world, Db.get_data(), Scenery.HEARTH), "旧湿地会点着埋着的余火")
	# 玩家已经改过的格子不覆盖；站人的墙位不补墙。
	var busy: Dictionary = _fresh()
	var bs: Dictionary = busy.s
	var bp: Dictionary = busy.p
	bs.tiles[Scenery.SHELL_WET.y][Scenery.SHELL_WET.x].type = "dirt"
	var hero: Dictionary = Rules.unit(bs, "hero")
	var wall_spot := Scenery.SHELL_WALL
	Rules.unit(bs, "world_foe_1").pos = Vector2i(14, 3)
	hero.pos = wall_spot
	bs.tiles[wall_spot.y][wall_spot.x] = {"type": "grass", "st": {}, "heat": 0, "damp": 0}
	Scenery.ensure_field(bs)
	check(bs.tiles[Scenery.SHELL_WET.y][Scenery.SHELL_WET.x].type == "dirt", "已经改过的格子不会被覆盖")
	check(bs.tiles[wall_spot.y][wall_spot.x].type != "wall", "有人站着时不把格子改成墙")
	check(Rules.unit(bs, "hero").pos == wall_spot and Session.valid(bs), "补地形不会把人卡进墙里")
	# 已有夹具：没有 scenery 的旧图不换，也不补出挡路的第一章敌人。
	var raw := FileAccess.get_file_as_string("res://tests/fixtures/v4_exact_profile.json")
	var old: Dictionary = JSON.parse_string(raw)
	check(Growth.validate(old) and old.schema == 4, "既有 schema4 夹具仍通过校验")
	var world: Dictionary = Session.decode(old.continuum)
	Session.sync_build(world, old)
	check(Session.valid(world) and Rules.unit(world, Chapters.ID) == null, "既有夹具没有序章单位，也不会补兵")
	check(Chapters.current(world) == 2, "既有夹具不挡路")
	check(not world.has("scenery") or str(world.get("scenery", "")) != "", "夹具读档后仍可校验")
	var missing := Growth.fresh()
	var ms: Dictionary = Session.decode(missing.continuum)
	ms.units = ms.units.filter(func(u): return u.id != "world_foe_0" and u.id != "world_foe_1" and u.id != Chapters.ID)
	missing.continuum = Session.encode(ms)
	var again: Dictionary = Session.decode(missing.continuum)
	Session.sync_build(again, missing)
	check(Rules.unit(again, "world_foe_0") == null and Rules.unit(again, "world_foe_1") == null, "没有第一章哨兵的旧档不会突然补出一个挡路敌人")

func _soft_gate_and_rest() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	check(Chapters.current(s) == 0, "新档仍从序章开始")
	h.pos = Vector2i(5, 3)
	h.acted = false
	h.spent_move = 0
	h.ready_at = Clock.time_of(s)
	var blocked := Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(6, 3)]})
	check(not blocked.ok and str(blocked.get("why", "")).contains("训练体"), "序章不能走进第一章")
	Chapters.open(s, 1)
	h.acted = false
	h.spent_move = 0
	h.moved = false
	h.ready_at = Clock.time_of(s)
	check(Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(6, 3)]}).ok, "第一章可以走进中图")
	h.pos = Vector2i(4, 10)
	h.acted = false
	h.spent_move = 0
	h.moved = false
	h.ready_at = Clock.time_of(s)
	var rift := Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(4, 9)]})
	check(not rift.ok and str(rift.get("why", "")).contains("铜哨"), "第一章不能进裂隙")
	# 营地休整仍忽略训练体，且近处若有第一章活敌则不能休整。
	var rest_pack: Dictionary = _fresh()
	var rp: Dictionary = rest_pack.p
	var rs: Dictionary = rest_pack.s
	var rh: Dictionary = Rules.unit(rs, "hero")
	rh.pos = Session.HOME
	rh.hp = maxi(int(rh.max_hp) - 4, 1)
	check(Session.restable(rs, rh.pos), "营地旁有训练体时仍可休整")
	var why := Session.rest(rs, rp)
	check(why == "" and int(rh.hp) == int(rh.max_hp), "休整会回满，且不被训练体打断")
	var busy: Dictionary = _fresh()
	var bps: Dictionary = busy.s
	var bh: Dictionary = Rules.unit(bps, "hero")
	Chapters.open(bps, 1)
	bh.pos = Session.HOME
	var copper: Dictionary = _copper(bps)
	copper.pos = Vector2i(5, 3)
	check(Board.dist(copper.pos, Session.HOME) <= 6, "把铜哨拉到营地附近")
	check(not Session.restable(bps, bh.pos), "营地 6 格内有活着的第一章敌人时不能休整")

func _starting_skills() -> void:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	var h: Dictionary = Rules.unit(s, "hero")
	check("strike" in h.skills and h.skills.size() == 1, "新档开局只有重击")
	check(Skills.actions(p) == ["strike"], "新档技能列表只有重击")
	check(p.marks.is_empty(), "新档不赠送导师技能")
	check(p.schema == 4, "schema 仍是 4")
