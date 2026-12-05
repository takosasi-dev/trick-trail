"""仮の効果音 6 つを合成して assets/sfx/<名前>.wav に書く。標準ライブラリだけ・乱数は種を固定(何度回しても同じバイト列)。
16bit PCM・モノラル・44100 Hz。Phase 5 で作り込む(仕様書 §12)。
写し元: knock-chain の tools/gen_sfx.py(コミット 39fae28。その元は parry-duel の df8197f)。合成の部品を写し、音はこのゲームの物にした。
    python tools/gen_sfx.py
"""

import math
import random
import struct
import wave
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / "assets" / "sfx"
RATE = 44100
TAU = 2 * math.pi
RELEASE = int(0.003 * RATE)
HEAD_FADE = int(0.0005 * RATE)
TAIL_FADE = int(0.006 * RATE)


def silence(dur):
    return [0.0] * int(dur * RATE)


def tone(buf, at, dur, f0, f1=None, gain=1.0, decay=0.0, attack=0.0, bend=1.0):
    """正弦波 1 本を buf に足す。f0→f1 へ指数で滑り、exp(-decay*t) で消える。"""
    f1 = f1 or f0
    start = int(at * RATE)
    n = min(int(dur * RATE), len(buf) - start)
    phase = 0.0
    for i in range(n):
        t = i / RATE
        e = gain * math.exp(-decay * t) * min(1.0, (n - i) / RELEASE)
        if t < attack:
            e *= t / attack
        buf[start + i] += e * math.sin(phase)
        phase += TAU * f0 * (f1 / f0) ** ((i / n) ** bend) / RATE


def hiss(rng, buf, at, dur, f0, f1, q, gain=1.0, decay=0.0, mode=1):
    """帯域を f0→f1 へ動かしたノイズを buf に足す(状態変数フィルター)。mode: 0 低域・1 帯域・2 高域。"""
    start = int(at * RATE)
    n = min(int(dur * RATE), len(buf) - start)
    low = band = 0.0
    for i in range(n):
        x = i / n
        t = i / RATE
        f = 2 * math.sin(math.pi * min(f0 * (f1 / f0) ** x, 7000.0) / RATE)
        damp = min(1.0 / q, 2.0 / f - 0.5 * f - 0.05)
        high = rng.random() * 2 - 1 - low - damp * band
        band += f * high
        low += f * band
        e = math.exp(-decay * t) * min(1.0, (n - i) / RELEASE)
        buf[start + i] += gain * e * (low, band, high)[mode]


def norm(buf):
    peak = max(abs(s) for s in buf) or 1.0
    for i in range(len(buf)):
        buf[i] /= peak
    return buf


def drive(buf, amount):
    for i in range(len(buf)):
        buf[i] = math.tanh(buf[i] * amount)
    return buf


def mix(dst, src, at=0.0, gain=1.0):
    start = int(at * RATE)
    for i in range(min(len(src), len(dst) - start)):
        dst[start + i] += src[i] * gain


def burst(seed, dur, f0, f1, q, decay, mode=1):
    buf = silence(dur)
    hiss(random.Random(seed), buf, 0, dur, f0, f1, q, decay=decay, mode=mode)
    return norm(buf)


def lowpass(buf, fc, passes=2):
    a = 1 - math.exp(-TAU * fc / RATE)
    for _ in range(passes):
        y = 0.0
        for i in range(len(buf)):
            y += a * (buf[i] - y)
            buf[i] = y
    return buf


def reverb(buf, tail, size=0.7, damp=0.4, wet=0.2):
    """小さな部屋の響き(櫛形 4 本 + 全域通過 2 本)。尻に tail 秒を足し、そこで静かに消す。"""
    n = len(buf) + int(tail * RATE)
    dry = buf + [0.0] * (n - len(buf))
    out = [0.0] * n
    for d in (1116, 1188, 1277, 1356):
        line = [0.0] * d
        idx = 0
        store = 0.0
        for i in range(n):
            y = line[idx]
            store = y * (1 - damp) + store * damp
            line[idx] = dry[i] + store * size
            idx = (idx + 1) % d
            out[i] += y
    for d in (556, 441):
        line = [0.0] * d
        idx = 0
        for i in range(n):
            b = line[idx]
            x = out[i]
            line[idx] = x + b * 0.5
            out[i] = b - x
            idx = (idx + 1) % d
    k = wet * max(abs(s) for s in dry) / max(abs(s) for s in out)
    m = len(buf)
    for i in range(n):
        fade = 1.0 if i < m else 0.5 + 0.5 * math.cos(math.pi * (i - m) / (n - m))
        out[i] = (dry[i] + out[i] * k) * fade
    return out


