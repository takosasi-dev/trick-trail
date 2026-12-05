# --smoke(§9.11): 窓なしで、区域 1 を画面ごと本物の入力(ゲームパッドの A・B・十字キーと動作)で通す。走りは記録(data/replays)を流す。
# タイトル → コース選択 → 1-1(記録の点と events・Phase 2 の物)→ 一時停止 →「走りを終える」→ 結果 → 保存・1-2 が開く → 1-2(時間切れ)→ 1-3(途中で一時停止・
# 窓から離れて自動で止まる)→ 1-4 → 区域 2 が開く → コース選択 → タイトル → 設定(音量・揺れ・白い光が保存される)→ 一時停止から設定してその場で効く。全部通れば SMOKE_OK。
extends Node

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const Replay := preload("res://core/replay.gd")
const Save := preload("res://save/save_store.gd")
const Kit := preload("res://ui/kit.gd")
const Title := preload("res://ui/title.gd")
const AreaSelect := preload("res://ui/area_select.gd")
const Result := preload("res://ui/result.gd")
const Pause := preload("res://ui/pause.gd")
const Settings := preload("res://ui/settings.gd")
const RunView := preload("res://ui/run_view.gd")

var main: Node2D
var bad: Array = []


func _ready() -> void:
	get_tree().create_timer(B.SMOKE_TIMEOUT_SECONDS).timeout.connect(func() -> void:
		print("SMOKE %d 秒で終わらなかった" % int(B.SMOKE_TIMEOUT_SECONDS))
		get_tree().quit(1))
	run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## ゲームパッドのボタンを押して離す(メニューのボタンは離した時に押される)。
func _pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)


func _action(action: String) -> void:
	for down: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)


func _wait(cond: Callable, seconds: float) -> bool:
	var start := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - start > seconds * 1000.0:
			return false
		await get_tree().process_frame
	return true


func _focus_text() -> String:
	var f := get_viewport().gui_get_focus_owner()
	return f.text if f is Button else str(f)


func _saved() -> Dictionary:
	var v: Variant = Save.parse(FileAccess.get_file_as_string(main.SMOKE_SAVE)) if FileAccess.file_exists(main.SMOKE_SAVE) else null
	return v if v is Dictionary else {}


static func _n(v: Node2D, k: String) -> int:
	return int(v.seen.get(k, 0)) if v != null else 0


func _check(name: String, good: bool) -> void:
	if not good:
		bad.append(name)


func run() -> void:
	await _frames(3)
	_font()
	await _area1()
	await _settings()
	print("SMOKE %s" % ("ok" if bad.is_empty() else "NG " + ",".join(bad)))
	if bad.is_empty():
		print("SMOKE_OK")
	get_tree().quit(0 if bad.is_empty() else 1)


## 字体: メニューの Label・Theme の無い Label・_draw の字が同梱の物で、漢字がある。
func _font() -> void:
	var plain := Label.new()
	main.add_child(plain)
	var fonts := [Kit.font(), (main.screen.get_child(1) as Label).get_theme_font("font"), plain.get_theme_font("font")]
	plain.free()
	var paths := fonts.map(func(f: Font) -> String: return f.resource_path if f != null else "null")
	var kanji: bool = fonts.all(func(f: Font) -> bool: return f != null and f.has_char("技".unicode_at(0)))
	print("SMOKE font kit=%s title_label=%s plain_label=%s kanji=%s" % [paths[0], paths[1], paths[2], kanji])
	_check("font", paths.all(func(p: String) -> bool: return p == Kit.FONT) and kanji)


