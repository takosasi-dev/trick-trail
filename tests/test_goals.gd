# 目標と評価(FR-12・FR-13・§9.9): ステッカーは触れると 1 回だけ拾う・点の段・お題(端から端まで・技 N 個の連鎖)・評価の境目。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const Goals := preload("res://core/goals.gd")
const Replay := preload("res://core/replay.gd")


static func course() -> Dictionary:
	return {"version": 1, "id": "t", "time_seconds": 0, "ground": [[[0, 600], [20000, 600]]], "start": [1000, 600],
		"rails": [{"id": "r1", "points": [[2000, 540], [3000, 540]]}],
		"stickers": [{"id": 1, "pos": [1200, 570]}, {"id": 2, "pos": [1400, 570]}, {"id": 3, "pos": [5000, 100]},
			{"id": 4, "pos": [6000, 100]}, {"id": 5, "pos": [7000, 100]}],
		"goals": {"scores": [100, 500, 1000], "tasks": [{"id": "rail", "kind": "grind_full", "rail": "r1"},
			{"id": "two", "kind": "combo_count", "count": 2}]}}


static func of_type(ev: Array, type: String) -> Array:
	return ev.filter(func(e: Dictionary) -> bool: return e["type"] == type)


func test_sticker_once() -> bool:
	var w := World.new(course(), 1)
	var ev: Array = []
	for i in 300:
		w.step(Replay.input_of("P"))
		ev.append_array(w.events())
	eq(of_type(ev, "sticker").map(func(e: Dictionary) -> int: return e["id"]), [1, 2], "体が触れたステッカーを拾う")
	for i in 300:
		w.step(Replay.input_of("LP"))
		ev.append_array(w.events())
	eq(of_type(ev, "sticker").size(), 2, "戻って同じステッカーに触れても 1 回だけ(§10)")
	eq(w.snapshot()["goals"]["stickers_got"], 2, "snapshot の数")
	return true


func test_goals_events() -> bool:
	var g := Goals.new(course())
	eq(g.banked(150, 1).map(func(e: Dictionary) -> String: return e["id"]), ["score1"], "1 段目")
	eq(g.banked(1200, 2).map(func(e: Dictionary) -> String: return e["id"]), ["score2", "score3", "two"], "2・3 段目とお題 技 2 つ")
	eq(g.banked(1500, 3), [], "1 度届いた目標はもう出さない")
	eq(g.grind_ended("r1", false), [], "途中から乗った手すりは数えない")
	eq(g.grind_ended("r2", true), [], "違う手すり")
	eq(g.grind_ended("r1", true).map(func(e: Dictionary) -> String: return e["id"]), ["rail"], "端から端まで")
	for s: Dictionary in g.stickers:
		g.touch(s["pos"])
	ok(g.all_stickers_done, "5 枚で目標 stickers")
	return true


func test_rank_boundaries() -> bool:
	# §9.9: S は 3 段目 かつ ステッカー 5 かつ お題 2。A は 2 段目。B は 1 段目。C はそれ未満
	var t := [100, 500, 1000]
	eq(Goals.rank_of(1000, t, 5, 5, 2, 2), "S", "全部")
	eq(Goals.rank_of(1000, t, 4, 5, 2, 2), "A", "3 段目でもステッカーが足りなければ A")
	eq(Goals.rank_of(1000, t, 5, 5, 1, 2), "A", "3 段目でもお題が足りなければ A")
	eq(Goals.rank_of(999, t, 5, 5, 2, 2), "A", "3 段目の 1 点下は A")
	eq(Goals.rank_of(500, t, 0, 5, 0, 2), "A", "2 段目ちょうど")
	eq(Goals.rank_of(499, t, 5, 5, 2, 2), "B", "2 段目の 1 点下")
	eq(Goals.rank_of(100, t, 0, 5, 0, 2), "B", "1 段目ちょうど")
	eq(Goals.rank_of(99, t, 5, 5, 2, 2), "C", "1 段目の 1 点下")
	return true


func test_world_banks_into_goals() -> bool:
	var w := World.new(course(), 1)
	w.combo.add({"name": "kickflip", "points": 200})
	w.combo.add({"name": "heelflip", "points": 200})
	w._bank()
	var ids := of_type(w.events(), "goal").map(func(e: Dictionary) -> String: return e["id"])
	eq(ids, ["score1", "score2", "two"], "確定で点の段とお題(800 点・技 2 つ)")
	eq(w.snapshot()["goals"]["rank"], "A", "今の評価")
	return true
