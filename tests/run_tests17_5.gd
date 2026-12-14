## 17-5:叠甲外层脱落露出里层。外层破了部位还不裸,里层材质才算;单层破了不报里层。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const Binds = preload("res://core/binds.gd")
const Intel = preload("res://core/intel.gd")
const Fmt = preload("res://view/fmt.gd")
const Tags = preload("res://view/tags.gd")

const NAMES := ["t_outer_break_inner", "t_both_layers_bare", "t_single_no_inner",
	"t_pry_burn_shatter", "t_preview_layers", "t_mail_guard", "t_badge_clear"]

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
	db.config.difficulty = "normal"

func ok(c: bool, m: String) -> void:
	t.check(c, m)

func U(s, id):
	return Rules.unit(s, id)

func A(spec: Array) -> Dictionary:
	return t.arena(spec)

func texts_of(ev: Array) -> String:
	var bits: Array = []
	for e in ev:
		if e.t == "shatter":
			bits.append(Fmt.float_text(db, e, true))
		elif e.t == "text":
			bits.append(str(e.s))
	return " ".join(bits)

func layered(s: Dictionary) -> Dictionary:
	var a = U(s, "archer")
	a.equip = ["oiled", "plate"]
	a.broken = {}
	a.dented = {}
	return a

func t_outer_break_inner() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a := layered(s)
	ok(C.armor(db, a, "torso") == 6, "板甲+油皮:躯干甲相加")
	ok(C.metal_on(db, a, "torso") and "conductive" in C.tags(s, db, a), "外层铁还在:按铁导电")
	ok(not "flammable_gear" in C.tags(s, db, a), "油皮被板甲盖住:可燃先不算")
	ok(C.bare_parts(db, a).is_empty() and C.inner_parts(db, a).is_empty(), "两层都完好:不裸也不报里层")
	var ev := []
	C.break_gear(db, ev, a, "plate")
	var sh: Dictionary = ev[0]
	ok(sh.t == "shatter" and sh.inner == ["torso"] and not "torso" in sh.bare, "外层碎:事件报露里层,躯干不裸")
	ok("arm" in sh.bare and sh.inner_mat == "leather", "板甲还盖着手:手裸露,里层材质是皮")
	ok(not "torso" in C.bare_parts(db, a) and C.armor(db, a, "torso") == 2, "躯干仍有油皮甲")
	ok(C.inner_parts(db, a) == ["torso"], "徽章数据:里层部位是躯干")
	ok(not C.metal_on(db, a, "torso") and not "conductive" in C.tags(s, db, a), "铁甲掉了:不再导电")
	ok("flammable_gear" in C.tags(s, db, a), "里层油皮露出来:可燃按里层算")
	var ft: String = Fmt.float_text(db, sh, true)
	ok("外甲脱落" in ft and "里层皮" in ft and "手裸露" in ft, "飘字:外甲脱落+里层皮+手裸露 %s" % ft)
	ok(not "躯干裸露" in ft and not "里层仍挡" in ft.replace("里层皮", ""), "躯干不报裸露")
	ok(not Binds.vital(db, a, "torso", s) and not "torso" in C.aim_parts(s, db, a), "里层还在:躯干不是要害,也不能直接瞄")
	ok("arm" in C.aim_parts(s, db, a), "裸手仍可瞄")
	ok(Fmt.part_mark(false, true) == "(里层)" and Fmt.part_mark(true, false) == "(裸露)", "部位菜单:里层和裸露两种角标")

func t_both_layers_bare() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a := layered(s)
	C.break_gear(db, [], a, "plate")
	var ev := []
	C.break_gear(db, ev, a, "oiled")
	var sh: Dictionary = ev[0]
	ok(sh.get("inner", []).is_empty() and "torso" in sh.bare, "里层也碎:事件报躯干裸露,没有露里层")
	ok("torso" in C.bare_parts(db, a) and C.armor(db, a, "torso") == 0 and C.inner_parts(db, a).is_empty(), "两层都没了:真正裸露")
	ok(not "flammable_gear" in C.tags(s, db, a) and not "conductive" in C.tags(s, db, a), "两层材质都没了")
	var ft: String = Fmt.float_text(db, sh, true)
	ok("躯干裸露" in ft and not "里层" in ft and not "外甲脱落" in ft, "飘字只报裸露 %s" % ft)
	ok("torso" in C.aim_parts(s, db, a) and Binds.vital(db, a, "torso", s), "裸露躯干:可瞄且是要害,和现网一致")

