# 1 走りの全状態と step()(§9.2): 地面・滑る人・技・手すりとマニュアルの釣り合い・連鎖・確定した点・ヒットストップ・目標。core は ui を知らない。
# 滑る・跳ぶ・着地は skater.gd、技は tricks.gd、釣り合いは grind.gd、点は combo.gd、目標と評価は goals.gd。ここはそれをつないで events(§9.3)にする。
# 同じコース・同じ種・同じ入力の列なら snapshot は毎回同じ(INV-1)。ボタンの「押した」は前の tick と比べ、止めの間の回すは方向ごと貯める。
extends RefCounted

const B := preload("res://core/balance.gd")
const Rng := preload("res://core/rng.gd")
const Ground := preload("res://core/ground.gd")
const Skater := preload("res://core/skater.gd")
const Tricks := preload("res://core/tricks.gd")
const Combo := preload("res://core/combo.gd")
const Grind := preload("res://core/grind.gd")
const Goals := preload("res://core/goals.gd")
const CourseStore := preload("res://core/course_store.gd")

var course: Dictionary
var rng: Rng  # 釣り合いの針の倒れる向き(§9.6)
var tick := 0
var hitstop_left := 0
var ground: Ground
var skater: Skater
var tricks: Tricks
var combo := Combo.new()
var bal := Grind.new()
var goals: Goals
var ride := {}  # 手すり・マニュアルの技 {def, state, ticks}(乗っている間)
var score := 0  # 確定した点の合計
var _events: Array = []
var _prev_flip := false
var _prev_grab := false
var _prev_restart := false
var _want_grind := false  # この空中で手すりのボタンを押した(着くまで覚え、乗れる所に来たら乗る。技の途中なら終わってから。§10)
var _latched_flip: Variant = null  # 止めの間に回しボタンを押した時の方向 [x, y](明けた tick に効かせる)


func _init(course_doc: Dictionary, seed_value: int) -> void:
	course = course_doc
	rng = Rng.new(seed_value)
	ground = Ground.new(course["ground"], course.get("rails", []))
	skater = Skater.new(ground, Vector2(course["start"][0], course["start"][1]))
	tricks = Tricks.new(CourseStore.load_tricks()["tricks"])
	goals = Goals.new(course)


func state() -> String:
	return "playing"  # 制限時間と走りの終わり(FR-11)は Phase 3(練習の公園 1-1 は制限時間なし)


func events() -> Array:
	var out := _events
	_events = []
	return out


## input = {x: -1|0|1, y: -1|0|1(上が -1), ollie, flip, grab, grind, push, restart}(押しているか。grab・grind・restart は無くてよい)。
func step(input: Dictionary) -> void:
	tick += 1
	var restart_now := bool(input.get("restart", false))
	if restart_now and not _prev_restart:  # 区間のやり直し(仕様書に無い。Phase 2 の決定で残す)
		_prev_restart = true
		_restart()
		return
	_prev_restart = restart_now
	var flip_now := bool(input["flip"])
	var pressed := flip_now and not _prev_flip
	_prev_flip = flip_now
	var grab_now := bool(input.get("grab", false))
	var grab_pressed := grab_now and not _prev_grab
	_prev_grab = grab_now
	var grind_now := bool(input.get("grind", false))
	if hitstop_left > 0:  # 止めの間は進めない。押したは貯める(しゃがみも進まない)
		hitstop_left -= 1
		if pressed and _latched_flip == null:
			_latched_flip = [int(input["x"]), int(input["y"])]
		return
	var flip_dir: Array = [int(input["x"]), int(input["y"])]
	if _latched_flip != null:
		pressed = true
		flip_dir = _latched_flip
		_latched_flip = null

	if skater.state == "air":
		if grind_now:  # 空中で押した・押している(地面で押したまま跳んでもよい)
			_want_grind = true
		var t := {}
		if pressed:
			t = tricks.start_flip(flip_dir[0], flip_dir[1])
		elif grab_pressed:
			t = tricks.start_grab(int(input["x"]), int(input["y"]))
		if not t.is_empty():
			_events.append({"type": "trick_start", "name": t["name"]})
		var done := tricks.tick(grab_now)
		if not done.is_empty():
			_add_trick(tricks.def(done["name"]), int(done["held"]))
	for h: Dictionary in skater.step(input, tricks.busy(), tricks.locked(), _want_grind):
		_on_skater(h, input)
	if skater.state != "air":
		_want_grind = false
	_ride_step(int(input["y"]))
	_events.append_array(goals.touch(skater.pos + Skater.up_of(skater.angle) * B.SPIN_CENTER_H))