def thump(dur, f0, f1, decay, amount=2.2):
    """低い胴(f0→f1 へ落ちる正弦 + 2 倍音)をつぶして倍音を足す。"""
    body = silence(dur)
    tone(body, 0, dur, f0, f1, decay=decay, bend=0.45)
    tone(body, 0, dur * 0.6, f0 * 2, f1 * 2, gain=0.5, decay=decay * 1.5, bend=0.45)
    return drive(norm(body), amount)


def kick():
    # 地面を蹴る「ザッ」: 低めのこすれ
    out = silence(0.14)
    mix(out, burst(11, 0.12, 900, 400, 0.8, 30, mode=0), gain=0.8)
    mix(out, thump(0.06, 120, 80, 50, 1.4), gain=0.4)
    return lowpass(out, 3000)


def pop():
    # 板の後ろを弾いて跳ぶ「パコッ」: 木の短い打音
    out = silence(0.12)
    mix(out, thump(0.08, 420, 260, 45, 2.4), gain=0.8)
    mix(out, burst(21, 0.02, 3200, 2200, 1.2, 240), gain=0.6)
    return lowpass(out, 7000)


def flick():
    # 板を払って回す「シュッ」: 上がる風切り
    out = silence(0.16)
    mix(out, burst(31, 0.15, 1200, 4200, 1.4, 14), gain=0.9)
    return lowpass(out, 8000)


def land():
    # 着地の「ガタン」: 車輪とトラックの重い打音
    out = silence(0.2)
    mix(out, thump(0.16, 150, 70, 18, 2.6), gain=0.9)
    mix(out, burst(41, 0.03, 2400, 1200, 0.9, 120), gain=0.5)
    return lowpass(out, 5000)


def bank():
    # 連鎖の確定の「キラン」: 5 度の和音 + きらめき。技の数ごとに音程を上げて鳴らす
    out = silence(0.5)
    for f, gain in [(659.25, 1.0), (987.77, 0.7), (1318.5, 0.35)]:
        tone(out, 0, 0.5, f, gain=gain, decay=7, attack=0.003)
    glint = silence(0.3)
    tone(glint, 0, 0.3, 2637.0, gain=0.5, decay=12, attack=0.01)
    mix(out, norm(glint), at=0.04, gain=0.15)
    lowpass(out, 7500)
    return reverb(out, 0.25, size=0.7, damp=0.4, wet=0.2)


def bail():
    # 転ぶ「ズザザッ」: 長いこすれ + 板が転がる打音
    out = silence(0.4)
    mix(out, burst(51, 0.35, 1800, 500, 0.7, 7, mode=1), gain=0.8)
    mix(out, thump(0.12, 110, 60, 20, 2.2), gain=0.7)
    mix(out, thump(0.08, 300, 200, 40, 1.8), at=0.16, gain=0.4)
    return lowpass(out, 4500)


# (名前, 作り方, 最大振幅 dBFS)
SOUNDS = [
    ("kick", kick, -14), ("pop", pop, -6), ("flick", flick, -10), ("land", land, -5), ("bank", bank, -4), ("bail", bail, -4),
]


def finish(buf, peak_db):
    """頭と尻を短くフェードしてから、最大振幅を peak_db に合わせて 16bit にする。"""
    n = len(buf)
    faded = [s * min(1.0, i / HEAD_FADE, (n - 1 - i) / TAIL_FADE) for i, s in enumerate(buf)]
    scale = 10 ** (peak_db / 20) * 32767 / max(abs(s) for s in faded)
    return struct.pack("<%dh" % n, *(round(s * scale) for s in faded))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, make, peak_db in SOUNDS:
        data = finish(make(), peak_db)
        with wave.open(str(OUT / (name + ".wav")), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(data)
        print("%-10s %4d ms  %5.1f dBFS" % (name, len(data) * 500 // RATE, peak_db))


if __name__ == "__main__":
    main()