func t_single_no_inner() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a = U(s, "archer")
	var ev := []
	C.break_gear(db, ev, a, "leather")
	ok(ev[0].get("inner", []).is_empty() and ev[0].bare == ["torso"], "单层皮甲:只报躯干裸露")
	var ft: String = Fmt.float_text(db, ev[0], true)
	ok("躯干裸露" in ft and not "里层" in ft and not "外甲脱落" in ft, "单层不误报里层 %s" % ft)
	ok(C.inner_parts(db, a).is_empty() and "torso" in C.bare_parts(db, a), "单层没有里层徽章")
	var s2 := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var b := layered(s2)
	var ev2 := []
	C.break_gear(db, ev2, b, "oiled")
	ok(ev2[0].get("inner", []).is_empty() and C.armor(db, b, "torso") == 4, "先撬里衬、外层铁还在:不报露里层,躯干仍有甲")
	ok(not "里层" in Fmt.float_text(db, ev2[0], true) and not "torso" in C.bare_parts(db, b), "里衬先掉:不说里层仍挡,也不裸")

func t_pry_burn_shatter() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a := layered(s)
	C.hit(s, db, [], a, 3, "torso")
	ok(a.dented.has("plate") and not a.dented.has("oiled"), "砸凹打在外层板甲上")
	var ev := []
	ok(C.pry(db, ev, a, "torso") == "plate", "撬落撬掉外层")
	ok(a.broken.has("plate") and not a.broken.has("oiled") and not "torso" in C.bare_parts(db, a), "撬掉板甲:油皮还在,躯干不裸")
	var ft: String = texts_of(ev)
	ok("被撬落" in ft and "外甲脱落" in ft and "里层皮" in ft and not "躯干裸露" in ft, "撬落飘字露里层 %s" % ft)
	var s2 := A([["hero", Vector2i(0, 0)], ["archer", Vector2i(3, 3)]])
	var b = U(s2, "archer")
	b.equip = ["oiled", "plate"]
	b.broken = {}
	var evb := []
	C.burn_gear(s2, db, evb, b)
	ok(b.broken.is_empty(), "油皮在铁甲底下:火烧不掉里层")
	b.equip = ["leather", "bark"]
	C.burn_gear(s2, db, evb, b)
	ok(b.broken.has("bark") and not b.broken.has("leather") and C.armor(db, b, "torso") == 2, "外层树皮烧毁,里层皮还在")
	ok(evb[-1].get("burnt", false) and evb[-1].inner == ["torso"] and not "torso" in evb[-1].bare, "烧毁事件:露里层,躯干不裸")
	var s3 := A([["hero", Vector2i(0, 0)], ["archer", Vector2i(3, 3)]])
	var c = U(s3, "archer")
	c.equip = ["leather", "bark"]
	c.broken = {}
	C.set_status(s3, db, [], c, "frozen")
	var evs := []
	C.hit(s3, db, evs, c, 6, "torso")
	ok(c.broken.has("bark") and not c.broken.has("leather"), "碎冰打穿:只碎外层树皮")
	ok(evs.any(func(e): return e.t == "shatter" and e.equip == "bark" and e.get("inner", []) == ["torso"] and not "torso" in e.bare), "shatter 事件区分露里层")
	var s4 := A([["hero", Vector2i(0, 0)], ["tree", Vector2i(3, 3)]])
	var tr = U(s4, "tree")
	C.set_status(s4, db, [], tr, "frozen")
	var ev4 := []
	C.hit(s4, db, ev4, tr, 6, "torso")
	var one: String = texts_of(ev4)
	ok(tr.broken.has("bark") and "裸露" in one and not "里层" in one and "torso" in C.bare_parts(db, tr), "单层树皮碎了就裸露,不报里层 %s" % one)

func t_preview_layers() -> void:
	var s := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a := layered(s)
	C.hit(s, db, [], a, 3, "torso")
	var info: Dictionary = Intel.inspect(s, db, U(s, "hero"), a)
	var line: String = Fmt.intel(db, a, info)
	ok("受损外层(可撬):板甲" in line and "里层完好:浸油皮甲" in line, "解析能分出凹了的外层和完好里层")
	ok(not "里层仍挡" in line and not "裸露:" in line, "还没脱落:不说仍挡,也不说裸露")
	ok(Tags.has_label(Tags.equip_tags("plate", a), "外层可撬"), "板甲词条:外层可撬")
	ok(Tags.has_label(Tags.equip_tags("oiled", a), "里层完好"), "油皮词条:里层完好")
	ok(Tags.has_label(Tags.intel_tags(db, a, info), "外层可撬") and Tags.has_label(Tags.intel_tags(db, a, info), "里层完好"), "解析胶囊同样分开")
	C.break_gear(db, [], a, "plate")
	var info2: Dictionary = Intel.inspect(s, db, U(s, "hero"), a)
	var line2: String = Fmt.intel(db, a, info2)
	ok("里层仍挡:浸油皮甲" in line2 and "裸露:手" in line2 and not "裸露:躯干" in line2, "脱落后解析写里层仍挡,只把裸手算裸露")
	ok(Tags.has_label(Tags.equip_tags("oiled", a), "里层仍挡"), "油皮词条改成里层仍挡")
	var s1 := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var lone = U(s1, "archer")
	C.hit(s1, db, [], lone, 3, "torso")
	var lone_line: String = Fmt.intel(db, lone, Intel.inspect(s1, db, U(s1, "hero"), lone))
	ok("受损(可撬):皮甲" in lone_line and not "里层" in lone_line and not "外层" in lone_line, "单层凹痕不报里层")

