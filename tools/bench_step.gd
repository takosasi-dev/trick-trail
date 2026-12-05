# §8.2 の材料: 1-1 の記録(data/replays/1-1.json)を流した時の world.step() 1 回の時間(中央値・99%・最大)を測って印字する(窓なし)。
# python tools/gd.py run res://tools/bench_step.gd [回す回数]
extends SceneTree

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const CourseStore := preload("res://core/course_store.gd")
const Replay := preload("res://core/replay.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var rounds := args[0].to_int() if args.size() > 0 else 5
	var rec := Replay.load_replay("1-1")
	var inputs := Replay.expand(rec["inputs"])
	var course: Dictionary = CourseStore.load_course("1-1")["course"]
	var times: Array = []
	for r in rounds:
		var w := World.new(course, int(rec["seed"]))
		for inp: Dictionary in inputs:
			var t0 := Time.get_ticks_usec()
			w.step(inp)
			times.append(Time.get_ticks_usec() - t0)
			w.events()
	times.sort()
	var n := times.size()
	var total := 0
	for x: int in times:
		total += x
	print("BENCH ticks=%d median=%dus p99=%dus max=%dus mean=%dus (1 tick = %dus)" % [n, times[n / 2], times[int(n * 0.99)], times[-1],
		total / n, 1000000 / B.TICK_HZ])
	quit(0)
