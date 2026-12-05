# 地面の折れ線(§9.4 の ground)。線の上の位置(線の番号 li + 線の上の距離 s)と画面の点の行き来、x の真下の地面の探し方。
# 線は x の順に並び、隣の線は同じ x で始まる(段差は高さの違い)ので、どの x にも地面は 1 本だけ(コースの検査が見る)。
# 境の x ちょうどは左の線の物として扱う。角度は度で、右へ下る向きが正(画面は y が下向き)。
extends RefCounted

const B := preload("res://core/balance.gd")


class Line:
	var pts: Array = []  # Vector2
	var cum: Array = []  # 始まりから各点までの距離
	var length := 0.0


var lines: Array = []  # Line
var x_min := 0.0
var x_max := 0.0


func _init(ground: Array) -> void:
	for raw: Array in ground:
		var l := Line.new()
		for i in raw.size():
			var p := Vector2(float(raw[i][0]), float(raw[i][1]))
			l.cum.append(0.0 if i == 0 else float(l.cum[i - 1]) + p.distance_to(l.pts[i - 1]))
			l.pts.append(p)
		l.length = l.cum[-1]
		lines.append(l)
	x_min = lines[0].pts[0].x
	x_max = lines[-1].pts[-1].x


## 線 li の上の距離 s がどの区間にあるか。継ぎ目の上なら、forward が真で先(右)の区間、偽で手前(左)の区間。
func seg_of(li: int, s: float, forward: bool = true) -> int:
	var l: Line = lines[li]
	var n := l.pts.size() - 1
	for i in n:
		if s < l.cum[i + 1] or (not forward and s <= l.cum[i + 1]):
			return i
	return n - 1


func point(li: int, s: float) -> Vector2:
	var l: Line = lines[li]
	var i := seg_of(li, s)
	var t := (s - float(l.cum[i])) / (float(l.cum[i + 1]) - float(l.cum[i]))
	return (l.pts[i] as Vector2).lerp(l.pts[i + 1], clampf(t, 0.0, 1.0))


## 区間の向き(右へ進む向きの単位ベクトル)。
func dir(li: int, seg: int) -> Vector2:
	var l: Line = lines[li]
	return ((l.pts[seg + 1] as Vector2) - (l.pts[seg] as Vector2)).normalized()


func angle(li: int, seg: int) -> float:
	var d := dir(li, seg)
	return rad_to_deg(atan2(d.y, d.x))


## x の真下(真上)の地面。{li, seg, s, y}。コースの外なら空。
func surface(x: float) -> Dictionary:
	if x < x_min or x > x_max:
		return {}
	for li in lines.size():
		var l: Line = lines[li]
		if x > (l.pts[-1] as Vector2).x:
			continue
		for i in l.pts.size() - 1:
			var a: Vector2 = l.pts[i]
			var b: Vector2 = l.pts[i + 1]
			if x <= b.x or i == l.pts.size() - 2:
				var t := clampf((x - a.x) / (b.x - a.x), 0.0, 1.0)
				return {"li": li, "seg": i, "s": float(l.cum[i]) + t * a.distance_to(b), "y": lerpf(a.y, b.y, t)}
	return {}


## 足元が f0 → f1 と動いた時、段差の面かコースの両端に当たったか(当たったら真)。境の x ちょうどは左の線の物。
func hits_wall(f0: Vector2, f1: Vector2) -> bool:
	if f1.x < x_min or f1.x > x_max:
		return true
	for i in lines.size() - 1:
		var xb: float = (lines[i].pts[-1] as Vector2).x
		var right := f0.x <= xb and f1.x > xb
		var left := f0.x > xb and f1.x <= xb
		if not right and not left:
			continue
		var yb := lerpf(f0.y, f1.y, (xb - f0.x) / (f1.x - f0.x))
		var top: float = (lines[i + 1].pts[0] as Vector2).y if right else (lines[i].pts[-1] as Vector2).y
		if yb > top + B.JOIN_TOL:
			return true
	return false


## 地面の点 p と、そこを通る線との距離(INV-2 の確かめ用)。
func distance_to_line(li: int, p: Vector2) -> float:
	var l: Line = lines[li]
	var best := INF
	for i in l.pts.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, l.pts[i], l.pts[i + 1])))
	return best
