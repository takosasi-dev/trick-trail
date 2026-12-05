# 入力の動作名(§9.1)を、起動時に InputMap へ登録する。キーボードとゲームパッドの両方(区間のやり直し R・Back は仕様書に無い。Phase 2 の決定で残す)。
# keymap(保存のキーの割り当て、動作 → physical_keycode)があれば、その動作のキーボードのキーだけ差し替える(パッドはそのまま)。
# 写し元: tether-blade の ui/input_setup.gd(コミット 006ed18)の形。動作と割り当てはこのゲームの物(Phase 2 までは ui/main.gd の BINDINGS)。
extends RefCounted

const B := preload("res://core/balance.gd")
const Kit := preload("res://ui/kit.gd")

# [キー, ボタン, 軸, 軸の向き]。軸が -1 なら軸なし
const BINDINGS := {
	"dir_left": [KEY_A, JOY_BUTTON_DPAD_LEFT, JOY_AXIS_LEFT_X, -1.0],
	"dir_right": [KEY_D, JOY_BUTTON_DPAD_RIGHT, JOY_AXIS_LEFT_X, 1.0],
	"dir_up": [KEY_W, JOY_BUTTON_DPAD_UP, JOY_AXIS_LEFT_Y, -1.0],
	"dir_down": [KEY_S, JOY_BUTTON_DPAD_DOWN, JOY_AXIS_LEFT_Y, 1.0],
	"ollie": [KEY_SPACE, JOY_BUTTON_A, -1, 0.0],
	"flip": [KEY_J, JOY_BUTTON_X, -1, 0.0],
	"grab": [KEY_K, JOY_BUTTON_B, -1, 0.0],
	"grind": [KEY_L, JOY_BUTTON_Y, -1, 0.0],
	"push": [KEY_SHIFT, JOY_BUTTON_RIGHT_SHOULDER, -1, 0.0],
	"restart": [KEY_R, JOY_BUTTON_BACK, -1, 0.0],
	"pause": [KEY_ESCAPE, JOY_BUTTON_START, -1, 0.0],
}


## 動作を全部登録し直し、keymap のキーを入れ、メニューにパッドの A・B を足す。何度呼んでもよい。
static func setup(keymap: Dictionary = {}) -> void:
	for action: String in BINDINGS:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		var b: Array = BINDINGS[action]
		InputMap.add_action(action, 0.5)
		var key := InputEventKey.new()
		key.physical_keycode = int(keymap.get(action, b[0]))
		InputMap.action_add_event(action, key)
		var pad := InputEventJoypadButton.new()
		pad.button_index = b[1]
		InputMap.action_add_event(action, pad)
		if int(b[2]) >= 0:
			var axis := InputEventJoypadMotion.new()
			axis.axis = b[2]
			axis.axis_value = b[3]
			InputMap.action_add_event(action, axis)
	Kit.add_pad_menu_keys()
