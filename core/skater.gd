# 滑る人と板(§9.5・D-1・D-3・D-8): 地面を滑る(線の上の位置と速さ)・押す・しゃがんで跳ぶ・空中の放物線と回転・着地の角度・転ぶ・
# 手すりを滑る(FR-6)・マニュアル(FR-7。地面と同じ動きで、押せない)。釣り合いの針は grind.gd、落ちる時は world が fall() を呼ぶ。
# 滑る・飛ぶ・着地はここだけが決める。技と点は知らない(動きの途中かどうかだけを world から受け取る)。pos はいつも足元(板の下)。
# 空中は「足元から板の上の向きへ SPIN_CENTER_H」の点が放物線を飛び、そこを中心に回る。起きた事は {type} の列で返す。
extends RefCounted

const B := preload("res://core/balance.gd")
const Ground := preload("res://core/ground.gd")

var ground: Ground
var state := "ground"  # ground・air・grind・manual・bail
var li := 0
var s := 0.0
var v := 0.0  # 地面: 線に沿った速さ(右へ進む向きが正)
var pos := Vector2.ZERO  # 足元
var center := Vector2.ZERO  # 空中で放物線を飛ぶ点
var vel := Vector2.ZERO  # 空中の速さ
var angle := 0.0  # 板の角度(度。右へ下る向きが正 = 画面の時計回り)
var facing := 1
var charge := 0  # しゃがんでいる tick(0 ならしゃがんでいない)
var pushing := false
var popped := false  # 今の空中は跳んで出たか(段差から落ちたのでなく)
var bail_left := 0
var fakie := false  # 段差の面で跳ね返って後ろ向きに転がっている(向きは変えない。押すと前へ戻る)
var rot_acc := 0.0  # 空中で回った角度の累積(巻かない)
var spins := 0
var air_ticks := 0
var ri := 0  # 手すりの上: 手すりの番号と線の上の距離(s は地面の線の物のまま)
var rs := 0.0
var _rs0 := 0.0  # 乗った所(お題「端から端まで」)
var anim_tick := 0  # 今の動きになってからの tick
var _last_anim := ""


func _init(g: Ground, start: Vector2) -> void:
	ground = g
	place(start.x)
	_last_anim = anim()


## x の地面の上に止まって立たせる(出発・区間のやり直し)。向きは右。
func place(x: float) -> void:
	var sf := ground.surface(x)
	li = sf["li"]
	s = sf["s"]
	pos = ground.point(li, s)
	angle = ground.angle(li, sf["seg"])
	state = "ground"
	v = 0.0
	vel = Vector2.ZERO
	facing = 1
	fakie = false
	charge = 0
	pushing = false
	popped = false
	bail_left = 0


func anim() -> String:
	match state:
		"bail":
			return "bail"
		"air":
			return "air"
		"grind", "manual":
			return state  # 技の絵は world が技の名前に置き換える
	if charge > 0:
		return "crouch"
	return "push" if pushing else "ride"


static func up_of(deg: float) -> Vector2:
	var a := deg_to_rad(deg)
	return Vector2(sin(a), -cos(a))


## 着地の決まり(D-3): 板と地面の角度の差(±180 に巻く)が LAND_TOL 以内で、技の動きの途中でなければ成功。
static func land_ok(board_deg: float, ground_deg: float, busy: bool) -> bool:
	return absf(angle_diff(board_deg, ground_deg)) <= B.LAND_TOL and not busy


static func angle_diff(board_deg: float, ground_deg: float) -> float:
	return wrapf(board_deg - ground_deg, -180.0, 180.0)


## 1 tick。inp = {x, y, push, ollie}(押しているか)。busy = 技の動きの途中か(着くと転ぶ)。locked = 決まった動きの間か(回らない)。
## want_grind = 手すりのボタンを押した(空中で乗れる手すりがあれば乗る。技の動きの途中は乗らない。§10)。
func step(inp: Dictionary, busy: bool, locked: bool = false, want_grind: bool = false) -> Array:
	var out: Array = []
	match state:
		"ground", "manual":
			_ground_step(inp, out)
		"air":
			_air_step(inp, busy, locked, want_grind and not busy, out)
		"grind":
			_grind_step(out)
		"bail":
			bail_left -= 1
			if bail_left <= 0:
				state = "ground"
	var a := anim()
	if a != _last_anim:
		_last_anim = a
		anim_tick = 0
	else:
		anim_tick += 1
	return out


