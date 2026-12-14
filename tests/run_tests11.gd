## 第十一批:开局内容循序渐进。不弹教程、不写教学战,只控敌人/地形/掉落/入口的首次出现。
extends RefCounted

const Run = preload("res://core/run.gd")
const RB = preload("res://core/run_battle.gd")
const Rw = preload("res://core/rewards.gd")
const Pace = preload("res://core/pace.gd")
const Db = preload("res://core/db.gd")
const Sc = preload("res://view/screens.gd")
const Learn = preload("res://core/learn.gd")
const Aim = preload("res://core/aim.gd")
const C = preload("res://core/combat.gd")

const NAMES := ["t_pace_early_battle", "t_pace_starter_kit", "t_pace_early_ui", "t_pace_first_elite",
	"t_pace_floor2_elements", "t_pace_shop_gate", "t_pace_learn_gate", "t_pace_relic_gate",
	"t_pace_hud_filters", "t_pace_open_later"]

var t: Object
var db: Dictionary

func run(main: Object) -> void:
	t = main
	db = Db.get_data()
	for n in NAMES:
		var before: int = t.fails
		db.config.difficulty = "normal"
		call(n)
		print(("PASS " if t.fails == before else "FAIL ") + n)

func ok(cond: bool, msg: String) -> void:
	t.check(cond, msg)

func t_pace_early_battle() -> void:
	var r := Run.new_run("hero", "normal", 7)
	var n: Dictionary = r.map.nodes[Run.available(r)[0]]
	var s: Dictionary = Rw.enter(r, n.id)
	ok(s.pace == "early" and r.phase == "battle", "第一场直接开战")
	ok(s.units.filter(func(u): return u.team == "player").size() == 1, "前几场只上主角")
	ok(s.units.filter(func(u): return u.team == "enemy").size() == 1, "前几场一只杂兵")
	var foe = s.units.filter(func(u): return u.team == "enemy")[0]
	ok(foe.tpl == "thug" and foe.skills == ["strike", "guard_stance"], "开局杂兵是无赖,普攻+格挡")
	ok(foe.equip == ["leather"] and foe.broken.has("leather"), "开局敌人破衣裸露,没有铁甲")
	ok(not foe.equip.any(func(e): return e in ["iron", "plate", "helm", "shield"]), "开局敌人无重甲")
	var h: Dictionary = s.units.filter(func(u): return u.team == "player")[0]
	ok(Aim.should_aim(s, db, h, db.skills.strike, foe), "开局就能处决瞄准,不等精英")
	var types := {}
	for row in s.tiles:
		for cell in row:
			types[cell.type] = true
	ok(not types.has("puddle") and not types.has("grass") and not types.has("mud"), "一层前几场地块无水草泥")
	ok(r.party[0].skills == ["strike", "guard_stance", "analyze"] and not "bolt" in r.party[0].skills, "转生者开局一攻一防")
	ok(Pace.skill_ok(r, "strike") and not Pace.skill_ok(r, "bolt") and not Pace.skill_ok(r, "flame"), "开局选项里没有元素招")
	ok(not Pace.open(r, "bag") and not Pace.open(r, "detail") and not Pace.open(r, "sockets") and not Pace.open(r, "triads"), "开局藏物品/详细/镶嵌/三维")

func t_pace_starter_kit() -> void:
	var r := Run.new_run("hero", "normal", 3)
	ok(r.party[0].skills.filter(func(sk): return sk != "analyze") == ["strike", "guard_stance"], "转生者:普攻+格挡")
	ok(r.party.size() >= 2, "有随行者")
	var extra: Array = r.party[1].skills.filter(func(sk): return sk != "analyze")
	ok(extra.size() <= 2 and extra.size() >= 1, "随行者最多一个职业招 %s" % [extra])
	ok(not extra.any(func(sk): return sk in ["fireball", "blaze", "inferno", "gale"]), "随行者开局没有高阶招")
	var dw := Run.new_run("hero_dwarf", "normal", 3)
	ok(dw.party[0].skills.filter(func(sk): return sk != "analyze") == ["strike", "patch_gear"], "矮人:普攻+加固")
	var dr := Run.new_run("hero_dragon", "normal", 3)
	ok(dr.party[0].skills.filter(func(sk): return sk != "analyze") == ["flame", "ward_vitals"], "龙人:火焰+护要害")
	var full: Array = db.units.hero.skills
	ok("bolt" in full and "flame" in full, "模板仍保留全套,沙盒不受影响")
	r.party[0].level = 2
	ok(Learn.pool(db, r.party[0], r).is_empty(), "玩家升级不再走旧池")
	var hero_nodes: Array = []
	for b in db.skill_trees.hero.branches:
		for n in b.nodes:
			hero_nodes.append(n.skill)
	ok("throw" in hero_nodes and not "bolt" in hero_nodes, "转生者树有投掷,没有雷击")
	var rec: Array = Sc.recruit({"party": r.party, "pending": {"recruits": ["ally_mage", "ally_warden"]}})
	var rec_txt := str(rec)
	ok(rec_txt.contains("重击") and rec_txt.contains("火焰") and rec_txt.contains("格挡架势"), "招募栏写起步套")
	ok(not rec_txt.contains("火球") and not rec_txt.contains("业火") and not rec_txt.contains("烈焰"), "招募栏不写高阶技")
	var st: Array = Sc.start("hero", "normal")
	ok(str(st[1]).contains("普攻") and str(st[1]).contains("职业招") and not str(st[1]).contains("宝箱"), "开局页只讲起步,不摊节点清单")
	var hero_row: String = ""
	for o in st[2]:
		if str(o.text).begins_with("[转生者") or str(o.text).begins_with("转生者"):
			hero_row = str(o.text)
	ok(hero_row.contains("重击") and hero_row.contains("格挡") and not hero_row.contains("雷击") and not hero_row.contains("火球"), "转生者行只写起步招")

