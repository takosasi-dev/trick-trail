# 滑る・跳ぶ・回る・着地・転ぶの決まりを tick の単位で確かめる(§9.5・FR-1〜FR-5・D-3・D-8・AC-5)。コースはテストの中で組む。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const Skater := preload("res://core/skater.gd")
const Replay := preload("res://core/replay.gd")


static func course(ground: Array, start: Array) -> Dictionary:
	return {"version": 1, "id": "t", "time_seconds": 0, "ground": ground, "start": start}


static func flat() -> World:
	return World.new(course([[[0, 600], [20000, 600]]], [1000, 600]), 1)


static func k(keys: String) -> Dictionary:
	return Replay.input_of(keys)


## 空中に置く(足元 pos・速さ vel・板の角度 deg)。
static func put_in_air(w: World, pos: Vector2, vel: Vector2, deg: float) -> void:
	var sk := w.skater
	sk.state = "air"
	sk.pos = pos
	sk.vel = vel
	sk.angle = deg
	sk.center = pos + Skater.up_of(deg) * B.SPIN_CENTER_H
	sk.rot_acc = 0.0
	sk.spins = 0


## 何か起きるまで(最大 n tick)進めて、出た events を返す。
static func run_until(w: World, inp: Dictionary, type: String, n: int = 2000) -> Array:
	var all: Array = []
	for i in n:
		w.step(inp)
		var ev := w.events()
		all.append_array(ev)
		if ev.any(func(e: Dictionary) -> bool: return e["type"] == type):
			break
	return all


static func of_type(ev: Array, type: String) -> Array:
	return ev.filter(func(e: Dictionary) -> bool: return e["type"] == type)


func test_push_accelerates_to_cap() -> bool:
	var w := flat()
	w.step(k("P"))
	ok(absf(w.skater.v - B.PUSH_ACCEL * B.DT) < 0.001, "1 tick 押すと PUSH_ACCEL/120 だけ速くなる(FR-1)")
	for i in 300:
		w.step(k("P"))
	eq(w.skater.v, B.MAX_PUSH_SPEED, "押す速さの上限")
	for i in 100:
		w.step(k(""))
	eq(w.skater.v, B.MAX_PUSH_SPEED, "平らでは押さなくても速さを保つ")
	return true


func test_push_direction_follows_held_key() -> bool:
	var w := flat()
	for i in 60:
		w.step(k("LP"))
	ok(w.skater.v < 0.0 and w.skater.facing == -1, "左を押しながら押すと左へ進み、左を向く")
	return true


func test_crouch_not_while_pushing() -> bool:
	var w := flat()
	w.step(k("PO"))
	eq(w.skater.charge, 0, "押している間はしゃがみ始めない(FR-1)")
	w.step(k("O"))
	w.step(k("O"))
	eq(w.skater.charge, 2, "跳ぶを押している間しゃがむ")
	w.step(k("PO"))
	eq(w.skater.charge, 3, "しゃがんでいる間は押すが効かない")
	eq(w.skater.anim(), "crouch", "しゃがむ絵")
	return true


## しゃがみ charge tick で跳んだ時の一番高い所(足元が上がった px)と、空中の tick。
static func jump(charge: int) -> Array:
	var w := flat()
	for i in charge:
		w.step(k("O"))
	w.step(k(""))
	var top := 0.0
	var ticks := 0
	while w.skater.state == "air" and ticks < 1000:
		top = maxf(top, 600.0 - w.skater.pos.y)
		ticks += 1
		w.step(k(""))
	return [top, ticks]


