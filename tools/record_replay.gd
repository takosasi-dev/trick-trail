# bot(tests/bot.gd)にコースを遊ばせ、起きた事を印字する。--write を付けると入力の列を data/replays/<コース>.json に書く(smoke と AC-4 が使う)。
# python tools/gd.py run res://tools/record_replay.gd 1-1 [--write]
# expect に終わりの点と events の数を書く。調整値を変えて bot の通り道が変わったら、これで記録を作り直す(tests/test_world.gd が見る)。
extends SceneTree

const World := preload("res://core/world.gd")
const CourseStore := preload("res://core/course_store.gd")
const Replay := preload("res://core/replay.gd")
const Bot := preload("res://tests/bot.gd")
const Plans := preload("res://tests/plans.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var id: String = args[0]
	var w := World.new(CourseStore.load_course(id)["course"], 1)
	var bot := Bot.new(Plans.PLANS[id])
	var inputs: Array = []
	var counts := {}
	var tail := 0
	while tail < Plans.TAIL_TICKS and w.tick < 20000:
		var inp := bot.next_input(w)
		inputs.append(inp)
		w.step(inp)
		for e: Dictionary in w.events():
			counts[e["type"]] = int(counts.get(e["type"], 0)) + 1
			var sk: Dictionary = w.snapshot()["skater"]
			print("%5d x=%.0f %s" % [w.tick, sk["pos"][0], e])
		if bot.done() and w.skater.state == "ground":
			tail += 1
	print("RESULT score=%d ticks=%d segments=%d" % [w.score, w.tick, Replay.compress(inputs).size()])
	if "--write" in args:
		var doc := {"version": 1, "course": id, "seed": 1, "expect": {"score": w.score, "events": counts}, "inputs": Replay.compress(inputs)}
		var f := FileAccess.open("res://data/replays/%s.json" % id, FileAccess.WRITE)
		f.store_string(JSON.stringify(doc) + "\n")
		f.close()
		print("WROTE data/replays/%s.json" % id)
	quit(0)