func t_pace_early_ui() -> void:
	var r := Run.new_run("hero", "normal", 3)
	ok(not Pace.open(r, "bag"), "未打完两场:物品入口关")
	r.battles_done = 2
	ok(Pace.open(r, "bag") and not Pace.open(r, "sockets"), "两场后开物品,镶嵌仍关")
	ok("智" not in Sc.member_line(r.party[0], r), "未到二层:队员行不写智力")
	var rec1: Array = Sc.recruit({"party": r.party, "pending": {"recruits": ["ally_mage"]}})
	ok(str(rec1).contains("火焰") and str(rec1).contains("护住要害") and not str(rec1).contains("火球"), "一层招募只展示起步套")
	r.pending = {"stock": Rw.shop_stock(r, "ui")}
	var shop: Array = Sc.shop(r)
	ok(not str(shop[1]).contains("宝石") and shop[2].all(func(o): return not str(o.text).contains("镶嵌")), "一层商店界面无宝石/镶嵌")

func t_pace_first_elite() -> void:
	var r := Run.new_run("hero", "normal", 7)
	var eid := -1
	for n in r.map.nodes:
		if n.type == "elite":
			eid = n.id
			break
	ok(eid >= 0, "有精英")
	Rw.enter(r, eid)
	ok(r.phase == "battle" and r.seen_elite, "首个精英直接开战,不弹窗")
	var foes: Array = r.battle.units.filter(func(u): return u.team == "enemy")
	ok(foes.size() == 2, "一层精英仍是轻装对手")
	ok(foes.all(func(u): return u.tpl in ["thug", "archer", "slime"] and not u.equip.any(func(e): return e in ["iron", "plate", "helm"])), "一层精英还没有铁甲")
	ok(foes.all(func(u): return u.skills.size() <= 2), "一层精英最多两招")
	ok(Pace.open(r, "analyze"), "解析开局就可用")
	var ep: Variant = Pace.tile_p(r, {"type": "elite", "id": eid})
	ok(ep is Dictionary and ep.has("puddle") and ep.has("grass"), "一层精英用地形权重含水草")
	var has_puddle := false
	var has_fuel := false
	var has_fire := false
	for row in r.battle.tiles:
		for cell in row:
			if cell.type == "puddle":
				has_puddle = true
			if cell.type in ["grass", "wood"]:
				has_fuel = true
			if cell.st.has("fire"):
				has_fire = true
	ok(has_puddle and has_fuel and has_fire, "一层精英图必有水洼+草木+火焰地板")
	# 普战仍压扁:再开一局看首场
	var r2 := Run.new_run("hero", "normal", 7)
	var bn: Dictionary = r2.map.nodes[Run.available(r2)[0]]
	var s2: Dictionary = Rw.enter(r2, bn.id)
	var early_types := {}
	for row2 in s2.tiles:
		for cell2 in row2:
			early_types[cell2.type] = true
	ok(not early_types.has("puddle") and not early_types.has("grass") and not early_types.has("wood"), "普战仍无元素地形")

