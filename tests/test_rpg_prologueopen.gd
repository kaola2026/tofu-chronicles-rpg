extends SceneTree

const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const Combat = preload("res://core/combat.gd")
const Aim = preload("res://core/aim.gd")
const Clock = preload("res://rpg/clock.gd")
const Chapters = preload("res://rpg/chapters.gd")
const Controls = preload("res://rpg/controls.gd")
const Spawn = preload("res://core/spawn.gd")
const Db = preload("res://core/db.gd")

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1


func _init() -> void:
	_fresh_is_open()
	_empty_strike_does_not_end_lesson()
	_first_aim_holds_and_armors()
	_strip_courtesy_unchanged()
	_schema_and_old_saves()
	_helper_is_idempotent()
	print("RPG PROLOGUEOPEN " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)


func _fresh() -> Dictionary:
	var p: Dictionary = Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	return {"p": p, "s": s}


func _tick(s: Dictionary, p: Dictionary) -> void:
	for _i in 8:
		if Clock.is_ready(s, Rules.unit(s, "hero")):
			break
		Clock.tick(s, p, 0.2)


func _stand(s: Dictionary) -> void:
	var h: Dictionary = Rules.unit(s, "hero")
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	h.pos = pro.pos + Vector2i.DOWN
	h.facing = Vector2i.UP
	h.acted = false
	h.spent_move = 0
	h.moved = false
	h.ready_at = Clock.time_of(s)
	pro.facing = Vector2i.DOWN
	Session.detect(s)


func _strike(s: Dictionary, p: Dictionary, part: String = "", aim: String = "") -> Dictionary:
	_tick(s, p)
	_stand(s)
	var a: Dictionary = {"type": "skill", "id": "hero", "skill": "strike", "target": Rules.unit(s, Chapters.ID).pos}
	if part != "":
		a.part = part
	if aim != "":
		a.aim = aim
	return Session.apply(s, p, a)


func _has_text(ev: Array, needle: String) -> bool:
	for e in ev:
		if e is Dictionary and str(e.get("t", "")) == "text" and str(e.get("s", "")).contains(needle):
			return true
	return false


func _fresh_is_open() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var p: Dictionary = pack.p
	var pro = Rules.unit(s, Chapters.ID)
	var h: Dictionary = Rules.unit(s, "hero")
	check(Growth.validate(p) and Session.valid(s) and p.schema == 4, "新档仍是 schema 4")
	check(pro != null and Chapters.is_opening(pro) and pro.equip.is_empty(), "新档训练体没有防具")
	check(Combat.has(s, pro, "exposed"), "开局浑身都是破绽")
	check(Aim.should_aim(s, Db.get_data(), h, Db.get_data().skills.strike, pro), "开局就能瞄准追击")
	check(not Controls.followup_aim(s, h, "strike", pro.pos).is_empty(), "开局重击走进原瞄准入口")
	check(pro.skills == ["strike"] and not "guard_stance" in pro.skills, "开局技能仍只有重击")
	check(Chapters.current(s) == 0, "仍从序章开始")


func _empty_strike_does_not_end_lesson() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	pro.hp = 1
	pro.max_hp = 1
	var ev: Dictionary = _strike(s, p)
	check(ev.ok, "空重击仍然打得中")
	check(Chapters.is_opening(pro) and pro.equip.is_empty(), "空重击不会结束第一段教学")
	check(int(pro.hp) > 0, "空重击不能在第一段打死训练体")
	check(not ev.ev.any(func(e): return e is Dictionary and str(e.get("t", "")) == "death" and str(e.get("id", "")) == Chapters.ID), "空重击不会写下训练体死亡")
	check(_has_text(ev.ev, "部位都露着") or int(pro.hp) == 1, "差一点打死时空重击会提示瞄准追击")
	check(Aim.should_aim(s, Db.get_data(), Rules.unit(s, "hero"), Db.get_data().skills.strike, pro), "空重击后仍能瞄准")


