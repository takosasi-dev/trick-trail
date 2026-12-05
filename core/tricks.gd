# 入力から技を決める(§9.7・D-7)。技の一覧は data/tricks.json。回し技は「方向 + 回す」で始まり ticks の間は動きの途中。
# つかみ技は「方向 + つかむ」で始まり、ボタンを離すか ticks_min のうち遅い方まで続く(長いほど点が増える。点は combo.gd、INV-4)。
# 手すり・マニュアルの技は乗った時の上下で決まる(ride)。空中の回転(FR-3)は 1 回転ごとに前回り・後ろ回りの技。
extends RefCounted

var table: Array = []  # tricks.json の tricks
var active: Dictionary = {}  # 動きの途中の技 {name, kind, ticks, left}(回し技)・{name, kind, held, ticks_min}(つかみ技)


func _init(list: Array) -> void:
	table = list


## 技の動きの途中か(この間に着くと転ぶ。D-3)。
func busy() -> bool:
	return not active.is_empty()


## 決まった動きの間か(回し技の ticks・つかみ技の ticks_min)。この間は空中で回らない(Phase 2 の決定 (b))。
func locked() -> bool:
	if active.is_empty():
		return false
	return active["kind"] == "flip" or int(active["held"]) < int(active["ticks_min"])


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


func def(trick_name: String) -> Dictionary:
	for t: Dictionary in table:
		if t["name"] == trick_name:
			return t
	return {}


func label(trick_name: String) -> String:
	var t := def(trick_name)
	return t["label"] if not t.is_empty() else trick_name


## 回しボタンを押した。始まった技を返す(動きの途中・方向に技が無い時は空)。
func start_flip(x: int, y: int) -> Dictionary:
	if busy():
		return {}
	var t := find("flip", dir_of(x, y))
	if t.is_empty():
		return {}
	active = {"name": t["name"], "kind": "flip", "ticks": int(t["ticks"]), "left": int(t["ticks"])}
	return active


## つかむボタンを押した。始まった技を返す(動きの途中・方向に技が無い時は空)。
func start_grab(x: int, y: int) -> Dictionary:
	if busy():
		return {}
	var t := find("grab", dir_of(x, y))
	if t.is_empty():
		return {}
	active = {"name": t["name"], "kind": "grab", "held": 0, "ticks_min": int(t["ticks_min"])}
	return active


## 1 tick 進める。grab_held = つかむボタンを押しているか。動きが終わった技 {name, held} を返す(無ければ空)。
func tick(grab_held: bool) -> Dictionary:
	if not busy():
		return {}
	if active["kind"] == "flip":
		active["left"] -= 1
		if active["left"] > 0:
			return {}
		var flip := {"name": active["name"], "held": 0}
		active = {}
		return flip
	active["held"] += 1
	if grab_held or active["held"] < active["ticks_min"]:
		return {}
	var grab := {"name": active["name"], "held": int(active["held"])}
	active = {}
	return grab


func cancel() -> void:
	active = {}


## 手すり(kind "grind")・マニュアル(kind "manual")に乗った時の技。乗った時の上下で決め、上下が無ければ dir "none" の技。
func ride(kind: String, y: int) -> Dictionary:
	var t := find(kind, dir_of(0, y))
	return t if not t.is_empty() else find(kind, "none")


## 1 回転した時の技(front が真なら前回り)。
func spin(front: bool) -> Dictionary:
	return find("spin", "front" if front else "back")