func t_mail_guard() -> void:
	ok(db.units.mail_guard.equip == ["oiled", "plate"], "叠甲卫:里层油皮+外层板甲")
	ok(["mail_guard", "slime"] in db.themes.ruins.groups, "废墟会遇到叠甲卫")
	var s := A([["hero", Vector2i(1, 1)], ["mail_guard", Vector2i(4, 4)]])
	var g = U(s, "mail_guard")
	ok(C.armor(db, g, "torso") == 6 and C.outer_gear(db, g, "torso") == "plate", "上场时躯干两层,外层是板甲")
	ok("conductive" in C.tags(s, db, g) and not "flammable_gear" in C.tags(s, db, g), "上场先按外层铁,油皮还没露")

## 徽章:里层琥珀,真裸露才是红;字形停在绿血条上方。
func _clear_of_bar(lay: Dictionary, bar: Rect2, what: String) -> void:
	var boxes: Array = [lay.name_glyph]
	if lay.status_glyph.size.x > 0.0:
		boxes.append(lay.status_glyph)
	for b in lay.badges:
		boxes.append(preload("res://view/board_view.gd")._glyph(ThemeDB.fallback_font, b.baseline, b.text, int(b.size)))
		ok(b.rect.end.y <= bar.position.y, "%s 徽章底边不压进血条" % what)
	for i in boxes.size():
		var g: Rect2 = boxes[i]
		ok(g.end.y <= bar.position.y and g.position.y >= 0.0, "%s 字形在血条上方且不出格 %s" % [what, g])
		ok(not g.intersects(bar), "%s 字形不与血条相交" % what)
		for j in range(i + 1, boxes.size()):
			ok(not g.intersects(boxes[j]), "%s 名字/状态/徽章互不叠字" % what)

func t_badge_clear() -> void:
	var BV = preload("res://view/board_view.gd")
	var font: Font = ThemeDB.fallback_font
	var origin := Vector2.ZERO
	var bar: Rect2 = BV.hp_bar_rect(origin)
	var none: Dictionary = BV.mark_layout(origin, font, [], [], "", "弓")
	ok(none.marks == false, "没有里层也没有裸露:不画徽章")
	var s := A([["hero", Vector2i(2, 3)], ["mail_guard", Vector2i(4, 4)]])
	var g = U(s, "mail_guard")
	C.break_gear(db, [], g, "plate")
	var bare: Array = C.bare_parts(db, g)
	var inner: Array = C.inner_parts(db, g)
	ok(inner == ["torso"] and "arm" in bare and not "torso" in bare, "叠甲卫外层板甲掉了:躯干是里层,手才裸")
	var lay: Dictionary = BV.mark_layout(origin, font, bare, inner, "燃", "叠甲")
	var inner_b: Dictionary = {}
	var bare_b: Dictionary = {}
	for b in lay.badges:
		if str(b.text).begins_with("里"):
			inner_b = b
		if str(b.text).begins_with("裸"):
			bare_b = b
	ok(inner_b.text == "里躯" and inner_b.color.to_html(false) == "c08020", "里层徽章琥珀「里躯」")
	ok(bare_b.text == "裸手" and bare_b.color.to_html(false) != "c08020", "裸露徽章不是琥珀")
	_clear_of_bar(lay, bar, "外层脱落后")
	var s1 := A([["hero", Vector2i(2, 3)], ["archer", Vector2i(3, 3)]])
	var a = U(s1, "archer")
	C.break_gear(db, [], a, "leather")
	var lay1: Dictionary = BV.mark_layout(origin, font, C.bare_parts(db, a), C.inner_parts(db, a), "", "弓")
	ok(lay1.badges.size() == 1 and lay1.badges[0].text == "裸躯", "单层皮甲破了只写裸躯")
	ok(lay1.badges[0].color.to_html(false) == "d0204a", "躯干真裸露是红裸")
	ok(not str(lay1.badges[0].text).contains("里"), "单层不误报里")
	_clear_of_bar(lay1, bar, "单层裸露")