## 記録を流し終わる(か走りが終わる)まで待ち、記録の expect と同じ点と events の数かを見る。{ok, view}
func _play_feed(id: String) -> Dictionary:
	var v: Node2D = main.run_view
	if v == null or v.world.course["id"] != id:
		print("SMOKE play %s 始まらない(screen=%s)" % [id, main.screen])
		return {"ok": false, "view": v}
	await _wait(func() -> bool: return v.feed_done() or v.world.state() == "ended", B.SMOKE_TIMEOUT_SECONDS)
	var exp: Dictionary = Replay.load_replay(id)["expect"]
	var counts: Dictionary = exp["events"]
	var same: bool = counts.keys().all(func(k: String) -> bool: return int(v.seen.get(k, 0)) == int(counts[k]))
	var n := func(k: String) -> int: return int(v.seen.get(k, 0))
	print("SMOKE play %s ticks=%d score=%d expect=%d same_events=%s trick_end=%d combo_bank=%d bail=%d grind=%d manual=%d sticker=%d goal=%d run_end=%d draws=%d frames=%d" % [
		id, v.world.tick, v.world.score, int(exp["score"]), same, n.call("trick_end"), n.call("combo_bank"), n.call("bail"), n.call("grind_start"),
		n.call("manual_start"), n.call("sticker"), n.call("goal"), n.call("run_end"), v.draws, v.actor.frames_seen if v.actor != null else 0])
	var good: bool = same and v.world.score == int(exp["score"]) and v.draws > 0 and v.actor != null and v.actor.frames_seen > 0 and n.call("sticker") == 5
	return {"ok": good, "view": v}


## 結果の画面を待って、保存と開いた物を印字する。
func _result(id: String, want_opened: String) -> bool:
	var got := await _wait(func() -> bool: return main.screen is Result, B.SMOKE_TIMEOUT_SECONDS)
	if got:  # 出た直後の決定は受けない(RESULT_INPUT_DELAY_MS)。受ける前に A を押しても進まないことを 1 回見る
		var early: bool = main.screen.ready_for_input()
		await _pad(JOY_BUTTON_A)
		var stayed: bool = main.screen is Result
		await _wait(func() -> bool: return main.screen.ready_for_input(), 5.0)
		print("SMOKE result_guard early_ready=%s stayed_after_A=%s" % [early, stayed])
		_check("result_guard", not early and stayed)
	var rec: Variant = _saved().get("courses", {}).get(id)
	var info: Dictionary = main.screen.info if got else {}
	print("SMOKE result %s shown=%s rank=%s score=%s opened=%s saved=%s focus=%s" % [id, got, info.get("rank", "-"), info.get("score", "-"),
		info.get("rec", {}).get("opened", "-"), rec, _focus_text()])
	return got and rec != null and Save.rank_at_least(rec["rank"], Save.OPEN_RANK) and info["rec"]["opened"] == want_opened


