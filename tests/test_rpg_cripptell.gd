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
const Scenery = preload("res://rpg/scenery.gd")
const Db = preload("res://core/db.gd")

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1

func _init() -> void:
	_tells_while_crippled_then_expire()
	_shell_arm_chase()
	_torso_does_not_cripple()
	_strip_hit_does_not_cripple()
	_old_saves_and_start()
	print("RPG CRIPPTELL " + ("OK" if failures == 0 else "FAIL"))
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

func _dmg(ev: Array, uid: String) -> int:
	var n := 0
	for e in ev:
		if e is Dictionary and e.get("t") == "dmg" and str(e.get("id", "")) == uid:
			n += int(e.get("n", 0))
	return n

func _stand_by(s: Dictionary, u: Dictionary, target: Vector2i) -> void:
	if Board.dist(u.pos, target) == 1:
		return
	for d in Board.DIRS:
		var n: Vector2i = target + d
		if Board.inside(s, n) and not Board.solid(s, Db.get_data(), n) and (Board.unit_at(s, n) == null or Board.unit_at(s, n) == u):
			u.pos = n
			u.facing = target - n
			return

func _tells_while_crippled_then_expire() -> void:
	var pack: Dictionary = _fresh()
	var s: Dictionary = pack.s
	var foe: Dictionary = Rules.unit(s, "world_foe_1")
	check(not _has_tell(s, foe, "手残") and not _has_tell(s, foe, "脚残") and not _has_tell(s, foe, "头残"), "没有致残时不标残")
	var ev: Array = []
	Combat.apply_cripple(s, Db.get_data(), ev, foe, "arm")
	Combat.apply_cripple(s, Db.get_data(), ev, foe, "leg")
	Combat.apply_cripple(s, Db.get_data(), ev, foe, "head")
	var marks: Array = Climate.unit_tells(s, foe)
	check(_has_tell(s, foe, "手残") and _has_tell(s, foe, "脚残") and _has_tell(s, foe, "头残"), "致残期间场上短标有手残、脚残、头残")
	check(_has_text(ev, str(foe.id), "手残!") and _has_text(ev, str(foe.id), "脚残!") and _has_text(ev, str(foe.id), "头残!"), "致残仍会报「手残!」「脚残!」「头残!」")
	var mapped: Dictionary = Climate.unit_mark_map(s)
	check(mapped.has(str(foe.id)) and _has_tell(s, foe, "手残"), "常驻单位标表也会带上残标")
	Rules.end_round(s)
	check(_has_tell(s, foe, "手残") and _has_tell(s, foe, "脚残") and _has_tell(s, foe, "头残"), "倒数未完时残标还在")
	Rules.end_round(s)
	check(not Combat.crippled(s, foe, "arm") and not Combat.crippled(s, foe, "leg") and not Combat.crippled(s, foe, "head"), "倒数结束后致残消退")
	check(not _has_tell(s, foe, "手残") and not _has_tell(s, foe, "脚残") and not _has_tell(s, foe, "头残"), "消退后短标不再有残")
	check(not foe.disabled.has("arm") and not foe.disabled.has("leg") and not foe.disabled.has("head"), "临时致残不会写成永久残疾")

func _strip_shell(s: Dictionary, p: Dictionary, foe: Dictionary) -> Dictionary:
	var h: Dictionary = Rules.unit(s, "hero")
	_open_chapter1(s)
	_park_others(s, foe)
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
	if not Combat.has(s, foe, "exposed"):
		h.pos = foe.pos + Vector2i.LEFT
		h.facing = Vector2i.RIGHT
		push = _strike(s, p, foe.pos)
	h.pos = foe.pos + Vector2i.LEFT
	if Board.solid(s, Db.get_data(), h.pos) or Board.unit_at(s, h.pos) != null:
		for d in Board.DIRS:
			var n: Vector2i = foe.pos + d
			if Board.inside(s, n) and not Board.solid(s, Db.get_data(), n) and Board.unit_at(s, n) == null:
				h.pos = n
				h.facing = foe.pos - h.pos
				break
	var follow: Dictionary = _strike(s, p, foe.pos, "torso", "outer")
	return {"push": push, "follow": follow}