func _first_aim_holds_and_armors() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	pro.hp = 1
	pro.max_hp = maxi(int(pro.get("max_hp", 1)), 1)
	var ev: Dictionary = _strike(s, p, "torso", "core")
	check(ev.ok, "第一次瞄准追击打得中")
	check(int(pro.hp) > 0, "第一次瞄准追击不会打死训练体")
	check(not ev.ev.any(func(e): return e is Dictionary and str(e.get("t", "")) == "death" and str(e.get("id", "")) == Chapters.ID), "第一次瞄准不会写下训练体死亡")
	check(not Chapters.is_opening(pro) and pro.equip == [Chapters.PIECE], "第一次瞄准后穿上弱皮甲")
	check(_has_text(ev.ev, Chapters.ARMOR_TELL), "穿甲时有短报")
	check(Combat.bare_parts(Db.get_data(), pro).is_empty(), "穿上完好弱甲后部位不再露着")
	check(not Combat.has(s, pro, "exposed"), "不会留下免费破绽状态")
	check(Controls.followup_aim(s, Rules.unit(s, "hero"), "strike", pro.pos).is_empty(), "穿甲后要再借湿或撞墙才能追击")
	p.continuum = Session.encode(s)
	check(p.schema == 4 and Growth.validate(p) and Session.valid(s), "穿甲后存档仍是 schema 4")


func _strip_courtesy_unchanged() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	Chapters.finish_opening_lesson(s)
	pro.broken = {}
	pro.dented = {Chapters.PIECE: true}
	pro.hp = 0
	var ev: Array = [{"t": "shatter", "id": Chapters.ID, "bare": ["torso"]}, {"t": "death", "id": Chapters.ID}]
	s.over = "win"
	s.kills = [{"id": Chapters.ID}]
	Chapters.hold_first_strip(s, ev)
	check(int(pro.hp) == 1, "第一次剥甲的手下留情仍会留下一口气")
	check(not ev.any(func(e): return e is Dictionary and str(e.get("t", "")) == "death" and str(e.get("id", "")) == Chapters.ID), "第一次剥甲仍不会写下死亡")
	check(str(s.get("over", "")) != "win", "第一次剥甲仍会清掉这一次击倒")


func _schema_and_old_saves() -> void:
	var p: Dictionary = Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	# 已穿甲的序章单位保持第二段
	var pro = Rules.unit(s, Chapters.ID)
	Chapters.finish_opening_lesson(s)
	Session.sync_build(s, p)
	check(not Chapters.is_opening(pro) and pro.equip == [Chapters.PIECE], "已穿甲的训练体不会退回无甲")
	# 活着的无甲史莱姆仍换弱甲
	var mid: Dictionary = Growth.fresh()
	var world: Dictionary = Session.decode(mid.continuum)
	var old = Rules.unit(world, Chapters.ID)
	old.tpl = "slime_small"
	old.race = "slime"
	old.equip = []
	var kept := int(old.hp)
	Session.sync_build(world, mid)
	var upgraded = Rules.unit(world, Chapters.ID)
	check(upgraded.tpl == Chapters.TPL and upgraded.equip == [Chapters.PIECE] and int(upgraded.hp) == kept, "活着的无甲史莱姆仍会安全换上弱甲")
	check(not Chapters.is_opening(upgraded), "换甲后的旧档不走第一段教学")
	var raw := FileAccess.get_file_as_string("res://tests/fixtures/v4_exact_profile.json")
	var oldp: Dictionary = JSON.parse_string(raw)
	check(Growth.validate(oldp) and oldp.schema == 4, "既有 schema4 夹具仍通过校验")
	var oldw: Dictionary = Session.decode(oldp.continuum)
	check(Session.valid(oldw) and Rules.unit(oldw, Chapters.ID) == null, "既有夹具没有序章单位")


func _helper_is_idempotent() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var ev: Array = []
	Chapters.finish_opening_lesson(s, ev)
	Chapters.finish_opening_lesson(s, ev)
	var pro = Rules.unit(s, Chapters.ID)
	check(pro.equip == [Chapters.PIECE], "重复调用不会多穿一件甲")
	check(ev.filter(func(e): return e is Dictionary and str(e.get("s", "")).contains(Chapters.ARMOR_TELL)).size() == 1, "重复调用不会再报一次穿甲")