func test_ollie_charge_height() -> bool:
	var lo := jump(1)
	var hi := jump(B.OLLIE_CHARGE_TICKS)
	var over := jump(B.OLLIE_CHARGE_TICKS * 3)
	var v_lo := lerpf(B.OLLIE_MIN_V, B.OLLIE_MAX_V, 1.0 / B.OLLIE_CHARGE_TICKS)
	ok(absf(lo[0] - v_lo * v_lo / (2.0 * B.G)) < 4.0, "短いしゃがみの高さ ≈ v²/2G: %s" % lo[0])
	ok(absf(hi[0] - B.OLLIE_MAX_V * B.OLLIE_MAX_V / (2.0 * B.G)) < 4.0, "長いしゃがみの高さ ≈ OLLIE_MAX_V²/2G: %s" % hi[0])
	ok(hi[0] > lo[0] + 100.0, "しゃがみが長いほど高い(FR-2)")
	eq(over[0], hi[0], "しゃがみの上限(OLLIE_CHARGE_TICKS)を超えても高くならない")
	return true


func test_ac5_landing_tolerance() -> bool:
	ok(Skater.land_ok(20.0 + B.LAND_TOL, 20.0, false), "20 度の坂に 20+LAND_TOL 度で着くと成功")
	ok(not Skater.land_ok(20.0 + B.LAND_TOL + 1.0, 20.0, false), "+1 度で転ぶ")
	ok(Skater.land_ok(20.0 - B.LAND_TOL, 20.0, false), "反対の向きも LAND_TOL まで")
	ok(Skater.land_ok(20.0 + 360.0 * 2, 20.0, false), "何回転しても角度は巻いて比べる")
	ok(not Skater.land_ok(200.0, 20.0, false), "逆さは転ぶ")
	ok(not Skater.land_ok(20.0, 20.0, true), "技の動きの途中で着くと転ぶ(D-3)")
	return true


## 20 度の坂(右へ下る)に、板の角度 deg で真上から落とす。land の events を返す。
static func drop_on_slope(deg: float) -> Dictionary:
	var dy := 1000.0 * tan(deg_to_rad(20.0))
	var w := World.new(course([[[0, 600], [1000, 600 + dy]]], [100, 600]), 1)
	put_in_air(w, Vector2(500, 500), Vector2.ZERO, deg)
	var land := of_type(run_until(w, k(""), "land"), "land")
	return land[0] if not land.is_empty() else {}


func test_ac5_on_real_slope() -> bool:
	var a := drop_on_slope(20.0 + B.LAND_TOL - 0.01)
	var b := drop_on_slope(20.0 + B.LAND_TOL + 1.0)
	eq(a.get("clean"), true, "20 度の坂に 44.99 度で着くと成功")
	eq(b.get("clean"), false, "46 度で転ぶ")
	return true


func test_trick_in_progress_bails() -> bool:
	var w := flat()
	put_in_air(w, Vector2(1000, 580), Vector2(300, 0), 0.0)
	var ev := run_until(w, k("LF"), "bail")
	eq(of_type(ev, "trick_start").size(), 1, "回し技が始まった")
	eq(of_type(ev, "trick_end").size(), 0, "動きの途中で着いた")
	eq(of_type(ev, "bail").size(), 1, "技の途中の着地は転ぶ(D-3)")
	eq(w.skater.state, "bail", "転んでいる")
	eq(w.skater.v, 0.0, "その場で止まる")
	for i in B.BAIL_TICKS:
		w.step(k(""))
	eq(w.skater.state, "ground", "BAIL_TICKS で立つ(D-8)")
	return true


func test_flip_trick_ticks_and_one_at_a_time() -> bool:
	var w := flat()
	put_in_air(w, Vector2(1000, 0), Vector2(0, -600), 0.0)
	w.step(k("LF"))
	var ev := w.events()
	eq(of_type(ev, "trick_start").size(), 1, "左 + 回すでキックフリップ")
	eq(of_type(ev, "trick_start")[0]["name"], "kickflip", "技の名前")
	w.step(k(""))
	w.step(k("RF"))
	eq(of_type(w.events(), "trick_start").size(), 0, "動きの途中に別の技は出せない(FR-4)")
	var ends := 0
	var at := 0
	for i in 60:
		w.step(k(""))
		if not of_type(w.events(), "trick_end").is_empty():
			ends += 1
			at = w.tick
	eq(ends, 1, "1 回だけ終わる")
	eq(at, 40, "ticks(40)で終わる")
	w.step(k("RF"))
	eq(of_type(w.events(), "trick_start")[0]["name"], "heelflip", "右 + 回すでヒールフリップ")
	w.step(k("F"))
	return true


