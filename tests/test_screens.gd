# 画面のテスト(窓なし、ui/main.gd の切り替え): タイトル → コース選択 → 走り → 一時停止から「走りを終える」→ 結果 → 保存・次のコースが開く・
# 閉じたコースと読めないコースはコース選択に理由・一時停止(手で・窓から離れた・パッドが抜けた)・押されたままのボタンは離すまで渡さない・
# 設定がすぐ効いて保存される・キーの割り当て・どの画面も開いた時にボタンが選ばれている・パッドの A と B がメニューの決定と戻る。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const Main := preload("res://ui/main.gd")
const Save := preload("res://save/save_store.gd")
const Replay := preload("res://core/replay.gd")
const Kit := preload("res://ui/kit.gd")
const Title := preload("res://ui/title.gd")
const AreaSelect := preload("res://ui/area_select.gd")
const Result := preload("res://ui/result.gd")
const Pause := preload("res://ui/pause.gd")
const Settings := preload("res://ui/settings.gd")
const KeysView := preload("res://ui/keys_view.gd")
const RunView := preload("res://ui/run_view.gd")

const PATH := "user://test_screens_save.json"


func _main() -> Node2D:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	var m: Node2D = Main.new()
	m.save_path = PATH
	(Engine.get_main_loop() as SceneTree).root.add_child(m)
	return m


func _done(m: Node2D) -> void:
	m.save.reset_keys()
	m.apply_keys()
	m.free()
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


## 走りの画面を n フレーム回す。
static func _frames(m: Node2D, n: int) -> void:
	for i in n:
		if m.run_view == null:
			return
		m.run_view._process(1.0 / 60.0)


## 今の走りに記録を流し切り、一時停止から「走りを終える」で結果の画面まで進める。
func _replay_and_finish(m: Node2D) -> void:
	var v: Node2D = m.run_view
	v.feed = Replay.expand(Replay.load_replay(v.world.course["id"])["inputs"])
	v.fast_steps = B.SMOKE_STEPS_PER_FRAME
	v.result_delay = 0.0
	_frames(m, 60)
	m.open_pause("")
	m.top().chose.emit("finish", null)
	_frames(m, 10)


func test_title_area_run_result_saved() -> bool:
	var m := _main()
	ok(m.screen is Title, "最初はタイトル")
	ok(m.screen.first.has_focus(), "タイトルではじめるが選ばれている")
	m.screen.first.pressed.emit()
	ok(m.screen is AreaSelect, "はじめる → コース選択")
	eq(m.screen.course_buttons.size(), B.COURSES_PER_AREA, "区域 1 のコース 4")
	ok(m.screen.course_buttons[0].has_focus(), "1-1 が選ばれている")
	ok(m.screen.course_buttons[1].disabled and m.screen.course_buttons[1].text.contains(S.LOCKED), "1-2 は閉じている")
	ok(m.screen.area_buttons[1].disabled, "区域 2 はまだ開いていない")
	m.screen.course_buttons[0].pressed.emit()
	ok(m.screen is RunView and m.run_view.world.course["id"] == "1-1", "1-1 が始まる")
	_replay_and_finish(m)
	ok(m.screen is Result, "走りを終えると結果の画面")
	if m.screen is Result:
		eq(m.screen.info["id"], "1-1", "結果のコース")
		eq(m.screen.info["rank"], "A", "記録の評価")
		eq(m.screen.info["rec"]["opened"], "1-2", "1-2 が開いた")
		ok(not m.screen.info["best_chain"].is_empty(), "一番長い連鎖がある")
		eq(m.screen.first.text, S.NEXT, "次のコースが選ばれている")
		ok(m.screen.first.has_focus(), "次のコースにフォーカス")
	var disk: Variant = Save.parse(FileAccess.get_file_as_string(PATH))
	ok(disk is Dictionary and disk["courses"].has("1-1"), "1-1 の記録が保存された")
	m.screen.accept_at = 0  # 出た直後の決定を受けない間(test_result_ignores_input_right_after_shown)を飛ばす
	m.screen.first.pressed.emit()
	ok(m.screen is RunView and m.run_view.world.course["id"] == "1-2", "次のコース → 1-2")
	ok(m.run_view.world.snapshot()["time_left_ticks"] == 120 * B.TICK_HZ, "1-2 は 120 秒")
	m.show_area(1)
	ok(m.screen.course_buttons[0].text.contains("最高"), "コース選択に最高が出る: " + m.screen.course_buttons[0].text)
	ok(not m.screen.course_buttons[1].disabled and m.screen.course_buttons[1].has_focus(), "1-2 が開いて選ばれている")
	_done(m)
	return true


