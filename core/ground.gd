# 地面と手すりの折れ線(§9.4 の ground・rails)。線の上の位置(線の番号 li + 線の上の距離 s)と画面の点の行き来、x の真下の地面の探し方、
# 空中の足元が乗れる手すりの探し方。手すりの関数は rail = true で rails を見る(地面と同じ形の線)。
# 地面の線は x の順に並び、隣の線は同じ x で始まるので、どの x にも地面は 1 本だけ(コースの検査が見る)。境の x ちょうどは左の線の物。角度は度で右へ下る向きが正。
extends RefCounted

const B := preload("res://core/balance.gd")


class Line:
	var id := ""  # 手すりの id(地面の線は空)
	var pts: Array = []  # Vector2
	var cum: Array = []  # 始まりから各点までの距離
	var length := 0.0


var lines: Array = []  # Line
var rails: Array = []  # Line
var x_min := 0.0
var x_max := 0.0


static func _make(raw: Array) -> Line:
	var l := Line.new()
	for i in raw.size():
		var p := Vector2(float(raw[i][0]), float(raw[i][1]))
		l.cum.append(0.0 if i == 0 else float(l.cum[i - 1]) + p.distance_to(l.pts[i - 1]))
		l.pts.append(p)
	l.length = l.cum[-1]
	return l


## ground = コースの ground、rails_doc = コースの rails([{id, points}])。
func _init(ground: Array, rails_doc: Array = []) -> void:
	for raw: Array in ground:
		lines.append(_make(raw))
	for r: Dictionary in rails_doc:
		var l := _make(r["points"])
		l.id = str(r["id"])
		rails.append(l)
	x_min = lines[0].pts[0].x
	x_max = lines[-1].pts[-1].x


func _line(li: int, rail: bool) -> Line:
	return rails[li] if rail else lines[li]


## 線 li の上の距離 s がどの区間にあるか。継ぎ目の上なら、forward が真で先(右)の区間、偽で手前(左)の区間。
func seg_of(li: int, s: float, forward: bool = true, rail: bool = false) -> int:
	var l: Line = _line(li, rail)
	var n := l.pts.size() - 1
	for i in n:
		if s < l.cum[i + 1] or (not forward and s <= l.cum[i + 1]):
			return i
	return n - 1


func point(li: int, s: float, rail: bool = false) -> Vector2:
	var l: Line = _line(li, rail)
	var i := seg_of(li, s, true, rail)
	var t := (s - float(l.cum[i])) / (float(l.cum[i + 1]) - float(l.cum[i]))
	return (l.pts[i] as Vector2).lerp(l.pts[i + 1], clampf(t, 0.0, 1.0))


## 区間の向き(右へ進む向きの単位ベクトル)。
func dir(li: int, seg: int, rail: bool = false) -> Vector2:
	var l: Line = _line(li, rail)
	return ((l.pts[seg + 1] as Vector2) - (l.pts[seg] as Vector2)).normalized()


func angle(li: int, seg: int, rail: bool = false) -> float:
	var d := dir(li, seg, rail)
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


## 空中の足元が f0 → f1 と動いた時、乗れる手すり。f1 の x で手すりの上下 RAIL_CATCH 以内か、上から手すりを通り抜けた。
## {ri, s}(手すりの番号と線の上の距離)。無ければ空。
func catch_rail(f0: Vector2, f1: Vector2) -> Dictionary:
	for ri in rails.size():
		var y1: Variant = y_at(rails[ri], f1.x)
		if y1 == null:
			continue
		var y0: Variant = y_at(rails[ri], f0.x)
		var crossed: bool = y0 != null and f0.y <= y0 and f1.y >= y1
		if absf(f1.y - y1) <= B.RAIL_CATCH or crossed:
			return {"ri": ri, "s": _s_at(rails[ri], f1.x)}
	return {}


## 線 l の x での高さ(x が線の外なら null)。
static func y_at(l: Line, x: float) -> Variant:
	if x < (l.pts[0] as Vector2).x or x > (l.pts[-1] as Vector2).x:
		return null
	for i in l.pts.size() - 1:
		var a: Vector2 = l.pts[i]
		var b: Vector2 = l.pts[i + 1]
		if x <= b.x:
			return lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))
	return null


static func _s_at(l: Line, x: float) -> float:
	for i in l.pts.size() - 1:
		var a: Vector2 = l.pts[i]
		var b: Vector2 = l.pts[i + 1]
		if x <= b.x:
			return float(l.cum[i]) + clampf((x - a.x) / (b.x - a.x), 0.0, 1.0) * a.distance_to(b)
	return l.length


## 点 p と、線 li(rail が真なら手すり)との距離(INV-2 の確かめ用)。
func distance_to_line(li: int, p: Vector2, rail: bool = false) -> float:
	var l: Line = _line(li, rail)
	var best := INF
	for i in l.pts.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, l.pts[i], l.pts[i + 1])))
	return best
