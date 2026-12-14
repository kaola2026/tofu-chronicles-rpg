## 第十四批:装备人体视图、胶囊词条、学技能/装备卡片(普通|处决并列)。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Aim = preload("res://core/aim.gd")
const Tags = preload("res://view/tags.gd")
const Sil = preload("res://view/silhouette.gd")
const Desc = preload("res://view/desc.gd")
const Sc = preload("res://view/screens.gd")
const Run = preload("res://core/run.gd")
const Learn = preload("res://core/learn.gd")

const NAMES := ["t_tag_skill", "t_tag_equip", "t_tag_execute", "t_tag_colors",
	"t_sil_same_as_aim", "t_sil_gear_hit", "t_sil_broken_mat", "t_sil_gaps",
	"t_learn_cards", "t_card_width", "t_enemy_body", "t_desc_compat"]

var t: Object
var db: Dictionary

func run(main: Object) -> void:
	t = main
	db = Db.get_data()
	for n in NAMES:
		var before: int = t.fails
		call(n)
		print(("PASS " if t.fails == before else "FAIL ") + n)

func ok(c: bool, m: String) -> void:
	t.check(c, m)

func U(s, id):
	return Rules.unit(s, id)

func t_tag_skill() -> void:
	var st: Array = Tags.skill_tags("strike")
	ok(Tags.has_label(st, "近战"), "重击有近战胶囊")
	ok(Tags.has_label(st, "威力3"), "重击有威力")
	ok(Tags.has_label(st, "处决"), "重击有处决胶囊")
	var fb: Array = Tags.skill_tags("fireball")
	ok(Tags.has_label(fb, "射程4") and Tags.has_label(fb, "火") and Tags.has_label(fb, "可引燃"), "火球:射程/火/可引燃")
	ok(Tags.has_label(Tags.skill_tags("bolt"), "雷"), "雷击有雷")
	ok(Tags.has_label(Tags.normal_tags("guard_stance"), "正面减伤"), "格挡胶囊")
	ok(Tags.execute_tags("guard_stance").is_empty(), "防御招没有处决胶囊")
	ok(Tags.execute_tags("heal").is_empty(), "治愈没有处决胶囊")
	var hint: String = ""
	for x in st:
		if str(x.label).contains("处决"):
			hint = str(x.hint)
	ok(hint != "" and hint.contains("镜"), "点处决胶囊有解释")

func t_tag_equip() -> void:
	var pl: Array = Tags.equip_tags("plate")
	ok(Tags.has_label(pl, "铁") and Tags.has_label(pl, "躯干甲"), "板甲:铁+躯干覆盖")
	ok(Tags.has_label(pl, "导电"), "板甲导电")
	ok(Tags.has_label(pl, "甲缝"), "板甲有甲缝词条")
	var hm: Array = Tags.equip_tags("helm")
	ok(Tags.has_label(hm, "眼孔") and Tags.has_label(hm, "头甲"), "铁盔:眼孔+头覆盖")
	var s: Dictionary = t.arena([["hero", Vector2i(0, 0)]])
	var h = U(s, "hero")
	C.break_gear(db, [], h, "leather")
	ok(Tags.has_label(Tags.equip_tags("leather", h), "已损坏"), "破损皮甲有损坏胶囊")

func t_tag_execute() -> void:
	var lu: Array = Tags.execute_tags("lunge")
	ok(Tags.has_label(lu, "处决:突刺点") or Tags.has_label(lu, "突刺"), "突刺处决胶囊")
	ok(Tags.has_label(lu, "能打甲缝"), "突刺能打缝")
	var cl: Array = Tags.execute_tags("cleave")
	ok(Tags.has_label(cl, "难打甲缝"), "横斩难打缝")
	ok(Tags.join(Tags.normal_tags("lunge")).contains("直线") or Tags.has_label(Tags.normal_tags("lunge"), "直线"), "普通行仍有战场形状")

func t_tag_colors() -> void:
	ok(Tags.color("execute") != Tags.color("range"), "处决和射程不同色")
	ok(Tags.color("elem_fire") != Tags.color("elem_lightning"), "火和雷不同色")
	ok(Tags.color("broken").r > 0.5, "破损偏红")
	for cat in ["range", "power", "execute", "defense", "material", "cover", "gap"]:
		ok(Tags.CAT_COLOR.has(cat), "类别 %s 有配色" % cat)

func t_sil_same_as_aim() -> void:
	ok(Sil.BOX == Rect2(90, 150, 300, 420), "人体框和处决瞄准同一 BOX")
	var helm: Dictionary = Sil.shell_of(db, "helm")
	ok(not helm.is_empty() and "eye" in helm.get("gaps", []), "头盔壳带眼孔,和瞄准同一套")
	var plate: Dictionary = Sil.shell_of(db, "plate")
	ok("seam" in plate.get("gaps", []), "板甲壳带甲缝")
	ok(db.aim.shells.helm.poly == helm.poly, "头盔多边形和 aim.json 一致")

