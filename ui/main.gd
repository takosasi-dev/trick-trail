# 画面の切り替え(§2): タイトル → コース選択 → 走り → 結果、走りの上の一時停止、設定(キーの割り当て)。
# 土台の画面(screen)の上に、重ねる画面(stack: 一時停止・設定・キー)を積む。積むと下の画面は止めて隠す(一時停止の下の走りは見せる)。
# 保存(save_store)を持ち、設定をすぐ効かせる。窓から離れた・パッドが抜けた時は走りを自動で止める(FR-16)。--smoke は ui/smoke.gd。写し元: parry-storm の ui/main.gd(コミット 1c0a1b5)。
extends Node2D

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const CourseStore := preload("res://core/course_store.gd")
const Replay := preload("res://core/replay.gd")
const Save := preload("res://save/save_store.gd")
const Kit := preload("res://ui/kit.gd")
const InputSetup := preload("res://ui/input_setup.gd")
const RunView := preload("res://ui/run_view.gd")
const Title := preload("res://ui/title.gd")
const AreaSelect := preload("res://ui/area_select.gd")
const Result := preload("res://ui/result.gd")
const Pause := preload("res://ui/pause.gd")
const Settings := preload("res://ui/settings.gd")
const KeysView := preload("res://ui/keys_view.gd")
const Smoke := preload("res://ui/smoke.gd")

const SMOKE_SAVE := "user://smoke_save.json"  # --smoke は手元の保存に触らない(毎回消して決まった状態から)

var save_path := Save.PATH  # テストは別の置き場を入れてから足す
var save: Save
var screen: Node = null  # 土台の画面
var stack: Array = []  # 重ねた画面(上が後ろ)
var run_view: Node2D = null  # 今の走り(土台が走りの時だけ)
var run_at := {}  # 今の走りの {area, number}
var replay_play := false  # 真なら、次に始める走りは記録(data/replays)を流す(--smoke)


func _ready() -> void:
	RenderingServer.set_default_clear_color(Kit.C_SKY)
	var smoke := "--smoke" in Array(OS.get_cmdline_user_args()) + Array(OS.get_cmdline_args())
	if smoke and FileAccess.file_exists(SMOKE_SAVE):
		DirAccess.remove_absolute(SMOKE_SAVE)
	save = Save.new(SMOKE_SAVE if smoke else save_path)
	apply_keys()
	apply_settings()
	Input.joy_connection_changed.connect(_on_joy)
	show_title()
	if smoke:
		var s := Smoke.new()
		s.main = self
		add_child(s)


# ---------- 土台の画面 ----------

func _set_screen(n: Node) -> Node:
	while not stack.is_empty():
		stack.pop_back().queue_free()
	if screen != null:
		screen.queue_free()
	screen = n
	run_view = n if n is RunView else null
	add_child(n)
	return n


func show_title() -> void:
	var t := Title.new()
	t.note = S.SAVE_BROKEN if save.broken else ""
	t.chose.connect(_on_title)
	_set_screen(t)


func _on_title(what: String, _arg: Variant) -> void:
	match what:
		"area":
			show_area(1)
		"settings":
			open_settings()
		"quit":
			get_tree().quit()


func show_area(area: int, error: String = "") -> void:
	var a := AreaSelect.new()
	a.save = save
	a.area = area
	a.error = error
	a.chose.connect(func(what: String, arg: Variant) -> void:
		if what == "play":
			start_run(arg[0], arg[1])
		else:
			show_title())
	_set_screen(a)


## 走りを始める。閉じたコース・読めないコース(§10)は始めず、コース選択へ戻して理由を出す。
func start_run(area: int, number: int) -> void:
	var id := "%d-%d" % [area, number]
	var got := CourseStore.load_course(id)
	if not got["errors"].is_empty():
		show_area(area, S.COURSE_ERROR + ", ".join(got["errors"]))
		return
	if not save.is_open(area, number):
		show_area(area, S.LOCKED)
		return
	var v: Node2D = RunView.new()
	v.course_data = got["course"]
	if replay_play:
		var rec := Replay.load_replay(id)
		v.seed_value = int(rec.get("seed", 1))
		v.feed = Replay.expand(rec.get("inputs", []))
		v.fast_steps = B.SMOKE_STEPS_PER_FRAME
	v.finished.connect(_on_run_finished)
	v.pause_requested.connect(open_pause.bind(""))
	run_at = {"area": area, "number": number}
	_set_screen(v)
	_apply_to_run()


