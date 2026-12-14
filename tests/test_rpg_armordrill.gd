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
const Spawn = preload("res://core/spawn.gd")
const Zones = preload("res://rpg/zones.gd")
const Scenery = preload("res://rpg/scenery.gd")
const Db = preload("res://core/db.gd")

const PUDDLE := Vector2i(3, 2)
const CAMP_WALL := Vector2i(4, 2)
const DRILL_WALL := Vector2i(3, 7)
const DRILL_SIDE := Vector2i(1, 6)

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1

func _init() -> void:
	_fresh_drill()
	_weaker_than_sentry()
	_wet_strip_loop()
	_wall_knock_loosen()
	_full_hp_strip_window()
	_full_hp_wall_window()
	_rest_ignores_drill()
	_soft_gate()
	_old_saves()
	_starting_skills()
	_tells_and_rift()
	_solo_two_turns()
	_pair_faster()
	print("RPG ARMORDRILL " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func _fresh() -> Dictionary:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	Climate.ensure(s)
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

func _tells_of(s: Dictionary, u: Dictionary) -> Array:
	return Climate.unit_tells(s, u)

func _has_tell(s: Dictionary, u: Dictionary, word: String) -> bool:
	for mark in _tells_of(s, u):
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
	var park := Vector2i(16, 1)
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

func _fresh_drill() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var pro = Rules.unit(s, Chapters.ID)
	check(pro != null and pro.pos == Chapters.POS and pro.hp > 0, "新档在(2,7)生成训练体")
	check(pro.tpl == Chapters.TPL and pro.race == "human" and pro.name == "训练体", "训练体是人形训练靶")
	check(Chapters.is_opening(pro) and pro.equip.is_empty(), "新档训练体先不穿甲")
	check(Combat.has(s, pro, "exposed"), "开局浑身都是破绽")
	var hero: Dictionary = Rules.unit(s, "hero")
	check(Aim.should_aim(s, Db.get_data(), hero, Db.get_data().skills.strike, pro), "开局就能进瞄准追击")
	check(not Controls.followup_aim(s, hero, "strike", pro.pos).is_empty(), "开局重击走进原瞄准入口")
	Chapters.finish_opening_lesson(s)
	check(pro.tpl == Chapters.TPL and pro.race == "human" and pro.name == "训练体", "追击教学结束后仍是人形训练体")
	check(pro.equip == [Chapters.PIECE] and pro.equip.size() == 1, "第一次瞄准教学后才穿上一件弱甲")
	check(str(Db.get_data().equipment[Chapters.PIECE].get("material", "")) == "leather", "这件甲是已有的皮甲")
	check(int(Db.get_data().equipment[Chapters.PIECE].get("cover", {}).get("torso", 0)) > 0, "皮甲确实挡住躯干")
	check(pro.skills == ["strike"] and not "guard_stance" in pro.skills, "训练体只会重击，没有格挡")
	check(Board.dist(pro.pos, Session.HOME) <= 5, "训练体靠近营地")
	check(s.tiles[PUDDLE.y][PUDDLE.x].type == "puddle", "营地旁仍有水洼")
	check(Board.solid(s, Db.get_data(), CAMP_WALL), "营地旁仍有墙")
	check(Board.solid(s, Db.get_data(), DRILL_WALL) and Board.dist(pro.pos, DRILL_WALL) == 1, "训练体身旁就有墙，可供撞墙")
	check(not Board.solid(s, Db.get_data(), DRILL_SIDE) and s.tiles[DRILL_SIDE.y][DRILL_SIDE.x].type == "floor", "训练体西侧可以绕路")
	check(Chapters.current(s) == 0 and Chapters.title(s) == "序章", "新档从序章开始")
	check(not Combat.partless(Db.get_data(), pro), "训练体有部位，甲落后能露出要害")

func _weaker_than_sentry() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	Chapters.finish_opening_lesson(s)
	var drill: Dictionary = Rules.unit(s, Chapters.ID)
	var copper: Dictionary = Spawn.spawn(s, Db.get_data(), "copper_sentry", Vector2i(17, 1))
	var shell: Dictionary = Spawn.spawn(s, Db.get_data(), "shell_sentry", Vector2i(16, 1))
	check(int(drill.hp) < int(copper.hp) and int(drill.max_hp) < int(copper.max_hp), "训练体HP低于铜哨")
	check(int(drill.hp) < int(shell.hp) and int(drill.max_hp) < int(shell.max_hp), "训练体HP低于甲壳哨")
	check(Combat.stat(Db.get_data(), drill, "power") < Combat.stat(Db.get_data(), copper, "power"), "训练体力量低于铜哨")
	check(Combat.stat(Db.get_data(), drill, "power") < Combat.stat(Db.get_data(), shell, "power"), "训练体力量低于甲壳哨")
	check(not "copper_mail" in drill.equip and not "chitin" in drill.equip, "训练体没有铜甲或甲壳整套")
	check(drill.equip.size() == 1 and copper.equip.size() >= 1, "训练体只有一件弱甲")
	check("guard_stance" in copper.skills and "guard_stance" in shell.skills and not "guard_stance" in drill.skills, "铜哨和壳哨会格挡，训练体不会")
	s.units.erase(copper)
	s.units.erase(shell)

func _wet_strip_loop() -> void:
	var pack: Dictionary = _fresh()
	Chapters.finish_opening_lesson(pack.s)
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	_park_others(s, pro)
	h.pos = Vector2i(3, 3)
	h.facing = Vector2i.UP
	pro.pos = PUDDLE
	pro.facing = Vector2i.DOWN
	pro.broken = {}
	pro.dented = {}
	_tough(pro)
	Climate.ensure(s)
	_tick(s, p)
	check(Combat.has(s, pro, "wet") or (pro.get("gear_wet") is Dictionary and bool(pro.gear_wet.get(Chapters.PIECE, false))), "皮甲站在序章水洼上会被打湿")
	check(Combat.armor(Db.get_data(), pro, "torso") > 0, "开口前皮甲仍在挡")
	var first: Dictionary = _strike(s, p, pro.pos)
	check(first.ok, "水洼上可用重击开打")
	check(pro.get("dented", {}).has(Chapters.PIECE) or _has_tell(s, pro, "松"), "潮湿后这一击能把弱甲打松")
	check(Combat.has(s, pro, "exposed"), "潮湿后这一击能露出破绽")
	check(_has_tell(s, pro, "松") or _has_tell(s, pro, "破"), "场上能看见「松」或「破」")
	check(not pro.get("broken", {}).has(Chapters.PIECE), "第一记空重击不会自动剥甲")
	check(not _has_tell(s, pro, "裸"), "还没剥掉时不标「裸」")
	check(not Controls.followup_aim(s, h, "strike", pro.pos).is_empty(), "破绽走进原瞄准入口")
	check(s.tiles[PUDDLE.y][PUDDLE.x].type == "puddle", "这一击不会把序章水洼打没")
	var second: Dictionary = _strike(s, p, pro.pos, "torso", "outer")
	check(second.ok and pro.get("broken", {}).has(Chapters.PIECE), "瞄准追击可以把这件弱甲剥掉")
	check(_has_text(second.ev, str(pro.id), "甲脱落了"), "甲脱落时场上有短报「甲脱落了」")
	check("torso" in Combat.bare_parts(Db.get_data(), pro), "甲落后躯干裸露")
	check(Combat.armor(Db.get_data(), pro, "torso") == 0, "裸露躯干失去这件甲的防护")
	check(_has_tell(s, pro, "裸"), "甲落后场上能看见「裸」")
	check(int(pro.hp) > 0, "剥甲本身不会直接处决")
	pro.st.erase("exposed")
	check(not Combat.has(s, pro, "exposed"), "临时破绽已经结束")
	check(_has_tell(s, pro, "裸") and not _has_tell(s, pro, "破"), "破绽结束后仍能看见「裸」")
	check("torso" in Combat.aim_parts(s, Db.get_data(), pro), "裸露躯干仍可进入原瞄准部位")
	check(Aim.should_aim(s, Db.get_data(), h, Db.get_data().skills.strike, pro), "裸露部位可进原处决瞄准")
	check(not Controls.followup_aim(s, h, "strike", pro.pos).is_empty(), "甲落后下一次重击仍走进瞄准")
	h.pos = pro.pos + Vector2i.DOWN
	h.facing = Vector2i.UP
	var before := int(pro.hp)
	var third: Dictionary = _strike(s, p, pro.pos, "torso")
	check(third.ok and int(pro.hp) > 0 and int(pro.hp) < before, "再追打裸露躯干会受伤，但不会自动处决")

func _wall_knock_loosen() -> void:
	var pack: Dictionary = _fresh()
	Chapters.finish_opening_lesson(pack.s)
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	_park_others(s, pro)
	check(Board.solid(s, Db.get_data(), DRILL_WALL), "训练体旁的墙还在")
	h.pos = Vector2i(1, 7)
	h.facing = Vector2i.RIGHT
	pro.pos = Chapters.POS
	pro.facing = Vector2i.LEFT
	pro.broken = {}
	pro.dented = {}
	pro.st.erase("exposed")
	_tough(pro)
	Session.detect(s)
	Session.settle(s, p)
	var push: Dictionary = _strike(s, p, pro.pos)
	check(push.ok, "可以从身旁把训练体推向墙壁")
	if not Combat.has(s, pro, "exposed"):
		h.pos = pro.pos + Vector2i.LEFT
		h.facing = Vector2i.RIGHT
		push = _strike(s, p, pro.pos)
	check(Combat.has(s, pro, "exposed"), "撞墙后出现破绽")
	check(pro.get("dented", {}).has(Chapters.PIECE) or _has_tell(s, pro, "松"), "撞墙这一击能把弱甲打松")
	check(_has_tell(s, pro, "破") and (_has_tell(s, pro, "松") or pro.get("dented", {}).has(Chapters.PIECE)), "撞墙后能看见破绽和松动")
	check(not pro.get("broken", {}).has(Chapters.PIECE), "撞墙的空重击不会自动剥甲")
	check(not Controls.followup_aim(s, h, "strike", pro.pos).is_empty(), "撞墙破绽走进原瞄准入口")
	h.pos = pro.pos + Vector2i.LEFT
	h.facing = Vector2i.RIGHT
	var follow: Dictionary = _strike(s, p, pro.pos, "torso", "outer")
	check(follow.ok and pro.get("broken", {}).has(Chapters.PIECE), "撞墙开口后可以瞄准把甲剥掉")
	check(int(pro.hp) > 0 and "torso" in Combat.bare_parts(Db.get_data(), pro) and _has_tell(s, pro, "裸"), "撞墙剥甲后躯干标「裸」")

func _full_hp_strip_window() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	Chapters.finish_opening_lesson(s)
	var h: Dictionary = Rules.unit(s, "hero")
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	var copper: Dictionary = Spawn.spawn(s, Db.get_data(), "copper_sentry", Vector2i(17, 1))
	var shell: Dictionary = Spawn.spawn(s, Db.get_data(), "shell_sentry", Vector2i(16, 1))
	check(int(pro.hp) == int(pro.max_hp) and int(pro.hp) < int(copper.hp) and int(pro.hp) < int(shell.hp), "满血训练体仍低于铜哨和壳哨的HP")
	check(Combat.stat(Db.get_data(), pro, "power") < Combat.stat(Db.get_data(), copper, "power"), "训练体力量仍低于铜哨")
	check(pro.equip == [Chapters.PIECE] and not "copper_mail" in pro.equip and not "chitin" in pro.equip, "训练体仍是一件皮甲，不是铜甲或甲壳")
	check("guard_stance" in copper.skills and not "guard_stance" in pro.skills, "训练体仍然不会格挡")
	s.units.erase(copper)
	s.units.erase(shell)
	_park_others(s, pro)
	var start_hp := int(pro.hp)
	h.pos = Vector2i(3, 3)
	h.facing = Vector2i.UP
	pro.pos = PUDDLE
	pro.facing = Vector2i.DOWN
	pro.broken = {}
	pro.dented = {}
	Climate.ensure(s)
	_tick(s, p)
	check(int(pro.hp) == start_hp, "布置水洼不会改训练体的满血")
	var first: Dictionary = _strike(s, p, pro.pos)
	check(first.ok, "满血时仍可用重击把湿甲打松")
	check(pro.get("dented", {}).has(Chapters.PIECE) or _has_tell(s, pro, "松"), "满血湿击仍能把弱甲打松")
	check(Combat.has(s, pro, "exposed"), "满血湿击仍能露出破绽")
	check(not pro.get("broken", {}).has(Chapters.PIECE), "第一记空重击仍不会自动剥甲")
	check(int(pro.hp) > 0, "打松这一击还不会结束教学")
	h.pos = pro.pos + Vector2i.DOWN
	h.facing = Vector2i.UP
	var second: Dictionary = _strike(s, p, pro.pos, "torso", "outer")
	check(second.ok and pro.get("broken", {}).has(Chapters.PIECE), "瞄准追击仍可剥掉这件弱甲")
	check(int(pro.hp) >= 1, "第一次成功剥甲露出部位时，满血训练体至少留 1 血")
	check(not _has_death(second.ev, str(pro.id)), "第一次剥甲命中不会把训练体结算为死亡")
	check(_has_text(second.ev, str(pro.id), "甲脱落了"), "甲脱落时场上仍有短报「甲脱落了」")
	check("torso" in Combat.bare_parts(Db.get_data(), pro) and _has_tell(s, pro, "裸"), "剥甲后躯干标「裸」")
	check(not Controls.followup_aim(s, h, "strike", pro.pos).is_empty(), "「裸」出现后下一次重击仍走进瞄准")
	check(Aim.should_aim(s, Db.get_data(), h, Db.get_data().skills.strike, pro), "裸露躯干可进原瞄准窗口")
	h.pos = pro.pos + Vector2i.DOWN
	h.facing = Vector2i.UP
	var third: Dictionary = _strike(s, p, pro.pos, "torso")
	check(third.ok and int(pro.hp) <= 0, "再瞄准打裸露躯干可以击败训练体")
	check(_has_death(third.ev, str(pro.id)) or int(pro.hp) <= 0, "后续追击可以正常打死训练体")
	Session.settle(s, p)
	check(Chapters.current(s) == 1, "打倒训练体后软门仍会打开")


func _full_hp_wall_window() -> void:
	var pack: Dictionary = _fresh()
	Chapters.finish_opening_lesson(pack.s)
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	_park_others(s, pro)
	check(int(pro.hp) == int(pro.max_hp) and int(pro.hp) > 0, "撞墙教学也从满血开始")
	check(Board.solid(s, Db.get_data(), DRILL_WALL), "训练体旁的墙还在")
	h.pos = Vector2i(1, 7)
	h.facing = Vector2i.RIGHT
	pro.pos = Chapters.POS
	pro.facing = Vector2i.LEFT
	pro.broken = {}
	pro.dented = {}
	pro.st.erase("exposed")
	Session.detect(s)
	Session.settle(s, p)
	var push: Dictionary = _strike(s, p, pro.pos)
	check(push.ok, "满血时仍可把训练体推向墙壁")
	if not Combat.has(s, pro, "exposed"):
		h.pos = pro.pos + Vector2i.LEFT
		h.facing = Vector2i.RIGHT
		push = _strike(s, p, pro.pos)
	check(Combat.has(s, pro, "exposed"), "满血撞墙后出现破绽")
	check(pro.get("dented", {}).has(Chapters.PIECE) or _has_tell(s, pro, "松"), "满血撞墙仍能把弱甲打松")
	check(not pro.get("broken", {}).has(Chapters.PIECE), "撞墙的空重击仍不会自动剥甲")
	check(int(pro.hp) > 0, "撞墙打松还不会结束教学")
	h.pos = pro.pos + Vector2i.LEFT
	h.facing = Vector2i.RIGHT
	var follow: Dictionary = _strike(s, p, pro.pos, "torso", "outer")
	check(follow.ok and pro.get("broken", {}).has(Chapters.PIECE), "撞墙开口后可以瞄准把甲剥掉")
	check(int(pro.hp) >= 1, "含撞墙与重伤扣上限的第一次剥甲，仍至少留 1 血")
	check(not _has_death(follow.ev, str(pro.id)), "第一次剥甲加上撞墙伤害也不会结算死亡")
	check("torso" in Combat.bare_parts(Db.get_data(), pro) and _has_tell(s, pro, "裸"), "撞墙剥甲后躯干仍标「裸」")
	check(not Controls.followup_aim(s, h, "strike", pro.pos).is_empty(), "撞墙剥甲后仍可走进瞄准打裸露躯干")
	h.pos = pro.pos + Vector2i.LEFT
	h.facing = Vector2i.RIGHT
	var finish: Dictionary = _strike(s, p, pro.pos, "torso")
	check(finish.ok and int(pro.hp) <= 0, "撞墙教学里，再打裸露部位也可以击败训练体")


func _has_death(ev: Array, uid: String) -> bool:
	for e in ev:
		if e is Dictionary and e.get("t") == "death" and str(e.get("id", "")) == uid:
			return true
	return false


func _rest_ignores_drill() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	check(pro != null and pro.hp > 0 and Board.dist(pro.pos, Session.HOME) <= 6, "训练体活着且在营地六格内")
	h.pos = Session.HOME
	h.acted = false
	s.continuity.phase = "explore"
	s.continuity.engaged.clear()
	check(Session.restable(s, h.pos), "营地休整会忽略序章训练体")
	check(Session.rest_cells(s).has(Session.HOME), "训练体活着时营地格仍可休整")
	var why := Session.rest(s, p)
	check(why == "", "训练体活着时仍可在营地休整")
	check(pro.hp > 0 and Chapters.current(s) == 0, "休整不会清掉训练体或提前结束序章")

func _soft_gate() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	h.pos = Vector2i(5, 3)
	h.acted = false
	h.spent_move = 0
	h.ready_at = Clock.time_of(s)
	var blocked := Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(6, 3)]})
	check(not blocked.ok and str(blocked.get("why", "")).contains("训练体"), "没打倒训练体时不能走进第一章")
	Rules.unit(s, Chapters.ID).hp = 0
	Session.settle(s, p)
	check(Chapters.current(s) == 1, "打倒训练体后序章结束")
	h.pos = Vector2i(5, 3)
	h.acted = false
	h.spent_move = 0
	h.ready_at = Clock.time_of(s)
	check(Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(6, 3)]}).ok, "序章结束后可以走进第一章")