func test_spin_full_turn_scores_front_and_back() -> bool:
	# 高い所から落とし、右を押し続ける。右向きで時計回り = 前回り
	var w := World.new(course([[[0, 0], [400, 0]], [[400, 3000], [5000, 3000]]], [100, 0]), 1)
	put_in_air(w, Vector2(500, 0), Vector2(100, 0), 0.0)
	var ticks_per_turn := ceili(TAU / B.SPIN_RATE * B.TICK_HZ)
	var ev := run_until(w, k("R"), "trick_end", ticks_per_turn + 2)
	var t := of_type(ev, "trick_end")
	eq(t.size(), 1, "1 回転で技 1 つ(FR-3)")
	eq(t[0].get("name"), "front_spin", "右向きで時計回りは前回り")
	ok(absf(w.tick - TAU / B.SPIN_RATE * B.TICK_HZ) <= 1.0, "1 回転にかかる tick ≈ 2π/SPIN_RATE 秒: %d" % w.tick)
	var w2 := World.new(course([[[0, 0], [400, 0]], [[400, 3000], [5000, 3000]]], [100, 0]), 1)
	put_in_air(w2, Vector2(500, 0), Vector2(100, 0), 0.0)
	eq(of_type(run_until(w2, k("L"), "trick_end", ticks_per_turn + 2), "trick_end")[0].get("name"), "back_spin", "反時計回りは後ろ回り")
	return true


func test_step_down_flies_and_step_up_bounces() -> bool:
	var w := World.new(course([[[0, 600], [1000, 600]], [[1000, 660], [2000, 660]], [[2000, 600], [3000, 600]]], [900, 600]), 1)
	w.skater.v = 400.0
	var ev := run_until(w, k(""), "land", 200)
	eq(of_type(ev, "land").size(), 1, "段差を下りると空中へ出て下の線に着く")
	ok(w.skater.li == 1 and w.skater.pos.y == 660.0, "下の線の上")
	w.skater.v = 400.0
	for i in 400:
		w.step(k(""))
		if w.skater.v < 0.0:
			break
	ok(absf(w.skater.v + 400.0 * B.WALL_BOUNCE) < 0.001, "上がる段差の面で跳ね返る(WALL_BOUNCE)")
	ok(w.skater.fakie and w.skater.facing == 1, "跳ね返っても向きは変えない")
	ok(w.skater.pos.x <= 2000.0 and w.skater.li == 1, "面を越えない")
	for i in 60:
		w.step(k("P"))
	ok(w.skater.v > 0.0 and not w.skater.fakie, "押すと前へ戻る")
	return true


func test_wall_in_air() -> bool:
	var w := World.new(course([[[0, 600], [1000, 600]], [[1000, 300], [2000, 300]]], [100, 600]), 1)
	put_in_air(w, Vector2(950, 500), Vector2(600, 0), 0.0)
	for i in 120:
		w.step(k(""))
		ok(w.skater.pos.x <= 1000.0, "空中でも段差の面を越えない")
	return true


func test_sharp_joint_launches() -> bool:
	# 右へ平ら → 急に下る(差 > LAUNCH_ANGLE)と空中へ、緩い(差 < LAUNCH_ANGLE)と地面のまま
	var steep := World.new(course([[[0, 600], [1000, 600], [1100, 600 + 100 * tan(deg_to_rad(B.LAUNCH_ANGLE + 5))], [2000, 900]]], [900, 600]), 1)
	steep.skater.v = 400.0
	var gentle := World.new(course([[[0, 600], [1000, 600], [1100, 600 + 100 * tan(deg_to_rad(B.LAUNCH_ANGLE - 5))], [2000, 900]]], [900, 600]), 1)
	gentle.skater.v = 400.0
	var flew_steep := false
	var flew_gentle := false
	for i in 60:
		steep.step(k(""))
		gentle.step(k(""))
		flew_steep = flew_steep or steep.skater.state == "air"
		flew_gentle = flew_gentle or gentle.skater.state == "air"
	ok(flew_steep, "角度の差が LAUNCH_ANGLE を超える継ぎ目で空中へ出る")
	ok(not flew_gentle, "超えなければ地面のまま")
	return true


