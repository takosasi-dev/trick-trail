# 滑る人と板の形・骨・動き(乗る・押す・しゃがむ・跳ぶ・空中・回し技 4・つかみ技 4・手すり 3・マニュアル 2・転ぶ)。render.py が build(kit) を呼ぶ。
# 右(+X)へ滑る。左向きは Godot の flip_h。Phase 2 で足した技の動きは形だけ(作り込みは Phase 4)。
# 人と板は 1 枚のシートに描く(板は骨でなく空の物の子。長い軸で回す)。人は体をカメラへ向け、足は板の上で前後に開く。
# 跳ぶ高さと空中の角度は core が決めるので、絵は板からの相対の姿勢だけ(転ぶ・回し技の時は板が人から離れる)。
import math

import bpy
from palette import PALETTE as P

HIP_Z = 0.99  # 休みの姿勢の腰の高さ(足首が板の上 0.17 m)
HIP_X = 0.1  # 腰の左右(前の脚は +X、後ろの脚は -X)
L1, L2 = 0.42, 0.40  # 太もも・すね
BOARD_Z = 0.09  # 板の中心の高さ(車輪の下が地面 z = 0)
DECK_TOP = 0.021  # 板の中心から表の面まで
ANKLE_UP = 0.06  # 靴の底から足首まで

BONES = [
    ("hips", None, (0, HIP_Z), (0, HIP_Z + 0.1), 0),
    ("spine", "hips", (0, HIP_Z + 0.1), (0, HIP_Z + 0.5), 0),
    ("head", "spine", (0, HIP_Z + 0.54), (0, HIP_Z + 0.78), 0),
    ("arm_f", "spine", (0.24, HIP_Z + 0.45), (0.24, HIP_Z + 0.18), 0),
    ("fore_f", "arm_f", (0.24, HIP_Z + 0.18), (0.24, HIP_Z - 0.06), 0),
    ("arm_b", "spine", (-0.24, HIP_Z + 0.45), (-0.24, HIP_Z + 0.18), 0),
    ("fore_b", "arm_b", (-0.24, HIP_Z + 0.18), (-0.24, HIP_Z - 0.06), 0),
    ("thigh_f", "hips", (HIP_X, HIP_Z), (HIP_X, HIP_Z - L1), 0),
    ("shin_f", "thigh_f", (HIP_X, HIP_Z - L1), (HIP_X, HIP_Z - L1 - L2), 0),
    ("foot_f", "shin_f", (HIP_X, HIP_Z - L1 - L2), (HIP_X, HIP_Z - L1 - L2 - 0.02), 0),
    ("thigh_b", "hips", (-HIP_X, HIP_Z), (-HIP_X, HIP_Z - L1), 0),
    ("shin_b", "thigh_b", (-HIP_X, HIP_Z - L1), (-HIP_X, HIP_Z - L1 - L2), 0),
    ("foot_b", "shin_b", (-HIP_X, HIP_Z - L1 - L2), (-HIP_X, HIP_Z - L1 - L2 - 0.02), 0),
]


def _dark(hexcol, k=0.8):
    h = hexcol.lstrip("#")
    return "#" + "".join(f"{round(int(h[i:i + 2], 16) * k):02X}" for i in (0, 2, 4))


def ik(hip, ankle, knee_dir):
    """2 本の骨で腰から足首へ届く角度(度。+ は先が前 = +X)。knee_dir: +1 で膝が前、-1 で後ろ。→ (太もも, すね(太ももから), すねの向き)"""
    dx, dz = ankle[0] - hip[0], ankle[1] - hip[1]
    dist = min(math.hypot(dx, dz), L1 + L2 - 1e-4)
    phi = math.atan2(dx, -dz)
    alpha = math.acos(max(-1.0, min(1.0, (L1 * L1 + dist * dist - L2 * L2) / (2 * L1 * dist))))
    thigh = phi + knee_dir * alpha
    kx, kz = hip[0] + L1 * math.sin(thigh), hip[1] - L1 * math.cos(thigh)
    shin = math.atan2(ankle[0] - kx, -(ankle[1] - kz))
    return math.degrees(thigh), math.degrees(shin - thigh), math.degrees(shin)