func _old_saves() -> void:
	# 旧档没有序章单位：同步后仍不补兵。
	var missing := Growth.fresh()
	var ms: Dictionary = Session.decode(missing.continuum)
	ms.units = ms.units.filter(func(u): return u.id != Chapters.ID)
	missing.continuum = Session.encode(ms)
	check(Session.valid(ms) and Growth.validate(missing), "去掉序章单位的旧形状仍有效")
	var loaded_missing: Dictionary = Session.decode(missing.continuum)
	Session.sync_build(loaded_missing, missing)
	check(Rules.unit(loaded_missing, Chapters.ID) == null, "没有序章单位的旧档不会突然补出一个挡路敌人")
	check(Chapters.current(loaded_missing) == 2 and not Chapters.has_track(loaded_missing), "没有序章单位的旧档不设软门")
	# 已经清过序章的旧档：死掉的无甲史莱姆不会复活。
	var cleared := Growth.fresh()
	var cs: Dictionary = Session.decode(cleared.continuum)
	var dead: Dictionary = Rules.unit(cs, Chapters.ID)
	dead.tpl = "slime_small"
	dead.race = "slime_small"
	dead.equip = []
	dead.hp = 0
	cleared.continuum = Session.encode(cs)
	var loaded_cleared: Dictionary = Session.decode(cleared.continuum)
	Session.sync_build(loaded_cleared, cleared)
	var after_clear = Rules.unit(loaded_cleared, Chapters.ID)
	check(after_clear != null and int(after_clear.hp) <= 0, "已清序章的旧档不会重生训练体")
	check(Chapters.current(loaded_cleared) == 1, "已清序章的旧档仍停在第一章")
	# 进行中的无甲史莱姆：安全换上弱甲，不另补一只。
	var mid := Growth.fresh()
	var mid_s: Dictionary = Session.decode(mid.continuum)
	var slime: Dictionary = Rules.unit(mid_s, Chapters.ID)
	slime.tpl = "slime_small"
	slime.race = "slime_small"
	slime.equip = []
	slime.hp = maxi(int(slime.hp) - 2, 1)
	var kept_hp: int = int(slime.hp)
	mid.continuum = Session.encode(mid_s)
	var loaded_mid: Dictionary = Session.decode(mid.continuum)
	Session.sync_build(loaded_mid, mid)
	var upgraded = Rules.unit(loaded_mid, Chapters.ID)
	var extras := 0
	for u in loaded_mid.units:
		if u is Dictionary and str(u.get("id", "")) == Chapters.ID:
			extras += 1
	check(upgraded != null and extras == 1, "进行中的序章旧档仍只有一只训练体")
	check(upgraded.tpl == Chapters.TPL and upgraded.equip == [Chapters.PIECE] and int(upgraded.hp) == kept_hp, "活着的无甲史莱姆会安全换上弱甲，不改当前血量")
	check(Chapters.current(loaded_mid) == 0, "换甲后仍停在序章")
	# 既有 schema4 夹具。
	var raw := FileAccess.get_file_as_string("res://tests/fixtures/v4_exact_profile.json")
	var old: Dictionary = JSON.parse_string(raw)
	check(Growth.validate(old) and old.schema == 4, "既有 schema4 夹具仍通过校验")
	var world: Dictionary = Session.decode(old.continuum)
	Session.sync_build(world, old)
	check(Session.valid(world) and Rules.unit(world, Chapters.ID) == null, "既有夹具没有序章单位，也不会补兵")
	check(Chapters.current(world) == 2, "既有夹具不挡路")
	check(Store.save_profile(missing) == OK, "没有序章单位的旧形状可保存")
	var stored := Store.load_profile()
	check(stored.ok and Growth.validate(stored.profile), "没有序章单位的旧形状可载入")
	var stored_world: Dictionary = Session.decode(stored.profile.continuum)
	Session.sync_build(stored_world, stored.profile)
	check(Rules.unit(stored_world, Chapters.ID) == null, "载入后仍不会补出一个挡路敌人")

