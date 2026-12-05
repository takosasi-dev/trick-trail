# TrickTrail(仮称)

> **開発の状況: Phase 1(遊びの芯)。名前は仮称です。**
> 練習の公園(1 コース、区間 1〜3)で、押す・しゃがんで跳ぶ・空中で回る・回し技 2 つ(キックフリップ・ヒールフリップ)・着地・転ぶ・連鎖の点が遊べます。
> 手すり・マニュアル・つかみ技・目標・画面一式・保存はまだありません。

坂・手すり・段差のある横から見たコースをスケボーで滑り、トリックを途切れずにつないで点を伸ばすアクションゲーム。Windows 用。絵は Blender の台本で作る。

![Blender の台本で描いた滑る人と板の動き(上から 空中・転ぶ・しゃがむ・ヒールフリップ・キックフリップ・跳ぶ・押す・普段)](docs/phase1-skater.png)

## 操作

| 動作 | キーボード | ゲームパッド |
|---|---|---|
| 押して進む(地面) | Shift | RB |
| しゃがむ → 離して跳ぶ(長くしゃがむほど高い) | Space | A |
| 空中で回る(右で時計回り・左で反時計回り) | D・A | 左スティック・十字キー |
| 回し技(空中で 方向 + 回す)。左でキックフリップ、右でヒールフリップ | J | X |
| 押す向きを変える(地面で 左右 + 押す。その向きを向く) | A・D + Shift | 左右 + RB |
| 今いる区間の始まりからやり直す(Phase 1 の練習用) | R | Back |

- 着地の時、板の角度と地面の傾きの差が 25 度以内なら成功。技の動きの途中で着いても転びます。
- 着地が成功すると、その連鎖の点(技の点の合計 × 技の数)が確定します。転ぶと連鎖の点は全部なくなり、少しして立ちます。
- 空中で 1 回転するごとに 前回り・後ろ回り の技になります。
- 段差の面に当たると跳ね返ります。向きは変わらないので、そのまま押せば前へ戻ります。コースの両端は坂で、上ると戻ってきます。

起動引数: `--shake=0|half|full`(画面の揺れ)、`--no-flash`(白く光らせない)。設定の画面は Phase 3 で作ります。

## 動かすのに要る物

| 物 | 版 |
|---|---|
| Godot | 4.7.2(Windows の書き出しテンプレートも) |
| Blender | 4.2 LTS(絵を作り直す時だけ) |
| Python | 3.11 以上と Pillow(絵をシートにまとめる時だけ) |

Godot と Blender の場所は環境変数 `GODOT`・`BLENDER` で渡します(無ければ PATH の `godot`・`blender`)。どのコマンドも窓を出しません。

```
python tools/gd.py import     # 最初に 1 回(取り込み)
python tools/gd.py test       # テスト
python tools/gd.py export     # build/TrickTrail.exe を作る
python tools/gd.py smoke      # 書き出した exe を窓なしで起動し、1-1 を記録のとおり自動で遊んで SMOKE_OK を確かめる
python tools/gd.py devsmoke   # 書き出さずに同じことを開発版の Godot で
python tools/gd.py run res://tools/record_replay.gd 1-1 --write   # bot に遊ばせて記録(data/replays)を作り直す
python tools/gd.py run res://tools/measure_land.gd                # 跳ぶ高さ・着地できる幅を測る
python tools/gd.py art        # Blender で描き出し(art_out/)、シートにまとめる(assets/sprites/)
```

## 作り

```
core/        画面に依存しないロジック。滑る・跳ぶ・着地(skater.gd)・地面(ground.gd)・技(tricks.gd)・連鎖と点(combo.gd)・1 走り(world.gd)
data/        技の一覧(tricks.json)・コース(courses/)・入力の記録(replays/)
ui/          画面(main.gd)・演出(fx.gd)・シートの読み込み(sprites.gd)・足元で立たせる絵(actor.gd)
audio/       効果音の再生(音は tools/gen_sfx.py で作る仮の物)
art_src/     Blender の台本(物ごと)と色の表(palette.py)
tools/art/   render.py(Blender で描き出す)・pack.py(シートと表にまとめる)
assets/sprites/  シートの PNG とコマの表の JSON
tests/       自前のテストランナー(python tools/gd.py test)と、自動で遊ぶ bot(bot.gd・plans.gd)
```

絵は「台本で形と骨と動きを組む → 背景透過の連番を描き出す → 1 枚のシートとコマの表(足元の点・印)にまとめる → Godot が起動時に読む」の流れです。2 倍の大きさで描き、画面では半分に縮めて出します(画面で 1 m = 60 px)。

滑る人と板は 1 枚のシートに描きます。キックフリップで板が長い軸で回る間も、足と板の前後の重なりと受ける瞬間が 1 コマの中でそろうからです。跳ぶ高さと空中の角度はゲームの側が決め、絵は板から見た姿勢だけを持ちます(足元の点 = 板の真下の地面)。空中では、足元から 0.5 m 上(縮めた姿勢のおなか)の点が放物線を飛び、そこを中心に回ります。

## ライセンス

MIT(LICENSE)。
