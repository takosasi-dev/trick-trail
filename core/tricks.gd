# 入力から技を決める(§9.7・D-7)。技の一覧は data/tricks.json。回し技は「方向 + 回しボタン」で始まり、ticks の間は動きの途中(別の技は出せない)。
# 空中の回転(FR-3)は 1 回転ごとに前回り・後ろ回りの技として数える。技の点を足すのは combo.gd(INV-4)。
# Phase 1 は回し技 2(kickflip・heelflip)と回転だけ。つかみ技・手すり・マニュアルは Phase 2。
extends RefCounted

var table: Array = []  # tricks.json の tricks
var active: Dictionary = {}  # 動きの途中の技 {name, ticks, left, points}


func _init(list: Array) -> void:
	table = list


func busy() -> bool:
	return not active.is_empty()


static func dir_of(x: int, y: int) -> String:
	if x < 0:
		return "left"
	if x > 0:
		return "right"
	if y < 0:
		return "up"
	if y > 0:
		return "down"
	return ""


func find(kind: String, d: String) -> Dictionary:
	for t: Dictionary in table:
		if t["kind"] == kind and t["dir"] == d:
			return t
	return {}


func label(trick_name: String) -> String:
	for t: Dictionary in table:
		if t["name"] == trick_name:
			return t["label"]
	return trick_name


## 回しボタンを押した。始まった技を返す(動きの途中・方向に技が無い時は空)。
func start_flip(x: int, y: int) -> Dictionary:
	if busy():
		return {}
	var t := find("flip", dir_of(x, y))
	if t.is_empty():
		return {}
	active = {"name": t["name"], "ticks": int(t["ticks"]), "left": int(t["ticks"]), "points": int(t["points"])}
	return active


## 1 tick 進める。動きが終わった技を返す(無ければ空)。
func tick() -> Dictionary:
	if not busy():
		return {}
	active["left"] -= 1
	if active["left"] > 0:
		return {}
	var done := active
	active = {}
	return done


func cancel() -> void:
	active = {}


## 1 回転した時の技(front が真なら前回り)。
func spin(front: bool) -> Dictionary:
	return find("spin", "front" if front else "back")
