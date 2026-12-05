# bot の予定(コースごと)。x に来たら charge tick しゃがんで跳び、空中で do をする(tests/bot.gd)。
# 1-1: 区間 1(平らで回し技・段差を下りる・低い台につかみ技で跳び乗る)→ 区間 2(わざと転ぶ・高い段差から前回り)→ 区間 3(坂の上で跳び、下りの坂に角度を合わせて着く・回し技とつかみ技の連鎖)
# → 区間 4(低く長い手すり r1 を端から端まで → マニュアルで着く → マニュアルから跳んで手すり r2 → 着いて確定)。
extends RefCounted

const TAIL_TICKS := 240  # 予定を終えて着いた後、記録を続ける tick

const PLANS := {
	"1-1": [
		{"x": 800, "charge": 40, "do": "kickflip"},
		{"x": 1440, "charge": 12, "do": "tailgrab", "hold": 20},
		{"x": 1950, "charge": 40, "do": "bail", "hold": 60},
		{"x": 3150, "charge": 40, "do": "front_spin"},
		{"x": 4330, "charge": 20, "do": "pop_shove_it"},
		{"x": 5250, "charge": 40, "do": "heelflip+melon", "hold": 20},
		{"x": 6770, "charge": 8, "do": "grind", "then": "manual"},
		{"x": 8420, "charge": 10, "do": "grind", "then": "manual"},
		{"x": 9100, "charge": 30, "do": "kickflip"},
	],
	# 1-2: 平らで回し技 → 登り坂でつかみ技 → 丘の上の手すり r1 を端から端まで → マニュアル → 丘の縁から回し技で下り坂へ(3 つの連鎖)→
	# くぼみへ跳び込む → 跳ね台で前回り → 回し技とつかみ技 → 手すり r2 → マニュアル → 回し技で右の端の坂へ。この後は往復
	"1-2": [
		{"x": 800, "charge": 30, "do": "kickflip"},
		{"x": 1400, "charge": 30, "do": "tailgrab", "hold": 30},
		{"x": 2045, "charge": 8, "do": "grind", "then": "manual"},
		{"x": 3150, "charge": 20, "do": "kickflip"},
		{"x": 4150, "charge": 8, "do": "heelflip+indy", "hold": 20},
		{"x": 6480, "charge": 40, "do": "front_spin"},
		{"x": 7480, "charge": 30, "do": "kickflip+tailgrab", "hold": 20},
		{"x": 8505, "charge": 8, "do": "grind", "then": "manual"},
		{"x": 9520, "charge": 20, "do": "heelflip"},
	],
	# 1-3: 回し技で段を下り、段に跳び乗る → 階段 A の手すり r1 → マニュアル → 平らな手すり r2(ノーズグラインド)→ ノーズマニュアル →
	# 階段 B の長い手すり r3(ファイブオー)で 5 つの連鎖 → 大きな段差で前回り → 折れた手すり r4 → マニュアル → 回し技で右の端の坂へ。この後は往復
	"1-3": [
		{"x": 800, "charge": 30, "do": "kickflip"},
		{"x": 1450, "charge": 30, "do": "pop_shove_it"},
		{"x": 2060, "charge": 20, "do": "grind", "then": "manual"},
		{"x": 2440, "charge": 8, "do": "grind", "y": -1, "then": "nose_manual"},
		{"x": 3650, "charge": 10, "do": "grind", "y": 1},
		{"x": 4600, "charge": 40, "do": "front_spin"},
		{"x": 6000, "charge": 8, "do": "grind", "then": "manual"},
		{"x": 7100, "charge": 20, "do": "kickflip"},
	],
	# 1-4: 回し技で慣らす → 1 本の線: 手すり r1 → マニュアル → 台 P1 に跳び乗ってノーズマニュアル → 回し技で跳び降りてマニュアル →
	# 下り坂の手すり r2(ノーズグラインド)→ ノーズマニュアル → 長い手すり r3(ファイブオー)→ マニュアル → 台 P2 → 回し技とつかみ技で段差を降りて 12 の連鎖。この後は往復
	"1-4": [
		{"x": 800, "charge": 30, "do": "kickflip"},
		{"x": 1656, "charge": 8, "do": "grind", "then": "manual"},
		{"x": 2650, "charge": 8, "do": "none", "then": "nose_manual"},
		{"x": 3300, "charge": 4, "do": "heelflip", "then": "manual"},
		{"x": 3685, "charge": 8, "do": "grind", "y": -1, "then": "nose_manual"},
		{"x": 4660, "charge": 8, "do": "grind", "y": 1, "then": "manual"},
		{"x": 6160, "charge": 8, "do": "none", "then": "nose_manual"},
		{"x": 6750, "charge": 20, "do": "kickflip+melon", "hold": 20},
	],
}
