# 設定の画面(FR-17・FR-18): 効果音の音量・画面の揺れ(普通・半分・なし)・白い光の入り切り、キーの割り当てへ。
# 変えたらすぐ保存し、changed で main に知らせてすぐ効かせる。音量はつまみ(選んで左右)、揺れは押すたびに替わる札、白い光は入り切り。Esc・B でもどる。
# 写し元: parry-storm の ui/settings.gd(コミット 1c0a1b5)。判定のずれとタイミング合わせを外した。
extends Control

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const Kit := preload("res://ui/kit.gd")

signal chose(what: String, arg: Variant)
signal changed

var save: RefCounted  # save/save_store.gd
var sfx: HSlider
var shake: Button
var flash: CheckButton
var _sfx_label: Label


func _ready() -> void:
	Kit.fill(self)
	Kit.label(self, S.SETTINGS, Vector2(0, 40), 40)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.position = Vector2(200, 150)
	grid.add_theme_constant_override("h_separation", 32)
	grid.add_theme_constant_override("v_separation", 22)
	add_child(grid)
	var st: Dictionary = save.settings()
	_name(grid, S.SET_SFX)
	sfx = HSlider.new()
	sfx.min_value = 0.0
	sfx.max_value = 1.0
	sfx.step = B.SFX_STEP
	sfx.value = float(st["sfx"])
	sfx.custom_minimum_size = Vector2(360, 32)
	sfx.focus_mode = Control.FOCUS_ALL
	grid.add_child(sfx)
	_sfx_label = Label.new()
	_sfx_label.custom_minimum_size = Vector2(160, 0)
	grid.add_child(_sfx_label)
	sfx.value_changed.connect(func(v: float) -> void: _put("sfx", snappedf(v, B.SFX_STEP)))
	_name(grid, S.SET_SHAKE)
	shake = Kit.button(grid, "", _next_shake)
	shake.custom_minimum_size = Vector2(240, 0)
	grid.add_child(Control.new())
	_name(grid, S.SET_FLASH)
	flash = CheckButton.new()
	flash.focus_mode = Control.FOCUS_ALL
	flash.button_pressed = bool(st["flash"])
	flash.toggled.connect(func(on: bool) -> void: _put("flash", on))
	grid.add_child(flash)
	grid.add_child(Control.new())
	var box := Kit.menu(self, Vector2(440, 420), 400)
	Kit.button(box, S.SET_KEYS, func() -> void: chose.emit("keys", null))
	Kit.button(box, S.BACK_BUTTON, func() -> void: chose.emit("back", null))
	_refresh_labels()
	focus_first()


func _put(key: String, value: Variant) -> void:
	save.set_setting(key, value)
	_refresh_labels()
	changed.emit()


func _name(grid: GridContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	grid.add_child(l)


func _next_shake() -> void:
	var now: String = save.settings()["shake"]
	_put("shake", B.SHAKE_ORDER[(B.SHAKE_ORDER.find(now) + 1) % B.SHAKE_ORDER.size()])


func _refresh_labels() -> void:
	var st: Dictionary = save.settings()
	_sfx_label.text = S.percent(float(st["sfx"]))
	shake.text = S.SHAKE_NAMES[st["shake"]]
	flash.text = S.ON if st["flash"] else S.OFF


func focus_first() -> void:
	sfx.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		chose.emit("back", null)