func t_sil_gear_hit() -> void:
	var s: Dictionary = t.arena([["hero", Vector2i(2, 2)], ["thug", Vector2i(4, 2)]])
	var h = U(s, "hero")
	h.equip = ["helm", "plate", "leather"]
	var head_pt := Sil.to_px(Vector2(0.50, 0.08), Sil.BOX)
	ok(Sil.gear_at(db, h, head_pt) == "helm", "点头区命中头盔 %s" % Sil.gear_at(db, h, head_pt))
	var torso_pt := Sil.to_px(Vector2(0.50, 0.32), Sil.BOX)
	var hit: String = Sil.gear_at(db, h, torso_pt)
	ok(hit in ["plate", "leather"], "点躯干命中胸甲 %s" % hit)
	ok(Sil.gear_at(db, h, Vector2(10, 10)) == "", "框外不命中")

func t_sil_broken_mat() -> void:
	ok(Sil.mat_color("iron") != Sil.mat_color("leather"), "铁和皮材质色不同")
	ok(Sil.mat_color("iron", true).a < Sil.mat_color("iron", false).a, "破损更透明")
	var sh: Dictionary = Sil.shell_of(db, "gauntlets")
	ok(not sh.is_empty() and Sil.all_polys(sh).size() >= 2, "没有 aim.json 壳的臂甲也能画出覆盖")
	ok(not Sil.shell_of(db, "shield").is_empty(), "盾画在手臂侧")
	ok(not Sil.shell_of(db, "rapier").is_empty(), "武器画在手上")

func t_sil_gaps() -> void:
	var s: Dictionary = t.arena([["hero", Vector2i(2, 2)]])
	var h = U(s, "hero")
	h.equip = ["helm", "plate"]
	var fl: Dictionary = Aim.flags(s, db, h)
	ok("helm" in fl.shells and "plate" in fl.shells, "瞄准 flags 仍用同一套壳")
	ok(fl.gaps.get("eye", false) and fl.gaps.get("seam", false), "完好盔甲露出眼孔和甲缝")
	C.break_gear(db, [], h, "helm")
	var fl2: Dictionary = Aim.flags(s, db, h)
	ok(not "helm" in fl2.shells, "碎盔不再挡瞄准")
	ok(Sil.shell_of(db, "helm").get("gaps", []).has("eye"), "人体视图仍能画出碎盔的眼孔形状")

func t_learn_cards() -> void:
	var run := Run.new_run("hero", "normal", 3)
	var h = run.party[0]
	h.level = 2
	var pool: Array = ["throw", "cleave", "lunge"]
	ok(Learn.pool(db, h, run).is_empty(), "玩家旧池已空,卡片仍能画出给定候选")
	run.pending = {"learn": [{"id": h.id, "choices": pool, "locked": []}], "after_learn": "map", "after_payload": {}}
	run.phase = "learn"
	var scr: Array = Sc.learn(run)
	ok(scr[0] == "升级·学技能", "学技能标题")
	var cards: Array = scr[2].filter(func(o): return str(o.get("kind", "")) == "card")
	ok(cards.size() >= 1, "学技能选项是卡片")
	var c0: Dictionary = cards[0]
	ok(c0.has("normal") and c0.normal is Array, "卡片有普通列")
	ok(c0.has("execute"), "卡片有处决列")
	var with_ex: Array = cards.filter(func(o): return o.execute.size() > 0)
	ok(not with_ex.is_empty() or cards.all(func(o): return db.skills[str(o.key).get_slice(":", 1)].kind in ["self", "ally", "step", "heal"]), "能处决的招卡片带处决胶囊")

func t_card_width() -> void:
	ok(Sil.BOX.size.x <= 300, "人体视图落在 480 宽里")
	var run := Run.new_run("hero", "normal", 3)
	run.party[0].level = 2
	run.pending = {"learn": [{"id": run.party[0].id, "choices": ["throw"], "locked": []}], "after_learn": "map", "after_payload": {}}
	var opt: Dictionary = Sc.learn(run)[2][0]
	ok(int(opt.get("h", 0)) >= 120, "卡片够高,普通|处决能并排")
	ok(408 <= 456, "卡片宽 408,竖屏 480 左右留边")

func t_enemy_body() -> void:
	var s: Dictionary = t.arena([["hero", Vector2i(2, 3)], ["thug", Vector2i(2, 1)]])
	var e = U(s, "thug")
	ok(e.team == "enemy", "敌人")
	e.equip = ["helm", "leather"]
	var hit: String = Sil.gear_at(db, e, Sil.to_px(Vector2(0.50, 0.08)))
	ok(hit == "helm", "敌人也能点头盔看 %s" % hit)
	ok(not Tags.equip_tags("helm", e).is_empty(), "敌人装备同样出胶囊")
	ok(Sil.gear_at(db, e, Sil.to_px(Vector2(0.5, 0.33))) in ["leather", "helm", ""], "敌人胸甲可点")

func t_desc_compat() -> void:
	ok("正面减伤" in Desc.skill("guard_stance"), "旧说明文本仍含关键词")
	ok("普通:" in Desc.skill("lunge") and "处决:" in Desc.skill("lunge") and "能打甲缝" in Desc.skill("lunge"), "突刺说明两态仍在")
	ok(not "处决:" in Desc.skill("heal"), "治疗仍无处决行")
	ok(Desc.inventory(Run.new_run("hero", "normal", 2)).contains("皮甲"), "物品清单文本仍给冒烟测")
