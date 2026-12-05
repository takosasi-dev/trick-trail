# 文言。画面に出す文字はここだけに置く(INV-5)。技の名前(label)は data/tricks.json に置く(§9.7)。
# 文字を足したら python tools/subset_font.py で同梱の字体を作り直す(tests/test_font.gd が見る)。
# 写し元: knock-chain の core/strings.gd(コミット 242bcba)。画面一式(Phase 3)の文言は parry-storm の core/strings.gd(コミット 1c0a1b5)の形。
extends RefCounted

const TITLE := "TrickTrail"
const SUBTITLE := "スケボートリックアクション(仮称)"
const SHEET_MISSING := "assets/sprites/skater.json を読めない"
const COURSE_ERROR := "コースを読めない: "
const HUD_SCORE := "%d 点"
const COMBO_JOIN := " + "
const COMBO_SUM := "%d × %d"  # 合計 × 技の数(D-6)
const BANK_POPUP := "+%d"
const BAIL_POPUP := "転んだ  -%d"
const REPEAT_MARK := "(×%s)"  # くり返しで減った技の後ろに付ける(FR-10)
const GOAL_RANK := "評価 %s"
const GOAL_SCORES := "点の目標  %s"
const GOAL_STICKERS := "ステッカー %d / %d"
const GOAL_DONE := "済"
const GOAL_TODO := "未"
const TASK_LABELS := {"grind_full": "手すり %s を端から端まで", "combo_count": "技 %d つの連鎖を確定"}
const GOAL_POPUP := "目標  %s"
const GOAL_NAMES := {"score1": "点の 1 段目", "score2": "点の 2 段目", "score3": "点の 3 段目", "stickers": "ステッカー全部"}
const BALANCE_LABEL := "釣り合い(上下)"

# --- コース(区域 1)。実在の地名・ブランドは使わない
const COURSE_NAMES := {"1-1": "練習の公園", "1-2": "うねり坂", "1-3": "階段と手すりの広場", "1-4": "ひとすじの手すり道"}
const HUD_NO_TIME := "制限時間なし"
const HUD_TIME_UP := "時間切れ  着くまで待つ"
const PRACTICE_HINT := "Esc・Start で一時停止 →「走りを終える」で結果へ。評価 B 以上で次のコースが開く。R・Back で区間のやり直し"

# --- タイトル・区域選択
const START := "はじめる"
const SETTINGS := "設定"
const QUIT := "終わる"
const BACK_BUTTON := "もどる"
const SAVE_BROKEN := "保存を読めなかったので、新しく始めた(読めなかった物は save.broken.json に残した)"
const AREA_TITLE := "コースを選ぶ"
const NOT_PLAYED := "まだ遊んでいない"
const LOCKED := "閉じている(前のコースで評価 B 以上を取ると開く)"

# --- 結果
const NEW_BEST := "最高点を更新"
const NO_CHAIN := "確定した連鎖なし"
const NEXT := "次のコースへ"
const RETRY := "もう一度"
const TO_AREA := "コース選択へ"
const NOT_OPEN_YET := "評価 B 以上で次のコースが開く"

# --- 一時停止(FR-16)
const PAUSE_TITLE := "一時停止"
const RESUME := "続ける"
const RESTART := "最初からやり直す"
const FINISH := "走りを終える(結果へ)"
const PAUSE_FOCUS := "窓から離れたので止めた"
const PAUSE_PAD := "ゲームパッドが抜けたので止めた"

# --- 設定(FR-17・FR-18)
const SET_SFX := "効果音の音量"
const SET_SHAKE := "画面の揺れ"
const SET_FLASH := "白い光"
const SET_KEYS := "キーの割り当て"
const SHAKE_NAMES := {"full": "普通", "half": "半分", "off": "なし"}
const ON := "入"
const OFF := "切"
const KEYS_TITLE := "キーの割り当て(キーボード)"
const KEYS_GUIDE := "変えたい動作を選んで、新しいキーを押す。Esc・B でやめる。ゲームパッドは変わらない"
const KEYS_WAIT := "キーを押す"
const KEYS_RESET := "初期に戻す"
const ACTION_NAMES := {"dir_left": "左", "dir_right": "右", "dir_up": "上", "dir_down": "下", "ollie": "跳ぶ(押してしゃがむ)",
	"flip": "回し技", "grab": "つかみ技", "grind": "手すり", "push": "押す", "restart": "区間のやり直し", "pause": "一時停止"}


static func version(v: String) -> String:
	return "版 %s" % v


static func course_name(id: String) -> String:
	return COURSE_NAMES.get(id, "")


static func hud_course(id: String) -> String:
	return "%s  %s" % [id, course_name(id)]


static func time_text(ticks: int, hz: int) -> String:
	var secs := ceili(float(ticks) / hz)
	return "残り %d:%02d" % [secs / 60, secs % 60]


static func area_tab(area: int, open: bool, has_courses: bool) -> String:
	if not has_courses:
		return "区域 %d(準備中)" % area
	return "区域 %d" % area if open else "区域 %d(閉じている)" % area


static func course_row(id: String, info: String) -> String:
	return "%s  %s    %s" % [id, course_name(id), info]


static func best_text(best: int, rank: String, stickers: int, tasks: int) -> String:
	return "最高 %d 点  評価 %s  ステッカー %d/5  お題 %d/2" % [best, rank, stickers, tasks]


static func result_title(id: String) -> String:
	return "%s  %s の結果" % [id, course_name(id)]


static func result_score(score: int) -> String:
	return "%d 点" % score


static func result_chain(count: int, points: int) -> String:
	return "一番長い連鎖  技 %d つ・%d 点" % [count, points]


static func result_goals(tiers: int, stickers: int, tasks: int) -> String:
	return "点の目標 %d / 3    ステッカー %d / 5    お題 %d / 2" % [tiers, stickers, tasks]


static func result_prev(best: int, rank: String) -> String:
	return "これまでの最高 %d 点(評価 %s)" % [best, rank]


static func course_opened(id: String) -> String:
	return "次のコースが開いた: %s  %s" % [id, course_name(id)]


static func area_opened(area: int) -> String:
	return "区域 %d が開いた" % area


static func percent(v: float) -> String:
	return "%d %%" % roundi(v * 100.0)


static func key_row(action_name: String, key: String) -> String:
	return "%s    %s" % [action_name, key]
