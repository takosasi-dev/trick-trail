# §8.2 の材料(窓なし): 跳ぶ高さと空中の tick、回し技の方向の押し方で着地できる幅、区間 3 の坂に合わせる回転の幅、1 回転にかかる tick。
# python tools/gd.py run res://tools/measure_land.gd
# 人の手触りは測らない(R-1 は依頼者が遊んで数える)。ここは「決まりの上で、どれだけの幅があるか」だけ。
extends SceneTree

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const CourseStore := preload("res://core/course_store.gd")
const Replay := preload("res://core/replay.gd")


static func flat() -> World:
	return World.new({"version": 1, "id": "t", "ground": [[[0, 600], [20000, 600]]], "start": [1000, 600]}, 1)


## 平らで charge tick しゃがんで跳び、空中で plan(tick → 文字)の入力。{air: 空中の tick, clean: 着地が成功か, trick: 技が始まったか}
static func flat_jump(charge: int, plan: Callable) -> Dictionary:
	var w := flat()
	w.skater.v = B.MAX_PUSH_SPEED
	for i in charge:
		w.step(Replay.input_of("O"))
	w.step(Replay.input_of(""))
	var t := 0
	var trick := false
	while t < 2000:
		t += 1
		w.step(Replay.input_of(plan.call(t)))
		for e: Dictionary in w.events():
			trick = trick or e["type"] == "trick_start"
			if e["type"] == "land":
				return {"air": t, "clean": e["clean"], "trick": trick}
			if e["type"] == "bail":
				return {"air": t, "clean": false, "trick": trick}
	return {"air": t, "clean": false, "trick": trick}


## 1-1 の区間 3 の坂: 予定の x でしゃがみ charge、跳んだら 2 tick 目に回し技(左 1 tick)、技の後 r tick 右で回す。着地の結果。
static func slope_try(start_x: float, charge: int, r: int, flip: bool) -> Dictionary:
	var w := World.new(CourseStore.load_course("1-1")["course"], 1)
	var sf := w.ground.surface(start_x)
	w.skater.li = sf["li"]
	w.skater.s = sf["s"]
	w.skater.v = B.MAX_PUSH_SPEED
	for i in charge:
		w.step(Replay.input_of("O"))
	w.step(Replay.input_of(""))
	var t := 0
	var t0 := 2 + (41 if flip else 0)
	while t < 2000:
		t += 1
		var k := ""
		if flip and t == 2:
			k = "LF"
		elif t >= t0 and t < t0 + r:
			k = "R"
		w.step(Replay.input_of(k))
		for e: Dictionary in w.events():
			if e["type"] == "land":
				return {"air": t, "clean": e["clean"], "diff": e["angle_diff"]}
			if e["type"] == "bail":
				return {"air": t, "clean": false, "diff": 999.0}
	return {"air": t, "clean": false, "diff": 999.0}


func _initialize() -> void:
	var deg_per_tick := rad_to_deg(B.SPIN_RATE) / B.TICK_HZ
	print("回転: %.2f 度/tick、1 回転 %.0f tick、LAND_TOL %.0f 度 = 回す押しの %.1f tick ぶん" % [deg_per_tick, 360.0 / deg_per_tick, B.LAND_TOL, B.LAND_TOL / deg_per_tick])
	for c: int in [1, 10, 20, 30, 40]:
		var r := flat_jump(c, func(_t: int) -> String: return "")
		print("平ら: しゃがみ %2d tick → 空中 %3d tick" % [c, r["air"]])
	# 回し技: 空中の k tick 目に 左+回す、左は h tick 押したまま(直さない)。着けた k の数
	for c: int in [1, 40]:
		var line := "平ら しゃがみ %2d: キックフリップを入れて着けた入れどき(踏み切りから何 tick 目)の数。左を h tick 押したまま直さない時:" % c
		for h: int in [1, 2, 4, 6, 8, 9, 10, 12]:
			var n := 0
			for k: int in range(1, 120):
				var r := flat_jump(c, func(t: int) -> String: return ("LF" if t == k else "L") if t >= k and t < k + h else "")
				if r["clean"] and r["trick"]:
					n += 1
			line += " h%d=%d" % [h, n]
		print(line)
	# 区間 3: 1 つ目の坂(上り -11 度 → 下り +18 度)、2 つ目(-14 度 → +22 度)。技の後に右を r tick。着けた r の幅
	for spot: Array in [["坂 1", 4300.0, 20], ["坂 2", 5300.0, 20]]:
		for flip: bool in [false, true]:
			var ok_r: Array = []
			var air := 0
			for r: int in range(0, 40):
				var res := slope_try(spot[1], spot[2], r, flip)
				air = res["air"]
				if res["clean"]:
					ok_r.append(r)
			var w := "" if ok_r.is_empty() else "%d〜%d tick(%d 通り)" % [ok_r.min(), ok_r.max(), ok_r.size()]
			print("区間 3 %s(x=%d から しゃがみ %d)%s: 空中 約 %d tick、着けた右の長さ %s" % [spot[0], spot[1], spot[2], " 技あり" if flip else " 技なし", air, w if w != "" else "なし"])
	quit(0)
