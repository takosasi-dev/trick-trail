# 絵の通り道のテスト: シートの表が共通 §5.3 の形で読め、動きとコマの数・印・足元の点が合う。色の表が palette.py と同じ。
# 写し元: knock-chain の tests/test_art.gd(コミット 242bcba)。
extends "res://tests/suite.gd"

const Sprites := preload("res://ui/sprites.gd")
const Actor := preload("res://ui/actor.gd")
const Kit := preload("res://ui/kit.gd")
const B := preload("res://core/balance.gd")


func test_skater_sheet_loads() -> bool:
	var s := Sprites.load_sheet("skater")
	ok(not s.is_empty(), "skater のシートを読めない")
	if s.is_empty():
		return true
	var f: SpriteFrames = s["frames"]
	for anim: String in ["push", "ollie", "kickflip"]:
		ok(f.has_animation(anim), "動き %s が無い" % anim)
		ok(f.get_frame_count(anim) >= 2, "動き %s のコマが少ない" % anim)
	eq(f.get_animation_loop("push"), true, "押すは繰り返す")
	eq(f.get_animation_loop("ollie"), false, "跳ぶは繰り返さない")
	eq(f.get_animation_loop("kickflip"), false, "キックフリップは繰り返さない")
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
	for pair: Array in [["push", "step"], ["ollie", "pop"], ["kickflip", "flick"], ["kickflip", "catch"]]:
		var found := 0
		for m: Array in s["marks"][pair[0]]:
			if pair[1] in m:
				found += 1
		eq(found, 1, "%s の印 %s はちょうど 1 コマ" % pair)
	return true


func test_kickflip_lasts_trick_ticks() -> bool:
	# 仕様書 §9.7 の例: キックフリップの ticks は 40(この間に着くと転ぶ)。絵の長さを同じにしておく
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sprites/skater.json"))
	var a: Dictionary = doc["animations"]["kickflip"]
	var ticks := roundi(a["frames"].size() / float(a["fps"]) * B.TICK_HZ)
	eq(ticks, 40, "キックフリップの絵の長さ(tick)")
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