func _ground_step(inp: Dictionary, out: Array) -> void:
	var seg := ground.seg_of(li, s, v >= 0.0)
	var d := ground.dir(li, seg)
	v += B.G * d.y * B.DT
	# 跳ぶ(FR-2): 押している間しゃがみ、離すと跳ぶ。押す(FR-1)の間はしゃがみ始めない
	if charge > 0 and not inp["ollie"]:
		var t := float(mini(charge, B.OLLIE_CHARGE_TICKS)) / B.OLLIE_CHARGE_TICKS
		var vo := lerpf(B.OLLIE_MIN_V, B.OLLIE_MAX_V, t)
		var n := up_of(ground.angle(li, seg))
		popped = true
		out.append({"type": "ollie", "charge": charge})
		_launch(d * v + n * vo, ground.angle(li, seg))
		return
	if inp["ollie"] and (charge > 0 or not inp["push"] or state == "manual"):
		charge += 1
	# マニュアル(FR-7): 地面で上か下を押すと前輪・後輪だけで滑る。しゃがみ・押すの間は入らない。マニュアルの間は押せない
	if state == "ground" and int(inp["y"]) != 0 and charge == 0 and not inp["push"]:
		state = "manual"
		out.append({"type": "manual_start"})
	pushing = inp["push"] and charge == 0 and state == "ground"
	if pushing:
		var pd := signi(int(inp["x"])) if int(inp["x"]) != 0 else facing
		if pd != facing:  # 方向を持って押したら、その向きを向く(後ろへ転がっていれば fakie)
			facing = pd
			fakie = v * facing < 0.0
		if v * pd < B.MAX_PUSH_SPEED:
			v = v + pd * B.PUSH_ACCEL * B.DT
			if v * pd > B.MAX_PUSH_SPEED:
				v = pd * B.MAX_PUSH_SPEED
	if fakie and v * facing > 0.0:
		fakie = false
	if v != 0.0 and not fakie:
		facing = 1 if v > 0.0 else -1
	_move_ground(v * B.DT)
	if state != "air":
		pos = ground.point(li, s)
		angle = ground.angle(li, ground.seg_of(li, s, v >= 0.0))


## 線に沿って dist 進む。継ぎ目では残りを次の区間へ持ち越す。尖った継ぎ目・線の終わりで空中へ、段差の面とコースの端で跳ね返る。
func _move_ground(dist: float) -> void:
	for guard in 256:
		if dist == 0.0:
			return
		var l: Ground.Line = ground.lines[li]
		var fwd := dist > 0.0
		var seg := ground.seg_of(li, s, fwd)
		if fwd:
			var room := float(l.cum[seg + 1]) - s
			if dist < room:
				s += dist
				return
			s = l.cum[seg + 1]
			dist -= room
			if seg + 1 == l.pts.size() - 1:
				if not _line_end(1, seg):
					return
			elif ground.angle(li, seg + 1) - ground.angle(li, seg) > B.LAUNCH_ANGLE:
				_launch(ground.dir(li, seg) * v, ground.angle(li, seg))
				return
		else:
			var room := s - float(l.cum[seg])
			if -dist < room:
				s += dist
				return
			s = l.cum[seg]
			dist += room
			if seg == 0:
				if not _line_end(-1, seg):
					return
			elif ground.angle(li, seg) - ground.angle(li, seg - 1) > B.LAUNCH_ANGLE:
				_launch(ground.dir(li, seg) * v, ground.angle(li, seg))
				return


## 線の終わり(dir = 1 で右の端、-1 で左の端)。次の線へ移れたら真。
func _line_end(dir: int, seg: int) -> bool:
	var here: Vector2 = ground.point(li, s)
	var nli := li + dir
	if nli < 0 or nli >= ground.lines.size():  # コースの端
		_bounce()
		return false
	var nl: Ground.Line = ground.lines[nli]
	var there: Vector2 = nl.pts[0] if dir > 0 else nl.pts[-1]
	if absf(there.y - here.y) <= B.JOIN_TOL:
		var nseg := 0 if dir > 0 else nl.pts.size() - 2
		if (ground.angle(nli, nseg) - ground.angle(li, seg)) * dir > B.LAUNCH_ANGLE:
			_launch(ground.dir(li, seg) * v, ground.angle(li, seg))
			return false
		li = nli
		s = 0.0 if dir > 0 else nl.length
		return true
	if there.y > here.y:  # 段差を下りる
		_launch(ground.dir(li, seg) * v, ground.angle(li, seg))
		return false
	_bounce()  # 段差の面
	return false


func _bounce() -> void:
	v = -v * B.WALL_BOUNCE
	fakie = v * facing < 0.0


func _launch(velocity: Vector2, deg: float) -> void:
	pos = ground.point(li, s)
	state = "air"
	vel = velocity
	angle = deg
	center = pos + up_of(angle) * B.SPIN_CENTER_H
	rot_acc = 0.0
	spins = 0
	air_ticks = 0
	charge = 0
	pushing = false


