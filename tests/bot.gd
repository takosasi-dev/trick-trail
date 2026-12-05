# 自動で遊ぶ bot(テストと記録づくりの道具)。コースの x ごとの予定(しゃがむ長さ・空中でする事)に従い、空中では着く所の地面の角度へ板を合わせる。
# テストの道具なので world の中(skater・ground)を読んで入力を決めてよい。出すのは §9.1 の入力の辞書(core/replay.gd と同じ形)。
# 予定の do: none・kickflip・heelflip・front_spin(右を押し続けて 1 回転を越えてから合わせる)・bail(回し技を入れ、右を hold tick 押して、わざと転ぶ)。
extends RefCounted

const B := preload("res://core/balance.gd")
const Skater := preload("res://core/skater.gd")

var plan: Array = []  # [{x, charge, do, at?, hold?}] x の順
var idx := 0
var cur: Dictionary = {}
var _charging := -1
var tol := 2.0  # 合わせる時の角度の遊び(度)


func _init(p: Array) -> void:
	plan = p


func done() -> bool:
	return idx >= plan.size() and cur.is_empty()


func next_input(w: Variant) -> Dictionary:
	var sk: Skater = w.skater
	var inp := {"x": 0, "y": 0, "ollie": false, "flip": false, "push": false}
	match sk.state:
		"ground":
			cur = {}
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
			inp["push"] = sk.fakie or absf(sk.v) < B.MAX_PUSH_SPEED * 0.98
			if sk.v < 0.0 and not sk.fakie:
				inp["x"] = 1  # 戻ってきたら右へ押す
		"air":
			if cur.is_empty() and sk.popped and idx < plan.size():
				cur = plan[idx]
				idx += 1
			_air(w, sk, inp)
	return inp


func _air(w: Variant, sk: Skater, inp: Dictionary) -> void:
	var what: String = cur.get("do", "none")
	var at := int(cur.get("at", 2))
	if what.begins_with("kickflip") or what.begins_with("heelflip"):  # 「heelflip+kickflip」なら続けて入れる
		var names := what.split("+")
		for i in names.size():
			if sk.air_ticks == at + i * 41:
				inp["flip"] = true
				inp["x"] = -1 if names[i] == "kickflip" else 1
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
