# コース選択の画面(§2 の area_select): 上に区域 1〜4 の札、下に選んだ区域のコース 4 つと最高点・一番の評価・ステッカー・お題。
# 開いていない区域・コースがまだ無い区域・閉じたコース(前のコースで評価 B 以上が要る。FR-13)は押せない。
# コースを読めなかった時は、main が理由を error に入れてこの画面へ戻す(§10)。Esc・B・もどるでタイトルへ。写し元: parry-storm の ui/area_select.gd(コミット 1c0a1b5)。
extends Control

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const Kit := preload("res://ui/kit.gd")
const CourseStore := preload("res://core/course_store.gd")

signal chose(what: String, arg: Variant)

var save: RefCounted  # save/save_store.gd
var area := 1
var error := ""
var course_buttons: Array = []  # 区域のコースのボタン(上から 1…4。閉じた物は押せない)
var area_buttons: Array = []


func _ready() -> void:
	Kit.fill(self)
	_build()


static func has_course(a: int, n: int) -> bool:
	return FileAccess.file_exists(CourseStore.DIR.path_join("%d-%d.json" % [a, n]))


func _build() -> void:
	for c: Node in get_children():
		if not c is ColorRect:
			c.queue_free()
	course_buttons = []
	area_buttons = []
	Kit.label(self, S.AREA_TITLE, Vector2(0, 40), 36)
	var tabs := HBoxContainer.new()
	tabs.position = Vector2(80, 120)
	tabs.add_theme_constant_override("separation", 12)
	add_child(tabs)
	for a in range(1, B.AREAS + 1):
		var open: bool = a <= save.areas_open()
		var b := Kit.button(tabs, S.area_tab(a, open, has_course(a, 1)), _pick_area.bind(a))
		b.disabled = not open or not has_course(a, 1)
		b.add_theme_font_size_override("font_size", 20)
		area_buttons.append(b)
	var box := Kit.menu(self, Vector2(120, 210), 1040)
	for n in range(1, B.COURSES_PER_AREA + 1):
		if not has_course(area, n):
			continue
		var id := "%d-%d" % [area, n]
		var open: bool = save.is_open(area, n)
		var best: Variant = save.best(id)
		var info := S.LOCKED if not open else (S.NOT_PLAYED if best == null else
			S.best_text(int(best["best"]), best["rank"], best["stickers"].size(), best["tasks"].size()))
		var b := Kit.button(box, S.course_row(id, info), func() -> void: chose.emit("play", [area, n]))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 22)
		b.disabled = not open
		course_buttons.append(b)
	Kit.button(box, S.BACK_BUTTON, func() -> void: chose.emit("back", null))
	if error != "":
		var l := Kit.label(self, error, Vector2(40, 620), 18, Kit.C_BAIL, HORIZONTAL_ALIGNMENT_LEFT, 1200)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	focus_first()


func _pick_area(a: int) -> void:
	area = a
	error = ""
	_build()


## 開いているコースのうち、まだ評価 B 以上を取っていない一番手前(無ければ最後の開いた物)を選ぶ。
func focus_first() -> void:
	var pick: Button = null
	for i in course_buttons.size():
		var b: Button = course_buttons[i]
		if b.disabled:
			break
		pick = b
		var best: Variant = save.best("%d-%d" % [area, i + 1])
		if best == null or not save.rank_at_least(best["rank"], save.OPEN_RANK):
			break
	if pick != null:
		pick.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		chose.emit("back", null)