ARM_UP, ARM_LO = 0.27, 0.27  # 肩から肘・肘から手の中心
SHOULDER = (0.24, HIP_Z + 0.45)  # 前の肩(後ろは x が逆)
SPINE_HEAD = (0.0, HIP_Z + 0.1)


def reach(side, hand, hips, spine):
    """手の中心を hand (x, z) に置く腕の角度 (腕, 肘)。side: "f" か "b"。腕は背中の子なので、背中の傾き spine を引いて返す。"""
    sx = 1 if side == "f" else -1
    s = math.radians(spine)
    vx, vz = SHOULDER[0] * sx - SPINE_HEAD[0], SHOULDER[1] - SPINE_HEAD[1]
    shx = SPINE_HEAD[0] + hips[0] + vx * math.cos(s) + vz * math.sin(s)
    shz = SPINE_HEAD[1] + hips[1] - vx * math.sin(s) + vz * math.cos(s)
    dx, dz = hand[0] - shx, hand[1] - shz
    dist = min(math.hypot(dx, dz), ARM_UP + ARM_LO - 1e-4)
    phi = math.atan2(dx, -dz)
    alpha = math.acos(max(-1.0, min(1.0, (ARM_UP * ARM_UP + dist * dist - ARM_LO * ARM_LO) / (2 * ARM_UP * dist))))
    upper = phi - alpha  # 肘は後ろへ曲げる(前腕が前へ振れる)
    ex, ez = shx + ARM_UP * math.sin(upper), shz - ARM_UP * math.cos(upper)
    lower = math.atan2(hand[0] - ex, -(hand[1] - ez))
    # 下向きの骨は、親(背中)が前へ傾くと後ろへ振れる → 背中の分を足し戻す
    return math.degrees(upper) + spine, math.degrees(lower - upper)


def deck_point(lx, board, depth=0.0):
    """板の表の上、長さ方向 lx の点 (x, z)。depth は表から上へのずれ。"""
    up, pitch = board[0], board[1]
    p = math.radians(pitch)
    cz = BOARD_Z + up
    return (lx * math.cos(p) - (DECK_TOP + depth) * math.sin(p), cz + lx * math.sin(p) + (DECK_TOP + depth) * math.cos(p))


def on_deck(lx, board):
    """板の表の上、板の長さ方向 lx(m)の点に置いた足首の位置。board = (上へのずれ, 前の上がり(度), 長い軸の回り(度))。"""
    up, pitch, _ = board
    p = math.radians(pitch)
    cx, cz = 0.0, BOARD_Z + up
    x = cx + lx * math.cos(p) - DECK_TOP * math.sin(p)
    z = cz + lx * math.sin(p) + DECK_TOP * math.cos(p)
    return (x - ANKLE_UP * math.sin(p), z + ANKLE_UP * math.cos(p))


