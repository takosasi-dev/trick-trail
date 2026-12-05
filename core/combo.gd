# 連鎖と点(§9.8・D-6)。技の点・技の数を決めるのはここだけ(INV-4)。確定の点 = 合計 × 技の数。
# Phase 1 はくり返しの減り(D-5・REPEAT_DECAY)を入れない(§12 で Phase 2)。同じ技も同じ点で足す。
extends RefCounted

var tricks: Array = []  # [{name, points}]
var total := 0


func add(trick_name: String, points: int) -> void:
	tricks.append({"name": trick_name, "points": points})
	total += points


func count() -> int:
	return tricks.size()


## 今確定したら入る点。
func value() -> int:
	return total * count()


func clear() -> void:
	tricks = []
	total = 0


func snapshot() -> Dictionary:
	return {"tricks": tricks.duplicate(true), "total": total, "count": count()}