func _starting_skills() -> void:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	var h: Dictionary = Rules.unit(s, "hero")
	check("strike" in h.skills and h.skills.size() == 1, "新档开局只有重击")
	check(Skills.actions(p) == ["strike"], "新档技能列表只有重击")
	check(p.marks.is_empty(), "新档不赠送导师技能")

func _tells_and_rift() -> void:
	# v16 场上短标：完好甲不标「裸」；湿甲标「湿」而不标「电」。
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	Chapters.finish_opening_lesson(s)
	check(not _has_tell(s, pro, "裸") and Combat.bare_parts(Db.get_data(), pro).is_empty(), "完好弱甲不标「裸」")
	h.pos = Vector2i(3, 3)
	h.facing = Vector2i.UP
	pro.pos = PUDDLE
	Climate.ensure(s)
	_tick(s, p)
	check(_has_tell(s, pro, "湿") and not _has_tell(s, pro, "电"), "湿甲仍标「湿」，单纯潮湿不标「电」")
	# v13 裂隙入口仍只标(4,9)。
	Chapters.open(s, 2)
	h.pos = Vector2i(4, 10)
	h.acted = false
	h.spent_move = 0
	h.moved = false
	h.ready_at = Clock.time_of(s)
	s.continuity.phase = "explore"
	s.continuity.engaged.clear()
	check(Zones.gate_at(s, Vector2i(4, 9)) != null, "地上入口仍在(4,9)")
	check(Vector2i(4, 9) in Zones.gate_cells(s) and not Vector2i(4, 10) in Zones.gate_cells(s), "只把(4,9)标成裂隙，不标(4,10)名牌")
	check(Scenery.LANDMARKS.has(Vector2i(4, 10)) and not Scenery.LANDMARKS.has(Vector2i(4, 9)), "入口格没有用地标名牌冒充门")
	var entered: Dictionary = Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(4, 9)]})
	check(entered.ok and Zones.current(s) == Zones.RIFT, "从(4,9)进入裂隙")
	check(Rules.unit(s, "hero").pos == Vector2i(6, 4), "进入仍落到(6,4)")
	check(Vector2i(2, 6) in Zones.gate_cells(s), "裂隙内出口也标在门格上")
	var left: Dictionary = Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(5, 4), Vector2i(4, 4), Vector2i(3, 4), Vector2i(2, 4), Vector2i(2, 5), Vector2i(2, 6)]})
	check(left.ok and Zones.current(s) == Zones.OVERWORLD, "从(2,6)离开裂隙")
	check(Rules.unit(s, "hero").pos == Vector2i(4, 10), "离开仍回到(4,10)")
	check(Vector2i(4, 9) in Zones.gate_cells(s) and not Vector2i(4, 10) in Zones.gate_cells(s), "回到地上后仍只标入口")