func _on_run_finished(result: Dictionary) -> void:
	var area: int = run_at["area"]
	var n: int = run_at["number"]
	var w: RefCounted = run_view.world
	var rec: Dictionary = save.record_course(area, n, result)
	var r := Result.new()
	r.info = result.duplicate(true)
	var labels := {}
	for t: Dictionary in w.tricks.table:
		labels[t["name"]] = t["label"]
	var task_names := {}
	for t: Dictionary in w.goals.tasks:
		task_names[t["id"]] = RunView.task_label(w.goals.tasks, t["id"])
	var has_next := n < B.COURSES_PER_AREA and AreaSelect.has_course(area, n + 1)
	r.info.merge({"id": "%d-%d" % [area, n], "area": area, "number": n, "rec": rec, "labels": labels, "task_names": task_names,
		"has_next": has_next, "next_open": has_next and save.is_open(area, n + 1)})
	r.chose.connect(func(what: String, arg: Variant) -> void:
		if what == "play":
			start_run(arg[0], arg[1])
		else:
			show_area(int(arg)))
	_set_screen(r)


# ---------- 重ねる画面 ----------

func top() -> Node:
	return screen if stack.is_empty() else stack.back()


## n を上に積む。下の画面は止める。hide_below が偽なら下を見せたまま(一時停止の下の走り)。
func push(n: Node, hide_below: bool = true) -> Node:
	var below := top()
	below.process_mode = Node.PROCESS_MODE_DISABLED
	if hide_below:
		below.visible = false
	stack.append(n)
	add_child(n)
	return n


## 一番上を外し、下の画面を動かして選ぶ所を戻す。走りに戻る時は、押されたままのボタンを離すまで渡さない。
func pop() -> void:
	stack.pop_back().queue_free()
	var below := top()
	below.process_mode = Node.PROCESS_MODE_INHERIT
	below.visible = true
	if below == run_view:
		run_view.block_held()
	if below.has_method("focus_first"):
		below.focus_first()


## 走りを一時停止する(FR-16)。reason は自動で止めた理由(手で止めた時は空)。走りの外・終わった後・もう止まっている時は何もしない。
func open_pause(reason: String) -> void:
	if run_view == null or not stack.is_empty() or run_view.world.state() == "ended":
		return
	var p := Pause.new()
	p.reason = reason
	p.chose.connect(_on_pause)
	push(p, false)


func _on_pause(what: String, _arg: Variant) -> void:
	match what:
		"resume":
			pop()
		"retry":
			start_run(run_at["area"], run_at["number"])
		"finish":  # 走りを終える: 今の連鎖の終わりを待って結果へ(練習の公園の終え方)
			pop()
			run_view.world.finish()
		"settings":
			open_settings()
		"area":
			show_area(run_at["area"])


func open_settings() -> void:
	var s := Settings.new()
	s.save = save
	s.changed.connect(apply_settings)
	s.chose.connect(func(what: String, _arg: Variant) -> void:
		if what == "keys":
			open_keys()
		else:
			pop())
	push(s)


func open_keys() -> void:
	var k := KeysView.new()
	k.save = save
	k.changed.connect(apply_keys)
	k.chose.connect(func(_what: String, _arg: Variant) -> void: pop())
	push(k)


# ---------- 設定を効かせる ----------

## 音量(効果音の Master の母線)と、走りがあれば揺れ・白い光。設定を変えるたびに呼ぶ。
func apply_settings() -> void:
	var v := float(save.settings()["sfx"])
	AudioServer.set_bus_mute(0, v <= 0.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.001)))
	_apply_to_run()


func _apply_to_run() -> void:
	if run_view != null:
		run_view.apply_settings(save.settings())


## 動作を登録し直し、保存のキーボードの割り当てを入れる(パッドはそのまま)。
func apply_keys() -> void:
	InputSetup.setup(save.keymap())


# ---------- 自動で止める(FR-16) ----------

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		open_pause(S.PAUSE_FOCUS)


func _on_joy(_device: int, connected: bool) -> void:
	if not connected:
		open_pause(S.PAUSE_PAD)
