# 1 走りを通しで確かめる: 記録(data/replays)を流して期待した点と events になる(AC-4・INV-1)、bot で全コースを遊んで地面の上(AC-8・INV-2)、
# 連鎖の点 = 合計 × 技の数(D-6)、転んだ連鎖は点に足さない(AC-7・INV-3)、確定でヒットストップ。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const CourseStore := preload("res://core/course_store.gd")
const Replay := preload("res://core/replay.gd")
const Combo := preload("res://core/combo.gd")
const Bot := preload("res://tests/bot.gd")
const Plans := preload("res://tests/plans.gd")


## 記録を流す。{world, events, snaps(毎 tick の snapshot の json)}
static func play(id: String) -> Dictionary:
	var rec := Replay.load_replay(id)
	var w := World.new(CourseStore.load_course(id)["course"], int(rec["seed"]))
	var ev: Array = []
	var snaps: Array = []
	for inp: Dictionary in Replay.expand(rec["inputs"]):
		w.step(inp)
		for e: Dictionary in w.events():
			e["tick"] = w.tick
			e["x"] = w.skater.pos.x
			ev.append(e)
		snaps.append(JSON.stringify(w.snapshot()))
	return {"world": w, "events": ev, "snaps": snaps, "rec": rec}


func test_replay_matches_expect() -> bool:
	var r := play("1-1")
	var exp: Dictionary = r["rec"]["expect"]
	eq(r["world"].score, int(exp["score"]), "終わりの点(記録を作った時と同じ)")
	var counts := {}
	for e: Dictionary in r["events"]:
		counts[e["type"]] = int(counts.get(e["type"], 0)) + 1
	for t: String in exp["events"]:
		eq(int(counts.get(t, 0)), int(exp["events"][t]), "events %s の数" % t)
	return true


func test_replay_covers_phase1() -> bool:
	# 1-1 の記録が Phase 1 の芯を全部通る: 跳ぶ・回し技 2 つ・1 回転・技 2 つの連鎖の確定・転ぶ(点を失う)・坂(区間 3)に着く
	var r := play("1-1")
	var ev: Array = r["events"]
	var names := ev.filter(func(e: Dictionary) -> bool: return e["type"] == "trick_end").map(func(e: Dictionary) -> String: return e["name"])
	ok("kickflip" in names and "heelflip" in names and "front_spin" in names, "回し技 2 つと前回り: %s" % [names])
	ok(ev.any(func(e: Dictionary) -> bool: return e["type"] == "combo_bank" and int(e["count"]) >= 2), "技 2 つの連鎖を確定")
	ok(ev.any(func(e: Dictionary) -> bool: return e["type"] == "bail" and int(e["lost"]) > 0), "転んで連鎖の点を失う")
	var w: World = r["world"]
	var slope_lands := ev.filter(func(e: Dictionary) -> bool:
		if e["type"] != "land" or not e["clean"]:
			return false
		var sf := w.ground.surface(float(e["x"]))
		return absf(w.ground.angle(sf["li"], sf["seg"])) > 5.0)
	ok(slope_lands.size() >= 1, "坂に着地した(区間 3)")
	return true


func test_inv1_same_input_same_snapshot() -> bool:
	var a := play("1-1")
	var b := play("1-1")
	eq(a["snaps"].size(), b["snaps"].size(), "tick の数")
	var diff := -1
	for i in a["snaps"].size():
		if a["snaps"][i] != b["snaps"][i]:
			diff = i
			break
	eq(diff, -1, "snapshot が初めて食い違った tick(INV-1・AC-4)")
	return true


func test_ac7_bail_keeps_banked_score() -> bool:
	var r := play("1-1")
	var before := 0
	var banked := 0
	for e: Dictionary in r["events"]:
		if e["type"] == "combo_bank":
			banked += int(e["points"])
		if e["type"] == "bail":
			before = banked
	eq(banked, r["world"].score, "点の合計 = 確定した点の和(転んだ連鎖は 1 点も足されない。INV-3)")
	ok(before > 0, "転ぶ前に確定した点がある")
	return true


func test_d6_score_is_total_times_count() -> bool:
	var c := Combo.new()
	c.add("kickflip", 200)
	c.add("heelflip", 200)
	c.add("front_spin", 300)
	eq(c.value(), (200 + 200 + 300) * 3, "合計 × 技の数(D-6)")
	c.clear()
	eq(c.value(), 0, "空")
	return true


func test_bank_hitstop() -> bool:
	var r := play("1-1")
	for e: Dictionary in r["events"]:
		if e["type"] == "combo_bank":
			var want := B.HITSTOP_BIG_BANK if int(e["count"]) >= B.BIG_BANK_COUNT else B.HITSTOP_BANK
			var snap: Dictionary = JSON.parse_string(r["snaps"][int(e["tick"]) - 1])
			eq(int(snap["hitstop_left"]), want, "確定の止め")
	return true


func test_ac8_bot_stays_on_line_all_courses() -> bool:
	for id: String in CourseStore.list_ids():
		var loaded := CourseStore.load_course(id)
		var w := World.new(loaded["course"], 1)
		var bot := Bot.new(Plans.PLANS.get(id, []))
		var worst := 0.0
		var ground_ticks := 0
		for i in 2400:
			w.step(bot.next_input(w))
			w.events()
			if w.skater.state != "air":
				ground_ticks += 1
				worst = maxf(worst, w.ground.distance_to_line(w.skater.li, w.skater.pos))
		ok(ground_ticks > 600, "%s: 地面にいた tick %d" % [id, ground_ticks])
		ok(worst <= 0.5, "%s: 地面の足元と線の距離の最大 %.4f px(AC-8)" % [id, worst])
	return true


func test_pos_never_jumps() -> bool:
	# 踏み切り・着地・空中の回転(回る中心 SPIN_CENTER_H)で、足元が 1 tick に飛ばない(転んだ tick は除く)
	var r := play("1-1")
	var worst := 0.0
	var at := 0
	var prev: Variant = null
	var prev_speed := 0.0
	for s: String in r["snaps"]:
		var sk: Dictionary = JSON.parse_string(s)["skater"]
		var p := Vector2(sk["pos"][0], sk["pos"][1])
		var v := Vector2(sk["vel"][0], sk["vel"][1])
		if prev != null and sk["state"] != "bail":  # 頭から転んだ時は足元を地面へ下ろす(飛んでよい)
			var d: float = (p - prev).length() - maxf(v.length(), prev_speed) * B.DT
			if d > worst:
				worst = d
				at = int(JSON.parse_string(s)["tick"])
		prev = p
		prev_speed = v.length()
	ok(worst <= 4.0, "1 tick の動きが速さの分を超えた最大 %.2f px(tick %d)" % [worst, at])
	return true
