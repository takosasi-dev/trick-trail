# 手すり(FR-6)・マニュアル(FR-7)・釣り合いの針(FR-8・D-4・§9.6)の決まりを tick の単位で確かめる。コースはテストの中で組む。
# 手すり r1 は平らな地面(y 600)の上 60 px、x 2000〜3000。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const Skater := preload("res://core/skater.gd")
const Grind := preload("res://core/grind.gd")
const Rng := preload("res://core/rng.gd")
const Replay := preload("res://core/replay.gd")


static func railed() -> World:
	var c := {"version": 1, "id": "t", "time_seconds": 0, "ground": [[[0, 600], [20000, 600]]], "start": [1000, 600],
		"rails": [{"id": "r1", "points": [[2000, 540], [3000, 540]]}]}
	return World.new(c, 1)


static func put_in_air(w: World, pos: Vector2, vel: Vector2) -> void:
	var sk := w.skater
	sk.state = "air"
	sk.pos = pos
	sk.vel = vel
	sk.angle = 0.0
	sk.center = pos + Skater.up_of(0.0) * B.SPIN_CENTER_H
	sk.rot_acc = 0.0
	sk.spins = 0


## 針を中に保つ上下(倒れる向きの逆を押す)。
static func keep(w: World) -> String:
	if w.bal.b > 0.1:
		return "U"
	if w.bal.b < -0.1:
		return "D"
	return ""


## keys を押し、その後は then(+ 釣り合いを保つ上下。hold が真の時)を n tick。出た events(tick つき)を返す。
static func run(w: World, keys: String, then: String, n: int, hold: bool = true) -> Array:
	var ev: Array = []
	for i in n:
		var kk := keys if i == 0 else then
		if i > 0 and hold and (w.skater.state == "grind" or w.skater.state == "manual"):
			kk += keep(w)
		w.step(Replay.input_of(kk))
		for e: Dictionary in w.events():
			e["tick"] = w.tick
			ev.append(e)
	return ev


static func of_type(ev: Array, type: String) -> Array:
	return ev.filter(func(e: Dictionary) -> bool: return e["type"] == type)


static func names(ev: Array, type: String) -> Array:
	return of_type(ev, type).map(func(e: Dictionary) -> String: return e["name"])


func test_grind_catch_ride_and_leave_at_end() -> bool:
	var w := railed()
	put_in_air(w, Vector2(2100, 530), Vector2(400, 0))
	var ev := run(w, "N", "", 2)
	eq(of_type(ev, "grind_start").size(), 1, "手すりの上で手すりのボタンを押すと乗る(FR-6)")
	eq(w.skater.state, "grind", "手すりの上")
	eq(w.skater.pos.y, 540.0, "足元は手すりの上")
	eq(names(ev, "trick_start"), ["fifty_fifty"], "上下なしで乗るとフィフティフィフティ")
	ev = run(w, "", "", 400)
	var gend := of_type(ev, "grind_end")
	eq(gend.size(), 1, "手すりの端で降りる")
	eq(gend[0]["full"], false, "途中から乗ったので端から端ではない")
	var te := of_type(ev, "trick_end")
	eq(te.size(), 1, "降りた時に技が終わる")
	var ticks := int(gend[0]["tick"]) - 2
	ok(absf(int(te[0]["points"]) - (100.0 + 100.0 * (ticks + 1) / 120.0)) <= 1.0, "点 = 100 + 100 × 乗った秒: %s(%d tick)" % [te[0]["points"], ticks])
	var bank := of_type(ev, "combo_bank")
	eq(bank.size(), 1, "端から空中へ出て、地面に着いて確定(連鎖は続く。§10)")
	eq(of_type(ev, "bail").size(), 0, "転ばない")
	return true


