# 連鎖と点(§9.8・D-5・D-6)。技の点・技の数・くり返しの減りを決めるのはここだけ(INV-4)。確定の点 = 合計 × 技の数。
# 技の点 = (points + points_per_sec × 長さの秒) × REPEAT_DECAY^(この連鎖で同じ技を出した回数)。長さの秒は、つかみ技は ticks_min を超えた分、
# 手すり・マニュアルは乗っていた間(tricks.json に points_per_sec が無い技は長さを見ない)。点は整数に丸める。
extends RefCounted

const B := preload("res://core/balance.gd")

var tricks: Array = []  # [{name, points, repeat}]。repeat は同じ技を前に出した回数(0 なら減っていない。FR-10 の表示に使う)
var total := 0
var _seen := {}  # 技の名前 → この連鎖で出した回数


## 技の定義(tricks.json の 1 つ)と長さ(tick)から、減る前の点。
static func base_points(t: Dictionary, held_ticks: int = 0) -> float:
	var secs := float(maxi(0, held_ticks - int(t.get("ticks_min", 0)))) / B.TICK_HZ
	return float(t["points"]) + float(t.get("points_per_sec", 0.0)) * secs


## 技を 1 つ足し、実際に足した点を返す。
func add(t: Dictionary, held_ticks: int = 0) -> int:
	var n := int(_seen.get(t["name"], 0))
	var p := roundi(base_points(t, held_ticks) * pow(B.REPEAT_DECAY, n))
	_seen[t["name"]] = n + 1
	tricks.append({"name": t["name"], "points": p, "repeat": n})
	total += p
	return p


func count() -> int:
	return tricks.size()


## 今確定したら入る点。
func value() -> int:
	return total * count()


func clear() -> void:
	tricks = []
	total = 0
	_seen = {}


func snapshot() -> Dictionary:
	return {"tricks": tricks.duplicate(true), "total": total, "count": count()}