class Skater:
    def __init__(self, kit):
        self.kit = kit
        self.rig = kit.Rig(BONES)
        self._body()
        self.board = self._board()

    def _body(self):
        s, rig = self.kit.shape, self.rig
        rig.attach(s("box", "pelvis", (0.36, 0.22, 0.2), (0, 0, HIP_Z + 0.02), P["pants"]), "hips")
        rig.attach(s("box", "torso", (0.46, 0.26, 0.5), (0, 0, HIP_Z + 0.3), P["hoodie"]), "spine")
        rig.attach(s("box", "pocket", (0.24, 0.04, 0.1), (0, -0.13, HIP_Z + 0.2), _dark(P["hoodie"], 0.88), line=None), "spine")
        hz = HIP_Z + 0.64
        rig.attach(s("ball", "head", (0.16, 0.16, 0.17), (0.0, 0, hz), P["skin"]), "head")
        rig.attach(s("ball", "hair", (0.17, 0.17, 0.1), (-0.02, 0.01, hz + 0.09), P["hair"]), "head")
        for name, x, y in (("eye_n", 0.05, -0.15), ("eye_f", 0.125, -0.095)):  # 顔は進む向き(+X)へ少し向ける
            rig.attach(s("ball", name, (0.022, 0.02, 0.04), (x, y, hz + 0.01), P["eye"], line=None), "head")
        for side, sx in (("f", 1), ("b", -1)):
            k = 1.0 if side == "f" else 0.9  # 後ろの手足を少しだけ暗く(重なりの見分け)
            hood = P["hoodie"] if k == 1.0 else _dark(P["hoodie"], k)
            pants = P["pants"] if k == 1.0 else _dark(P["pants"], k)
            ax = 0.24 * sx
            rig.attach(s("box", f"uarm_{side}", (0.13, 0.13, 0.3), (ax, 0, HIP_Z + 0.31), hood), f"arm_{side}")
            rig.attach(s("box", f"farm_{side}", (0.11, 0.11, 0.24), (ax, 0, HIP_Z + 0.06), hood), f"fore_{side}")
            rig.attach(s("ball", f"hand_{side}", (0.065, 0.06, 0.07), (ax, 0, HIP_Z - 0.09), P["skin"]), f"fore_{side}")
            lx = HIP_X * sx
            rig.attach(s("box", f"thigh_{side}", (0.17, 0.17, 0.44), (lx, 0, HIP_Z - 0.21), pants), f"thigh_{side}")
            rig.attach(s("box", f"shin_{side}", (0.15, 0.15, 0.4), (lx, 0, HIP_Z - L1 - 0.18), pants), f"shin_{side}")
            # 靴のつま先はカメラ(-Y)を向く(板に対して横向きに立つ)
            rig.attach(s("box", f"shoe_{side}", (0.16, 0.27, 0.1), (lx, -0.07, HIP_Z - L1 - L2 - ANKLE_UP + 0.05), P["shoe"]), f"foot_{side}")

    def _board(self):
        """板。空の物を板の中心に置き、部品をその子にする(位置は空の物から見た位置)。"""
        s, kit = self.kit.shape, self.kit
        root = bpy.data.objects.new("board", None)
        bpy.context.scene.collection.objects.link(root)
        root.location = (0, 0, BOARD_Z)
        root.rotation_mode = "XYZ"
        parts = [
            s("box", "deck", (0.8, 0.24, 0.032), (0, 0, -0.013), P["deck"], line=None),
            s("box", "grip", (0.8, 0.24, 0.018), (0, 0, 0.012), P["grip"], line=None),
        ]
        for end in (1, -1):  # 反り上がった先と後ろ
            rot = (0, -22 * end, 0)
            x = 0.46 * end
            parts.append(s("box", f"tail_d{end}", (0.16, 0.24, 0.032), (x, 0, 0.015), P["deck"], line=None, rot=rot))
            parts.append(s("box", f"tail_g{end}", (0.16, 0.24, 0.018), (x - 0.009 * end, 0, 0.038), P["grip"], line=None, rot=rot))
            tx = 0.25 * end
            parts.append(s("box", f"base{end}", (0.09, 0.08, 0.03), (tx, 0, -0.04), P["truck"], line=None))
            parts.append(s("cyl", f"axle{end}", (0.018, 0.2), (tx, 0, -0.058), P["truck"], line=None, rot=(90, 0, 0)))
            for wy in (-0.095, 0.095):
                parts.append(s("cyl", f"wheel{end}{wy}", (0.034, 0.044), (tx, wy, -0.056), P["wheel"], line=None, rot=(90, 0, 0)))
        for o in parts:
            o.parent = root
            kit.outline(o, P["line"], 0.014)
        return root

    def pose(self, frame, hips=(0.0, 0.0), spine=0, head=0, arms=(60, 10, -60, -10), front=None, back=None, board=(0, 0, 0),
             knees=(1, -1), tilt=(0, 0), board_x=0.0, yaw=0.0):
        """1 コマの姿勢。front・back は足首の位置 (x, z)。数値なら板の上のその lx に置く。arms = (前の腕, 前の肘, 後ろの腕, 後ろの肘)。
        knees: 膝の向き(前の足・後ろの足。+1 で前)。tilt: 靴の傾きの足し(度)。board_x: 板を前へずらす(m。転ぶ時だけ使う)。
        yaw: 板の縦の軸の回り(度。ポップショービット)。"""
        angles = {"spine": spine, "head": head, "arm_f": arms[0], "fore_f": arms[1], "arm_b": arms[2], "fore_b": arms[3]}
        for side, foot, sx, knee, tl in (("f", front, 1, knees[0], tilt[0]), ("b", back, -1, knees[1], tilt[1])):
            on_board = not isinstance(foot, tuple)
            ankle = on_deck(foot, board) if on_board else foot
            hip = (HIP_X * sx + hips[0], HIP_Z + hips[1])
            t, sh, sh_abs = ik(hip, ankle, knee)
            flat = board[1] if on_board else 0.0  # 板の上では靴を板の傾きに合わせる
            angles.update({f"thigh_{side}": t, f"shin_{side}": sh, f"foot_{side}": flat - sh_abs + tl})
        self.rig.pose(frame, angles, offset=hips)
        up, pitch, roll = board
        self.board.location = (board_x, 0, BOARD_Z + up)
        self.board.rotation_euler = (math.radians(roll), math.radians(-pitch), math.radians(yaw))
        self.board.keyframe_insert("location", frame=frame)
        self.board.keyframe_insert("rotation_euler", frame=frame)

    def linear_roll(self, spans=()):
        """板の長い軸の回り(rotation_euler の X)は一定の速さで回す(既定のなめらかな補間だと途中で止まって見える)。
        spans = [(軸の番号, 始まり, 終わり)]: その軸のその範囲のキーも一定の速さにする(縦の軸・短い軸で回す技)。"""
        for fc in self.board.animation_data.action.fcurves:
            if fc.data_path != "rotation_euler":
                continue
            for kp in fc.keyframe_points:
                f = kp.co[0]
                if fc.array_index == 0 or any(fc.array_index == ax and a <= f < b for ax, a, b in spans):
                    kp.interpolation = "LINEAR"

    def freeze(self):
        """今あるキーの補間の曲線を固定する。後からキーを足すと自動の取っ手が全体で解き直され、前の動きの途中のコマが動いてしまうため。"""
        curves = [fc for ob in (self.rig.obj, self.board) for fc in ob.animation_data.action.fcurves]
        saved = [[(kp.handle_left[:], kp.handle_right[:]) for kp in fc.keyframe_points] for fc in curves]
        for fc in curves:
            for kp in fc.keyframe_points:
                kp.handle_left_type = kp.handle_right_type = "FREE"
        for fc, hs in zip(curves, saved):
            for kp, (hl, hr) in zip(fc.keyframe_points, hs):
                kp.handle_left, kp.handle_right = hl, hr