func test_grind_needs_button_and_direction_picks_trick() -> bool:
	var w := railed()
	put_in_air(w, Vector2(2100, 530), Vector2(400, 0))
	var ev := run(w, "", "", 60)
	eq(of_type(ev, "grind_start").size(), 0, "ボタンなしでは乗らない")
	eq(of_type(ev, "land").size(), 1, "通り抜けて地面に着く")
	for pair: Array in [["UN", "nosegrind"], ["DN", "five_o"], ["LN", "fifty_fifty"]]:
		w = railed()
		put_in_air(w, Vector2(2100, 530), Vector2(400, 0))
		eq(names(run(w, pair[0], "", 2), "trick_start"), [pair[1]], "%s で乗ると %s" % pair)
	return true


func test_grind_not_during_trick_then_after() -> bool:
	# §10: 技の途中で手すりのボタン → 技が終わってから乗る(途中は乗れない)
	var w := railed()
	put_in_air(w, Vector2(2100, 525), Vector2(100, 0))
	var ev := run(w, "LF", "N", 80)
	eq(of_type(ev, "grind_start").size(), 0, "回し技の途中は手すりを通り抜ける")
	eq(of_type(ev, "bail").size(), 1, "そのまま技の途中で着いて転ぶ")
	w = railed()
	put_in_air(w, Vector2(2100, 400), Vector2(100, -300))
	ev = run(w, "LF", "", 1)
	ev.append_array(run(w, "N", "", 120))
	var te := of_type(ev, "trick_end")
	var gs := of_type(ev, "grind_start")
	eq(gs.size(), 1, "技の途中に押した手すりのボタンが、技の後に効く")
	ok(te.size() >= 1 and gs.size() == 1 and int(te[0]["tick"]) <= int(gs[0]["tick"]), "キックフリップが終わってから乗る")
	return true


func test_grind_full_end_to_end() -> bool:
	var w := railed()
	put_in_air(w, Vector2(2005, 535), Vector2(500, 0))
	var ev := run(w, "N", "", 400)
	var g := of_type(ev, "grind_end")
	eq(g.size(), 1, "降りた")
	eq(g[0].get("full"), true, "端から乗って端で降りると端から端")
	return true


func test_grind_balance_fall_bails() -> bool:
	# 針を放っておくと端に行き、手すりから落ちて転ぶ(D-4)。手すりの技の点は入らない
	var w := railed()
	put_in_air(w, Vector2(2005, 535), Vector2(150, 0))
	var ev := run(w, "N", "", 600, false)
	eq(of_type(ev, "bail").size(), 1, "落ちて転ぶ")
	eq(of_type(ev, "grind_end").size(), 1, "grind_end も出る")
	eq(of_type(ev, "trick_end").size(), 0, "手すりの技は終わらない(点にならない)")
	eq(w.score, 0, "点は入らない")
	ok(w.skater.pos.y == 600.0, "真下の地面に落ちる")
	return true


func test_manual_on_landing_does_not_bank() -> bool:
	var w := railed()
	put_in_air(w, Vector2(500, 300), Vector2(300, -400))
	var ev := run(w, "LF", "U", 120)  # 上を押したまま着く
	ok(of_type(ev, "land").size() == 1 and of_type(ev, "land")[0]["clean"], "きれいに着く")
	eq(of_type(ev, "manual_start").size(), 1, "上を押したまま着くとマニュアル(FR-7)")
	eq(of_type(ev, "combo_bank").size(), 0, "マニュアル中は確定しない(FR-5)")
	eq(names(ev, "trick_start"), ["kickflip", "manual"], "上はマニュアル")
	eq(w.skater.state, "manual", "マニュアル")
	# 跳んで抜けると技が終わり、普通に着くと キックフリップ + マニュアル を確定
	ev = run(w, "O", "O", 20)
	ev.append_array(run(w, "", "", 200))
	eq(names(ev, "trick_end"), ["manual"], "跳ぶとマニュアルが終わる")
	var bank := of_type(ev, "combo_bank")
	eq(bank.size(), 1, "普通に着いて確定")
	eq(int(bank[0]["count"]) if bank.size() == 1 else 0, 2, "キックフリップとマニュアルの 2 つ")
	return true


