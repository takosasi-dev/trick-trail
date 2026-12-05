# Phase 2 の画面: 練習の公園 1-1 を遊ぶ。経った時間ぶん world.step() を回し(1 フレームの上限は balance)、snapshot を描き、events を演出と音に渡す。
# 手すり・ステッカーは形だけ(絵は Phase 4〜5)。釣り合いの針・目標と評価・くり返しで減った技を出す。
# 位置・技・点は core だけが決める。カメラは速さの向きの先を見せる(D-9)。起動引数 --shake=0|half|full・--no-flash。
# --smoke: 1-1 を記録(data/replays)のとおり自動で遊び、記録の expect と同じ点と events になったら SMOKE_OK と終了コード 0。
extends Node2D

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const World := preload("res://core/world.gd")
const CourseStore := preload("res://core/course_store.gd")
const Replay := preload("res://core/replay.gd")
const Sprites := preload("res://ui/sprites.gd")
const Actor := preload("res://ui/actor.gd")
const Kit := preload("res://ui/kit.gd")
const Fx := preload("res://ui/fx.gd")
const Sfx := preload("res://audio/sfx.gd")

const COURSE_ID := "1-1"
# キーボードとゲームパッドの初期の割り当て(§9.1)。[キー, ボタン, 軸, 軸の向き]。一時停止は Phase 3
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
	"restart": [KEY_R, JOY_BUTTON_BACK, -1, 0.0],  # 区間のやり直し(仕様書に無い。Phase 2 の決定で残す)
}

var world: World
var snap: Dictionary = {}
var fx := Fx.new()
var sfx: Sfx
var view := Node2D.new()  # コースと滑る人。カメラと揺れはこのノードの位置で出す
var top := Node2D.new()  # 字(揺らさない)
var actor: Actor
var sheet: Dictionary = {}
var cam := Vector2.ZERO
var course_error := ""
var _acc := 0.0
# --smoke
var smoke := false
var _smoke_inputs: Array = []
var _smoke_pos := 0
var _smoke_expect := {}
var _seen := {}
var _draws := 0


static func register_inputs() -> void:
	for action: String in BINDINGS:
		if InputMap.has_action(action):
			continue
		var b: Array = BINDINGS[action]
		InputMap.add_action(action, 0.5)
		var key := InputEventKey.new()
		key.physical_keycode = b[0]
		InputMap.action_add_event(action, key)
		var pad := InputEventJoypadButton.new()
		pad.button_index = b[1]
		InputMap.action_add_event(action, pad)
		if int(b[2]) >= 0:
			var axis := InputEventJoypadMotion.new()
			axis.axis = b[2]
			axis.axis_value = b[3]
			InputMap.action_add_event(action, axis)


func _ready() -> void:
	register_inputs()
	var args := Array(OS.get_cmdline_user_args()) + Array(OS.get_cmdline_args())
	smoke = "--smoke" in args
	for a: String in args:
		if a.begins_with("--shake="):
			fx.shake_scale = float(B.SHAKE_LEVELS.get(a.trim_prefix("--shake="), 1.0))
		elif a == "--no-flash":
			fx.flash_on = false
	RenderingServer.set_default_clear_color(Kit.C_SKY)
	sfx = Sfx.new()
	add_child(sfx)
	add_child(view)
	add_child(top)
	view.draw.connect(_draw_view)
	top.draw.connect(_draw_top)
	sheet = Sprites.load_sheet("skater")
	if not sheet.is_empty():
		actor = Actor.new()
		view.add_child(actor)
		actor.setup(sheet, "ride")
		actor.mark.connect(func(m: String) -> void:
			if m == "step":
				sfx.play("kick"))
	var loaded := CourseStore.load_course(COURSE_ID)
	if not loaded["errors"].is_empty():  # §10: 読み込まずに理由を出す(区域選択は Phase 3)
		course_error = "%s\n%s" % [S.COURSE_ERROR, "\n".join(loaded["errors"])]
		push_warning(course_error)
	else:
		var rec := Replay.load_replay(COURSE_ID) if smoke else {}
		world = World.new(loaded["course"], int(rec.get("seed", 1)))
		if smoke:
			_smoke_inputs = Replay.expand(rec.get("inputs", []))
			_smoke_expect = rec.get("expect", {})
		snap = world.snapshot()
		cam = _cam_target()
	if smoke:
		get_tree().create_timer(B.SMOKE_TIMEOUT_SECONDS).timeout.connect(_smoke_end.bind(false))