## 不改 acted / ready：只在摆位时清一次，之后靠 end_turn 进入下一回合。
func _live_skill(s: Dictionary, p: Dictionary, uid: String, at: Vector2i) -> Dictionary:
	return Session.apply(s, p, {"type": "skill", "id": uid, "skill": "strike", "target": at})


func _solo_two_turns() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var ev := []
	Chapters.finish_opening_lesson(s, ev)
	check(_has_text(ev, Chapters.ID, Chapters.SOLO_TELL), "穿上皮甲时会说明一人两回合也能撕开，两人更快")
	var h: Dictionary = Rules.unit(s, "hero")
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	_park_others(s, pro)
	h.pos = Vector2i(2, 6)
	h.facing = Vector2i.DOWN
	h.acted = false
	h.moved = false
	h.spent_move = 0
	h.ready_at = Clock.time_of(s)
	pro.pos = Chapters.POS
	pro.facing = Vector2i.UP
	pro.broken = {}
	pro.dented = {}
	pro.st.erase("exposed")
	_tough(pro)
	Session.detect(s)
	Session.settle(s, p)
	var players := 0
	for u in s.units:
		if u is Dictionary and str(u.get("team", "")) == "player" and int(u.get("hp", 0)) > 0:
			players += 1
	check(players == 1, "序章仍是单人，两名角色不是硬门")
	var first: Dictionary = _live_skill(s, p, "hero", pro.pos)
	check(first.ok, "从北巷第一记重击能打出")
	check(not Combat.has(s, pro, "exposed"), "北巷第一记只是把人往南推，还没有破绽")
	# 真实结束回合，不手工改 acted。
	Session.end_turn(s, p)
	check(not bool(h.get("acted", true)), "第二回合开始时行动已重置")
	check(Clock.is_ready(s, h), "第二回合开始时已经就绪")
	var around: Dictionary = Session.apply(s, p, {"type": "move", "id": "hero", "path": [Vector2i(1, 5), Vector2i(1, 6), Vector2i(1, 7)]})
	if not around.ok:
		around = Session.apply(s, p, {"type": "move", "id": "hero", "to": Vector2i(1, 7)})
	check(around.ok and h.pos == Vector2i(1, 7), "第二回合能从西侧绕到训练体身旁")
	check(not bool(h.get("acted", false)), "绕路还没有用掉行动")
	h.facing = Vector2i.RIGHT
	var second: Dictionary = _live_skill(s, p, "hero", pro.pos)
	check(second.ok, "绕到西侧后可以再打一记")
	check(Combat.has(s, pro, "exposed"), "一名角色连续两回合能自己打出破绽")
	check(not Controls.followup_aim(s, h, "strike", pro.pos).is_empty(), "这记破绽能走进瞄准")


