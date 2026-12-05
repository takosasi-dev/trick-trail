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