func _read_input() -> Dictionary:
	if smoke:
		var i: Dictionary = _smoke_inputs[_smoke_pos] if _smoke_pos < _smoke_inputs.size() else Replay.input_of("")
		_smoke_pos += 1
		return i
	return {"x": int(Input.is_action_pressed("dir_right")) - int(Input.is_action_pressed("dir_left")),
		"y": int(Input.is_action_pressed("dir_down")) - int(Input.is_action_pressed("dir_up")),
		"ollie": Input.is_action_pressed("ollie"), "flip": Input.is_action_pressed("flip"), "grab": Input.is_action_pressed("grab"),
		"grind": Input.is_action_pressed("grind"), "push": Input.is_action_pressed("push"),
		"restart": Input.is_action_pressed("restart")}


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec()
	if world != null:
		var steps := B.MAX_STEPS_PER_FRAME
		if not smoke:
			_acc += delta
			steps = int(_acc * B.TICK_HZ)
			if steps > B.MAX_STEPS_PER_FRAME:  # 長すぎるフレームは打ち切り、残りの時間は捨てる
				steps = B.MAX_STEPS_PER_FRAME
				_acc = 0.0
			else:
				_acc -= float(steps) / B.TICK_HZ
		for i in steps:
			world.step(_read_input())
			for e: Dictionary in world.events():
				_on_event(e, now)
		snap = world.snapshot()
		if smoke and _smoke_pos >= _smoke_inputs.size():
			_smoke_end(true)
			return
		cam = cam.lerp(_cam_target(), minf(1.0, delta * B.CAM_FOLLOW))
	_update_actor(now)
	view.position = Vector2(B.SCREEN_W, B.SCREEN_H) * 0.5 - cam + fx.offset(now)
	view.queue_redraw()
	top.queue_redraw()


## カメラの中心: 足元の少し上、速さの向きの先(D-9)。
func _cam_target() -> Vector2:
	var sk: Dictionary = snap["skater"]
	var look := Vector2(sk["vel"][0], 0.0) * B.CAM_LOOK_AHEAD
	return Vector2(sk["pos"][0], sk["pos"][1] - B.CAM_ABOVE) + look.limit_length(B.CAM_LOOK_MAX)


func _on_event(e: Dictionary, now: int) -> void:
	fx.on_event(e, now)
	_seen[e["type"]] = int(_seen.get(e["type"], 0)) + 1
	match e["type"]:
		"ollie":
			sfx.play("pop")
		"trick_start":
			sfx.play("flick")
		"land":
			if e["clean"]:
				sfx.play("land")
		"combo_bank":  # 技の数ごとに音程を 1 段上げる
			sfx.play("bank", mini(int(e["count"]) - 1, B.BANK_PITCH_MAX))
		"bail":
			sfx.play("bail")
		"grind_start", "manual_start":
			sfx.play("land")
		"sticker":  # 仮の音(Phase 5 で作り込む)
			sfx.play("bank", B.BANK_PITCH_MAX + 5)
		"goal":
			sfx.play("bank", B.BANK_PITCH_MAX + 2)


## 動きの絵: 繰り返す物は絵の時計、技・転ぶ・跳ぶの出だしは core の tick からコマを決める。
func _update_actor(now: int) -> void:
	if actor == null or snap.is_empty():
		return
	var sk: Dictionary = snap["skater"]
	actor.position = Vector2(sk["pos"][0], sk["pos"][1])
	actor.rotation = deg_to_rad(float(sk["angle"]))
	var face: int = sk["facing"]
	var anim: String = sk["anim"]
	var t: int = sk["anim_tick"]
	var frames: SpriteFrames = sheet["frames"]
	var fps: float = frames.get_animation_speed(anim) if frames.has_animation(anim) else 12.0
	if sk["trick"] != null and sk["trick"]["kind"] == "flip":
		actor.show_frame(anim, face, t * frames.get_frame_count(anim) / int(sk["trick"]["ticks"]))
	elif sk["trick"] != null:  # つかみ技: ticks_min で手が届き、最後のコマでつかんだまま
		actor.show_frame(anim, face, t * (frames.get_frame_count(anim) - 1) / int(sk["trick"]["ticks_min"]))
	elif anim == "air" and sk["popped"] and B.OLLIE_POP_FRAME + int(t * fps / B.TICK_HZ) <= B.OLLIE_TUCK_FRAME:
		actor.show_frame("ollie", face, B.OLLIE_POP_FRAME + int(t * fps / B.TICK_HZ))
	elif anim == "bail" or anim == "crouch":
		actor.show_frame(anim, face, int(t * fps / B.TICK_HZ))
	else:
		actor.show_loop(anim, face)
	actor.set_flash(fx.flash(now))


