# bot の予定(コースごと)。x に来たら charge tick しゃがんで跳び、空中で do をする(tests/bot.gd)。
# 1-1: 区間 1(平らで回し技・段差を下りる・低い台に跳び乗る)→ 区間 2(わざと転ぶ・高い段差から前回り)→ 区間 3(坂の上で跳び、下りの坂に角度を合わせて着く・回し技 2 つの連鎖)。
extends RefCounted

const TAIL_TICKS := 240  # 予定を終えて着いた後、記録を続ける tick

const PLANS := {
	"1-1": [
		{"x": 800, "charge": 40, "do": "kickflip"},
		{"x": 1440, "charge": 12, "do": "none"},
		{"x": 1950, "charge": 40, "do": "bail", "hold": 60},
		{"x": 3150, "charge": 40, "do": "front_spin"},
		{"x": 4330, "charge": 20, "do": "kickflip"},
		{"x": 5250, "charge": 40, "do": "heelflip+kickflip"},
	],
}