func t_pace_floor2_elements() -> void:
	ok(Run.floor_count() == 3, "一共三层")
	ok(float(db.run.floors[0].gold_mult) < float(db.run.floors[1].gold_mult) and float(db.run.floors[1].gold_mult) < float(db.run.floors[2].gold_mult), "金币随层加")
	var r := Run.new_run("hero", "normal", 9)
	ok(r.theme == "outskirts" and r.boss == "brigand", "第1层郊外+自己的Boss")
	Run.next_floor(r)
	ok(r.floor == 2 and r.theme in ["ruins", "wetland"], "第2层是原一层")
	var n: Dictionary = r.map.nodes[Run.available(r)[0]]
	var s: Dictionary = Rw.enter(r, n.id)
	ok(s.pace == "full" and Pace.tile_p(r, n) == null, "第2层用原主题地图")
	ok(Pace.open(r, "elements") and not Pace.skill_ok(r, "bolt"), "第2层开元素地形,非本属性仍学不到雷击")
	ok(s.units.any(func(u): return u.team == "enemy" and u.tpl in ["dwarf", "slime", "ghost", "mage", "tree", "stormcaller", "mossback", "crystal", "salamander"]), "第2层用原一层敌人")
	var r3 := Run.new_run("hero", "normal", 9)
	Run.next_floor(r3)
	Run.next_floor(r3, "tundra")
	ok(r3.floor == 3 and Pace.open(r3, "elements") and Pace.skill_ok(r3, "bolt") and Pace.skill_ok(r3, "flame"), "第3层起他人元素招也可学可买")
	ok(r3.party[0].skills.filter(func(sk): return sk != "analyze") == ["strike", "guard_stance"], "没学之前技能栏仍是起步套")
	var th: Dictionary = db.themes[r3.theme]
	ok(th.map.p.has("grass") or th.map.p.has("puddle") or th.map.p.has("ice") or th.map.p.has("snow"), "第3层主题地图带元素地形")
	var s3: Dictionary = Rw.enter(r3, Run.available(r3)[0])
	ok(s3.units.any(func(u): return u.team == "enemy" and u.tpl in ["dullahan", "mantis", "archer", "wolf", "icemage", "ghost", "harpy", "wisp", "salamander"]), "第3层用原二层敌人")
	ok(Pace.open(r3, "high_skills") and Pace.open(r3, "sockets") and Pace.open(r3, "triads") and Pace.open(r3, "complex_relics"), "第3层才开高阶/镶嵌/三维/复杂遗物")

func t_pace_shop_gate() -> void:
	var r := Run.new_run("hero", "normal", 5)
	var st: Array = Rw.shop_stock(r, "p1")
	ok(st.all(func(i): return i.kind != "gem" and i.kind != "scroll"), "一层货架无宝石/技能书")
	ok(st.filter(func(i): return i.kind == "relic").all(func(i): return Pace.relic_ok(r, i.id)), "一层只出简单遗物")
	r.floor = 2
	ok(Rw.shop_stock(r, "p2").all(func(i): return i.kind != "gem"), "二层货架仍无宝石")
	r.floor = 3
	var st2: Array = Rw.shop_stock(r, "p3")
	ok(st2.any(func(i): return i.kind == "gem") and st2.any(func(i): return i.kind == "scroll"), "三层货架才有宝石和技能书")

func t_pace_learn_gate() -> void:
	var r := Run.new_run("hero", "normal", 3)
	var h: Dictionary = r.party[0]
	h.level = 5
	ok(Learn.pool(db, h, r).is_empty(), "玩家学技能不再走层门池")
	ok(not Pace.skill_ok(r, "fireball") and not Pace.skill_ok(r, "gale"), "一层商店/卷轴仍没有高阶咒文")
	r.floor = 3
	ok(Pace.skill_ok(r, "fireball") and Pace.skill_ok(r, "thunder_line"), "三层起高阶咒文才过层门")

func t_pace_relic_gate() -> void:
	var r := Run.new_run("hero", "normal", 4)
	ok(Pace.relic_ok(r, "anvil") and not Pace.relic_ok(r, "ember_heart") and not Pace.relic_ok(r, "chain"), "一层只给简单遗物")
	var n := {"id": 0, "type": "elite", "row": 2}
	var s: Dictionary = RB.build(r, n)
	s.over = "win"
	var out: Dictionary = RB.finish(r, s)
	ok(out.relic == "" or out.relic in Pace.cfg().simple_relics, "一层精英掉简单遗物")

func t_pace_hud_filters() -> void:
	var r := Run.new_run("hero", "normal", 2)
	ok(not Pace.open(r, "bag") and not Pace.open(r, "detail"), "HUD 开局藏物品和详细")
	ok(not Pace.open(r, "elements"), "一层未到元素")

func t_pace_open_later() -> void:
	var r := Run.new_run("hero", "normal", 1)
	Pace.open_all(r)
	ok(Pace.open(r, "sockets") and Pace.skill_ok(r, "inferno") and Pace.relic_ok(r, "ember_heart"), "open_all 打开全部入口")
	ok(Rw.shop_stock(r, "all").any(func(i): return i.kind == "gem"), "全开后商店有宝石")
