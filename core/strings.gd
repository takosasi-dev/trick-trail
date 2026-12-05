# 文言。画面に出す文字はここだけに置く(INV-5)。技の名前(label)は data/tricks.json に置く(§9.7)。
# 写し元: knock-chain の core/strings.gd(コミット 242bcba)。
extends RefCounted

const TITLE := "TrickTrail"
const SUBTITLE := "スケボートリックアクション(仮称)"
const SHEET_MISSING := "assets/sprites/skater.json を読めない"
const COURSE_ERROR := "コースを読めない"
const HUD_COURSE := "練習の公園 %s"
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