func test_c_rank_does_not_open_next() -> bool:
	var m := _main()
	m.start_run(1, 1)
	m.open_pause("")
	m.top().chose.emit("finish", null)  # 何もせずに終える → 0 点で C
	m.run_view.result_delay = 0.0
	_frames(m, 5)
	ok(m.screen is Result, "結果")
	if m.screen is Result:
		eq(m.screen.info["rank"], "C", "0 点は C")
		eq(m.screen.info["rec"]["opened"], "", "C では次が開かない(§9.9)")
		eq(m.screen.first.text, S.RETRY, "次のコースのボタンは無く、もう一度が選ばれている")
	ok(not m.save.is_open(1, 2), "1-2 は閉じたまま")
	_done(m)
	return true


func test_locked_and_unreadable_course_go_back_with_reason() -> bool:
	var m := _main()
	m.start_run(1, 3)
	ok(m.screen is AreaSelect and m.screen.error == S.LOCKED, "閉じたコースは始めない: " + str(m.screen.get("error")))
	m.start_run(1, 99)
	ok(m.screen is AreaSelect and m.screen.error.begins_with(S.COURSE_ERROR), "読めないコースは理由を出す")
	_done(m)
	return true


func test_pause_manual_focus_out_and_pad_out() -> bool:
	var m := _main()
	m.start_run(1, 1)
	m.run_view.pause_requested.emit()
	ok(m.top() is Pause, "一時停止の画面")
	eq(m.run_view.process_mode, Node.PROCESS_MODE_DISABLED, "走りは止まる")
	ok(m.run_view.visible, "走りは見せたまま")
	ok(m.top().first.has_focus(), "続けるが選ばれている")
	m.top().chose.emit("resume", null)
	ok(m.stack.is_empty() and m.run_view.process_mode == Node.PROCESS_MODE_INHERIT, "続ける")
	m._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	ok(m.top() is Pause and m.top().reason == S.PAUSE_FOCUS, "窓から離れると止まる")
	m._on_joy(0, false)
	eq(m.stack.size(), 1, "止まっている時に重ねない")
	m.top().chose.emit("resume", null)
	m._on_joy(0, false)
	ok(m.top() is Pause and m.top().reason == S.PAUSE_PAD, "パッドが抜けると止まる")
	m.top().chose.emit("retry", null)
	ok(m.screen is RunView and m.stack.is_empty() and m.run_view.world.tick == 0, "最初からやり直す")
	m.show_title()
	m._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	ok(m.stack.is_empty(), "走りの外では止めない")
	_done(m)
	return true


## パッドの A(決定・跳ぶ)で一時停止から続けても、押したままの A ではしゃがまない。離してから押せばしゃがむ。走りの始まりも同じ。
func test_held_button_is_blocked_until_released() -> bool:
	var m := _main()
	Input.action_press("ollie")
	m.start_run(1, 1)
	_frames(m, 6)
	eq(m.run_view.world.skater.charge, 0, "始めた時に押したままの跳ぶではしゃがまない")
	Input.action_release("ollie")
	_frames(m, 2)
	m.open_pause("")
	Input.action_press("ollie")
	m.top().chose.emit("resume", null)
	_frames(m, 6)
	eq(m.run_view.world.skater.charge, 0, "続けた時に押したままの A ではしゃがまない")
	Input.action_release("ollie")
	_frames(m, 1)
	Input.action_press("ollie")
	_frames(m, 3)
	ok(m.run_view.world.skater.charge > 0, "離してから押せばしゃがむ")
	Input.action_release("ollie")
	_done(m)
	return true


func test_settings_apply_now_and_save() -> bool:
	var m := _main()
	m.start_run(1, 1)
	m.open_pause("")
	m.top().chose.emit("settings", null)
	var s: Node = m.top()
	ok(s is Settings, "一時停止から設定")
	ok(s.sfx.has_focus(), "音量が選ばれている")
	s.shake.pressed.emit()
	eq(m.save.settings()["shake"], "half", "揺れ: 普通 → 半分")
	eq(m.run_view.fx.shake_scale, 0.5, "走りの揺れにすぐ効く")
	s.shake.pressed.emit()
	eq(m.run_view.fx.shake_scale, 0.0, "なし")
	s.flash.button_pressed = false
	eq(m.run_view.fx.flash_on, false, "白い光を切るとすぐ効く")
	s.sfx.value = 0.0
	ok(AudioServer.is_bus_mute(0), "音量 0 で消える")
	s.sfx.value = 0.5
	ok(not AudioServer.is_bus_mute(0) and absf(AudioServer.get_bus_volume_db(0) - linear_to_db(0.5)) < 0.01, "音量 0.5")
	var disk: Dictionary = Save.parse(FileAccess.get_file_as_string(PATH))
	eq(disk["settings"], {"sfx": 0.5, "shake": "off", "flash": false}, "保存された")
	s.chose.emit("back", null)
	ok(m.top() is Pause and m.top().visible and m.top().first.has_focus(), "設定から一時停止へ戻る")
	m.top().chose.emit("area", null)
	ok(m.screen is AreaSelect, "一時停止からコース選択へ")
	m.save.set_setting("sfx", B.DEFAULT_SFX)
	m.apply_settings()
	_done(m)
	return true


