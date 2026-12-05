# コースの検査(§2・AC-2・AC-8): 全コースと tricks.json を course_store で検査し、記録(data/replays)があるコースは流して 1 コース 1 行で印字する。
# 点・評価・ステッカー・お題・run_end・地面と手すりにいる全 tick の足元と線の距離の最大・step() の時間の最大。全部よければ CHECK_OK、だめなら理由と終了コード 1。
# python tools/gd.py run res://tools/check_courses.gd    (play() は tests/test_area1.gd も使う)
extends SceneTree

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const CourseStore := preload("res://core/course_store.gd")
const Replay := preload("res://core/replay.gd")

const LINE_TOL := 0.5  # 足元と線の距離の上限(AC-8・INV-2)
const PASS_RANKS := ["S", "A", "B"]  # 次のコースが開く評価(§9.9)


## 記録を流す。{world, rec, counts(events の種類ごとの数), run_end({} か run_end の event + tick), worst(足元と線の距離の最大),
## line_ticks(地面・手すりにいた tick), step_max_us, snaps(keep_snaps の時だけ。毎 tick の snapshot の json)}
static func play(id: String, keep_snaps: bool = false) -> Dictionary:
	var rec := Replay.load_replay(id)
	var w := World.new(CourseStore.load_course(id)["course"], int(rec["seed"]))
	var counts := {}
	var run_end := {}
	var snaps: Array = []
	var worst := 0.0
	var line_ticks := 0
	var step_max := 0
	for inp: Dictionary in Replay.expand(rec["inputs"]):
		var t0 := Time.get_ticks_usec()
		w.step(inp)
		step_max = maxi(step_max, Time.get_ticks_usec() - t0)
		for e: Dictionary in w.events():
			counts[e["type"]] = int(counts.get(e["type"], 0)) + 1
			if e["type"] == "run_end":
				run_end = e.duplicate()
				run_end["tick"] = w.tick
		var sk := w.skater
		if sk.state == "grind":  # 手すりの上は手すりの線の上
			worst = maxf(worst, w.ground.distance_to_line(sk.ri, sk.pos, true))
			line_ticks += 1
		elif sk.state != "air":
			worst = maxf(worst, w.ground.distance_to_line(sk.li, sk.pos))
			line_ticks += 1
		if keep_snaps:
			snaps.append(JSON.stringify(w.snapshot()))
	return {"world": w, "rec": rec, "counts": counts, "run_end": run_end, "worst": worst, "line_ticks": line_ticks,
		"step_max_us": step_max, "snaps": snaps}


## 1 コースの検査と記録の確かめ。{line(印字する 1 行), errors}
static func check(id: String) -> Dictionary:
	var loaded := CourseStore.load_course(id)
	if not loaded["errors"].is_empty():
		return {"line": "%s NG 検査" % id, "errors": loaded["errors"]}
	var e: Array = []
	if not FileAccess.file_exists(Replay.DIR.path_join(id + ".json")):
		return {"line": "%s OK 検査のみ(記録なし)" % id, "errors": []}
	if Replay.load_replay(id).is_empty():
		return {"line": "%s NG 記録を読めない" % id, "errors": ["%s: data/replays/%s.json を読めない" % [id, id]]}
	var r := play(id)
	var w: World = r["world"]
	var res := w.result()
	var exp: Dictionary = r["rec"].get("expect", {})
	if w.score != int(exp.get("score", -1)):
		e.append("%s: 点 %d が記録の expect %s と違う" % [id, w.score, exp.get("score")])
	var want: Dictionary = exp.get("events", {})
	for t: String in want:
		if int(r["counts"].get(t, 0)) != int(want[t]):
			e.append("%s: events %s の数 %d が記録の expect %d と違う" % [id, t, int(r["counts"].get(t, 0)), int(want[t])])
	var total_st := w.goals.stickers.size()
	var total_tasks := w.goals.tasks.size()
	if res["stickers"].size() != total_st:
		e.append("%s: ステッカー %d/%d" % [id, res["stickers"].size(), total_st])
	if res["tasks"].size() != total_tasks:
		e.append("%s: お題 %d/%d" % [id, res["tasks"].size(), total_tasks])
	if not res["rank"] in PASS_RANKS:
		e.append("%s: 評価 %s(B 以上でないと次が開かない)" % [id, res["rank"]])
	var limit := int(loaded["course"]["time_seconds"]) * B.TICK_HZ
	var end_text := "-"
	if limit > 0:
		if r["run_end"].is_empty():
			e.append("%s: 制限時間のあるコースの記録が run_end で終わらない" % id)
		else:
			end_text = str(r["run_end"]["tick"])
			if int(r["run_end"]["tick"]) < limit or w.snapshot()["time_left_ticks"] != 0:
				e.append("%s: run_end が制限時間(%d tick)より前" % [id, limit])
	if r["worst"] > LINE_TOL:
		e.append("%s: 足元と線の距離の最大 %.4f px が %.1f を超える(AC-8)" % [id, r["worst"], LINE_TOL])
	var line := "%s %s 点 %d 評価 %s 段 %s ステッカー %d/%d お題 %d/%d run_end %s tick %d 線の上 %d tick 足元と線の距離の最大 %.4f px step 最大 %d us" % [
		id, "OK" if e.is_empty() else "NG", w.score, res["rank"], w.goals.scores.map(func(v: Variant) -> int: return int(v)), res["stickers"].size(), total_st, res["tasks"].size(), total_tasks,
		end_text, w.tick, r["line_ticks"], r["worst"], r["step_max_us"]]
	return {"line": line, "errors": e}


func _initialize() -> void:
	var errors: Array = []
	var t := CourseStore.load_tricks()
	errors.append_array(t["errors"])
	print("tricks.json %s 技 %d" % ["OK" if t["errors"].is_empty() else "NG", t["tricks"].size()])
	var areas := {}
	for id: String in CourseStore.list_ids():
		var c := check(id)
		print(c["line"])
		errors.append_array(c["errors"])
		var area := id.get_slice("-", 0)
		areas[area] = int(areas.get(area, 0)) + 1
	for a: String in areas:
		print("区域 %s: コース %d" % [a, areas[a]])
	for err: String in errors:
		print("  ", err)
	if errors.is_empty():
		print("CHECK_OK")
		quit(0)
	else:
		print("CHECK_NG %d 件" % errors.size())
		quit(1)