## Phase 3 の決定: マニュアルに入った tick の上下は針に効かせない(針の倒れる向きは乱数で決まる)。次の tick からは効く。
func test_manual_entry_tick_ignores_up_down() -> bool:
	for keys: String in ["U", "D"]:
		var w := railed()
		put_in_air(w, Vector2(500, 300), Vector2(300, -400))
		var entry_b := INF
		for i in 200:
			w.step(Replay.input_of(keys))
			if w.skater.state == "manual":
				entry_b = w.bal.b
				break
		ok(entry_b != INF, "%s を押したまま着いてマニュアル" % keys)
		var want: float = w.bal._start_sign * B.BALANCE_DRIFT_BASE * B.DT
		ok(is_equal_approx(entry_b, want), "入った tick は乱数の向きだけ: b=%f want=%f" % [entry_b, want])
		var b1 := w.bal.b
		w.step(Replay.input_of(keys))
		ok((w.bal.b - b1) * (1 if keys == "D" else -1) > 0.0, "次の tick から %s が効く" % keys)
	return true


func test_manual_from_ground_and_no_push() -> bool:
	var w := railed()
	w.skater.v = 300.0
	var ev := run(w, "D", "", 30)
	eq(names(ev, "trick_start"), ["nose_manual"], "地面で下を押すとノーズマニュアル")
	var v := w.skater.v
	run(w, "P", "P", 30)
	eq(w.skater.v, v, "マニュアルの間は押せない")
	return true


func test_manual_bail_loses_combo() -> bool:
	# INV-3: マニュアルで転んだ連鎖は 1 点も足されない
	var w := railed()
	put_in_air(w, Vector2(500, 300), Vector2(300, -400))
	var ev := run(w, "LF", "U", 110, false)
	ev.append_array(run(w, "", "", 600, false))
	var bail := of_type(ev, "bail")
	eq(bail.size(), 1, "針が端に行って転ぶ")
	ok(bail.size() == 1 and int(bail[0]["lost"]) == 200, "失った点 = キックフリップ 200 × 1")
	eq(w.score, 0, "確定した点は 0 のまま")
	eq(of_type(ev, "trick_end").filter(func(e: Dictionary) -> bool: return e["name"] == "manual").size(), 0, "マニュアルの技は点にならない")
	return true


func test_balance_needle() -> bool:
	# §9.6: drift は乗っている時間とともに大きくなる(FR-8)。上で針は上(負)へ、下で下(正)へ。|b| ≥ 1 で端
	var g := Grind.new()
	g.start(Rng.new(1))
	var d0 := g.drift()
	for i in 120:
		g.step(0)
	ok(g.drift() > d0, "1 秒乗ると drift が大きい: %.3f → %.3f" % [d0, g.drift()])
	eq(g.drift(), B.BALANCE_DRIFT_BASE + B.BALANCE_DRIFT_GROW, "1 秒後の drift = BASE + GROW")
	var g2 := Grind.new()
	g2.start(Rng.new(1))
	g2.b = 0.5
	g2.step(-1)
	ok(g2.b < 0.5, "上を押すと針は上へ戻る")
	var g3 := Grind.new()
	g3.start(Rng.new(1))
	var fell_at := -1
	for i in 1200:
		if g3.step(0):
			fell_at = i + 1
			break
	ok(fell_at > 120 and fell_at < 600, "放っておくと端に行く: %d tick" % fell_at)
	var signs := {}
	for s in 20:
		var gg := Grind.new()
		gg.start(Rng.new(s + 1))
		gg.step(0)
		signs[signf(gg.b)] = true
	eq(signs.size(), 2, "倒れる向きは乱数で両方出る")
	return true


func test_grind_button_held_from_ground() -> bool:
	# 地面で手すりのボタンを押したまま跳んでも乗れる(空中で押し直さなくてよい)
	var w := railed()
	w.skater.place(1900.0)
	w.skater.v = 400.0
	var ev := run(w, "ON", "ON", 6)
	ev.append_array(run(w, "N", "N", 60))
	eq(of_type(ev, "grind_start").size(), 1, "押したまま跳んで乗る")
	return true