func _draw_view() -> void:
	_draws += 1
	if world == null:
		return
	var font := ThemeDB.fallback_font
	var bottom := cam.y + B.SCREEN_H
	for l: Variant in world.ground.lines:
		var pts := PackedVector2Array(l.pts)
		var poly := pts.duplicate()
		poly.append(Vector2(pts[-1].x, maxf(bottom, pts[-1].y + 40.0)))
		poly.append(Vector2(pts[0].x, maxf(bottom, pts[0].y + 40.0)))
		view.draw_colored_polygon(poly, Kit.C_GROUND)
		view.draw_polyline(pts, Kit.C_GROUND_TOP, 4.0, true)
	# 平らな所でも速さが分かるように、地面に印を置く(画面の中だけ)
	var x := floorf((cam.x - B.SCREEN_W) / B.GROUND_MARK_STEP) * B.GROUND_MARK_STEP
	while x < cam.x + B.SCREEN_W:
		var sf := world.ground.surface(x)
		if not sf.is_empty():
			view.draw_line(Vector2(x, sf["y"] + 10.0), Vector2(x, sf["y"] + 40.0), Kit.C_GROUND_MARK, 3.0)
		x += B.GROUND_MARK_STEP
	view.draw_string(font, Vector2(world.course["start"][0] - 60.0, world.course["start"][1] + 80.0), S.HUD_COURSE % COURSE_ID,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Kit.C_DIM)
	# 手すり(形だけ): 線と、下の地面への支柱
	for r: Variant in world.ground.rails:
		var rp := PackedVector2Array(r.pts)
		var px := rp[0].x
		while px <= rp[-1].x:
			var top_y: float = world.ground.y_at(r, px)
			var sf := world.ground.surface(px)
			if not sf.is_empty():
				view.draw_line(Vector2(px, top_y), Vector2(px, sf["y"]), Kit.C_RAIL_POST, 4.0)
			px += B.RAIL_POST_STEP
		view.draw_polyline(rp, Kit.C_LINE, 9.0, true)
		view.draw_polyline(rp, Kit.C_RAIL, 5.0, true)
	# ステッカー(形だけ): まだ拾っていない物
	for s: Dictionary in snap["stickers"]:
		if not s["got"]:
			var c := Vector2(s["pos"][0], s["pos"][1])
			view.draw_circle(c, B.STICKER_DRAW_R + 3.0, Kit.C_LINE)
			view.draw_circle(c, B.STICKER_DRAW_R, Kit.C_STICKER)
	# 釣り合いの針(D-4): 手すり・マニュアルの間だけ、滑る人の右に縦の目盛り
	var bal: Dictionary = snap["balance"]
	if bal["active"]:
		var foot := Vector2(snap["skater"]["pos"][0], snap["skater"]["pos"][1])
		var r := Rect2(foot + Vector2(B.BALANCE_BAR_GAP, -B.BALANCE_BAR.y - 20.0), B.BALANCE_BAR)
		view.draw_rect(r.grow(3.0), Kit.C_LINE)
		view.draw_rect(r, Kit.C_GROUND)
		var mid := r.get_center()
		var y := mid.y + float(bal["value"]) * B.BALANCE_BAR.y * 0.5
		var col := Kit.C_BALANCE_OK.lerp(Kit.C_BAIL, clampf(absf(float(bal["value"])), 0.0, 1.0))
		view.draw_line(Vector2(r.position.x - 6.0, mid.y), Vector2(r.end.x + 6.0, mid.y), Kit.C_DIM, 2.0)
		view.draw_rect(Rect2(r.position.x - 4.0, y - 4.0, B.BALANCE_BAR.x + 8.0, 8.0), col)


