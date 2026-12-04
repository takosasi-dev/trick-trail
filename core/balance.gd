# 調整値。数値はここだけに置く(INV-5)。初期値は仕様書 §9.10 の目安で根拠は無い。Phase 1 で測って決め、§8.2 に書く。
# Phase 0 では刻みと 1 フレームの上限と smoke の長さだけを使う(§9.10 の値は Phase 1 で足す)。
# 写し元: knock-chain の core/balance.gd(コミット 242bcba)。
extends RefCounted

const TICK_HZ := 120
const MAX_STEPS_PER_FRAME := 8
const SMOKE_SECONDS := 1.0  # --smoke で画面を出してから終わるまで(§9.11)