func _shell_arm_chase() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = Rules.unit(s, "world_foe_1")
	var evs: Dictionary = _strip_shell(s, p, foe)
	check(evs.follow.ok and foe.get("broken", {}).has("chitin"), "瞄准可以把甲壳剥掉")
	check("arm" in Combat.bare_parts(Db.get_data(), foe) and Combat.armor(Db.get_data(), foe, "arm") == 0, "甲壳脱落后手臂也裸露")
	check(_has_tell(s, foe, "裸") and not _has_tell(s, foe, "手残"), "刚剥甲时标「裸」，还没有手残")
	check(not Combat.crippled(s, foe, "arm"), "剥甲这一击不会把手致残")
	check(not Controls.followup_aim(s, h, "strike", foe.pos).is_empty(), "甲落后仍可进入瞄准追击")
	_hold_foe(s, foe)
	h.pos = foe.pos + Vector2i.LEFT if Board.dist(h.pos, foe.pos) > 1 else h.pos
	if Board.dist(h.pos, foe.pos) > 1:
		for d in Board.DIRS:
			var n: Vector2i = foe.pos + d
			if Board.inside(s, n) and not Board.solid(s, Db.get_data(), n) and (Board.unit_at(s, n) == null or Board.unit_at(s, n) == h):
				h.pos = n
				break
	var hp_before := int(foe.hp)
	var chase: Dictionary = _strike(s, p, foe.pos, "arm", "arm")
	check(chase.ok and Combat.crippled(s, foe, "arm"), "瞄准追击裸露手臂会致残")
	check(_has_text(chase.ev, str(foe.id), "手残!"), "追击手臂时场上有短报「手残!」")
	check(_has_tell(s, foe, "手残") and _has_tell(s, foe, "裸"), "致残后可以同时看见「裸」和「手残」")
	check(int(foe.hp) > 0, "追击致残不会直接打死甲壳哨")
	check(int(foe.hp) <= hp_before, "追击仍走原有伤害，没有另加一层")
	# 手残后物理近战变弱。追击若同时留下原有的束缚/创伤，先只留下临时手残再对照。
	_tough(h)
	_stand_by(s, foe, h.pos)
	if not foe.has("bonus") or not foe.bonus is Dictionary:
		foe.bonus = {}
	foe.bonus.power = 8
	foe.st.erase("bind_arm")
	if foe.get("disabled") is Array:
		foe.disabled.erase("arm")
	foe.acted = false
	var weak: Dictionary = Rules.apply(s, {"type": "skill", "id": foe.id, "skill": "strike", "target": h.pos})
	var n_weak := _dmg(weak.ev, h.id)
	foe.st.erase("crip_arm")
	h.hp = h.max_hp
	foe.acted = false
	var full: Dictionary = Rules.apply(s, {"type": "skill", "id": foe.id, "skill": "strike", "target": h.pos})
	var n_full := _dmg(full.ev, h.id)
	if not Combat.crippled(s, foe, "arm"):
		Combat.apply_cripple(s, Db.get_data(), [], foe, "arm")
	check(weak.ok and full.ok and n_full > 1 and n_weak >= 1 and n_weak < n_full, "手残后物理近战变弱")