func test_head_first_bails() -> bool:
	var w := flat()
	put_in_air(w, Vector2(1000, 600 - B.HEAD_H - 30), Vector2(0, 300), 180.0)
	var ev := run_until(w, k(""), "bail", 60)
	eq(of_type(ev, "land").size(), 0, "足が着く前に")
	eq(of_type(ev, "bail").size(), 1, "逆さで頭から地面に入ると転ぶ")
	return true


func test_hitstop_latches_flip() -> bool:
	var w := flat()
	put_in_air(w, Vector2(1000, 0), Vector2(0, -600), 0.0)
	w.hitstop_left = 3
	w.step(k("LF"))
	w.step(k(""))
	eq(of_type(w.events(), "trick_start").size(), 0, "止めの間は進まない")
	var pos := w.skater.pos
	w.step(k(""))
	eq(w.skater.pos, pos, "止めの間は動かない")
	w.step(k(""))
	eq(of_type(w.events(), "trick_start").size(), 1, "止めの間に押した回すは、押した時の方向で明けた tick に効く")
	return true


func test_ground_position_on_line() -> bool:
	# INV-2: 地面にいる間、足元は折れ線の上(坂・継ぎ目を通っても)
	var w := World.new(course([[[0, 600], [500, 600], [800, 700], [1200, 650], [3000, 650]]], [100, 600]), 1)
	var worst := 0.0
	for i in 600:
		w.step(k("P"))
		if w.skater.state == "ground":
			worst = maxf(worst, w.ground.distance_to_line(w.skater.li, w.skater.pos))
	ok(worst <= 0.5, "足元と線の距離 %.4f px" % worst)
	return true


func test_held_push_turns_after_wall() -> bool:
	# 左向きで段差の面に当たって右へ跳ね返った後、右 + 押すで右を向いて進む(fakie が解ける)
	var w := World.new(course([[[0, 600], [1000, 600]], [[1000, 660], [3000, 660]]], [2000, 660]), 1)
	for i in 400:
		w.step(k("LP"))
		if w.skater.v > 0.0:
			break
	ok(w.skater.v > 0.0 and w.skater.fakie and w.skater.facing == -1, "面で跳ね返り、左を向いたまま右へ転がる")
	for i in 30:
		w.step(k("RP"))
	ok(w.skater.facing == 1 and not w.skater.fakie and w.skater.v > 0.0, "右 + 押すで右を向き、fakie が解ける")
	return true


func test_restart_goes_to_section_start() -> bool:
	var c := course([[[0, 600], [5000, 600]]], [100, 600])
	c["sections"] = [100, 2000, 4000]
	var w := World.new(c, 1)
	w.skater.place(3000.0)
	w.skater.v = 400.0
	w.combo.add({"name": "kickflip", "points": 200})
	w.step(k("X"))
	ok(w.skater.pos.x == 2000.0 and w.skater.v == 0.0, "今いる区間の始まりに止まって立つ")
	eq(w.combo.count(), 0, "連鎖は捨てる")
	eq(w.events()[0]["type"], "restart", "events")
	w.step(k("X"))
	eq(w.skater.pos.x, 2000.0, "押したままでは続けて効かない")
	return true


func test_no_spin_during_flip_motion() -> bool:
	# Phase 2 の決定 (b): 回し技の動きの間(ticks)は、左右を押していても回らない。終われば回る
	var w := flat()
	put_in_air(w, Vector2(1000, 0), Vector2(0, -900), 0.0)
	w.step(k("LF"))
	for i in 38:
		w.step(k("L"))
	eq(w.skater.angle, 0.0, "キックフリップの動きの間は左を押し続けても回らない")
	w.step(k("L"))
	w.step(k("L"))
	ok(w.skater.angle < 0.0, "動きが終わると回る: %.2f" % w.skater.angle)
	return true


