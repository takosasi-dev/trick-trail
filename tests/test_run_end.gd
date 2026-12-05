# 制限時間と走りの終わり(FR-11・§10・§9.3 の run_end)を tick の単位で確かめる: 地面なら時間切れで終わる・空中なら着くまで待つ・
# マニュアルは END_WAIT_TICKS まで待って、着いていない連鎖は点にしない・練習の公園(制限時間なし)は finish() で終わる・一番長い連鎖(FR-14)。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const Replay := preload("res://core/replay.gd")
const G := preload("res://tests/test_grind.gd")


static func timed(seconds: int) -> World:
	var c := {"version": 1, "id": "t", "time_seconds": seconds, "ground": [[[0, 600], [20000, 600]]], "start": [1000, 600],
		"rails": [{"id": "r1", "points": [[2000, 540], [3000, 540]]}]}
	return World.new(c, 1)


func test_time_runs_out_on_ground() -> bool:
	var w := timed(2)
	eq(w.snapshot()["time_left_ticks"], 2 * B.TICK_HZ, "残り時間 2 秒")
	var ev := G.run(w, "P", "P", 2 * B.TICK_HZ - 1)
	eq(w.state(), "playing", "まだ走っている")
	eq(G.of_type(ev, "run_end").size(), 0, "まだ終わらない")
	ev = G.run(w, "P", "P", 1)
	eq(G.of_type(ev, "run_end").size(), 1, "時間切れで run_end")
	eq(w.state(), "ended", "終わった")
	eq(w.snapshot()["time_left_ticks"], 0, "残り 0")
	var t := w.tick
	G.run(w, "P", "P", 10)
	eq(w.tick, t, "終わった後は進まない")
	return true


func test_time_up_in_air_waits_for_landing() -> bool:
	var w := timed(1)
	G.run(w, "", "", B.TICK_HZ - 10)
	G.put_in_air(w, Vector2(1500, 300), Vector2(300, -400))
	var ev := G.run(w, "LF", "", 30)
	eq(w.state(), "ending", "時間切れの時に空中なら待つ")
	ok(w.snapshot()["time_left_ticks"] == 0, "残り 0")
	ev.append_array(G.run(w, "", "", 200))
	var bank := G.of_type(ev, "combo_bank")
	eq(bank.size(), 1, "着いて確定する")
	eq(G.of_type(ev, "run_end").size(), 1, "着いたら終わる")
	eq(w.score, 200, "キックフリップの点が入る")
	eq(G.of_type(ev, "run_end")[0]["score"] if G.of_type(ev, "run_end").size() == 1 else -1, 200, "run_end に点")
	return true


func test_time_up_in_manual_waits_at_most_end_wait() -> bool:
	var w := timed(1)
	G.run(w, "", "", B.TICK_HZ - 120)
	G.put_in_air(w, Vector2(1500, 300), Vector2(300, -400))
	var ev := G.run(w, "LF", "U", 120)  # 上を押したまま着く → マニュアル(針は G.run が保つ)
	eq(w.skater.state, "manual", "マニュアルのまま時間切れを迎える")
	ev.append_array(G.run(w, "", "", B.END_WAIT_TICKS + 10))
	var ends := G.of_type(ev, "run_end")
	eq(ends.size(), 1, "待ちの上限で終わる")
	ok(ends.size() == 1 and int(ends[0]["tick"]) <= B.TICK_HZ + B.END_WAIT_TICKS + 1, "上限までに終わる: %s" % [ends])
	eq(G.of_type(ev, "combo_bank").size(), 0, "着いていない連鎖は確定しない")
	eq(w.score, 0, "点は 0 のまま")
	return true


func test_practice_has_no_time_and_finish_ends() -> bool:
	var w := G.railed()  # time_seconds 0
	eq(w.snapshot()["time_left_ticks"], null, "制限時間なしは null")
	G.run(w, "P", "P", 5 * B.TICK_HZ)
	eq(w.state(), "playing", "5 秒走っても終わらない")
	w.finish()
	var ev := G.run(w, "", "", 2)
	eq(G.of_type(ev, "run_end").size(), 1, "finish で終わる")
	eq(w.state(), "ended", "終わった")
	return true


func test_restart_ignored_while_ending() -> bool:
	var w := timed(1)
	G.run(w, "", "", B.TICK_HZ - 5)
	G.put_in_air(w, Vector2(1500, 300), Vector2(300, -400))
	G.run(w, "", "", 10)
	eq(w.state(), "ending", "待っている")
	var ev := G.run(w, "X", "", 1)
	eq(G.of_type(ev, "restart").size(), 0, "待ちの間は区間のやり直しをしない")
	return true


func test_best_chain_and_result() -> bool:
	var w := G.railed()
	G.put_in_air(w, Vector2(500, 300), Vector2(300, -400))
	G.run(w, "LF", "", 200)  # キックフリップ 1 つ
	G.put_in_air(w, Vector2(1500, 200), Vector2(300, -500))
	var ev := G.run(w, "RF", "", 50)
	ev.append_array(G.run(w, "DG", "G", 25))
	ev.append_array(G.run(w, "", "", 200))
	eq(G.of_type(ev, "combo_bank").size(), 1, "2 つの連鎖を確定")
	var r := w.result()
	eq(r["best_chain"]["tricks"], ["heelflip", "melon"], "一番長い連鎖の技の並び")
	eq(int(r["best_chain"]["count"]), 2, "技の数")
	eq(r["score"], w.score, "結果の点")
	eq(r["rank"], w.goals.rank(w.score), "結果の評価")
	return true


func test_time_up_on_rail_waits_until_off() -> bool:
	var w := timed(1)
	G.run(w, "", "", B.TICK_HZ - 20)
	G.put_in_air(w, Vector2(2100, 520), Vector2(300, 0))
	var ev := G.run(w, "N", "", 30)
	eq(w.skater.state, "grind", "手すりの上で時間切れ")
	eq(w.state(), "ending", "手すりの間は待つ(§10)")
	ev.append_array(G.run(w, "", "", B.END_WAIT_TICKS))
	eq(G.of_type(ev, "grind_end").size(), 1, "手すりの端まで行く")
	eq(G.of_type(ev, "combo_bank").size(), 1, "端から出て着いて確定")
	eq(G.of_type(ev, "run_end").size(), 1, "その後に終わる")
	ok(w.score > 0, "手すりの点が入る: %d" % w.score)
	return true