func _torso_does_not_cripple() -> void:
	# 铜甲只挡躯干，剥甲后打裸躯干不残。
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = Rules.unit(s, "world_foe_0")
	_open_chapter1(s)
	_park_others(s, foe)
	h.pos = Scenery.COPPER_AT
	h.facing = Vector2i.DOWN
	foe.pos = Scenery.COPPER_WET
	foe.broken = {}
	foe.dented = {}
	foe.st.erase("exposed")
	_tough(foe)
	_hold_foe(s, foe)
	Climate.ensure(s)
	_tick(s, p)
	Session.detect(s)
	Session.settle(s, p)
	_strike(s, p, foe.pos)
	var stripped: Dictionary = _strike(s, p, foe.pos, "torso", "outer")
	check(stripped.ok and foe.get("broken", {}).has("copper_mail"), "瞄准可以剥掉铜甲")
	check("torso" in Combat.bare_parts(Db.get_data(), foe) and not "arm" in Combat.bare_parts(Db.get_data(), foe), "铜甲脱掉后只有躯干裸露")
	_hold_foe(s, foe)
	var chase: Dictionary = _strike(s, p, foe.pos, "torso", "outer")
	check(chase.ok and not Combat.crippled(s, foe, "arm") and not Combat.crippled(s, foe, "leg") and not Combat.crippled(s, foe, "head"), "打裸露躯干不会致残")
	check(not _has_tell(s, foe, "手残") and not _has_tell(s, foe, "脚残") and not _has_tell(s, foe, "头残"), "打裸躯干后没有残标")
	check(_has_tell(s, foe, "裸"), "打裸躯干后「裸」还在")
	# 序章皮甲也只挡躯干。
	var pack2: Dictionary = _fresh()
	var p2: Dictionary = pack2.p
	var s2: Dictionary = pack2.s
	var h2: Dictionary = Rules.unit(s2, "hero")
	var pro: Dictionary = Rules.unit(s2, Chapters.ID)
	_park_others(s2, pro)
	h2.pos = Vector2i(3, 3)
	h2.facing = Vector2i.UP
	pro.pos = Vector2i(3, 2)
	pro.facing = Vector2i.DOWN
	Chapters.finish_opening_lesson(s2)
	pro.broken = {}
	pro.dented = {}
	_tough(pro)
	_hold_foe(s2, pro)
	Climate.ensure(s2)
	_tick(s2, p2)
	Session.detect(s2)
	Session.settle(s2, p2)
	_strike(s2, p2, pro.pos)
	var second: Dictionary = _strike(s2, p2, pro.pos, "torso", "outer")
	check(second.ok and pro.get("broken", {}).has(Chapters.PIECE), "瞄准可以剥掉序章皮甲")
	_hold_foe(s2, pro)
	_stand_by(s2, h2, pro.pos)
	var third: Dictionary = _strike(s2, p2, pro.pos, "torso", "outer")
	check(third.ok and not Combat.crippled(s2, pro, "arm") and not Combat.crippled(s2, pro, "leg") and not Combat.crippled(s2, pro, "head"), "训练体裸躯干也不会致残")
	check(int(pro.hp) > 0, "v18：训练体第一次剥甲后的追击窗口仍不会直接打死它")

func _strip_hit_does_not_cripple() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var foe: Dictionary = Rules.unit(s, "world_foe_1")
	var evs: Dictionary = _strip_shell(s, p, foe)
	check(evs.follow.ok and foe.get("broken", {}).has("chitin"), "剥甲这一击确实脱掉了甲壳")
	check(not Combat.crippled(s, foe, "arm") and not Combat.crippled(s, foe, "leg") and not Combat.crippled(s, foe, "head"), "脱掉覆盖件的这一击不会同时致残该部位")
	check(not _has_text(evs.follow.ev, str(foe.id), "手残!") and not _has_text(evs.follow.ev, str(foe.id), "脚残!") and not _has_text(evs.follow.ev, str(foe.id), "头残!"), "剥甲当击没有残的短报")
	check(_has_tell(s, foe, "裸") and not _has_tell(s, foe, "手残"), "剥甲当击只标裸，不标残")

func _old_saves_and_start() -> void:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	var h: Dictionary = Rules.unit(s, "hero")
	check("strike" in h.skills and h.skills.size() == 1, "新档开局只有重击")
	check(Skills.actions(p) == ["strike"], "新档技能列表只有重击")
	check(p.marks.is_empty(), "新档不赠送导师技能")
	check(p.schema == 4, "schema 仍是 4")
	var raw := FileAccess.get_file_as_string("res://tests/fixtures/v4_exact_profile.json")
	var old: Dictionary = JSON.parse_string(raw)
	var old_slots: Array = old.slots.duplicate()
	var old_cleared: Array = old.cleared.duplicate()
	var old_marks: Array = old.marks.duplicate()
	check(Growth.validate(old) and int(old.schema) == 4, "既有 schema4 夹具仍通过校验")
	var world: Dictionary = Session.decode(old.continuum)
	Session.sync_build(world, old)
	check(Session.valid(world), "没有残标字段的旧档仍有效")
	var any_crip := false
	for u in world.units:
		if u is Dictionary and (Combat.crippled(world, u, "arm") or Combat.crippled(world, u, "leg") or Combat.crippled(world, u, "head")):
			any_crip = true
		if u is Dictionary:
			check(not _has_tell(world, u, "手残") and not _has_tell(world, u, "脚残") and not _has_tell(world, u, "头残"), "旧档缺省没有残标")
	check(not any_crip, "旧档缺省没有临时致残")
	check(old.slots == old_slots and old.cleared == old_cleared and old.marks == old_marks, "旧档技能和已领关卡不会被清掉")