func _air_step(inp: Dictionary, busy: bool, locked: bool, want_grind: bool, out: Array) -> void:
	air_ticks += 1
	# 度/秒(FR-3)。右で時計回り。技の決まった動きの間(回し技の ticks・つかみ技の ticks_min)は回さない
	# (Phase 2 の決定 (b): 回し技の左と回転の左が同じ入力のため)
	var spin := 0.0 if locked else rad_to_deg(B.SPIN_RATE) * int(inp["x"])
	var arc := absf(deg_to_rad(spin) * B.DT) * maxf(B.SPIN_CENTER_H, B.HEAD_H - B.SPIN_CENTER_H)
	var n := maxi(1, ceili((vel.length() * B.DT + arc) / B.SUBSTEP_PX))
	var dt := B.DT / n
	for k in n:
		var f0 := pos
		vel.y += B.G * dt
		center += vel * dt
		angle += spin * dt
		rot_acc += spin * dt
		pos = center - up_of(angle) * B.SPIN_CENTER_H
		if ground.hits_wall(f0, pos):  # 段差の面・コースの端: 横の動きを戻して跳ね返す
			center.x += f0.x - pos.x
			pos.x = f0.x
			vel.x = -vel.x * B.WALL_BOUNCE
		while absf(rot_acc) >= 360.0 * (spins + 1):
			spins += 1
			out.append({"type": "turn", "sign": 1 if rot_acc > 0.0 else -1})
		if want_grind:
			var rc := ground.catch_rail(f0, pos)
			if not rc.is_empty():
				_start_grind(rc, out)
				return
		var sf := ground.surface(pos.x)
		if pos.y >= sf["y"]:
			_land(sf, busy, int(inp["y"]), out)
			return
		var head := pos + up_of(angle) * B.HEAD_H
		var sh := ground.surface(head.x)
		if not sh.is_empty() and head.y > sh["y"]:  # 逆さで頭から地面に入った
			_put_on(sf)
			_bail(out)
			return


func _put_on(sf: Dictionary) -> void:
	li = sf["li"]
	s = sf["s"]
	pos = ground.point(li, s)


## y = 着いた瞬間の上下の入力(押していればマニュアルで着く。FR-7)。
func _land(sf: Dictionary, busy: bool, y: int, out: Array) -> void:
	_put_on(sf)
	var ga := ground.angle(li, sf["seg"])
	var diff := angle_diff(angle, ga)
	var clean := land_ok(angle, ga, busy)
	out.append({"type": "land", "clean": clean, "angle_diff": diff})
	if not clean:
		_bail(out)
		return
	state = "ground"
	v = vel.dot(ground.dir(li, sf["seg"]))
	angle = ga
	popped = false
	fakie = false
	if v != 0.0:
		facing = 1 if v > 0.0 else -1
	if y != 0:
		state = "manual"
		out.append({"type": "manual_start"})


## 手すりに乗る(FR-6)。足元を手すりの上に置き、速さは手すりに沿った分。板の角度は手すりに合わせる。
func _start_grind(rc: Dictionary, out: Array) -> void:
	state = "grind"
	ri = rc["ri"]
	rs = rc["s"]
	_rs0 = rs
	var seg := ground.seg_of(ri, rs, true, true)
	v = vel.dot(ground.dir(ri, seg, true))
	pos = ground.point(ri, rs, true)
	angle = ground.angle(ri, seg, true)
	vel = Vector2.ZERO
	popped = false
	if v != 0.0:
		facing = 1 if v > 0.0 else -1
	out.append({"type": "grind_start", "rail": ground.rails[ri].id})


## 手すりの上の 1 tick: 傾きに応じて重力で速さが変わる。端に着いたら手すりの向きのまま空中へ(連鎖は続く。§10)。
func _grind_step(out: Array) -> void:
	var l: Ground.Line = ground.rails[ri]
	var seg := ground.seg_of(ri, rs, v >= 0.0, true)
	var d := ground.dir(ri, seg, true)
	v += B.G * d.y * B.DT
	rs += v * B.DT
	if rs >= 0.0 and rs <= l.length:
		pos = ground.point(ri, rs, true)
		angle = ground.angle(ri, ground.seg_of(ri, rs, v >= 0.0, true), true)
		return
	rs = clampf(rs, 0.0, l.length)
	pos = ground.point(ri, rs, true)
	var full := absf(rs - _rs0) >= l.length - B.GRIND_FULL_TOL
	out.append({"type": "grind_end", "rail": l.id, "full": full})
	var sf := ground.surface(pos.x)  # 空中へ出る時の足元の地面(線の番号を持たせておく)
	if not sf.is_empty():
		li = sf["li"]
		s = sf["s"]
	state = "air"
	vel = d * v
	center = pos + up_of(angle) * B.SPIN_CENTER_H
	rot_acc = 0.0
	spins = 0
	air_ticks = 0


## 釣り合いの針が端に行った(D-4)。手すりからは真下の地面に落ちて転び、マニュアルはその場で転ぶ。
func fall(out: Array) -> void:
	if state == "grind":
		var sf := ground.surface(pos.x)
		_put_on(sf)
	_bail(out)


## 転ぶ(D-8): その場で止まり、BAIL_TICKS で立つ。
func _bail(out: Array) -> void:
	state = "bail"
	bail_left = B.BAIL_TICKS
	v = 0.0
	vel = Vector2.ZERO
	charge = 0
	pushing = false
	popped = false
	angle = ground.angle(li, ground.seg_of(li, s))
	out.append({"type": "bail"})
