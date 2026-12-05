# コースの json と tricks.json の検査(§9.4・§9.7・AC-2)。壊れた物を落とすこと、Phase 1 のコースと技があること。
extends "res://tests/suite.gd"

const CourseStore := preload("res://core/course_store.gd")


func test_phase1_course_exists() -> bool:
	ok("1-1" in CourseStore.list_ids(), "練習の公園 1-1 がある")
	var c: Dictionary = CourseStore.load_course("1-1")["course"]
	eq(int(c["time_seconds"]), 0, "練習の公園は制限時間なし(Phase 2 の決定)")
	eq(c["sections"].size(), 4, "区間 1〜4(§1)")
	ok(c["rails"].size() >= 1, "区間 4 に手すり")
	return true


func test_ac2_all_courses_and_tricks_valid() -> bool:
	for id: String in CourseStore.list_ids():
		eq(CourseStore.load_course(id)["errors"], [], "%s の検査" % id)
	var t := CourseStore.load_tricks()
	eq(t["errors"], [], "tricks.json の検査")
	var names: Array = t["tricks"].map(func(x: Dictionary) -> String: return x["name"])
	for n: String in ["kickflip", "heelflip", "front_spin", "back_spin"]:
		ok(n in names, "技 %s がある" % n)
	# 技 8(D-7): 回し技 4・つかみ技 4 が 4 方向に 1 つずつ。手すり 3(FR-6)・マニュアル 2(FR-7)
	for kind: String in ["flip", "grab"]:
		var dirs: Array = t["tricks"].filter(func(x: Dictionary) -> bool: return x["kind"] == kind).map(func(x: Dictionary) -> String: return x["dir"])
		dirs.sort()
		eq(dirs, ["down", "left", "right", "up"], "%s の方向" % kind)
	eq(t["tricks"].filter(func(x: Dictionary) -> bool: return x["kind"] == "grind").size(), 3, "手すりの技 3")
	eq(t["tricks"].filter(func(x: Dictionary) -> bool: return x["kind"] == "manual").size(), 2, "マニュアル 2")
	return true


func test_validate_rejects_bad_courses() -> bool:
	var good: Dictionary = CourseStore.load_course("1-1")["course"]
	var cases := {
		"version": func(c: Dictionary) -> void: c["version"] = 2,
		"time_neg": func(c: Dictionary) -> void: c["time_seconds"] = -1,
		"time_none": func(c: Dictionary) -> void: c.erase("time_seconds"),
		"no_ground": func(c: Dictionary) -> void: c.erase("ground"),
		"x_back": func(c: Dictionary) -> void: c["ground"][0][2] = [5, 430],
		"vertical": func(c: Dictionary) -> void: c["ground"][1][1] = [1100, 600],
		"gap": func(c: Dictionary) -> void: c["ground"][1][0] = [1150, 640],
		"one_point": func(c: Dictionary) -> void: c["ground"][1] = [[1100, 640]],
		"start_out": func(c: Dictionary) -> void: c["start"] = [-50, 600],
		"start_bad": func(c: Dictionary) -> void: c["start"] = "here",
		"sections_order": func(c: Dictionary) -> void: c["sections"] = [420, 300],
		"sections_out": func(c: Dictionary) -> void: c["sections"] = [99999],
		"rail_below": func(c: Dictionary) -> void: c["rails"][0]["points"][0] = [6900, 1100],
		"rail_order": func(c: Dictionary) -> void: c["rails"][0]["points"][1] = [6800, 1032],
		"rail_dup": func(c: Dictionary) -> void: c["rails"][1]["id"] = "r1",
		"rail_out": func(c: Dictionary) -> void: c["rails"][0]["points"][0] = [-100, 500],
		"stickers_4": func(c: Dictionary) -> void: c["stickers"].pop_back(),
		"sticker_dup": func(c: Dictionary) -> void: c["stickers"][1]["id"] = c["stickers"][0]["id"],
		"sticker_out": func(c: Dictionary) -> void: c["stickers"][0]["pos"] = [-500, 0],
		"no_goals": func(c: Dictionary) -> void: c.erase("goals"),
		"scores_order": func(c: Dictionary) -> void: c["goals"]["scores"] = [100, 50, 1000],
		"scores_2": func(c: Dictionary) -> void: c["goals"]["scores"] = [100, 500],
		"tasks_1": func(c: Dictionary) -> void: c["goals"]["tasks"].pop_back(),
		"task_rail": func(c: Dictionary) -> void: c["goals"]["tasks"][0]["rail"] = "nope",
		"task_kind": func(c: Dictionary) -> void: c["goals"]["tasks"][0]["kind"] = "dance",
		"task_count": func(c: Dictionary) -> void: c["goals"]["tasks"][1]["count"] = 1,
		"task_id": func(c: Dictionary) -> void: c["goals"]["tasks"][1]["id"] = "score1",
	}
	for name: String in cases:
		var c: Dictionary = good.duplicate(true)
		cases[name].call(c)
		ok(not CourseStore.validate_course(c).is_empty(), "壊れたコースを落とす: %s" % name)
	eq(CourseStore.validate_course(good.duplicate(true)), [], "元のコースは通る")
	return true


func test_validate_rejects_bad_tricks() -> bool:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CourseStore.TRICKS_PATH))
	var cases := {
		"dup_name": func(d: Dictionary) -> void: d["tricks"][1]["name"] = "kickflip",
		"kind": func(d: Dictionary) -> void: d["tricks"][0]["kind"] = "dance",
		"dir": func(d: Dictionary) -> void: d["tricks"][0]["dir"] = "north",
		"same_slot": func(d: Dictionary) -> void: d["tricks"][1]["dir"] = "left",
		"no_ticks": func(d: Dictionary) -> void: d["tricks"][0].erase("ticks"),
		"zero_points": func(d: Dictionary) -> void: d["tricks"][0]["points"] = 0,
		"no_label": func(d: Dictionary) -> void: d["tricks"][0]["label"] = "",
		"grab_no_min": func(d: Dictionary) -> void: d["tricks"][4].erase("ticks_min"),
		"grind_no_pps": func(d: Dictionary) -> void: d["tricks"][8].erase("points_per_sec"),
		"spin_dir": func(d: Dictionary) -> void: d["tricks"][-1]["dir"] = "left",
	}
	for name: String in cases:
		var d: Dictionary = good.duplicate(true)
		cases[name].call(d)
		ok(not CourseStore.validate_tricks(d).is_empty(), "壊れた技の一覧を落とす: %s" % name)
	eq(CourseStore.validate_tricks(good.duplicate(true)), [], "元の一覧は通る")
	return true
