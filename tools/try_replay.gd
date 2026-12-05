# コースに入力の列を流して、起きた事を印字する(コースと記録を作る時の道具。窓なし)。
# python tools/gd.py run res://tools/try_replay.gd 1-1 "100:P,30:O,1:,60:"   (回数:文字 を , で区切る。文字は core/replay.gd の決まり)
# 環境変数 TT_TRACE=n で n tick ごとに滑る人の状態も出す。最後の行は「RESULT 点 tick」。
extends SceneTree

const World := preload("res://core/world.gd")
const CourseStore := preload("res://core/course_store.gd")
const Replay := preload("res://core/replay.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var loaded := CourseStore.load_course(args[0])
	if not loaded["errors"].is_empty():
		print(loaded["errors"])
		quit(1)
		return
	var segs: Array = []
	for part: String in args[1].split(","):
		var kv := part.split(":")
		segs.append([kv[0].to_int(), kv[1] if kv.size() > 1 else ""])
	var trace := OS.get_environment("TT_TRACE").to_int() if OS.has_environment("TT_TRACE") else 0
	var w := World.new(loaded["course"], 1)
	for inp: Dictionary in Replay.expand(segs):
		w.step(inp)
		for e: Dictionary in w.events():
			print("%5d %s" % [w.tick, e])
		if trace > 0 and w.tick % trace == 0:
			var sk: Dictionary = w.snapshot()["skater"]
			print("%5d %s pos=(%.1f, %.1f) vel=(%.1f, %.1f) ang=%.1f %s" % [w.tick, sk["state"], sk["pos"][0], sk["pos"][1], sk["vel"][0], sk["vel"][1], sk["angle"], sk["anim"]])
	print("RESULT %d %d" % [w.score, w.tick])
	quit(0)
