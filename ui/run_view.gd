# 1 走りの画面(§2 の run_view): 経った時間ぶん world.step() を回し(1 フレームの上限は balance)、snapshot を描き、events を演出と音に渡す。
# 地面・手すり・ステッカーは形だけ(絵は Phase 4〜5)。連鎖・目標・残り時間を出す。走りが終わったら少し待って finished、Esc・Start で pause_requested。
# feed(入力の列。--smoke とテスト)があればそれを流す。一時停止明けと始まりに押されたままのボタンは、離すまで渡さない(パッドの A・B はメニューと跳ぶ・つかむの両方)。
extends Node2D

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const World := preload("res://core/world.gd")
const Replay := preload("res://core/replay.gd")
const Sprites := preload("res://ui/sprites.gd")
const Actor := preload("res://ui/actor.gd")
const Kit := preload("res://ui/kit.gd")
const Fx := preload("res://ui/fx.gd")
const Sfx := preload("res://audio/sfx.gd")

signal finished(result: Dictionary)  # world.result()
signal pause_requested

const BUTTONS := ["ollie", "flip", "grab", "grind", "push", "restart"]  # 離すまで渡さないボタン

var course_data: Dictionary = {}
var seed_value := 1
var world: World
var snap: Dictionary = {}
var fx := Fx.new()
var sfx: Sfx
var view := Node2D.new()  # コースと滑る人。カメラと揺れはこのノードの位置で出す
var top := Node2D.new()  # 字(揺らさない)
var actor: Actor
var sheet: Dictionary = {}
var cam := Vector2.ZERO
var feed: Array = []  # 入力の列(空なら本物の入力)
var feed_pos := 0
var fast_steps := 0  # 0 でなければ、経った時間によらず 1 フレームにこの数だけ回す(--smoke)
var result_delay := B.RESULT_DELAY_SECONDS  # 走りが終わってから finished を出すまで
var seen := {}  # events の種類 → 数(テストと --smoke が読む)
var draws := 0
var _acc := 0.0
var _end_left := -1.0
var _sent := false
var _held_block := {}


func _ready() -> void:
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
	world = World.new(course_data, seed_value)
	snap = world.snapshot()
	cam = _cam_target()
	block_held()


## 設定(揺れ・白い光)をすぐ効かせる。
func apply_settings(st: Dictionary) -> void:
	fx.shake_scale = float(B.SHAKE_LEVELS[st["shake"]])
	fx.flash_on = bool(st["flash"])


## 今押されているボタンを、一度離すまで押していないことにする(始まりと一時停止明け。main が呼ぶ)。
func block_held() -> void:
	_held_block = {}
	for k: String in BUTTONS:
		if InputMap.has_action(k) and Input.is_action_pressed(k):
			_held_block[k] = true


func _read_input() -> Dictionary:
	if not feed.is_empty():
		var i: Dictionary = feed[feed_pos] if feed_pos < feed.size() else Replay.input_of("")
		feed_pos += 1
		return i
	var inp := {"x": int(Input.is_action_pressed("dir_right")) - int(Input.is_action_pressed("dir_left")),
		"y": int(Input.is_action_pressed("dir_down")) - int(Input.is_action_pressed("dir_up"))}
	for k: String in BUTTONS:
		var down := Input.is_action_pressed(k)
		if _held_block.has(k):
			if down:
				down = false
			else:
				_held_block.erase(k)
		inp[k] = down
	return inp


func feed_done() -> bool:
	return not feed.is_empty() and feed_pos >= feed.size()


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec()
	var steps := fast_steps
	if steps == 0:
		_acc += delta
		steps = int(_acc * B.TICK_HZ)
		if steps > B.MAX_STEPS_PER_FRAME:  # 長すぎるフレームは打ち切り、残りの時間は捨てる
			steps = B.MAX_STEPS_PER_FRAME
			_acc = 0.0
		else:
			_acc -= float(steps) / B.TICK_HZ
	for i in steps:
		if world.state() == "ended":
			break
		world.step(_read_input())
		for e: Dictionary in world.events():
			_on_event(e, now)
	snap = world.snapshot()
	cam = cam.lerp(_cam_target(), minf(1.0, delta * B.CAM_FOLLOW))
	if world.state() == "ended" and not _sent:
		if _end_left < 0.0:
			_end_left = result_delay
		_end_left -= delta
		if _end_left <= 0.0:
			_sent = true
			finished.emit(world.result())
	_update_actor(now)
	view.position = Vector2(B.SCREEN_W, B.SCREEN_H) * 0.5 - cam + fx.offset(now)
	view.queue_redraw()
	top.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not event.is_echo():
		get_viewport().set_input_as_handled()
		pause_requested.emit()


## カメラの中心: 足元の少し上、速さの向きの先(D-9)。
func _cam_target() -> Vector2:
	var sk: Dictionary = snap["skater"]
	var look := Vector2(sk["vel"][0], 0.0) * B.CAM_LOOK_AHEAD
	return Vector2(sk["pos"][0], sk["pos"][1] - B.CAM_ABOVE) + look.limit_length(B.CAM_LOOK_MAX)


func _on_event(e: Dictionary, now: int) -> void:
	fx.on_event(e, now)
	seen[e["type"]] = int(seen.get(e["type"], 0)) + 1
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
		"goal", "run_end":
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
	draws += 1
	var font := Kit.font()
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
	view.draw_string(font, Vector2(world.course["start"][0] - 60.0, world.course["start"][1] + 80.0), S.hud_course(world.course["id"]),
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
	var now := Time.get_ticks_msec()
	_text(S.HUD_SCORE % int(snap["score"]), Vector2(40, 52), 34, Kit.C_TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	# 残り時間(FR-11)。練習の公園は制限時間なしと、終え方の案内
	var tl: Variant = snap["time_left_ticks"]
	if tl == null:
		_text(S.HUD_NO_TIME, Vector2(40, 88), 20, Kit.C_DIM, HORIZONTAL_ALIGNMENT_LEFT)
		_text(S.PRACTICE_HINT, Vector2(0, 712), 16, Kit.C_DIM)
	elif snap["state"] != "playing":
		_text(S.HUD_TIME_UP, Vector2(40, 88), 22, Kit.C_BAIL, HORIZONTAL_ALIGNMENT_LEFT)
	else:
		_text(S.time_text(int(tl), B.TICK_HZ), Vector2(40, 88), 22, Kit.C_TEXT if int(tl) > B.TIME_WARN_TICKS else Kit.C_WARN, HORIZONTAL_ALIGNMENT_LEFT)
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
	var font := Kit.font()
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


## 目標と評価(FR-12・FR-13)を右上に小さく。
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
		_text("%s %s" % [S.GOAL_DONE if t["done"] else S.GOAL_TODO, task_label(world.goals.tasks, t["id"])], Vector2(x, yy), 18,
			Kit.C_DIM if t["done"] else Kit.C_TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		yy += 26


## お題の文言(右上と結果の画面)。tasks は goals.gd の tasks。
static func task_label(tasks: Array, id: String) -> String:
	for task: Dictionary in tasks:
		if task["id"] == id:
			return S.TASK_LABELS[task["kind"]] % (task["rail"] if task["kind"] == "grind_full" else int(task["count"]))
	return id


func _text(text: String, at: Vector2, size: int, col: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var font := Kit.font()
	var w := -1.0 if align == HORIZONTAL_ALIGNMENT_LEFT else B.SCREEN_W
	top.draw_string_outline(font, at, text, align, w, size, 8, Color(Kit.C_LINE, col.a))
	top.draw_string(font, at, text, align, w, size, col)
