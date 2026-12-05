# 区域 1 のコース 1-1〜1-4(AC-9 の区域 1 の分): 全部が検査を通る(AC-2)・記録を 2 回流して snapshot の列が同じ(INV-1・AC-4)・記録の expect と同じ・
# 1-2〜1-4 の記録は制限時間 120 秒を過ぎて run_end で終わり、ステッカー 5・お題 2・評価 B 以上・
# 地面と手すりにいる全 tick で足元と線の距離 ≤ 0.5 px(AC-8。test_world の test_ac8 は 2400 tick まで)。記録を流すのは tools/check_courses.gd の play()。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const CourseStore := preload("res://core/course_store.gd")
const Check := preload("res://tools/check_courses.gd")

const AREA1 := ["1-1", "1-2", "1-3", "1-4"]
const TIMED := ["1-2", "1-3", "1-4"]


func test_area1_has_four_courses() -> bool:
	eq(CourseStore.list_ids().filter(func(id: String) -> bool: return id.begins_with("1-")), AREA1, "区域 1 のコース")
	eq(AREA1.size(), B.COURSES_PER_AREA, "区域 1 のコースの数")
	return true


func test_area1_courses_valid() -> bool:
	for id: String in AREA1:
		eq(CourseStore.load_course(id)["errors"], [], "%s の検査" % id)
	return true


func test_replay_twice_same_snapshots() -> bool:
	for id: String in AREA1:
		var a := Check.play(id, true)
		var b := Check.play(id, true)
		eq(a["snaps"].size(), b["snaps"].size(), "%s: tick の数" % id)
		var diff := -1
		for i in mini(a["snaps"].size(), b["snaps"].size()):
			if a["snaps"][i] != b["snaps"][i]:
				diff = i
				break
		eq(diff, -1, "%s: snapshot が初めて食い違った tick(INV-1・AC-4)" % id)
		eq(a["world"].score, b["world"].score, "%s: 終わりの点" % id)
	return true


func test_replay_matches_expect_and_line() -> bool:
	for id: String in AREA1:
		var r := Check.play(id)
		var exp: Dictionary = r["rec"]["expect"]
		eq(r["world"].score, int(exp["score"]), "%s: 終わりの点(記録を作った時と同じ)" % id)
		for t: String in exp["events"]:
			eq(int(r["counts"].get(t, 0)), int(exp["events"][t]), "%s: events %s の数" % [id, t])
		ok(r["line_ticks"] > 600, "%s: 地面と手すりにいた tick %d" % [id, r["line_ticks"]])
		ok(r["worst"] <= Check.LINE_TOL, "%s: 地面と手すりの足元と線の距離の最大 %.4f px(AC-8。全 tick)" % [id, r["worst"]])
	return true


func test_timed_courses_run_to_the_end() -> bool:
	for id: String in TIMED:
		var c: Dictionary = CourseStore.load_course(id)["course"]
		eq(int(c["time_seconds"]), 120, "%s: 制限時間 120 秒" % id)
		var r := Check.play(id)
		var res: Dictionary = r["world"].result()
		ok(not r["run_end"].is_empty(), "%s: 記録が run_end で終わる" % id)
		if not r["run_end"].is_empty():
			ok(int(r["run_end"]["tick"]) >= 120 * B.TICK_HZ, "%s: run_end の tick %d が 14400 以上" % [id, r["run_end"]["tick"]])
			eq(r["run_end"]["rank"], res["rank"], "%s: run_end の評価" % id)
		eq(r["world"].snapshot()["time_left_ticks"], 0, "%s: 残り時間 0" % id)
		eq(r["world"].state(), "ended", "%s: 走りが終わった" % id)
		eq(res["stickers"].size(), 5, "%s: ステッカー 5 枚" % id)
		eq(res["tasks"].size(), 2, "%s: お題 2 つ" % id)
		ok(res["rank"] in ["S", "A", "B"], "%s: 評価 %s が B 以上(次のコースが開く)" % [id, res["rank"]])
	return true


func test_courses_have_rails_tasks_sections() -> bool:
	# 区域 1 の普通のコース: 手すり 1 本以上・お題 2 つ(手すりを端から端までか、連鎖の技の数)・区間のやり直しの始まり
	for id: String in TIMED:
		var c: Dictionary = CourseStore.load_course(id)["course"]
		ok(c["rails"].size() >= 1, "%s: 手すり" % id)
		ok(c.get("sections", []).size() >= 2, "%s: 区間の始まり %s" % [id, c.get("sections")])
		for t: Dictionary in c["goals"]["tasks"]:
			ok(t["kind"] in ["grind_full", "combo_count"], "%s: お題 %s" % [id, t])
	return true
