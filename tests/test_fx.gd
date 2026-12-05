# 演出と音と画面のテスト: 揺れ 0 でカメラのずれが全部のフレームで (0, 0)、光を切ったら滑る人を白く塗らない(共通 §4)、
# 確定の時だけ大きく出す(FR-9)、同じ音を同じフレームに重ねない(共通 §4)、画面を窓なしで組んで記録を流せる。fx には 1-1 の記録で出た events を流す。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const Fx := preload("res://ui/fx.gd")
const Sfx := preload("res://audio/sfx.gd")
const TestWorld := preload("res://tests/test_world.gd")


## 1-1 の記録の events を、1 tick を 1 フレーム(約 8 ms)として fx に渡す。毎フレームのずれと白く塗る強さの和を返す。
static func feed(fx: Fx) -> Dictionary:
	var r := TestWorld.play("1-1")
	var offsets: Array = []
	var lit := 0.0
	var by_tick := {}
	for e: Dictionary in r["events"]:
		by_tick[int(e["tick"])] = by_tick.get(int(e["tick"]), []) + [e]
	for tick in r["snaps"].size():
		var now := int(tick * 1000.0 / B.TICK_HZ)
		for e: Dictionary in by_tick.get(tick + 1, []):
			fx.on_event(e, now)
		offsets.append(fx.offset(now))
		lit += fx.flash(now)
	return {"offsets": offsets, "lit": lit}


func test_shake_zero_never_moves_camera() -> bool:
	var fx := Fx.new()
	fx.shake_scale = float(B.SHAKE_LEVELS["0"])
	var r := feed(fx)
	ok(r["offsets"].size() > 1000, "フレームが流れた")
	eq(r["offsets"].filter(func(o: Vector2) -> bool: return o != Vector2.ZERO).size(), 0, "揺れ 0 でずれたフレームの数")
	var full := feed(Fx.new())
	ok(full["offsets"].any(func(o: Vector2) -> bool: return o != Vector2.ZERO), "普通の揺れではずれる(テストが空振りしていない)")
	var half := Fx.new()
	half.shake_scale = float(B.SHAKE_LEVELS["half"])
	var rh := feed(half)
	var mf := 0.0
	var mh := 0.0
	for o: Vector2 in full["offsets"]:
		mf = maxf(mf, o.length())
	for o: Vector2 in rh["offsets"]:
		mh = maxf(mh, o.length())
	ok(mh < mf, "半分の揺れは普通より小さい")
	return true


func test_flash_off_never_lights() -> bool:
	var off := Fx.new()
	off.flash_on = false
	eq(feed(off)["lit"], 0.0, "光を切ったら白く塗らない")
	ok(feed(Fx.new())["lit"] > 0.0, "光を入れていれば確定で光る")
	return true


func test_popup_only_on_bank_and_bail() -> bool:
	var fx := Fx.new()
	fx.on_event({"type": "trick_end", "name": "kickflip", "points": 200}, 100)
	fx.on_event({"type": "land", "clean": true, "angle_diff": 0.0}, 110)
	eq(fx.popup_t(120), -1.0, "技が終わっただけでは大きく出さない")
	fx.on_event({"type": "combo_bank", "total": 400, "count": 2, "points": 800}, 1000)
	ok(fx.popup_t(1001) >= 0.0 and fx.popup["kind"] == "bank", "確定の時に出す(FR-9)")
	eq(fx.popup_t(1000 + B.POPUP_MS + 1), -1.0, "1 回だけで消える")
	fx.on_event({"type": "bail", "lost": 0}, 3000)
	eq(fx.popup_t(3001), -1.0, "失った点が 0 なら出さない")
	fx.on_event({"type": "bail", "lost": 600}, 4000)
	ok(fx.popup_t(4001) >= 0.0 and fx.popup["kind"] == "bail", "転んで失った点を出す")
	return true


func test_sfx_same_sound_not_doubled_in_frame() -> bool:
	var s := Sfx.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(s)
	ok(s.play("land"), "鳴る")
	ok(not s.play("land"), "同じフレームの同じ音は鳴らさない")
	ok(s.play("bank", 3), "別の音は鳴る")
	ok(absf(s.last_pitch - pow(2.0, 3.0 / 12.0)) < 0.0001, "音程を半音で上げる")
	ok(not s.play("no_such_sound"), "知らない音は鳴らさず続ける")
	for n: String in Sfx.NAMES:
		ok(ResourceLoader.exists("res://assets/sfx/%s.wav" % n), "音 %s がある(tools/gen_sfx.py)" % n)
	eq(s.played, 2, "鳴らした数")
	s.free()
	return true


func test_main_scene_plays_replay_headless() -> bool:
	# 画面を窓なしで組み、記録の入力を流して絵を動かす所まで(_process を手で回す。描く所は devsmoke と exe の smoke が見る)
	var main: Node2D = (load("res://ui/main.tscn") as PackedScene).instantiate()
	main.smoke = false
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	ok(main.world != null and main.course_error == "", "1-1 を読めた")
	var rec: Dictionary = TestWorld.play("1-1")["rec"]
	var inputs: Array = load("res://core/replay.gd").expand(rec["inputs"])
	main.smoke = true
	main._smoke_inputs = inputs
	var frames := 0
	while main._smoke_pos < inputs.size() - B.MAX_STEPS_PER_FRAME and frames < 2000:
		main._process(1.0 / 60.0)
		frames += 1
	eq(main.world.score, int(rec["expect"]["score"]), "画面の中で回した走りの点")
	ok(main.actor.frames_seen > 0, "絵のコマが動いた")
	main.free()
	return true
