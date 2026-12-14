extends SceneTree

const Growth = preload("res://rpg/growth.gd")
const Skills = preload("res://rpg/skills.gd")
const Session = preload("res://rpg/session.gd")
const Store = preload("res://rpg/store.gd")
const Rules = preload("res://core/rules.gd")
const Clock = preload("res://rpg/clock.gd")
const Combat = preload("res://core/combat.gd")
const Board = preload("res://core/board.gd")
const Db = preload("res://core/db.gd")
const Aim = preload("res://core/aim.gd")
const Chapters = preload("res://rpg/chapters.gd")

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL " + message)
		failures += 1

func _init() -> void:
	_starter()
	_old_save()
	_mutex()
	_bullet()
	_auto()
	_link()
	_openings()
	print("RPG PLAYSTYLES " + ("OK" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func _starter() -> void:
	var p := Growth.fresh()
	check(Growth.validate(p) and p.schema == 4, "新档有效")
	check(Skills.actions(p) == ["strike"], "新档只会普通攻击")
	check(not "guard_stance" in Skills.actions(p) and not "analyze" in Skills.actions(p), "新档不能直接用格挡或解析")
	var s: Dictionary = Session.decode(p.continuum)
	Chapters.open(s, 2)
	Session.sync_build(s, p)
	var h: Dictionary = Rules.unit(s, "hero")
	check("strike" in h.skills and not "guard_stance" in h.skills and not "analyze" in h.skills, "同步后本体也只会重击")
	check(Rules.ready(s, h, "strike"), "开局可用重击")
	check(not Rules.ready(s, h, "guard_stance"), "开局不能用格挡")
	check(Growth.playstyle_of(p) == "", "开局不预选打法")

func _old_save() -> void:
	var p := Growth.fresh()
	p.erase("playstyle")
	p.erase("auto_skill")
	p.erase("skill_link")
	p.erase("base_actions")
	check(Growth.validate(p), "缺新字段的旧形状仍可通过校验")
	check("guard_stance" in Skills.actions(p) and "analyze" in Skills.actions(p) and "strike" in Skills.actions(p), "旧档仍保留基础格挡与解析")
	check(Store.save_profile(p) == OK, "无新字段仍可保存")
	var loaded := Store.load_profile()
	check(loaded.ok and Growth.validate(loaded.profile), "无新字段仍可载入")
	check("guard_stance" in Skills.actions(loaded.profile), "读档不剥夺旧基础技能")
	check(Growth.playstyle_of(loaded.profile) == "", "缺字段时打法默认为空")

func _mutex() -> void:
	var p := Growth.fresh()
	check(Growth.command(p, "playstyle:rapid_thought") != "", "未学会不能选高速思考")
	check(Growth.command(p, "playstyle:auto_cast") != "", "未学会并列思考不能选自动释放")
	check(Growth.command(p, "playstyle:skill_link") != "", "未学会不能选技能连携")
	check(Growth.playstyle_of(p) == "", "拒绝后仍无打法")
	check(Growth.command(p, "study:rapid_thought") == "", "学会高速思考")
	check(Growth.command(p, "study:parallel_thought") == "", "学会并列思考")
	check(Growth.command(p, "study:skill_link") == "", "学会技能连携")
	check(Growth.command(p, "playstyle:rapid_thought") == "" and Growth.playstyle_of(p) == "rapid_thought", "选用高速思考")
	check(Growth.command(p, "playstyle:auto_cast") == "" and Growth.playstyle_of(p) == "auto_cast", "改选自动释放会清掉高速思考")
	check(p.playstyle != "rapid_thought", "同一时刻不能保留两种打法")
	check(Growth.command(p, "playstyle:skill_link") == "" and Growth.playstyle_of(p) == "skill_link", "改选连携会清掉自动释放")
	check(Growth.command(p, "playstyle:none") == "" and Growth.playstyle_of(p) == "", "可以退回不选用")
	var bare := Growth.fresh()
	bare.playstyle = "auto_cast"
	check(not Growth.validate(bare), "未学会并列思考的自动释放存档无效")

func _world_combat(p: Dictionary) -> Dictionary:
	var s: Dictionary = Session.decode(p.continuum)
	Chapters.open(s, 2)
	Session.sync_build(s, p)
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = Rules.unit(s, "world_foe_0")
	h.pos = Vector2i(8, 3)
	foe.pos = Vector2i(9, 3)
	Session.detect(s)
	Session.settle(s, p)
	return s

func _advance(s: Dictionary, p: Dictionary, seconds: float, deciding := false) -> Array:
	var ev := []
	var left := seconds
	while left > 0.0001:
		var step := minf(left, 0.05)
		ev.append_array(Clock.tick(s, p, step, deciding))
		left -= step
		if s.continuity.phase == "downed":
			break
	return ev

func _bullet() -> void:
	var p := Growth.fresh()
	Growth.command(p, "study:rapid_thought")
	Growth.command(p, "playstyle:rapid_thought")
	var s := _world_combat(p)
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = Rules.unit(s, "world_foe_0")
	var t0 := Clock.time_of(s)
	var hp0: int = h.hp
	foe.skills = ["strike"]
	foe.ready_at = t0 + 0.5
	foe.acted = false
	var ev := _advance(s, p, 0.8, true)
	var t1 := Clock.time_of(s)
	check(t1 > t0 + 0.1, "子弹时间下世界时钟仍前进")
	check(t1 < t0 + 0.8, "子弹时间不是全速")
	check(t1 < t0 + 0.5, "短窗口内敌人还没到就绪")
	check(hp0 == h.hp, "尚未就绪时不会提前挨打")
	ev = _advance(s, p, 2.0, true)
	check(Clock.time_of(s) > t0 + 0.5, "继续思考时时间仍够让敌人就绪")
	check(h.hp < hp0 or ev.any(func(e): return e.get("t") == "dmg" and e.get("id") == "hero"), "子弹时间里延迟的打击仍会落下")
	check(Clock.time_of(s) < t0 + 0.8 + 2.0, "思考期间不是暂停菜单")

func _auto() -> void:
	var p := Growth.fresh()
	Growth.command(p, "study:magic_art")
	Growth.command(p, "study:parallel_thought")
	Growth.command(p, "slot:magic_art")
	check(Clock.auto_action(Session.decode(p.continuum), p).is_empty(), "未选用自动释放时不会自行施放")
	Growth.command(p, "playstyle:auto_cast")
	Growth.command(p, "auto_skill:bolt")
	var s := _world_combat(p)
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = Rules.unit(s, "world_foe_0")
	var other: Dictionary = Rules.unit(s, "world_foe_1")
	other.pos = Vector2i(8, 4)
	Combat.expose(s, Db.get_data(), [], foe)
	check(Combat.has(s, foe, "exposed"), "夹具先给近敌破绽")
	var action := Clock.auto_action(s, p)
	check(action.get("skill") == "bolt", "满足打法、并列思考、指定技能和目标时会自动释放")
	check(action.get("source") == "auto" and not action.has("aim"), "自动释放不带处决瞄准")
	check(action.get("target") != foe.pos, "有破绽时仍可能打向没有破绽的目标")
	var fired := Session.apply(s, p, action)
	check(fired.ok, "粗释放可以打出")
	check(action.target != foe.pos, "自动释放不是永远追破绽处决")
	p.active = -1
	check(Growth.command(p, "study:rapid_thought") == "", "战斗外可再学高速思考")
	check(Growth.command(p, "playstyle:rapid_thought") == "" and Growth.playstyle_of(p) == "rapid_thought", "改选高速思考成功")
	Session.sync_build(s, p)
	h.acted = false
	h.ready_at = Clock.time_of(s)
	check(Clock.auto_action(s, p).is_empty(), "改选其他打法后自动释放关闭")


func _has_tell(ev: Array, s: Dictionary, phrase: String) -> bool:
	if str(s.rpg.get("link_tell", "")).contains(phrase):
		return true
	for e in ev:
		if e is Dictionary and e.get("t") == "text" and str(e.get("s", "")).contains(phrase):
			return true
	return false


func _assert_break(cond: String, phrase: String, spoil: Callable, prepare: Callable = Callable()) -> void:
	var p := Growth.fresh()
	Growth.command(p, "study:magic_art")
	Growth.command(p, "study:skill_link")
	Growth.command(p, "slot:magic_art")
	Growth.command(p, "playstyle:skill_link")
	check(Growth.command(p, "link:strike,bolt:%s" % cond) == "", "写下%s才接雷击的连携" % Clock.cond_label(cond))
	var s := _world_combat(p)
	var foe: Dictionary = Rules.unit(s, "world_foe_0")
	if prepare.is_valid():
		prepare.call(s, foe)
	check(Session.apply(s, p, {"type": "skill", "id": "hero", "skill": "strike", "target": foe.pos}).ok, "%s链起手命中" % phrase)
	spoil.call(s, foe)
	var h: Dictionary = Rules.unit(s, "hero")
	h.acted = false
	h.ready_at = Clock.time_of(s)
	for u in s.units:
		if u is Dictionary and str(u.get("team", "")) == "enemy":
			u.ready_at = Clock.time_of(s) + 99.0
	var ev := Clock.tick(s, p, 0.05)
	var used_bolt := false
	for e in ev:
		if e is Dictionary and e.get("t") == "cast" and str(e.get("skill", "")) == "bolt":
			used_bolt = true
	check(not used_bolt and int(s.rpg.get("link_step", 0)) == 0, "%s不成立时连携中断，不放雷击" % phrase)
	check(_has_tell(ev, s, phrase), "%s不成立时出现对应说明" % phrase)


func _link() -> void:
	var p := Growth.fresh()
	Growth.command(p, "study:magic_art")
	Growth.command(p, "study:skill_link")
	Growth.command(p, "slot:magic_art")
	Growth.command(p, "playstyle:skill_link")
	check(Growth.command(p, "link:strike,bolt:wet") == "", "写下命中后潮湿才接雷击的连携")
	var s := _world_combat(p)
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = Rules.unit(s, "world_foe_0")
	Combat.set_status(s, Db.get_data(), [], foe, "wet")
	check(Combat.has(s, foe, "wet"), "目标先潮湿")
	var first := Session.apply(s, p, {"type": "skill", "id": "hero", "skill": "strike", "target": foe.pos})
	check(first.ok and int(s.rpg.get("link_step", 0)) == 1, "起手命中后进入下一步")
	h.acted = false
	h.ready_at = Clock.time_of(s)
	var follow := Clock.link_action(s, p)
	check(follow.get("skill") == "bolt" and follow.get("target") == foe.pos, "潮湿条件仍成立时接下雷击")
	check(str(s.rpg.get("link_tell", "")) == "", "条件成立时不断链、不写说明")
	_assert_break("wet", "仍潮湿", func(s2, foe2): foe2.st.erase("wet"))
	_assert_break("exposed", "仍有破绽", func(s2, foe2):
		Combat.expose(s2, Db.get_data(), [], foe2)
		foe2.st.erase("exposed")
	, func(s2, foe2): Combat.expose(s2, Db.get_data(), [], foe2))
	_assert_break("hit", "命中后", func(s2, foe2): s2.rpg.link_hit = false)
	_assert_break("wet", "目标已不在", func(s2, foe2): foe2.hp = 0)

func _openings() -> void:
	var p := Growth.fresh()
	check(Growth.command(p, "equip:3") == "" and 3 in p.equipped, "穿上铜匕首")
	var s: Dictionary = Session.decode(p.continuum)
	Chapters.open(s, 2)
	Session.sync_build(s, p)
	var h: Dictionary = Rules.unit(s, "hero")
	var foe: Dictionary = Rules.unit(s, "world_foe_0")
	h.pos = Vector2i(8, 3)
	foe.pos = Vector2i(9, 3)
	Board.tile(s, foe.pos).type = "puddle"
	Combat.enter_cell(s, Db.get_data(), [], foe)
	check(Combat.has(s, foe, "wet"), "站上水洼会湿")
	var ev := Session.apply(s, p, {"type": "skill", "id": "hero", "skill": "strike", "target": foe.pos})
	check(ev.ok, "新档只用重击也能打出")
	check(Combat.has(s, foe, "shocked") or Combat.has(s, foe, "exposed") or ev.ev.any(func(e): return str(e.get("s", "")).contains("引雷") or str(e.get("s", "")).contains("触电")), "铜刃重击湿地目标走出雷反应")
	check(Combat.has(s, foe, "exposed"), "湿加导电兵器的重击能打出元素破绽")
	check(Aim.should_aim(s, Db.get_data(), h, Db.get_data().skills.strike, foe), "元素破绽后重击可进处决瞄准")

	var phys := Growth.fresh()
	var board: Dictionary = Session.decode(phys.continuum)
	Chapters.open(board, 2)
	Session.sync_build(board, phys)
	var hero: Dictionary = Rules.unit(board, "hero")
	var mage: Dictionary = Rules.unit(board, "world_foe_0")
	hero.pos = Vector2i(6, 3)
	mage.pos = Vector2i(9, 3)
	Board.tile(board, Vector2i(12, 3)).type = "wall"
	var hit := Session.apply(board, phys, {"type": "skill", "id": "hero", "skill": "strike", "target": mage.pos})
	check(hit.ok, "重击可以推敌")
	check(Combat.has(s if false else board, mage, "exposed") or hit.ev.any(func(e): return e.get("t") == "knock" and e.get("wall", false)), "重击借墙或拆甲能走物理破绽路径")
	if not Combat.has(board, mage, "exposed"):
		# 若这一推没有撞墙，再近打一次靠近墙的位置补验。
		hero.acted = false
		hero.ready_at = Clock.time_of(board)
		mage.pos = Vector2i(10, 3)
		hit = Session.apply(board, phys, {"type": "skill", "id": "hero", "skill": "strike", "target": mage.pos})
	check(Combat.has(board, mage, "exposed"), "重击撞墙后出现物理破绽")
	check(Aim.should_aim(board, Db.get_data(), hero, Db.get_data().skills.strike, mage), "物理破绽后可进处决")