func _draw_top() -> void:
	var font := ThemeDB.fallback_font
	var now := Time.get_ticks_msec()
	if course_error != "":
		top.draw_string(font, Vector2(0, 340), course_error, HORIZONTAL_ALIGNMENT_CENTER, B.SCREEN_W, 26, Kit.C_TEXT)
		return
	if world == null:
		return
	_text(S.HUD_SCORE % int(snap["score"]), Vector2(40, 52), 34, Kit.C_TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	# 連鎖(FR-9): 今の技の並び・合計 × 技の数を画面の下に小さく
	var c: Dictionary = snap["combo"]
	if int(c["count"]) > 0:
		_draw_combo_line(c["tricks"], 640.0)
		_text(S.COMBO_SUM % [int(c["total"]), int(c["count"])], Vector2(0, 682), 30, Kit.C_TEXT)
	_draw_goals(snap["goals"])
	# 確定の時だけ大きく出す(FR-9)。転んだ時は失った点を赤で小さめに
	var t := fx.popup_t(now)
	if t >= 0.0:
		var fade := 1.0 if t < 0.7 else 1.0 - (t - 0.7) / 0.3
		var pop := 1.0 + 0.35 * maxf(0.0, 1.0 - t * 6.0)
		var bank: bool = fx.popup["kind"] == "bank"
		var text := (S.BANK_POPUP if bank else S.BAIL_POPUP) % int(fx.popup["points"])
		_text(text, Vector2(0, 230.0 - 30.0 * t), int((72 if bank else 40) * pop), Color(Kit.C_BANK if bank else Kit.C_BAIL, fade))


## 今の技の並び(FR-9)。くり返しで減った技は色を落として倍率を付ける(FR-10)。画面の真ん中にそろえる。
func _draw_combo_line(list: Array, y: float) -> void:
	var font := ThemeDB.fallback_font
	var parts: Array = []
	for i in list.size():
		var tr: Dictionary = list[i]
		var text: String = world.tricks.label(tr["name"])
		if int(tr["repeat"]) > 0:
			text += S.REPEAT_MARK % String.num(pow(B.REPEAT_DECAY, int(tr["repeat"])))
		parts.append([text, Kit.C_REPEAT if int(tr["repeat"]) > 0 else Kit.C_TEXT])
		if i < list.size() - 1:
			parts.append([S.COMBO_JOIN, Kit.C_TEXT])
	var width := 0.0
	for p: Array in parts:
		width += font.get_string_size(p[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	var x := (B.SCREEN_W - width) * 0.5
	for p: Array in parts:
		_text(p[0], Vector2(x, y), 26, p[1], HORIZONTAL_ALIGNMENT_LEFT)
		x += font.get_string_size(p[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x


## 目標と評価(FR-12・FR-13)を右上に小さく。結果の画面は Phase 3。
func _draw_goals(g: Dictionary) -> void:
	var x := B.SCREEN_W - 360.0
	var y := 40.0
	_text(S.GOAL_RANK % g["rank"], Vector2(x, y), 28, Kit.C_BANK, HORIZONTAL_ALIGNMENT_LEFT)
	var tiers: Array = []
	for i in g["scores"].size():
		tiers.append("%s%d" % [S.GOAL_DONE if i < int(g["tiers"]) else S.GOAL_TODO, int(g["scores"][i])])
	_text(S.GOAL_SCORES % " ".join(PackedStringArray(tiers)), Vector2(x, y + 32), 18, Kit.C_TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	_text(S.GOAL_STICKERS % [int(g["stickers_got"]), int(g["stickers_total"])], Vector2(x, y + 58), 18, Kit.C_TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	var yy := y + 84
	for t: Dictionary in g["tasks"]:
		var task: Dictionary = world.goals.tasks.filter(func(q: Dictionary) -> bool: return q["id"] == t["id"])[0]
		var label: String = S.TASK_LABELS[t["kind"]] % (task["rail"] if t["kind"] == "grind_full" else int(task["count"]))
		_text("%s %s" % [S.GOAL_DONE if t["done"] else S.GOAL_TODO, label], Vector2(x, yy), 18,
			Kit.C_DIM if t["done"] else Kit.C_TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		yy += 26


func _text(text: String, at: Vector2, size: int, col: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var font := ThemeDB.fallback_font
	var w := -1.0 if align == HORIZONTAL_ALIGNMENT_LEFT else B.SCREEN_W
	top.draw_string_outline(font, at, text, align, w, size, 8, Color(Kit.C_LINE, col.a))
	top.draw_string(font, at, text, align, w, size, col)


func _smoke_end(finished: bool) -> void:
	var counts: Dictionary = _smoke_expect.get("events", {})
	var same := counts.keys().all(func(k: String) -> bool: return int(_seen.get(k, 0)) == int(counts[k]))
	var score := int(snap.get("score", -1))
	var want := int(_smoke_expect.get("score", -2))
	var moved := actor.frames_seen if actor != null else 0
	var n := func(k: String) -> int: return int(_seen.get(k, 0))
	print("SMOKE ticks=%d score=%d expect=%d ollie=%d trick_end=%d combo_bank=%d bail=%d grind=%d manual=%d sticker=%d goal=%d rank=%s sfx=%d draws=%d frames=%d" % [
		world.tick if world != null else 0, score, want, n.call("ollie"), n.call("trick_end"), n.call("combo_bank"), n.call("bail"),
		n.call("grind_start"), n.call("manual_start"), n.call("sticker"), n.call("goal"),
		snap["goals"]["rank"] if snap.has("goals") else "-", sfx.played, _draws, moved])
	# Phase 2 の物(手すり 2 回・マニュアル・ステッカー 5 枚・目標 4 つ)を通ったことも見る
	var ok: bool = finished and same and score == want and n.call("combo_bank") >= 3 and n.call("grind_start") >= 2 and n.call("manual_start") >= 1 and n.call("sticker") == 5 and n.call("goal") >= 4 and _draws > 0 and moved > 0
	if ok:
		print("SMOKE_OK")
	get_tree().quit(0 if ok else 1)
