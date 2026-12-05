# 結果の画面(§2・FR-14・FR-13): 評価・点・一番長い連鎖の技の並び・目標の達成(点の段・ステッカー・お題)、最高点の更新か前の最高、開いたコース・区域。
# 次のコース(開いていれば)・もう一度・コース選択へ。保存は main が済ませてから、その戻り(rec)を渡す。
# 出てから RESULT_INPUT_DELAY_MS は決定・戻るを受けない(パッドの A・B は跳ぶ・つかむと同じなので、走りの終わりの連打で進まない)。写し元: parry-storm の ui/result.gd(1c0a1b5)。
extends Control

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const Kit := preload("res://ui/kit.gd")

signal chose(what: String, arg: Variant)

## {id, area, number, score, rank, best_chain, tiers, stickers, tasks, labels(技の名前 → 表示名), task_names(お題の id → 文言),
##  next_open(次のコースが開いているか), has_next(次のコースがあるか), rec: {prev, new_best, opened, opened_area}}
var info: Dictionary = {}
var first: Button
var accept_at := 0  # この時刻(ms)より前の決定・戻るは受けない(テストと smoke が読む)


func _ready() -> void:
	accept_at = Time.get_ticks_msec() + B.RESULT_INPUT_DELAY_MS
	Kit.fill(self)
	Kit.label(self, S.result_title(info["id"]), Vector2(0, 30), 34)
	Kit.label(self, info["rank"], Vector2(0, 70), 110, Kit.C_WARN)
	Kit.label(self, S.result_score(int(info["score"])), Vector2(0, 230), 40)
	var chain: Dictionary = info["best_chain"]
	var chain_text := S.NO_CHAIN
	if not chain.is_empty():
		chain_text = S.result_chain(int(chain["count"]), int(chain["points"])) + "\n" + S.COMBO_JOIN.join(
			PackedStringArray(chain["tricks"].map(func(n: String) -> String: return info["labels"].get(n, n))))
	var cl := Kit.label(self, chain_text, Vector2(60, 300), 22, Kit.C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, 1160)
	cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cl.size.y = 70
	Kit.label(self, S.result_goals(int(info["tiers"]), info["stickers"].size(), info["tasks"].size()), Vector2(0, 380), 22)
	var tasks: Array = []
	for id: String in info["task_names"]:
		tasks.append("%s %s" % [S.GOAL_DONE if id in info["tasks"] else S.GOAL_TODO, info["task_names"][id]])
	Kit.label(self, "    ".join(PackedStringArray(tasks)), Vector2(0, 412), 18, Kit.C_DIM)
	var rec: Dictionary = info["rec"]
	var prev: Variant = rec["prev"]
	var y := 446.0
	if rec["new_best"]:
		Kit.label(self, S.NEW_BEST, Vector2(0, y), 22, Kit.C_ACCENT)
	elif prev is Dictionary:
		Kit.label(self, S.result_prev(int(prev["best"]), prev["rank"]), Vector2(0, y), 20, Kit.C_DIM)
	y += 30
	if rec["opened"] != "" and int(rec["opened_area"]) == 0:
		Kit.label(self, S.course_opened(rec["opened"]), Vector2(0, y), 22, Kit.C_WARN)
	elif int(rec["opened_area"]) > 0:
		Kit.label(self, S.area_opened(int(rec["opened_area"])), Vector2(0, y), 22, Kit.C_WARN)
	elif info["has_next"] and not info["next_open"]:
		Kit.label(self, S.NOT_OPEN_YET, Vector2(0, y), 20, Kit.C_DIM)
	var box := Kit.menu(self, Vector2(490, 520), 300)
	box.add_theme_constant_override("separation", 8)
	var n := int(info["number"])
	if info["has_next"] and info["next_open"]:
		first = Kit.button(box, S.NEXT, _pick.bind("play", [info["area"], n + 1]))
	var retry := Kit.button(box, S.RETRY, _pick.bind("play", [info["area"], n]))
	Kit.button(box, S.TO_AREA, _pick.bind("area", info["area"]))
	if first == null:
		first = retry
	focus_first()


func ready_for_input() -> bool:
	return Time.get_ticks_msec() >= accept_at


func _pick(what: String, arg: Variant) -> void:
	if ready_for_input():
		chose.emit(what, arg)


func focus_first() -> void:
	first.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_pick("area", info["area"])
