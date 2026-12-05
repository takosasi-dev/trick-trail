# 手すり・マニュアルの釣り合いの針(§9.6・D-4・FR-8)。針 b は -1〜1。毎 tick b += (drift + 上下の入力 × BALANCE_CORRECT) × dt。
# drift の大きさは BALANCE_DRIFT_BASE + BALANCE_DRIFT_GROW × 乗っている秒(長いほど速い)。向きは乗った時に core の乱数で決め、
# その後は針が中から離れる向き(倒れる向き)。上(-1)を押すと針は上(負)へ、下で下(正)へ動く。|b| ≥ 1 で落ちる・転ぶ。
extends RefCounted

const B := preload("res://core/balance.gd")
const Rng := preload("res://core/rng.gd")

var b := 0.0
var active := false
var ticks := 0  # 乗ってからの tick
var _start_sign := 1


func start(rng: Rng) -> void:
	b = 0.0
	ticks = 0
	active = true
	_start_sign = 1 if rng.range_int(2) == 0 else -1


func stop() -> void:
	active = false
	b = 0.0


## 今の drift の大きさ(1 秒あたり)。
func drift() -> float:
	return B.BALANCE_DRIFT_BASE + B.BALANCE_DRIFT_GROW * float(ticks) / B.TICK_HZ


## 1 tick。y = 上下の入力(上 -1・下 1)。端に行ったら真。
func step(y: int) -> bool:
	var dir := _start_sign if b == 0.0 else (1 if b > 0.0 else -1)
	b += (dir * drift() + y * B.BALANCE_CORRECT) * B.DT
	ticks += 1
	return absf(b) >= 1.0