func _area1() -> void:
	# タイトル → コース選択(1-1 が選ばれている)
	print("SMOKE title focus=%s" % _focus_text())
	_check("title", main.screen is Title and _focus_text() == S.START)
	await _pad(JOY_BUTTON_A)
	var area_ok := await _wait(func() -> bool: return main.screen is AreaSelect, 5.0)
	print("SMOKE area focus=%s locked_1_2=%s" % [_focus_text(), main.screen.course_buttons[1].disabled if area_ok else "-"])
	_check("area", area_ok and _focus_text().begins_with("1-1") and main.screen.course_buttons[1].disabled)
	# 1-1(練習の公園、制限時間なし): 記録を流す → 一時停止 →「走りを終える」→ 結果 → 1-2 が開く
	main.replay_play = true
	await _pad(JOY_BUTTON_A)
	await _frames(2)
	var p11 := await _play_feed("1-1")
	var v: Node2D = p11["view"]
	_check("play_1_1", p11["ok"] and _n(v, "grind_start") >= 2 and _n(v, "manual_start") >= 1 and _n(v, "goal") >= 4 and v.world.state() == "playing")
	await _action("pause")
	var paused: bool = main.top() is Pause
	for i in 2:
		await _pad(JOY_BUTTON_DPAD_DOWN)
	var finish_focus := _focus_text()
	await _pad(JOY_BUTTON_A)
	print("SMOKE finish paused=%s focus=%s" % [paused, finish_focus])
	_check("finish", paused and finish_focus == S.FINISH)
	_check("result_1_1", await _result("1-1", "1-2"))
	_check("next_focus", _focus_text() == S.NEXT)
	# 1-2(120 秒): 次のコースへ → 記録が時間切れまで流れて run_end → 結果 → 1-3 が開く
	await _pad(JOY_BUTTON_A)
	await _frames(2)
	var p12 := await _play_feed("1-2")
	v = p12["view"]
	_check("play_1_2", p12["ok"] and _n(v, "run_end") == 1 and v.world.tick >= 120 * B.TICK_HZ)
	_check("result_1_2", await _result("1-2", "1-3"))
	# 1-3: 途中で一時停止して B で続ける・窓から離れて自動で止まる・パッドが抜けても重ねない → 続ける → 最後まで
	await _pad(JOY_BUTTON_A)
	await _frames(3)
	await _action("pause")
	var p2: bool = main.top() is Pause
	await _pad(JOY_BUTTON_B)
	var resumed: bool = main.stack.is_empty() and main.run_view.process_mode == Node.PROCESS_MODE_INHERIT
	main._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(2)
	var auto: bool = main.top() is Pause and main.top().reason == S.PAUSE_FOCUS
	main._on_joy(0, false)
	var one: bool = main.stack.size() == 1
	await _pad(JOY_BUTTON_B)
	print("SMOKE pause paused=%s resumed=%s auto_focus=%s no_stack=%s" % [p2, resumed, auto, one])
	_check("pause", p2 and resumed and auto and one and main.stack.is_empty())
	var p13 := await _play_feed("1-3")
	_check("play_1_3", p13["ok"])
	_check("result_1_3", await _result("1-3", "1-4"))
	# 1-4 → 区域 2 が開く(区域 2 のコースはまだ無いので準備中)
	await _pad(JOY_BUTTON_A)
	await _frames(2)
	var p14 := await _play_feed("1-4")
	_check("play_1_4", p14["ok"])
	_check("result_1_4", await _result("1-4", "2-1"))
	var areas := int(_saved().get("areas_open", 1))
	print("SMOKE area1_done opened_area=%s saved_areas=%d focus=%s" % [main.screen.info["rec"]["opened_area"] if main.screen is Result else "-", areas, _focus_text()])
	_check("area2", areas == 2 and main.screen is Result and int(main.screen.info["rec"]["opened_area"]) == 2)
	main.replay_play = false
	# 結果 → コース選択へ → 4 つとも記録が出る・区域 2 は準備中 → B でタイトル
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	var back := await _wait(func() -> bool: return main.screen is AreaSelect, 5.0)
	var rows: Array = main.screen.course_buttons.map(func(b: Button) -> String: return b.text) if back else []
	var tab2: String = main.screen.area_buttons[1].text if back else ""
	print("SMOKE area rows=%s tab2=%s" % [rows, tab2])
	_check("area_rows", back and rows.size() == 4 and rows.all(func(t: String) -> bool: return t.contains("最高")) and tab2 == S.area_tab(2, true, false))
	await _pad(JOY_BUTTON_B)
	_check("to_title", await _wait(func() -> bool: return main.screen is Title, 5.0))


## タイトル → 設定: 音量を 1 段下げ・揺れを 1 つ替え・白い光を切る → 保存される。走りの一時停止から設定を開くと、その場で走りに効く。
func _settings() -> void:
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	var open := await _wait(func() -> bool: return main.top() is Settings, 5.0)
	await _pad(JOY_BUTTON_DPAD_LEFT)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	var st: Dictionary = _saved().get("settings", {})
	var saved_ok: bool = is_equal_approx(float(st.get("sfx", 0)), B.DEFAULT_SFX - B.SFX_STEP) and st.get("shake") == B.SHAKE_ORDER[1] and st.get("flash") == false
	print("SMOKE settings open=%s saved=%s bus_db=%.1f" % [open, st, AudioServer.get_bus_volume_db(0)])
	_check("settings", open and saved_ok)
	await _pad(JOY_BUTTON_B)
	var closed: bool = main.top() is Title
	main.start_run(1, 1)
	await _frames(3)
	main.top().apply_settings({"shake": "full", "flash": true})  # 走りの側を一度戻し、設定を変えた時に入るのを見る
	main.open_pause("")
	for i in 3:
		await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	var from_pause := await _wait(func() -> bool: return main.top() is Settings, 5.0)
	if from_pause:
		main.top().shake.pressed.emit()  # half → off
	var fx: RefCounted = main.run_view.fx
	print("SMOKE settings closed=%s from_pause=%s run_shake=%.2f run_flash=%s" % [closed, from_pause, fx.shake_scale, fx.flash_on])
	_check("settings_live", closed and from_pause and fx.shake_scale == 0.0 and fx.flash_on == false)
