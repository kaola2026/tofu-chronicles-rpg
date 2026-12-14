extends SceneTree

const Growth = preload("res://rpg/growth.gd")
const Session = preload("res://rpg/session.gd")
const Climate = preload("res://rpg/climate.gd")
const Rules = preload("res://core/rules.gd")
const Board = preload("res://core/board.gd")
const Combat = preload("res://core/combat.gd")
const Clock = preload("res://rpg/clock.gd")
const Runtime = preload("res://rpg/runtime.gd")
const Chapters = preload("res://rpg/chapters.gd")
const Scenery = preload("res://rpg/scenery.gd")
const Loot = preload("res://rpg/loot.gd")
const Skills = preload("res://rpg/skills.gd")
const Db = preload("res://core/db.gd")

const PUDDLE := Vector2i(3, 2)

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1

func _init() -> void:
	_drill_strip_drops_and_pickup()
	_copper_and_shell()
	_step_on_and_no_autoequip()
	_tile_change_keeps_loot()
	_persist_and_old_saves()
	_courtesy_and_loops()
	_starting_skills()
	print("RPG DROPLOOT " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func _fresh() -> Dictionary:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	Climate.ensure(s)
	Loot.ensure(s)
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

func _hold(s: Dictionary, u: Dictionary) -> void:
	u.ready_at = Clock.time_of(s) + 10000
	u.acted = true
	u.moved = true

func _kinds(p: Dictionary) -> Array:
	var out: Array = []
	for it in p.inventory:
		out.append(it.kind)
	return out

func _equipped_kinds(s: Dictionary) -> Array:
	var h: Dictionary = Rules.unit(s, "hero")
	return h.equip.duplicate()

func _has_text(ev: Array, needle: String) -> bool:
	for e in ev:
		if e is Dictionary and e.get("t") == "text" and needle in str(e.get("s", "")):
			return true
	return false

func _kinds_at(s: Dictionary, c: Vector2i) -> Array:
	var out: Array = []
	for it in Loot.items_at(s, c):
		out.append(it.kind)
	return out

func _loot_cell(s: Dictionary, kind: String) -> Vector2i:
	for it in s.get("loot", []):
		if it is Dictionary and str(it.get("kind", "")) == kind and it.get("c") is Vector2i:
			return it.c
	return Vector2i(-1, -1)

func _stand_by(s: Dictionary, c: Vector2i) -> void:
	var h: Dictionary = Rules.unit(s, "hero")
	if Board.dist(h.pos, c) <= 1:
		return
	for d in Board.DIRS:
		var n: Vector2i = c + d
		if Board.inside(s, n) and not Board.solid(s, Db.get_data(), n) and Board.unit_at(s, n) == null:
			h.pos = n
			return
	h.pos = c

func _pick(s: Dictionary, p: Dictionary, kind: String) -> Dictionary:
	var at := _loot_cell(s, kind)
	if at.x < 0:
		return {"ok": false, "ev": [], "why": "地上没有" + kind}
	_stand_by(s, at)
	return Session.apply(s, p, {"type": "loot", "id": "hero", "target": at})

func _prep_drill(s: Dictionary, p: Dictionary, pro: Dictionary, tough := true) -> void:
	Chapters.finish_opening_lesson(s)
	var h: Dictionary = Rules.unit(s, "hero")
	_park_others(s, pro)
	h.pos = Vector2i(3, 3)
	h.facing = Vector2i.UP
	pro.pos = PUDDLE
	pro.facing = Vector2i.DOWN
	pro.broken = {}
	pro.dented = {}
	if tough:
		_tough(pro)
	_hold(s, pro)
	Climate.ensure(s)
	_tick(s, p)
	Session.detect(s)
	Session.settle(s, p)

func _profile_ok(s: Dictionary, p: Dictionary) -> bool:
	p.continuum = Session.encode(s)
	p.active = -1 if s.continuity.phase == "explore" else 0
	return Growth.validate(p) and Session.valid(s)

func _return_to_camp(s: Dictionary, p: Dictionary) -> void:
	s.continuity.phase = "explore"
	s.continuity.engaged.clear()
	s.over = ""
	p.active = -1
	p.continuum = Session.encode(s)

func _drill_strip_drops_and_pickup() -> void:

	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	var start_inv: Array = _kinds(p)
	var start_eq: Array = p.equipped.duplicate()
	_prep_drill(s, p, pro)
	var first: Dictionary = _strike(s, p, pro.pos)
	check(first.ok and not pro.get("broken", {}).has(Chapters.PIECE), "空重击仍不会自动剥甲")
	check(_loot_cell(s, "leather").x < 0, "还没剥掉时地上没有脱落的甲")
	var second: Dictionary = _strike(s, p, pro.pos, "torso", "outer")
	check(second.ok and pro.get("broken", {}).has(Chapters.PIECE), "瞄准可以把序章弱甲剥掉")
	check(_has_text(second.ev, "甲脱落了"), "剥甲仍会报「甲脱落了」")
	var at := _loot_cell(s, "leather")
	check(at == pro.pos or Board.dist(at, pro.pos) <= 1, "脱落的皮甲留在训练体所在格或邻格")
	check(_kinds(p) == start_inv, "掉在地上时还没有进库存")
	check(p.equipped == start_eq, "掉地时不会自动穿上")
	var grabbed: Dictionary = _pick(s, p, "leather")
	check(grabbed.ok, "站在邻格可以拾取脱落的皮甲")
	check(_has_text(grabbed.ev, "拾到皮甲"), "拾取时有短报「拾到皮甲」")
	check(_loot_cell(s, "leather").x < 0, "拾走后地上不再留这件")
	check(_kinds(p).count("leather") == start_inv.count("leather") + 1, "库存多了一件皮甲")
	check(p.equipped == start_eq, "拾进库存后不会自动穿上")
	check(_profile_ok(s, p), "拾取后档案和战场仍有效")

func _copper_and_shell() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = Rules.unit(s, "world_foe_0")
	Chapters.open(s, 1)
	_park_others(s, foe)
	h.pos = Scenery.COPPER_AT
	h.facing = Vector2i.DOWN
	foe.pos = Scenery.COPPER_WET
	foe.broken = {}
	foe.dented = {}
	_tough(foe)
	_hold(s, foe)
	Climate.ensure(s)
	_tick(s, p)
	Session.detect(s)
	Session.settle(s, p)
	check(_strike(s, p, foe.pos).ok, "先把湿铜甲打松")
	var start_eq: Array = p.equipped.duplicate()
	var start_kinds: Array = _kinds(p)
	var stripped: Dictionary = _strike(s, p, foe.pos, "torso", "outer")
	check(stripped.ok and foe.get("broken", {}).has("copper_mail"), "瞄准可以剥掉铜甲")
	var copper_at := _loot_cell(s, "copper_mail")
	check(copper_at.x >= 0, "脱落的铜甲留在铜哨所在格或邻格")
	var grabbed: Dictionary = _pick(s, p, "copper_mail")
	check(grabbed.ok and _has_text(grabbed.ev, "拾到铜甲"), "可以拾到铜甲")
	check("copper_mail" in _kinds(p) and p.equipped == start_eq, "铜甲进库存且未自动穿上")
	check(_kinds(p).count("copper_dagger") == start_kinds.count("copper_dagger"), "拾取不会清掉已有库存")
	check(_profile_ok(s, p), "带铜甲的库存仍能通过校验")
	_return_to_camp(s, p)
	var uid := 0
	for it in p.inventory:
		if it.kind == "copper_mail":
			uid = int(it.uid)
	var wear := Growth.command(p, "equip:%d" % uid)
	check(uid > 0 and wear == "", "营地可以穿上拾来的铜甲" + ("" if wear == "" else "：" + wear))
	Session.sync_build(s, p)
	check("copper_mail" in _equipped_kinds(s) and not "leather" in _equipped_kinds(s), "穿上铜甲会换下同部位皮甲")
	var pack2: Dictionary = _fresh()
	var p2: Dictionary = pack2.p
	var s2: Dictionary = pack2.s
	var h2: Dictionary = Rules.unit(s2, "hero")
	var shell: Dictionary = Rules.unit(s2, "world_foe_1")
	Chapters.open(s2, 1)
	_park_others(s2, shell)
	shell.pos = Scenery.SHELL_AT
	shell.facing = Vector2i.LEFT
	shell.broken = {}
	shell.dented = {}
	_tough(shell)
	_hold(s2, shell)
	h2.pos = Scenery.SHELL_WET
	h2.facing = Vector2i.RIGHT
	Session.detect(s2)
	Session.settle(s2, p2)
	var push: Dictionary = _strike(s2, p2, shell.pos)
	if not shell.get("dented", {}).has("chitin"):
		h2.pos = shell.pos + Vector2i.LEFT
		h2.facing = Vector2i.RIGHT
		push = _strike(s2, p2, shell.pos)
	check(push.ok, "重击能把甲壳打松或撞墙开口")
	h2.pos = shell.pos + Vector2i.LEFT
	if Board.solid(s2, Db.get_data(), h2.pos) or Board.unit_at(s2, h2.pos) != null:
		_stand_by(s2, shell.pos)
	h2.facing = Vector2i.RIGHT
	var follow: Dictionary = _strike(s2, p2, shell.pos, "torso", "outer")
	check(follow.ok and shell.get("broken", {}).has("chitin"), "瞄准可以剥掉甲壳")
	check(_loot_cell(s2, "chitin").x >= 0, "脱落的甲壳留在甲壳哨所在格或邻格")
	var take: Dictionary = _pick(s2, p2, "chitin")
	check(take.ok and _has_text(take.ev, "拾到甲壳") and "chitin" in _kinds(p2), "可以拾到甲壳")
	check(p2.equipped == Growth.fresh().equipped, "甲壳不会自动穿上")
	check(_profile_ok(s2, p2), "拾到甲壳后仍有效")
	_return_to_camp(s2, p2)
	var shell_uid := 0
	for it in p2.inventory:
		if it.kind == "chitin":
			shell_uid = int(it.uid)
	var wear2 := Growth.command(p2, "equip:%d" % shell_uid)
	check(shell_uid > 0 and wear2 == "", "营地可以穿上拾来的甲壳" + ("" if wear2 == "" else "：" + wear2))

func _step_on_and_no_autoequip() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var h: Dictionary = Rules.unit(s, "hero")
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	_prep_drill(s, p, pro)
	_strike(s, p, pro.pos)
	_strike(s, p, pro.pos, "torso", "outer")
	var at := _loot_cell(s, "leather")
	check(at.x >= 0, "皮甲还在原格或邻格")
	pro.pos = Vector2i(4, 3)
	_hold(s, pro)
	_stand_by(s, at)
	if h.pos == at:
		for d in Board.DIRS:
			var n: Vector2i = at + d
			if Board.inside(s, n) and not Board.solid(s, Db.get_data(), n) and Board.unit_at(s, n) == null:
				h.pos = n
				break
	h.ready_at = Clock.time_of(s)
	h.acted = false
	h.spent_move = 0
	h.moved = false
	s.continuity.phase = "explore"
	s.continuity.engaged.clear()
	p.active = -1
	p.continuum = Session.encode(s)
	var start_eq: Array = p.equipped.duplicate()
	var walk: Dictionary = Session.apply(s, p, {"type": "move", "id": "hero", "path": [at]})
	check(walk.ok, "训练体走开后可以踩上脱落的皮甲" + ("" if walk.ok else "：" + str(walk.get("why", ""))))
	check(h.pos == at, "英雄走到了那一格")
	check(_loot_cell(s, "leather").x < 0, "踩上去会拾走地上的甲")
	check(_has_text(walk.ev, "拾到皮甲"), "踩拾也有「拾到皮甲」")
	check(p.equipped == start_eq, "踩拾同样不会自动穿上")
	var far: Dictionary = Session.apply(s, p, {"type": "loot", "id": "hero", "target": Vector2i(14, 4)})
	check(not far.ok, "离得太远不能隔空拾取")

func _tile_change_keeps_loot() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	_prep_drill(s, p, pro)
	_strike(s, p, pro.pos)
	_strike(s, p, pro.pos, "torso", "outer")
	var at := _loot_cell(s, "leather")
	check(at.x >= 0, "先确认皮甲掉在格上")
	s.tiles[at.y][at.x].type = "puddle"
	s.tiles[at.y][at.x].st = {"fire": int(s.round) + 4}
	s.tiles[at.y][at.x].heat = 2
	s.tiles[at.y][at.x].damp = 2
	Climate.ensure(s)
	check("leather" in _kinds_at(s, at), "格上变湿变热后，脱落的甲仍可拾")
	var grabbed: Dictionary = _pick(s, p, "leather")
	check(grabbed.ok and "leather" in _kinds(p), "潮湿或有火的格子上仍能拾取")

func _persist_and_old_saves() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	check(not s.has("loot") or s.loot.is_empty(), "新档开局地上没有脱落装备")
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	var start_kinds: Array = _kinds(p)
	_prep_drill(s, p, pro)
	_strike(s, p, pro.pos)
	_strike(s, p, pro.pos, "torso", "outer")
	var at := _loot_cell(s, "leather")
	check(at.x >= 0, "脱落的皮甲还在")
	var chapter := Chapters.current(s)
	var cleared: Array = p.cleared.duplicate()
	var claimed: Array = s.continuity.claimed.duplicate()
	p.continuum = Session.encode(s)
	var again: Dictionary = Session.decode(p.continuum)
	Session.sync_build(again, p)
	check(Session.valid(again) and _loot_cell(again, "leather") == at, "读档后未拾的装备还在原地")
	check(Chapters.current(again) == chapter, "读档不会改章节")
	var grabbed: Dictionary = _pick(again, p, "leather")
	check(grabbed.ok, "读档后仍可拾取")
	p.continuum = Session.encode(again)
	var after: Dictionary = Session.decode(p.continuum)
	Session.sync_build(after, p)
	check(_loot_cell(after, "leather").x < 0, "已经拾走的不会再刷出来")
	check(_kinds(p).count("leather") == start_kinds.count("leather") + 1, "库存里仍保留拾来的皮甲")
	var raw := FileAccess.get_file_as_string("res://tests/fixtures/v4_exact_profile.json")
	var oldp: Dictionary = JSON.parse_string(raw)
	var old_slots: Array = oldp.slots.duplicate()
	var old_cleared: Array = oldp.cleared.duplicate()
	check(Growth.validate(oldp) and int(oldp.schema) == 4, "既有 schema4 夹具仍通过校验")
	var world: Dictionary = Session.decode(oldp.continuum)
	Session.sync_build(world, oldp)
	check(Session.valid(world), "没有 loot 字段的旧档仍有效")
	check(not world.has("loot") or world.loot.is_empty(), "旧档地上不会凭空出现脱落装备")
	check(oldp.slots == old_slots and oldp.cleared == old_cleared, "旧档技能栏和已领关卡不会被清掉")
	check(p.cleared == cleared and again.continuity.claimed == claimed, "新档已领关卡不会被这次改动清掉")

func _courtesy_and_loops() -> void:
	var pack: Dictionary = _fresh()
	var p: Dictionary = pack.p
	var s: Dictionary = pack.s
	var pro: Dictionary = Rules.unit(s, Chapters.ID)
	_prep_drill(s, p, pro, false)
	_strike(s, p, pro.pos)
	var second: Dictionary = _strike(s, p, pro.pos, "torso", "outer")
	check(second.ok and pro.get("broken", {}).has(Chapters.PIECE) and int(pro.hp) > 0, "v18：第一次剥甲露出部位时训练体不会被这一击打死")
	check(_loot_cell(s, "leather").x >= 0, "即便训练体被优待留了一滴血，脱落的皮甲仍在地上")
	var pack2: Dictionary = _fresh()
	var s2: Dictionary = pack2.s
	var copper: Dictionary = Rules.unit(s2, "world_foe_0")
	copper.hp = 0
	copper.broken = {"copper_mail": true}
	var ev: Array = [{"t": "shatter", "id": copper.id, "equip": "copper_mail", "bare": ["torso"]}, {"t": "death", "id": copper.id}]
	s2.over = "win"
	Chapters.hold_first_strip(s2, ev)
	check(int(copper.hp) <= 0, "第一章铜哨仍没有剥甲不死的优待")
	copper.pos = Scenery.COPPER_WET
	Loot.drop_from(s2, ev)
	check("copper_mail" in _kinds_at(s2, Scenery.COPPER_WET), "第一章铜哨死后，脱落的铜甲仍会掉在地上")

func _starting_skills() -> void:
	var p := Growth.fresh()
	var s: Dictionary = Session.decode(p.continuum)
	Session.sync_build(s, p)
	var h: Dictionary = Rules.unit(s, "hero")
	check("strike" in h.skills and h.skills.size() == 1, "新档开局只有重击")
	check(Skills.actions(p) == ["strike"], "新档技能列表只有重击")
	check(p.marks.is_empty(), "新档不赠送导师技能")
	check(p.schema == 4, "schema 仍是 4")
