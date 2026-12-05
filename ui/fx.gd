# 手応えの演出(共通 §4・FR-9): world.events() を受けて、画面の揺れ(カメラのずれ)・滑る人の白い光・確定の点の大きな表示・転んだ時の失った点を持つ。
# 判定はしない。時間は画面の時計(ms)。揺れ 0 ならずれは常に (0, 0)、光を切ったら光の強さは常に 0。
# 写し元: knock-chain の ui/fx.gd(コミット 39fae28)の揺れの形。出来事はこのゲームの物。
extends RefCounted

const B := preload("res://core/balance.gd")

var shake_scale := 1.0  # 0・0.5・1(B.SHAKE_LEVELS)
var flash_on := true
var popup := {}  # {text の種類 "bank"|"bail", points, count, at}。確定の時だけ大きく出す(FR-9)
var _flash_at := -100000
var _shake_at := -100000
var _shake_amp := 0.0


func on_event(e: Dictionary, now: int) -> void:
	match e["type"]:
		"combo_bank":
			popup = {"kind": "bank", "points": int(e["points"]), "count": int(e["count"]), "at": now}
			if flash_on:
				_flash_at = now
			if int(e["count"]) >= B.BIG_BANK_COUNT:
				_shake(B.SHAKE_BIG_BANK, now)
		"bail":
			if int(e["lost"]) > 0:
				popup = {"kind": "bail", "points": int(e["lost"]), "count": 0, "at": now}
			_shake(B.SHAKE_BAIL, now)


func _shake(amp: float, now: int) -> void:
	if amp >= _remaining(now):
		_shake_amp = amp
		_shake_at = now


func _remaining(now: int) -> float:
	var t := float(now - _shake_at) / B.SHAKE_MS
	return 0.0 if t >= 1.0 or t < 0.0 else _shake_amp * (1.0 - t)


## カメラのずれ(px)。揺れ 0 なら必ず (0, 0)。
func offset(now: int) -> Vector2:
	if shake_scale <= 0.0:
		return Vector2.ZERO
	var a := _remaining(now) * shake_scale
	if a <= 0.0:
		return Vector2.ZERO
	return Vector2(sin(now * 0.091) * a, cos(now * 0.127) * a).round()


## 滑る人を白く塗る強さ(0〜1)。光を切っていれば必ず 0。
func flash(now: int) -> float:
	if not flash_on:
		return 0.0
	var t := float(now - _flash_at) / B.FLASH_MS
	return 0.0 if t < 0.0 or t >= 1.0 else 1.0


## 大きな表示の進み(0〜1)。出していなければ -1。
func popup_t(now: int) -> float:
	if popup.is_empty():
		return -1.0
	var t := float(now - int(popup["at"])) / B.POPUP_MS
	return t if t < 1.0 else -1.0
