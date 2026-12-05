# 目標(FR-12): 点の 3 段・ステッカー 5 枚(体が触れると拾う。同じ物は 1 回だけ)・お題 2 つ。評価 S・A・B・C(§9.9・FR-13)。
# お題の kind: grind_full(手すり rail を端から端まで)・combo_count(技 count 個以上の連鎖を確定)。
# 起きた事は events(sticker {id}・goal {id})の形で返す。goal の id は score1〜3・stickers・お題の id。
extends RefCounted

const B := preload("res://core/balance.gd")

var scores: Array = []  # 点の 3 段
var tiers := 0  # 届いた段の数
var stickers: Array = []  # [{id, pos: Vector2, got}]
var tasks: Array = []  # [{id, kind, rail?, count?, done}]
var all_stickers_done := false


func _init(course: Dictionary) -> void:
	var g: Dictionary = course.get("goals", {})
	scores = g.get("scores", [])
	for t: Dictionary in g.get("tasks", []):
		var task := t.duplicate()
		task["done"] = false
		tasks.append(task)
	for s: Dictionary in course.get("stickers", []):
		stickers.append({"id": int(s["id"]), "pos": Vector2(s["pos"][0], s["pos"][1]), "got": false})


## 評価(§9.9)。S: 3 段目 かつ ステッカー全部 かつ お題全部。A: 2 段目。B: 1 段目。C: それ未満。
static func rank_of(score: int, tiers_doc: Array, stickers_got: int, stickers_total: int, tasks_done: int, tasks_total: int) -> String:
	var t := 0
	for v: Variant in tiers_doc:
		if score >= int(v):
			t += 1
	if t >= 3 and stickers_got >= stickers_total and tasks_done >= tasks_total:
		return "S"
	if t >= 2:
		return "A"
	if t >= 1:
		return "B"
	return "C"


func stickers_got() -> int:
	return stickers.filter(func(s: Dictionary) -> bool: return s["got"]).size()


func tasks_done() -> int:
	return tasks.filter(func(t: Dictionary) -> bool: return t["done"]).size()


func rank(score: int) -> String:
	return rank_of(score, scores, stickers_got(), stickers.size(), tasks_done(), tasks.size())


## 体の中心 body が触れたステッカーを拾う。
func touch(body: Vector2) -> Array:
	var out: Array = []
	for s: Dictionary in stickers:
		if not s["got"] and body.distance_to(s["pos"]) <= B.STICKER_R:
			s["got"] = true
			out.append({"type": "sticker", "id": s["id"]})
	if not all_stickers_done and not stickers.is_empty() and stickers_got() == stickers.size():
		all_stickers_done = true
		out.append({"type": "goal", "id": "stickers"})
	return out


## 確定した(score は確定した点の合計、count はその連鎖の技の数)。
func banked(score: int, count: int) -> Array:
	var out: Array = []
	while tiers < scores.size() and score >= int(scores[tiers]):
		tiers += 1
		out.append({"type": "goal", "id": "score%d" % tiers})
	for t: Dictionary in tasks:
		if not t["done"] and t["kind"] == "combo_count" and count >= int(t["count"]):
			out.append(_done(t))
	return out


## 手すりを降りた(full = 端から端まで)。
func grind_ended(rail: String, full: bool) -> Array:
	var out: Array = []
	for t: Dictionary in tasks:
		if not t["done"] and t["kind"] == "grind_full" and full and str(t["rail"]) == rail:
			out.append(_done(t))
	return out


func _done(t: Dictionary) -> Dictionary:
	t["done"] = true
	return {"type": "goal", "id": t["id"]}


func snapshot(score: int) -> Dictionary:
	return {"scores": scores.duplicate(), "tiers": tiers, "stickers_got": stickers_got(), "stickers_total": stickers.size(),
		"tasks": tasks.map(func(t: Dictionary) -> Dictionary: return {"id": t["id"], "kind": t["kind"], "done": t["done"]}),
		"rank": rank(score)}