## 高い所で止まった空中から、keys を 1 tick 押して技を始め、then を押し続けて n tick 進める。出た events を返す。
static func air_trick(keys: String, then: String, n: int) -> Array:
	var w := flat()
	put_in_air(w, Vector2(1000, -20000), Vector2.ZERO, 0.0)
	var ev: Array = []
	w.step(k(keys))
	ev.append_array(w.events())
	for i in n:
		w.step(k(then))
		for e: Dictionary in w.events():
			e["tick"] = w.tick
			ev.append(e)
	return ev


func test_eight_tricks_by_direction() -> bool:
	# D-7: 方向 4 つ × 回す(F)で回し技 4、方向 4 つ × つかむ(G)でつかみ技 4
	var want := {"LF": "kickflip", "RF": "heelflip", "UF": "pop_shove_it", "DF": "impossible",
		"LG": "tailgrab", "RG": "nosegrab", "UG": "indy", "DG": "melon"}
	for keys: String in want:
		var ev := air_trick(keys, "", 60)
		var st := of_type(ev, "trick_start")
		eq(st.size(), 1, "%s で技が 1 つ始まる" % keys)
		if st.size() == 1:
			eq(st[0]["name"], want[keys], "%s の技" % keys)
		var en := of_type(ev, "trick_end")
		eq(en.size(), 1, "%s の技が終わる" % keys)
	eq(of_type(air_trick("F", "", 60), "trick_start").size(), 0, "方向なしの回すは技にならない")
	eq(of_type(air_trick("G", "", 60), "trick_start").size(), 0, "方向なしのつかむは技にならない")
	return true


func test_flip_tricks_last_40_ticks() -> bool:
	for keys: String in ["UF", "DF"]:
		var en := of_type(air_trick(keys, "", 60), "trick_end")
		eq(int(en[0]["tick"]), 40, "%s は ticks(40)で終わる" % keys)
	eq(int(of_type(air_trick("DF", "", 60), "trick_end")[0]["points"]), 250, "インポッシブルの点")
	return true


func test_grab_hold_longer_more_points() -> bool:
	# つかみ技: 押している間つかみ続け、ticks_min を超えた分だけ points_per_sec で点が増える(D-7)
	var short := of_type(air_trick("UG", "", 60), "trick_end")
	eq(int(short[0]["tick"]), 20, "すぐ離しても ticks_min(20)までは動きの途中")
	eq(int(short[0]["points"]), 150, "ticks_min だけなら points")
	var long := of_type(air_trick("UG", "G", 200), "trick_end")
	eq(long.size(), 0, "押している間は終わらない")
	var w := flat()
	put_in_air(w, Vector2(1000, -20000), Vector2.ZERO, 0.0)
	w.step(k("UG"))
	for i in 138:
		w.step(k("G"))
	w.step(k(""))  # 離した tick も数える(つかんだ長さ 140 tick)
	var en := of_type(w.events(), "trick_end")
	eq(en.size(), 1, "離したら終わる")
	eq(int(en[0]["points"]), 150 + 120, "140 tick つかむと 150 + 120 × (140 - 20) / 120 秒")
	return true


func test_grab_landing_bails_and_spin_after_min() -> bool:
	var w := flat()
	put_in_air(w, Vector2(1000, 560), Vector2(200, 0), 0.0)
	var ev := run_until(w, k("UG"), "bail", 200)
	eq(of_type(ev, "bail").size(), 1, "つかんだまま着くと転ぶ(技の動きの途中。D-3)")
	w = flat()
	put_in_air(w, Vector2(1000, -20000), Vector2.ZERO, 0.0)
	w.step(k("UG"))
	for i in 18:
		w.step(k("LG"))
	eq(w.skater.angle, 0.0, "ticks_min の間は回らない")
	for i in 10:
		w.step(k("LG"))
	ok(w.skater.angle < 0.0, "ticks_min を過ぎれば、つかんだまま回れる: %.2f" % w.skater.angle)
	return true
