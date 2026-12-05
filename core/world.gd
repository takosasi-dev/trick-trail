# 1 走りの全状態と step()(§9.2): 地面・滑る人・技・連鎖・確定した点・ヒットストップ。core は ui を知らない(RefCounted だけ)。
# 滑る・跳ぶ・着地は skater.gd、技は tricks.gd、点は combo.gd。ここはそれをつないで events(§9.3)にする。
# 同じコース・同じ種・同じ入力の列なら snapshot は毎回同じ(INV-1)。回しボタンの「押した」は前の tick と比べ、止めの間は押した時の方向ごと貯める。
extends RefCounted

const B := preload("res://core/balance.gd")
const Rng := preload("res://core/rng.gd")
const Ground := preload("res://core/ground.gd")
const Skater := preload("res://core/skater.gd")
const Tricks := preload("res://core/tricks.gd")
const Combo := preload("res://core/combo.gd")
const CourseStore := preload("res://core/course_store.gd")

var course: Dictionary
var rng: Rng  # Phase 1 では使わない(釣り合いの針の乱れは Phase 2)。種は INV-1 の口として持つ
var tick := 0
var hitstop_left := 0
var ground: Ground
var skater: Skater
var tricks: Tricks
var combo := Combo.new()
var score := 0  # 確定した点の合計
var _events: Array = []
var _prev_flip := false
var _prev_restart := false
var _latched_flip: Variant = null  # 止めの間に回しボタンを押した時の方向 [x, y](明けた tick に効かせる)


func _init(course_doc: Dictionary, seed_value: int) -> void:
	course = course_doc
	rng = Rng.new(seed_value)
	ground = Ground.new(course["ground"])
	skater = Skater.new(ground, Vector2(course["start"][0], course["start"][1]))
	tricks = Tricks.new(CourseStore.load_tricks()["tricks"])


func state() -> String:
	return "playing"  # 制限時間と走りの終わり(FR-11)は Phase 3


func events() -> Array:
	var out := _events
	_events = []
	return out


## input = {x: -1|0|1, y: -1|0|1(上が -1), ollie, flip, push, restart}(押しているか)。
func step(input: Dictionary) -> void:
	tick += 1
	var restart_now := bool(input.get("restart", false))
	if restart_now and not _prev_restart:  # 区間のやり直し(Phase 1 の練習用。仕様書に無い)
		_prev_restart = true
		_restart()
		return
	_prev_restart = restart_now
	var flip_now := bool(input["flip"])
	var pressed := flip_now and not _prev_flip
	_prev_flip = flip_now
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
		if pressed:
			var t := tricks.start_flip(flip_dir[0], flip_dir[1])
			if not t.is_empty():
				_events.append({"type": "trick_start", "name": t["name"]})
		var done := tricks.tick()
		if not done.is_empty():
			_add_trick(done["name"], int(done["points"]))
	for h: Dictionary in skater.step(input, tricks.busy()):
		match h["type"]:
			"ollie":
				_events.append({"type": "ollie", "charge": h["charge"]})
			"turn":
				var sp := tricks.spin(int(h["sign"]) * skater.facing > 0)
				if not sp.is_empty():
					_add_trick(sp["name"], int(sp["points"]))
			"land":
				_events.append({"type": "land", "clean": h["clean"], "angle_diff": h["angle_diff"]})
				if h["clean"] and combo.count() > 0:
					_bank()
			"bail":
				_events.append({"type": "bail", "lost": combo.value()})
				combo.clear()
				tricks.cancel()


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
	hitstop_left = 0
	_latched_flip = null
	_events.append({"type": "restart", "x": x})


func _add_trick(trick_name: String, points: int) -> void:
	combo.add(trick_name, points)
	_events.append({"type": "trick_end", "name": trick_name, "points": points})


## 着地の確定(FR-5・D-6)。
func _bank() -> void:
	var points := combo.value()
	var n := combo.count()
	score += points
	_events.append({"type": "combo_bank", "total": combo.total, "count": n, "points": points})
	hitstop_left = B.HITSTOP_BIG_BANK if n >= B.BIG_BANK_COUNT else B.HITSTOP_BANK
	combo.clear()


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
		anim_tick = int(tricks.active["ticks"]) - int(tricks.active["left"])
		trick = {"name": tricks.active["name"], "ticks": tricks.active["ticks"], "left": tricks.active["left"]}
	var vel := sk.vel if sk.state == "air" else ground.dir(sk.li, ground.seg_of(sk.li, sk.s, sk.v >= 0.0)) * sk.v
	return {
		"tick": tick,
		"hitstop_left": hitstop_left,
		"score": score,
		"skater": {"pos": _xy(sk.pos), "vel": _xy(vel), "angle": sk.angle, "state": sk.state, "anim": anim, "anim_tick": anim_tick,
			"trick": trick, "facing": sk.facing, "charge": sk.charge, "popped": sk.popped, "air_ticks": sk.air_ticks},
		"balance": {"value": 0.0, "active": false},  # 手すり・マニュアルは Phase 2
		"combo": combo.snapshot(),
		"time_left_ticks": null,  # 制限時間は Phase 3
		"stickers": [],  # Phase 2
	}
