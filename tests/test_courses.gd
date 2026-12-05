# コースの json と tricks.json の検査(§9.4・§9.7・AC-2)。壊れた物を落とすこと、Phase 1 のコースと技があること。
extends "res://tests/suite.gd"

const CourseStore := preload("res://core/course_store.gd")


func test_phase1_course_exists() -> bool:
	ok("1-1" in CourseStore.list_ids(), "練習の公園 1-1 がある")
	return true


func test_ac2_all_courses_and_tricks_valid() -> bool:
	for id: String in CourseStore.list_ids():
		eq(CourseStore.load_course(id)["errors"], [], "%s の検査" % id)
	var t := CourseStore.load_tricks()
	eq(t["errors"], [], "tricks.json の検査")
	var names: Array = t["tricks"].map(func(x: Dictionary) -> String: return x["name"])
	for n: String in ["kickflip", "heelflip", "front_spin", "back_spin"]:
		ok(n in names, "技 %s がある" % n)
	return true


func test_validate_rejects_bad_courses() -> bool:
	var good: Dictionary = CourseStore.load_course("1-1")["course"]
	var cases := {
		"version": func(c: Dictionary) -> void: c["version"] = 2,
		"no_ground": func(c: Dictionary) -> void: c.erase("ground"),
		"x_back": func(c: Dictionary) -> void: c["ground"][0][2] = [5, 430],
		"vertical": func(c: Dictionary) -> void: c["ground"][1][1] = [1100, 600],
		"gap": func(c: Dictionary) -> void: c["ground"][1][0] = [1150, 640],
		"one_point": func(c: Dictionary) -> void: c["ground"][1] = [[1100, 640]],
		"start_out": func(c: Dictionary) -> void: c["start"] = [-50, 600],
		"start_bad": func(c: Dictionary) -> void: c["start"] = "here",
		"sections_order": func(c: Dictionary) -> void: c["sections"] = [420, 300],
		"sections_out": func(c: Dictionary) -> void: c["sections"] = [99999],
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
	}
	for name: String in cases:
		var d: Dictionary = good.duplicate(true)
		cases[name].call(d)
		ok(not CourseStore.validate_tricks(d).is_empty(), "壊れた技の一覧を落とす: %s" % name)
	eq(CourseStore.validate_tricks(good.duplicate(true)), [], "元の一覧は通る")
	return true
