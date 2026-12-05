# 調整値。数値はここだけに置く(INV-5)。§9.10 の初期値は作成者の目安で根拠は無い。Phase 1 で測って決め、§8.2 に書く。
# 「§9.10 に無い」と書いた値は Phase 1 の担当が足した物。長さは px(画面で 1 m = 60 px)、速さは px/秒、角度は度、時間は tick(1/120 秒)。ui の演出は ms。
# 写し元: knock-chain の core/balance.gd(コミット 242bcba)の形。値はこのゲームの物。
extends RefCounted

# --- 刻み(共通 §3)
const TICK_HZ := 120
const DT := 1.0 / TICK_HZ
const MAX_STEPS_PER_FRAME := 8

# --- 滑る・跳ぶ(§9.10)
const G := 1800.0
const PUSH_ACCEL := 600.0
const MAX_PUSH_SPEED := 520.0
const OLLIE_MIN_V := 520.0
const OLLIE_MAX_V := 860.0
const OLLIE_CHARGE_TICKS := 40
const SPIN_RATE := 6.0  # rad/秒
const LAND_TOL := 25.0
const LAUNCH_ANGLE := 35.0
const BAIL_TICKS := 60
const SUBSTEP_PX := 12.0
const END_WAIT_TICKS := 600  # 時間切れの後、連鎖の終わりを待つ上限(FR-11・§10)

# --- 段差の面・コースの両端(§9.10 に無い)。地面で当たっても空中で当たっても、線に沿った速さ(空中は横の速さ)を逆にしてこの割合にする
const WALL_BOUNCE := 0.3
const JOIN_TOL := 0.5  # 線の終わりと次の線の始まりの高さの差がこれ以下なら、つながった地面として滑り続ける

# --- 空中で回る中心(§9.10 に無い)。足元(板の下)から板の上の向きへこの距離の点が放物線を飛び、そこを中心に回る。0 なら足元で回る
const SPIN_CENTER_H := 30.0  # 0.5 m = 空中の縮めた姿勢のおなか(docs/phase1-spin-center.png で 0・30・50 を見比べて決めた)
const HEAD_H := 80.0  # 足元から頭のてっぺんまで(空中の縮めた姿勢)。逆さで頭が地面に入ったら転ぶ

# --- 手すり・マニュアル(§9.10 の釣り合い。RAIL_CATCH・GRIND_FULL_TOL は §9.10 に無い)
const BALANCE_DRIFT_BASE := 0.4  # 針が倒れる速さ(1 秒あたり)
const BALANCE_DRIFT_GROW := 0.15  # 乗っている 1 秒ごとに足す速さ(FR-8)
const BALANCE_CORRECT := 2.0  # 上下を押している間に針を戻す速さ
const RAIL_CATCH := 20.0  # 空中で足元が手すりの上下この距離にいれば、手すりのボタンで乗る
const GRIND_FULL_TOL := 40.0  # お題「端から端まで」: 手すりの長さからこれだけ短くても端から端と数える

# --- 区域とコース(§3)
const AREAS := 4
const COURSES_PER_AREA := 4

# --- 目標(§9.10 に無い)
const STICKER_R := 45.0  # 体の中心(足元から SPIN_CENTER_H 上)とステッカーの距離がこれ以下なら拾う

# --- 連鎖とヒットストップ(§9.10)
const HITSTOP_BANK := 4  # 着地の確定
const HITSTOP_BIG_BANK := 8  # 大きい確定
const BIG_BANK_COUNT := 3  # 技の数がこれ以上なら「大きい確定」(§9.10 に無い)
const REPEAT_DECAY := 0.5  # 同じ技を連鎖の中でくり返すと、その技の点がこの倍ずつになる(D-5)

# --- 画面(§9.10 に無い。ui だけが使う。時間は ms)
const SCREEN_W := 1280.0
const SCREEN_H := 720.0
const CAM_LOOK_AHEAD := 0.35  # 速さ(px/秒)× これ秒 だけ先を見せる(D-9)
const CAM_LOOK_MAX := 320.0
const CAM_FOLLOW := 5.0  # 1 秒あたりの寄り方
const CAM_ABOVE := 90.0  # 足元より上を画面の中心にする
const OLLIE_POP_FRAME := 3  # 跳ぶの絵の、板を弾くコマ(印 pop)。踏み切りの時はここから流す
const OLLIE_TUCK_FRAME := 5  # 跳ぶの絵の、膝を抱えたコマ。ここまで流したら空中の絵へ
const GROUND_MARK_STEP := 160.0  # 地面の印の間(速さを見せる)
# 設定(FR-17・共通 §4)。揺れは 普通・半分・なし、白い光は入り切り。音量は 0〜1 を SFX_STEP ずつ
const SHAKE_LEVELS := {"full": 1.0, "half": 0.5, "off": 0.0}
const SHAKE_ORDER := ["full", "half", "off"]  # 設定の画面で押すたびにこの順に替わる
const DEFAULT_SFX := 0.8
const SFX_STEP := 0.1
const SHAKE_BAIL := 10.0  # 転んだ時の揺れ(px)
const SHAKE_BIG_BANK := 8.0  # 大きい確定の揺れ
const SHAKE_MS := 240
const FLASH_MS := 70  # 白く光る長さ(1 コマ強)
const POPUP_MS := 1300  # 確定の点の大きな表示(FR-9: 確定の時だけ大きく出す)
const SFX_VOLUME_DB := -6.0
const SFX_VOICES := 8
const BANK_PITCH_MAX := 7  # 確定の音は技の数ごとに半音上げる。その上限

const BALANCE_BAR := Vector2(18.0, 150.0)  # 釣り合いの針の目盛り(滑る人の右に縦に出す)
const BALANCE_BAR_GAP := 70.0  # 足元から目盛りまでの横の距離
const STICKER_DRAW_R := 16.0  # ステッカーの絵(形だけ)
const RAIL_POST_STEP := 120.0  # 手すりの支柱の間
const SMOKE_TIMEOUT_SECONDS := 90.0  # --smoke の打ち切り
const SMOKE_STEPS_PER_FRAME := 400  # --smoke でコースを流す時、1 フレームに回す step の数
const RESULT_DELAY_SECONDS := 1.5  # 走りが終わってから結果の画面へ移るまで(run_end の後の大きな表示を見せる)
const RESULT_INPUT_DELAY_MS := 700  # 結果の画面が出てからこの間は決定・戻るを受けない(走りの終わりの連打で進まない)
const TIME_WARN_TICKS := 1200  # 残りがこれ以下なら残り時間の字を黄色に(10 秒)
