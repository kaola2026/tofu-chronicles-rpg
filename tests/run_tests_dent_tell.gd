## dent-tell:棋盘上能看见当前外层的凹/撬/破。不改耐久,脱落的不标,不盖住「里」。
extends RefCounted

const Rules = preload("res://core/rules.gd")
const C = preload("res://core/combat.gd")
const Db = preload("res://core/db.gd")
const BV = preload("res://view/board_view.gd")

const NAMES := ["t_version", "t_badges_show", "t_outer_only", "t_follow_inner", "t_shed_quiet", "t_line"]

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

func A(spec: Array) -> Dictionary:
	return t.arena(spec)

func t_version() -> void:
	ok(str(db.config.version) == "dent-tell", "版本 dent-tell")

## 盔凹在护颈上=撬,胸上单层皮=凹,脚甲只剩一下=破。三枚徽章都出现。
func t_badges_show() -> void:
	var s := A([["hero", Vector2i(2, 2)]])
	var h = U(s, "hero")
	h.equip = ["gorget", "helm", "leather", "greaves"]
	h.broken = {}
	h.dented = {"helm": true, "leather": true}
	h.wear = {"greaves": 1}
	ok(C.outer_tell(db, h, "head") == "撬", "盔在里层护颈上:撬")
	ok(C.outer_tell(db, h, "torso") == "凹", "单层皮甲:凹")
	ok(C.outer_tell(db, h, "leg") == "破", "耐久只剩一下:破")
	ok(C.outer_tell(db, h, "arm") == "", "没有甲的手不标")
	var lay: Dictionary = BV.mark_layout(Vector2.ZERO, ThemeDB.fallback_font, [], [], "", "勇", C.tell_map(db, h))
	var words := {}
	for b in lay.badges:
		words[str(b.text)] = b
	ok(words.has("撬头") and words.has("凹躯") and words.has("破脚"), "凹/撬/破徽章出现 " + str(words.keys()))
	ok(words["凹躯"].color.to_html(false) != BV.INNER_COL.to_html(false), "凹不是琥珀里")
	ok(words["撬头"].color.to_html(false) == BV.TELL_COL["撬"].to_html(false), "撬用撬的颜色")
	var bar: Rect2 = BV.hp_bar_rect(Vector2.ZERO)
	for b in lay.badges:
		ok(b.rect.end.y <= bar.position.y and not b.rect.intersects(bar), "徽章不压血条")
	h.wear = {}
	h.broken = {}
	h.dented = {}
	h.patch = {"leather": 9}
	ok(C.outer_tell(db, h, "torso") == "破" and C.armor(db, h, "torso") > 0, "加固着的破甲仍标破,甲还在")

## 盖住的里层凹了也不标;标在当前外层。
func t_outer_only() -> void:
	var s := A([["hero", Vector2i(1, 1)], ["mail_guard", Vector2i(4, 4)]])
	var g = U(s, "mail_guard")
	g.dented = {"oiled": true}
	ok(C.outer_tell(db, g, "torso") == "" and C.outer_tell(db, g, "arm") == "", "里层凹、外层完好:不标")
	g.dented = {"plate": true}
	ok(C.outer_tell(db, g, "torso") == "撬", "板甲盖着油皮:胸标撬")
	ok(C.outer_tell(db, g, "arm") == "凹", "手只有板甲:手标凹")
	ok(C.armor(db, g, "torso") > 0, "标撬时甲还在")

## 外层脱落后,标改看新外层,并跟琥珀「里」分开。
func t_follow_inner() -> void:
	var s := A([["hero", Vector2i(1, 1)], ["mail_guard", Vector2i(4, 4)]])
	var g = U(s, "mail_guard")
	g.dented = {"plate": true, "oiled": true}
	ok(C.outer_tell(db, g, "torso") == "撬", "两层都凹时先标外层撬")
	C.break_gear(db, [], g, "plate")
	ok(not g.broken.has("oiled") and C.armor(db, g, "torso") > 0, "外层脱了,里层还挡")
	ok(C.outer_tell(db, g, "torso") == "凹", "标跟到新外层的凹")
	ok(C.outer_tell(db, g, "arm") == "", "板甲脱落的手不再标凹")
	var bare: Array = C.bare_parts(db, g)
	var inner: Array = C.inner_parts(db, g)
	ok("torso" in inner and "arm" in bare, "胸是里,手是裸")
	var lay: Dictionary = BV.mark_layout(Vector2.ZERO, ThemeDB.fallback_font, bare, inner, "燃", "叠", C.tell_map(db, g))
	var inner_b := {}
	var dent_b := {}
	for b in lay.badges:
		if str(b.text).begins_with("里"):
			inner_b = b
		if str(b.text).begins_with("凹"):
			dent_b = b
	ok(inner_b.get("text", "") == "里躯" and inner_b.color.to_html(false) == "c08020", "里仍是琥珀里躯")
	ok(dent_b.get("text", "") == "凹躯", "新外层凹躯")
	ok(not inner_b.is_empty() and not dent_b.is_empty() and not inner_b.rect.intersects(dent_b.rect), "凹不挡住里")
	ok(not lay.name_glyph.intersects(inner_b.rect) and not lay.name_glyph.intersects(dent_b.rect), "名字不压徽章")
	var s2 := A([["mail_guard", Vector2i(3, 3)]])
	var fresh = U(s2, "mail_guard")
	fresh.dented = {"plate": true}
	C.break_gear(db, [], fresh, "plate")
	ok(C.outer_tell(db, fresh, "torso") == "", "新外层完好:不把撬留在上面")
	ok("torso" in C.inner_parts(db, fresh), "完好里层仍有里")

## 没甲、已经脱落,不标凹撬破。
func t_shed_quiet() -> void:
	var s := A([["hero", Vector2i(1, 1)], ["archer", Vector2i(3, 3)]])
	var a = U(s, "archer")
	ok(C.outer_tell(db, a, "torso") == "" and C.tell_line(db, a) == "", "完好甲不标")
	C.break_gear(db, [], a, "leather")
	ok(C.armor(db, a, "torso") == 0 and C.outer_tell(db, a, "torso") == "", "皮甲脱落后不标凹撬破")
	var lay: Dictionary = BV.mark_layout(Vector2.ZERO, ThemeDB.fallback_font, C.bare_parts(db, a), C.inner_parts(db, a), "", "弓", C.tell_map(db, a))
	for b in lay.badges:
		var tx := str(b.text)
		ok(not tx.begins_with("凹") and not tx.begins_with("撬") and not tx.begins_with("破"), "脱落只剩裸,没有凹撬破 %s" % tx)
	ok(lay.badges[0].text == "裸躯", "单层脱落仍是裸躯")

func t_line() -> void:
	var s := A([["hero", Vector2i(2, 2)]])
	var h = U(s, "hero")
	h.equip = ["gorget", "helm", "leather"]
	h.broken = {}
	h.dented = {"helm": true, "leather": true}
	ok(C.tell_line(db, h) == "盔:撬 / 胸:凹", "抬头一行 %s" % C.tell_line(db, h))