func _on_skater(h: Dictionary, input: Dictionary) -> void:
	match h["type"]:
		"ollie":
			_events.append({"type": "ollie", "charge": h["charge"]})
		"turn":
			var sp := tricks.spin(int(h["sign"]) * skater.facing > 0)
			if not sp.is_empty():
				_add_trick(sp)
		"land":
			_events.append({"type": "land", "clean": h["clean"], "angle_diff": h["angle_diff"]})
			if h["clean"] and combo.count() > 0 and skater.state == "ground":  # マニュアルで着いたら確定しない(FR-5)
				_bank()
		"grind_start":
			_start_ride("grind", int(input["y"]))
			_events.append({"type": "grind_start", "rail": h["rail"]})
			_events.append({"type": "trick_start", "name": ride["def"]["name"]})
		"grind_end":
			_end_ride()
			_events.append({"type": "grind_end", "rail": h["rail"], "full": h["full"]})
			_events.append_array(goals.grind_ended(h["rail"], h["full"]))
		"manual_start":
			_start_ride("manual", int(input["y"]))
			_events.append({"type": "manual_start"})
			_events.append({"type": "trick_start", "name": ride["def"]["name"]})
		"bail":
			_events.append({"type": "bail", "lost": combo.value()})
			if not ride.is_empty() and ride["state"] == "grind":
				_events.append({"type": "grind_end", "rail": ground.rails[skater.ri].id, "full": false})
			ride = {}
			bal.stop()
			combo.clear()
			tricks.cancel()


func _start_ride(kind: String, y: int) -> void:
	ride = {"def": tricks.ride(kind, y), "state": kind, "ticks": 0}
	bal.start(rng)


## 手すり・マニュアルを降りた(転んだ時は呼ばない)。乗っていた長さで技の点(combo)。
func _end_ride() -> void:
	if ride.is_empty():
		return
	_add_trick(ride["def"], int(ride["ticks"]))
	ride = {}
	bal.stop()


## 手すり・マニュアルの間の 1 tick: 降りた(ollie・線の終わり)なら技を終え、乗っていれば釣り合いの針を進める(D-4)。
func _ride_step(y: int) -> void:
	if ride.is_empty():
		return
	if skater.state != ride["state"]:
		_end_ride()
		return
	ride["ticks"] += 1
	if bal.step(y):
		var out: Array = []
		skater.fall(out)
		for h: Dictionary in out:
			_on_skater(h, {"x": 0, "y": 0})


## 今いる区間の始まり(コースの sections。無ければ出発点)に止まって立つ。連鎖は点にせず捨てる。
func _restart() -> void:
	var starts: Array = course.get("sections", [course["start"][0]])
	var x := float(starts[0])
	for sx: Variant in starts:
		if float(sx) <= skater.pos.x:
			x = float(sx)
	skater.place(x)
	combo.clear()
	tricks.cancel()
	ride = {}
	bal.stop()
	_want_grind = false
	hitstop_left = 0
	_latched_flip = null
	_events.append({"type": "restart", "x": x})


## 技が終わった。点(くり返しの減りを入れた後)は combo が決める(INV-4)。
func _add_trick(t: Dictionary, held_ticks: int = 0) -> void:
	var points := combo.add(t, held_ticks)
	_events.append({"type": "trick_end", "name": t["name"], "points": points, "repeat": int(combo.tricks[-1]["repeat"])})


## 着地の確定(FR-5・D-6)。
func _bank() -> void:
	var points := combo.value()
	var n := combo.count()
	score += points
	_events.append({"type": "combo_bank", "total": combo.total, "count": n, "points": points})
	hitstop_left = B.HITSTOP_BIG_BANK if n >= B.BIG_BANK_COUNT else B.HITSTOP_BANK
	combo.clear()
	_events.append_array(goals.banked(score, n))


static func _xy(v: Vector2) -> Array:
	return [v.x, v.y]


## 描くための状態(§9.3)。位置と速さは [x, y] の数。anim_tick は今の動きになってからの tick(技の絵のコマは core の時間で決める)。
func snapshot() -> Dictionary:
	var sk := skater
	var anim := sk.anim()
	var anim_tick := sk.anim_tick
	var trick: Variant = null
	if sk.state == "air" and tricks.busy():
		anim = tricks.active["name"]
		trick = tricks.active.duplicate()
		anim_tick = int(trick["ticks"]) - int(trick["left"]) if trick["kind"] == "flip" else int(trick["held"])
	elif not ride.is_empty():
		anim = ride["def"]["name"]
		anim_tick = int(ride["ticks"])
	var vel := sk.vel
	if sk.state == "grind":
		vel = ground.dir(sk.ri, ground.seg_of(sk.ri, sk.rs, sk.v >= 0.0, true), true) * sk.v
	elif sk.state != "air":
		vel = ground.dir(sk.li, ground.seg_of(sk.li, sk.s, sk.v >= 0.0)) * sk.v
	return {
		"tick": tick,
		"hitstop_left": hitstop_left,
		"score": score,
		"skater": {"pos": _xy(sk.pos), "vel": _xy(vel), "angle": sk.angle, "state": sk.state, "anim": anim, "anim_tick": anim_tick,
			"trick": trick, "facing": sk.facing, "charge": sk.charge, "popped": sk.popped, "air_ticks": sk.air_ticks},
		"balance": {"value": bal.b, "active": bal.active},
		"combo": combo.snapshot(),
		"time_left_ticks": null,  # 練習の公園は制限時間なし。制限時間は Phase 3
		"stickers": goals.stickers.map(func(s: Dictionary) -> Dictionary: return {"id": s["id"], "pos": _xy(s["pos"]), "got": s["got"]}),
		"goals": goals.snapshot(score),
	}
