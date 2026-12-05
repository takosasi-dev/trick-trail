# 自動で遊ぶ bot(テストと記録づくりの道具)。コースの x ごとの予定(しゃがむ長さ・空中でする事)に従い、空中では着く所の地面の角度へ板を合わせる。
# テストの道具なので world の中(skater・ground・bal・tricks)を読んで入力を決めてよい。出すのは §9.1 の入力の辞書(core/replay.gd と同じ形)。
# 予定の do: none・技の名前を + でつないだ列(回し技・つかみ技を順に。つかみは hold tick 握る)・front_spin(1 回転を越えてから合わせる)・
# bail(回し技を入れ、右を hold tick 押して、わざと転ぶ)・grind(手すりに乗り針を保つ。y で乗る時の上下)。then: manual は上・nose_manual は下を押して着く。
extends RefCounted

const B := preload("res://core/balance.gd")
const Skater := preload("res://core/skater.gd")
const KEYS := {  # 技 → [x, y, ボタン]
	"kickflip": [-1, 0, "flip"], "heelflip": [1, 0, "flip"], "pop_shove_it": [0, -1, "flip"], "impossible": [0, 1, "flip"],
	"tailgrab": [-1, 0, "grab"], "nosegrab": [1, 0, "grab"], "indy": [0, -1, "grab"], "melon": [0, 1, "grab"],
}

var plan: Array = []  # [{x, charge, do, at?, hold?, then?}] x の順
var idx := 0
var cur: Dictionary = {}
var _charging := -1
var _seq := 0  # 技の列の何番目まで出したか
var _grab_left := 0
var tol := 2.0  # 合わせる時の角度の遊び(度)
var shuttle := false  # 予定を終えた後、進む向きへ押し続ける(端の坂で戻ったらその向きへ。制限時間のあるコースの残り時間)


func _init(p: Array, shuttle_after: bool = false) -> void:
	plan = p
	shuttle = shuttle_after


func done() -> bool:
	return idx >= plan.size() and cur.is_empty()


## 針を中に保つ上下(倒れる向きの逆を押す)。
static func keep(w: Variant) -> int:
	if w.bal.b > 0.1:
		return -1
	if w.bal.b < -0.1:
		return 1
	return 0


func next_input(w: Variant) -> Dictionary:
	var sk: Skater = w.skater
	var inp := {"x": 0, "y": 0, "ollie": false, "flip": false, "grab": false, "grind": false, "push": false}
	match sk.state:
		"ground", "manual":
			cur = {}
			_seq = 0
			_grab_left = 0
			if sk.state == "manual":
				inp["y"] = keep(w)
			if _charging > 0:
				_charging -= 1
				inp["ollie"] = true
				return inp
			if _charging == 0:  # 離す tick
				_charging = -1
				return inp
			if idx < plan.size() and sk.pos.x >= float(plan[idx]["x"]):
				_charging = int(plan[idx]["charge"]) - 1
				inp["ollie"] = true
				return inp
			if sk.state == "manual":
				return inp
			if shuttle and idx >= plan.size():
				inp["push"] = absf(sk.v) < B.MAX_PUSH_SPEED * 0.98
				inp["x"] = signi(int(signf(sk.v))) if sk.v != 0.0 else sk.facing
				return inp
			inp["push"] = sk.fakie or absf(sk.v) < B.MAX_PUSH_SPEED * 0.98
			if sk.v < 0.0 and not sk.fakie:
				inp["x"] = 1  # 戻ってきたら右へ押す
		"grind":
			inp["y"] = keep(w)
		"air":
			if cur.is_empty() and sk.popped and idx < plan.size():
				cur = plan[idx]
				idx += 1
			_air(w, sk, inp)
	return inp


func _air(w: Variant, sk: Skater, inp: Dictionary) -> void:
	var what: String = cur.get("do", "none")
	var at := int(cur.get("at", 2))
	if what == "grind":
		if sk.air_ticks == at and sk.popped:
			inp["grind"] = true
		if sk.popped:
			inp["y"] = int(cur.get("y", 0))
	elif KEYS.has(what.split("+")[0]):
		if _grab_left > 0:
			_grab_left -= 1
			inp["grab"] = true
			return
		var names := what.split("+")
		if _seq < names.size() and sk.air_ticks >= at and not w.tricks.busy():
			var k: Array = KEYS[names[_seq]]
			inp["x"] = k[0]
			inp["y"] = k[1]
			inp[k[2]] = true
			if k[2] == "grab":
				_grab_left = int(cur.get("hold", 30)) - 1
			_seq += 1
			return
		if w.tricks.busy():
			return
	elif what == "front_spin":
		if sk.rot_acc < 362.0:  # 1 回転を越えるまで(越えて初めて数える)
			inp["x"] = 1
			return
	elif what == "bail":  # 回し技を入れてから回し過ぎて着く(連鎖の点を失う)
		if sk.air_ticks == at:
			inp["flip"] = true
			inp["x"] = -1
		elif sk.air_ticks > at and sk.air_ticks <= at + int(cur.get("hold", 40)):
			inp["x"] = 1
		return
	# 上を押したまま着く(マニュアル)。手すりへ跳ぶ時は、手すりから出た後だけ(乗る時の上はノーズグラインドになる)
	var then: String = cur.get("then", "")
	if then in ["manual", "nose_manual"] and (what != "grind" or not sk.popped):
		inp["y"] = -1 if then == "manual" else 1
	if sk.air_ticks < at:
		return
	var target := landing_angle(w, sk)
	target += 360.0 * roundf((sk.angle - target) / 360.0)
	if sk.angle < target - tol:
		inp["x"] = 1
	elif sk.angle > target + tol:
		inp["x"] = -1


## 回さずに落ちた時に着く地面の角度(放物線を先へ進めて探す)。
static func landing_angle(w: Variant, sk: Skater) -> float:
	var p: Vector2 = sk.pos
	var v: Vector2 = sk.vel
	for i in 1200:
		v.y += B.G * B.DT
		p += v * B.DT
		var sf: Dictionary = w.ground.surface(p.x)
		if sf.is_empty():
			break
		if p.y >= sf["y"]:
			return w.ground.angle(sf["li"], sf["seg"])
	return 0.0