def build(kit):
    sk = Skater(kit)
    pose = sk.pose

    # 押す(1〜24、繰り返す): 前の足は板の前、後ろの足で地面を蹴る。地面に着く所に印 step
    g = ANKLE_UP  # 地面に立った足首の高さ
    pose(1, hips=(0.04, -0.05), spine=8, arms=(45, 15, -55, -10), front=0.12, back=-0.22)
    pose(5, hips=(0.05, -0.11), spine=12, arms=(35, 20, -35, -10), front=0.12, back=(-0.02, g + 0.1))
    pose(8, hips=(0.06, -0.15), spine=14, arms=(25, 20, -20, -10), front=0.12, back=(0.02, g))
    pose(14, hips=(-0.02, -0.24), spine=18, arms=(65, 15, -80, -15), front=0.12, back=(-0.5, g))
    pose(18, hips=(0.0, -0.16), spine=14, arms=(58, 15, -68, -15), front=0.12, back=(-0.46, g + 0.2))
    pose(22, hips=(0.03, -0.08), spine=10, arms=(48, 15, -58, -10), front=0.12, back=(-0.3, 0.3))
    pose(25, hips=(0.04, -0.05), spine=8, arms=(45, 15, -55, -10), front=0.12, back=-0.22)

    # 跳ぶ(31〜50): 構え → しゃがむ → 後ろの足で板の後ろを弾く(37 に印 pop)→ 前の足で板を水平にして膝を抱える → 着地へ伸ばす
    pose(31, hips=(-0.03, -0.07), spine=4, arms=(55, 10, -55, -10), front=0.16, back=-0.33)
    pose(35, hips=(-0.03, -0.32), spine=22, head=-8, arms=(15, 30, -25, -30), front=0.16, back=-0.33)
    pose(37, hips=(-0.02, -0.02), spine=6, head=-4, arms=(110, 10, -110, -10), front=0.02, back=-0.36, board=(0.12, 24, 0))
    pose(40, hips=(0.0, -0.3), spine=10, arms=(125, 25, -120, -25), front=0.2, back=-0.26, board=(0.0, 4, 0))
    pose(44, hips=(0.0, -0.33), spine=12, arms=(120, 25, -118, -25), front=0.2, back=-0.24, board=(0.0, 0, 0))
    pose(48, hips=(0.0, -0.14), spine=8, arms=(80, 15, -80, -15), front=0.18, back=-0.22, board=(0.0, -3, 0))
    pose(50, hips=(-0.01, -0.08), spine=5, arms=(60, 10, -60, -10), front=0.16, back=-0.22, board=(0.0, 0, 0))

    # キックフリップ(61〜68、24fps で 8 コマ = 1/3 秒 = 40 tick。仕様書 §9.7 の ticks 40):
    # 空中で膝を抱えた形から、前の足で板の前を払う(61 に印 flick)→ 足を上げたまま板が長い軸で 1 回転 → 67 で足で受ける(印 catch)
    up = 0.3  # 板の上に浮かせた足首の高さ
    pose(61, hips=(0.0, -0.28), spine=10, arms=(120, 25, -118, -25), front=(0.38, BOARD_Z + 0.24), back=-0.25, board=(0, 2, 0))
    pose(62, hips=(0.0, -0.24), spine=12, arms=(122, 25, -120, -25), front=(0.32, BOARD_Z + up + 0.06), back=(-0.24, BOARD_Z + 0.22), board=(0, 2, 60))
    pose(64, hips=(0.0, -0.22), spine=12, arms=(125, 25, -122, -25), front=(0.24, BOARD_Z + up + 0.06), back=(-0.24, BOARD_Z + up), board=(0, 0, 180))
    pose(66, hips=(0.0, -0.24), spine=10, arms=(118, 25, -115, -25), front=(0.2, BOARD_Z + up), back=(-0.23, BOARD_Z + up - 0.04), board=(0, 0, 300))
    pose(67, hips=(0.0, -0.3), spine=10, arms=(110, 20, -110, -20), front=0.2, back=-0.24, board=(0, 0, 360))
    pose(68, hips=(0.0, -0.26), spine=9, arms=(100, 20, -100, -20), front=0.2, back=-0.24, board=(0, 0, 360))
    sk.freeze()  # ここまでの 3 つの動きは、下の動きを足しても 1 コマも変わらない

    # 乗る(81〜87、繰り返す): 押す 1 コマ目と同じ足の置き方で、腰と背中が少し揺れるだけ
    pose(81, hips=(0.04, -0.05), spine=8, arms=(45, 15, -55, -10), front=0.12, back=-0.22)
    pose(83, hips=(0.04, -0.07), spine=9, arms=(47, 15, -57, -10), front=0.12, back=-0.22)
    pose(85, hips=(0.04, -0.05), spine=8, arms=(44, 16, -53, -10), front=0.12, back=-0.22)
    pose(87, hips=(0.04, -0.03), spine=7, arms=(43, 15, -53, -10), front=0.12, back=-0.22)

    # しゃがむ(91、止める): 跳ぶ 35 と同じ
    pose(91, hips=(-0.03, -0.32), spine=22, head=-8, arms=(15, 30, -25, -30), front=0.16, back=-0.33)

    # 空中(95〜97、繰り返す): 板を足の下で水平に、膝を抱えて小さく
    pose(95, hips=(0.0, -0.34), spine=14, arms=(120, 25, -118, -25), front=0.2, back=-0.24, board=(0, 0, 0))
    pose(97, hips=(0.0, -0.30), spine=12, arms=(126, 25, -122, -25), front=0.2, back=-0.24, board=(0, 0, 0))

    # ヒールフリップ(101〜108、24fps で 8 コマ = 40 tick): キックフリップの逆向きに 1 回転(roll 0 → -360)。
    # 前の足は低い所から、かかとで板の横を払う(101 に印 flick)→ 107 で足で受ける(印 catch)
    hup = 0.26
    pose(101, hips=(0.0, -0.26), spine=4, arms=(112, 25, -122, -25), front=(0.42, BOARD_Z + 0.1), back=-0.25, board=(0, 2, 0), tilt=(28, 0))
    pose(102, hips=(0.0, -0.24), spine=5, arms=(114, 25, -122, -25), front=(0.36, BOARD_Z + 0.14), back=(-0.24, BOARD_Z + 0.22), board=(0, 2, -60), tilt=(28, 0))
    pose(103, hips=(0.0, -0.23), spine=6, arms=(116, 25, -122, -25), front=(0.3, BOARD_Z + hup), back=(-0.24, BOARD_Z + hup), board=(0, 1, -120), tilt=(20, 0))
    pose(104, hips=(0.0, -0.22), spine=7, arms=(118, 25, -122, -25), front=(0.26, BOARD_Z + hup + 0.04), back=(-0.24, BOARD_Z + hup), board=(0, 0, -180), tilt=(10, 0))
    pose(105, hips=(0.0, -0.22), spine=8, arms=(118, 25, -120, -25), front=(0.23, BOARD_Z + hup + 0.02), back=(-0.24, BOARD_Z + hup), board=(0, 0, -240))
    pose(106, hips=(0.0, -0.24), spine=9, arms=(118, 25, -115, -25), front=(0.2, BOARD_Z + hup - 0.02), back=(-0.23, BOARD_Z + hup - 0.04), board=(0, 0, -300))
    pose(107, hips=(0.0, -0.3), spine=10, arms=(110, 20, -110, -20), front=0.2, back=-0.24, board=(0, 0, -360))
    pose(108, hips=(0.0, -0.26), spine=9, arms=(100, 20, -100, -20), front=0.2, back=-0.24, board=(0, 0, -360))

    # 転ぶ(121〜131、0.5 秒): 後ろへ崩れる → 尻もち(板は前へ裏返って止まる)→ 起きる → 板に戻る(最後は乗る 81 と同じ)
    g = ANKLE_UP
    pose(121, hips=(-0.06, -0.12), spine=-12, head=6, arms=(150, 10, -140, -10), front=0.12, back=(-0.38, 0.35), board=(0, 18, 0))
    pose(123, hips=(-0.08, -0.4), spine=-20, head=10, arms=(160, 0, -125, 0), front=(0.12, 0.5), back=(-0.22, 0.3), board=(0.25, 40, 0), board_x=0.45)
    pose(125, hips=(-0.4, -0.84), spine=-10, arms=(70, 20, -22, 0), front=(-0.12, g), back=(-0.3, g), knees=(1, 1), board=(0, 0, 180), board_x=0.65)
    pose(127, hips=(-0.3, -0.5), spine=25, head=-5, arms=(30, 40, -30, -20), front=(0.0, g), back=(-0.2, g), knees=(1, 1), board=(0, 0, 0), board_x=0.5)
    pose(129, hips=(0.0, -0.2), spine=15, arms=(60, 15, -60, -15), front=0.12, back=(-0.46, g + 0.06), board=(0, 0, 0))
    pose(131, hips=(0.04, -0.05), spine=8, arms=(45, 15, -55, -10), front=0.12, back=-0.22)
    sk.freeze()  # Phase 1 までの動きは、下の Phase 2 の動きを足しても 1 コマも変わらない

    # --- Phase 2 の技(形だけ。作り込みは Phase 4)
    air_arms = (120, 25, -118, -25)
    # ポップショービット(141〜148、24fps で 8 コマ = 40 tick): 後ろの足で板を払い、板が縦の軸で半回転(yaw 0 → 180)、両足を上げて待ち 147 で受ける
    up = 0.3
    for i, yw in enumerate((0, 30, 60, 90, 120, 150, 180)):
        f = 141 + i
        feet_up = 0.0 < yw < 180
        fr = (0.24, BOARD_Z + up) if feet_up else 0.2
        bk = (-0.24, BOARD_Z + up - 0.04) if feet_up else -0.24
        pose(f, hips=(0.0, -0.24 if feet_up else -0.3), spine=11, arms=air_arms, front=fr, back=bk, board=(0, 0, 0), yaw=yw)
    pose(148, hips=(0.0, -0.26), spine=9, arms=(100, 20, -100, -20), front=0.2, back=-0.24, board=(0, 0, 0), yaw=180)

    # インポッシブル(151〜158、8 コマ = 40 tick): 板が後ろの足の回りを縦に 1 回転(pitch 0 → 360)。足を高く上げて待ち 157 で受ける
    for i, pt in enumerate((0, 60, 120, 180, 240, 300, 360)):
        f = 151 + i
        mid = 0 < pt < 360
        fr = (0.3, BOARD_Z + 0.52) if mid else 0.2
        bk = (-0.3, BOARD_Z + 0.46) if mid else -0.24
        pose(f, hips=(0.0, -0.2 if mid else -0.3), spine=8, arms=(130, 25, -128, -25), front=fr, back=bk,
             board=(0.22 if mid else 0.0, pt, 0))
    pose(158, hips=(0.0, -0.26), spine=9, arms=(100, 20, -100, -20), front=0.2, back=-0.24, board=(0, 360, 0))

    # つかみ技(5 コマ、24fps): 4 コマで手を板へ伸ばし(= ticks_min 20 tick)、5 コマ目でつかんだまま止める
    def grab(start, side, lx, board, hips, spine, other):
        """side の手で板の lx をつかむ。board = (上へ, 前の上がり)。other = 空いた腕の (腕, 肘)。空中の構えから t で混ぜる。"""
        mine, rest = (air_arms[:2], air_arms[2:]) if side == "f" else (air_arms[2:], air_arms[:2])
        for i, t in enumerate((0.0, 0.35, 0.7, 1.0, 1.0)):
            hp = (hips[0] * t, -0.3 + (hips[1] + 0.3) * t)
            sp = 11 + (spine - 11) * t
            bd = (board[0] * t, board[1] * t, 0)
            a, e = reach(side, deck_point(lx, bd, 0.04), hp, sp)
            hand = (mine[0] + (a - mine[0]) * t, mine[1] + (e - mine[1]) * t)
            free = (rest[0] + (other[0] - rest[0]) * t, rest[1] + (other[1] - rest[1]) * t)
            pose(start + i, hips=hp, spine=sp, arms=(*hand, *free) if side == "f" else (*free, *hand), front=0.2, back=-0.24, board=bd)

    grab(161, "b", 0.02, (0.22, 4), (0.02, -0.42), 34, (95, 20))  # インディー: 後ろの手で板の真ん中
    grab(171, "f", -0.02, (0.22, -4), (-0.02, -0.42), 34, (-110, -20))  # メロン: 前の手で板の真ん中
    grab(181, "f", 0.4, (0.24, 18), (0.04, -0.4), 30, (-120, -20))  # ノーズグラブ: 前の手で板の前
    grab(191, "b", -0.4, (0.24, -18), (-0.04, -0.4), 30, (120, 20))  # テールグラブ: 後ろの手で板の後ろ

    # 手すり・マニュアル(2 コマで繰り返す。12fps): 腕を広げて釣り合いを取る。足元の点 = 手すりに当たる車輪の下
    def ride(start, board, hips, spine):
        pose(start, hips=hips, spine=spine, arms=(80, 10, -80, -10), front=0.14, back=-0.22, board=board)
        pose(start + 2, hips=(hips[0], hips[1] - 0.03), spine=spine + 2, arms=(88, 15, -72, -8), front=0.14, back=-0.22, board=board)
        pose(start + 4, hips=hips, spine=spine, arms=(80, 10, -80, -10), front=0.14, back=-0.22, board=board)

    ride(201, (0.0, 0, 0), (0.0, -0.14), 8)  # フィフティフィフティ: 板は平ら
    ride(211, (0.035, -8, 0), (0.07, -0.14), 16)  # ノーズグラインド: 前の車輪だけ
    ride(221, (0.035, 8, 0), (-0.06, -0.12), 2)  # ファイブオー: 後ろの車輪だけ
    ride(231, (0.055, 12, 0), (-0.07, -0.1), 0)  # マニュアル: 後輪だけ(前を上げる)
    ride(241, (0.055, -12, 0), (0.08, -0.12), 18)  # ノーズマニュアル: 前輪だけ
    sk.linear_roll([(2, 141, 148), (1, 151, 158)])

    return {
        "size_px": (256, 288),
        "center_m": (0.0, 1.08),  # 画の中心。足元(0, 0)は下から 14 px ほど
        "pivot_m": (0.0, 0.0),  # 足元 = 板の真下の地面
        "animations": {
            "push": {"start": 1, "end": 24, "step": 2, "loop": True, "marks": {"step": 8}},
            "ollie": {"start": 31, "end": 50, "step": 2, "loop": False, "marks": {"pop": 37}},
            "kickflip": {"start": 61, "end": 68, "step": 1, "loop": False, "marks": {"flick": 61, "catch": 67}},
            "ride": {"start": 81, "end": 88, "step": 2, "loop": True, "marks": {}},
            "crouch": {"start": 91, "end": 91, "step": 2, "loop": False, "marks": {}},
            "air": {"start": 95, "end": 98, "step": 2, "loop": True, "marks": {}},
            "heelflip": {"start": 101, "end": 108, "step": 1, "loop": False, "marks": {"flick": 101, "catch": 107}},
            "bail": {"start": 121, "end": 132, "step": 2, "loop": False, "marks": {}},
            "pop_shove_it": {"start": 141, "end": 148, "step": 1, "loop": False, "marks": {"flick": 141, "catch": 147}},
            "impossible": {"start": 151, "end": 158, "step": 1, "loop": False, "marks": {"flick": 151, "catch": 157}},
            "indy": {"start": 161, "end": 165, "step": 1, "loop": False, "marks": {"grab": 164}},
            "melon": {"start": 171, "end": 175, "step": 1, "loop": False, "marks": {"grab": 174}},
            "nosegrab": {"start": 181, "end": 185, "step": 1, "loop": False, "marks": {"grab": 184}},
            "tailgrab": {"start": 191, "end": 195, "step": 1, "loop": False, "marks": {"grab": 194}},
            "fifty_fifty": {"start": 201, "end": 204, "step": 2, "loop": True, "marks": {}},
            "nosegrind": {"start": 211, "end": 214, "step": 2, "loop": True, "marks": {}},
            "five_o": {"start": 221, "end": 224, "step": 2, "loop": True, "marks": {}},
            "manual": {"start": 231, "end": 234, "step": 2, "loop": True, "marks": {}},
            "nose_manual": {"start": 241, "end": 244, "step": 2, "loop": True, "marks": {}},
        },
    }