func _pair_faster() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	Chapters.finish_opening_lesson(s)
	var h: Dictionary = Rules.unit(s, "hero")
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	_park_others(s, pro)
	h.pos = Vector2i(2, 6)
	h.facing = Vector2i.DOWN
	h.acted = false
	h.moved = false
	h.spent_move = 0
	h.ready_at = Clock.time_of(s)
	pro.pos = Chapters.POS
	pro.facing = Vector2i.LEFT
	pro.broken = {}
	pro.dented = {}
	pro.st.erase("exposed")
	_tough(pro)
	var ally: Dictionary = h.duplicate(true)
	ally.id = "ally"
	ally.pos = Vector2i(1, 7)
	ally.facing = Vector2i.RIGHT
	ally.acted = false
	ally.moved = false
	ally.spent_move = 0
	ally.ready_at = Clock.time_of(s)
	s.units.append(ally)
	Session.detect(s)
	Session.settle(s, p)
	var start_round := int(s.round)
	var hit: Dictionary = _live_skill(s, p, "ally", pro.pos)
	check(hit.ok, "第二名角色可以从西侧直接撞墙")
	check(Combat.has(s, pro, "exposed"), "两名角色同一回合就能打出破绽，只是更快")
	check(int(s.round) == start_round, "两人这条线不必跨回合")
