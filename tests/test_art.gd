# 絵の通り道のテスト: シートの表が共通 §5.3 の形で読め、core が使う動きが全部あり、コマの数・印・足元の点・技の長さが合う。色の表が palette.py と同じ。
# 写し元: knock-chain の tests/test_art.gd(コミット 242bcba)。
extends "res://tests/suite.gd"

const Sprites := preload("res://ui/sprites.gd")
const Actor := preload("res://ui/actor.gd")
const Kit := preload("res://ui/kit.gd")
const B := preload("res://core/balance.gd")
const CourseStore := preload("res://core/course_store.gd")


func test_skater_sheet_loads() -> bool:
	var s := Sprites.load_sheet("skater")
	ok(not s.is_empty(), "skater のシートを読めない")
	if s.is_empty():
		return true
	var f: SpriteFrames = s["frames"]
	# core の anim(skater.gd の anim() と tricks.json の回し技)が全部シートにある
	for anim: String in ["ride", "push", "crouch", "ollie", "air", "kickflip", "heelflip", "bail"]:
		ok(f.has_animation(anim), "動き %s が無い" % anim)
	for anim: String in ["ride", "push", "air"]:
		eq(f.get_animation_loop(anim), true, "%s は繰り返す" % anim)
	for anim: String in ["crouch", "ollie", "kickflip", "heelflip", "bail"]:
		eq(f.get_animation_loop(anim), false, "%s は繰り返さない(core の時間でコマを置く)" % anim)
	ok(f.get_frame_count("ollie") > B.OLLIE_TUCK_FRAME, "跳ぶの膝を抱えたコマがある")
	# core が snapshot の anim に出す技の名前(回し技・つかみ技・手すり・マニュアル)が全部シートにある。手すり・マニュアルは繰り返す
	for t: Dictionary in CourseStore.load_tricks()["tricks"]:
		if t["kind"] == "spin":
			continue
		ok(f.has_animation(t["name"]), "技 %s の動きが無い" % t["name"])
		if f.has_animation(t["name"]):
			eq(f.get_animation_loop(t["name"]), t["kind"] in ["grind", "manual"], "%s の繰り返し" % t["name"])
	eq(float(s["scale"]), 0.5, "2 倍で描いて半分で出す(共通 §5.2)")
	return true


func test_sheet_counts_match_json() -> bool:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sprites/skater.json"))
	var s := Sprites.load_sheet("skater")
	for anim: String in doc["animations"]:
		eq(s["frames"].get_frame_count(anim), doc["animations"][anim]["frames"].size(), "%s のコマの数" % anim)
	return true


func test_marks_once() -> bool:
	var s := Sprites.load_sheet("skater")
	for pair: Array in [["push", "step"], ["ollie", "pop"], ["kickflip", "flick"], ["kickflip", "catch"], ["heelflip", "flick"], ["heelflip", "catch"],
			["pop_shove_it", "flick"], ["pop_shove_it", "catch"], ["impossible", "flick"], ["impossible", "catch"],
			["indy", "grab"], ["melon", "grab"], ["nosegrab", "grab"], ["tailgrab", "grab"]]:
		var found := 0
		for m: Array in s["marks"][pair[0]]:
			if pair[1] in m:
				found += 1
		eq(found, 1, "%s の印 %s はちょうど 1 コマ" % pair)
	return true


func test_flip_tricks_last_trick_ticks() -> bool:
	# 回し技の絵の長さ = tricks.json の ticks(この間に着くと転ぶ)。絵の印 pop の位置も balance と合う
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sprites/skater.json"))
	for t: Dictionary in CourseStore.load_tricks()["tricks"]:
		var a: Dictionary = doc["animations"].get(t["name"], {})
		if t["kind"] == "flip":
			eq(roundi(a["frames"].size() / float(a["fps"]) * B.TICK_HZ), int(t["ticks"]), "%s の絵の長さ(tick)" % t["name"])
		elif t["kind"] == "grab":  # つかみ技は ticks_min で手が板に届く(最後のコマはつかんだまま止める)
			eq(roundi((a["frames"].size() - 1) / float(a["fps"]) * B.TICK_HZ), int(t["ticks_min"]), "%s の伸ばす長さ(tick)" % t["name"])
	ok("pop" in doc["animations"]["ollie"]["frames"][B.OLLIE_POP_FRAME]["marks"], "OLLIE_POP_FRAME が印 pop のコマ")
	eq(roundi(doc["animations"]["bail"]["frames"].size() / float(doc["animations"]["bail"]["fps"]) * B.TICK_HZ), B.BAIL_TICKS, "転ぶの絵の長さ = BAIL_TICKS")
	return true


func test_actor_stands_on_pivot() -> bool:
	var s := Sprites.load_sheet("skater")
	var right: AnimatedSprite2D = Actor.new()
	var left: AnimatedSprite2D = Actor.new()
	right.setup(s, "push", 1)
	left.setup(s, "push", -1)
	var p: Vector2 = s["pivots"]["push"][0]
	var w: float = s["size"]["push"][0].x
	eq(right.offset, -p, "右向きの足元")
	eq(left.offset, Vector2(-(w - p.x), -p.y), "左向きは足元の点も左右を返す")
	right.free()
	left.free()
	return true


func test_palette_matches_art_src() -> bool:
	var text := FileAccess.get_file_as_string("res://art_src/palette.py")
	ok(not text.is_empty(), "art_src/palette.py を読めない")
	var re := RegEx.create_from_string("\"(\\w+)\":\\s*\"(#[0-9A-Fa-f]{6})\"")
	var py := {}
	for m in re.search_all(text):
		py[m.get_string(1)] = m.get_string(2).to_upper()
	eq(py, Kit.PALETTE, "palette.py と ui/kit.gd の色")
	return true