func test_key_rebind_applies_to_input_map() -> bool:
	var m := _main()
	m.open_settings()
	m.top().chose.emit("keys", null)
	var k: Node = m.top()
	ok(k is KeysView, "設定からキーの割り当て")
	ok(k.rows["dir_left"].has_focus(), "最初の動作が選ばれている")
	k._wait("flip")
	eq(k.rows["flip"].text, S.key_row(S.ACTION_NAMES["flip"], S.KEYS_WAIT), "キーを待つ")
	var e := InputEventKey.new()
	e.physical_keycode = KEY_U
	e.pressed = true
	k._input(e)
	eq(m.save.keymap(), {"flip": KEY_U}, "保存された")
	eq(Kit.key_name("flip"), OS.get_keycode_string(KEY_U), "InputMap のキーが替わる")
	ok(InputMap.action_get_events("flip").any(func(ev: InputEvent) -> bool: return ev is InputEventJoypadButton), "パッドはそのまま")
	k._wait("grab")
	var pad_b := InputEventJoypadButton.new()
	pad_b.button_index = JOY_BUTTON_B
	pad_b.pressed = true
	k._input(pad_b)
	ok(k.waiting == "" and Kit.key_name("grab") == OS.get_keycode_string(KEY_K), "パッドの B でもやめる")
	k._wait("ollie")
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	k._input(esc)
	eq(Kit.key_name("ollie"), OS.get_keycode_string(KEY_SPACE), "Esc でやめると変えない")
	m.save.reset_keys()
	m.apply_keys()
	eq(Kit.key_name("flip"), OS.get_keycode_string(KEY_J), "初期に戻す")
	m.top().chose.emit("back", null)
	m.top().chose.emit("back", null)
	ok(m.screen is Title and m.stack.is_empty() and m.screen.first.has_focus(), "設定からタイトルへ")
	_done(m)
	return true


func test_pad_a_and_b_drive_menus() -> bool:
	var m := _main()
	ok(InputMap.action_get_events("ui_accept").any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton and e.button_index == JOY_BUTTON_A), "ui_accept にパッドの A")
	ok(InputMap.action_get_events("ui_cancel").any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton and e.button_index == JOY_BUTTON_B), "ui_cancel にパッドの B")
	Kit.add_pad_menu_keys()
	eq(InputMap.action_get_events("ui_accept").filter(func(e: InputEvent) -> bool: return e is InputEventJoypadButton).size(), 1, "何度足しても 1 つ")
	for a: String in ["pause", "ollie", "flip", "grab", "grind", "push", "restart", "dir_left"]:
		ok(InputMap.action_get_events(a).any(func(e: InputEvent) -> bool: return e is InputEventKey) and
			InputMap.action_get_events(a).any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton), "%s はキーとパッドの両方" % a)
	_done(m)
	return true


func test_broken_save_shows_note_on_title() -> bool:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string("{ 壊れている")
	f.close()
	var m: Node2D = Main.new()
	m.save_path = PATH
	(Engine.get_main_loop() as SceneTree).root.add_child(m)
	ok(m.save.broken, "壊れていると分かる")
	eq(m.screen.note, S.SAVE_BROKEN, "タイトルに 1 行出す")
	ok(FileAccess.file_exists("user://test_screens_save.broken.json"), "save.broken.json ができる")
	_done(m)
	DirAccess.remove_absolute("user://test_screens_save.broken.json")
	return true


## 結果の画面は出た直後の決定・戻るを受けない(パッドの A・B は跳ぶ・つかむと同じ)。時間が経てば受ける。
func test_result_ignores_input_right_after_shown() -> bool:
	var m := _main()
	m.start_run(1, 1)
	_replay_and_finish(m)
	ok(m.screen is Result, "結果")
	var r: Node = m.screen
	ok(not r.ready_for_input(), "出た直後は受けない")
	r.first.pressed.emit()
	ok(m.screen == r, "出た直後の決定では進まない")
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	r._unhandled_input(cancel)
	ok(m.screen == r, "出た直後の戻るでも進まない")
	r.accept_at = 0
	r.first.pressed.emit()
	ok(m.screen is RunView and m.run_view.world.course["id"] == "1-2", "時間が経てば次のコースへ")
	_done(m)
	return true
