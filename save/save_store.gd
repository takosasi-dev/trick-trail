# 保存の読み書き(§9.11・共通 §3): user://save.json。区域の解放・コースごとの最高点と一番の評価・拾ったステッカー・済んだお題(走りをまたいで足す)・設定・キー。
# コースの解放(FR-13・§9.9): 前のコースで評価 B 以上を取ると次が開く(C は開かない)。区域の 4 つ目で B 以上なら次の区域が開く。読めない時は save.broken.json に退避して新しく始める。
# 写し元: parry-storm の save/save_store.gd(コミット 1c0a1b5)。面の評価と時間 → コースの点・評価・ステッカー・お題、ボスで開く → 評価で開く、判定のずれは外した。
extends RefCounted

const B := preload("res://core/balance.gd")

const PATH := "user://save.json"
const VERSION := 1
const RANKS := ["C", "B", "A", "S"]  # 後ろほど良い(§9.9)
const OPEN_RANK := "B"  # これ以上で次のコースが開く(§9.9: C は次が開かない)
const ACTIONS := ["dir_left", "dir_right", "dir_up", "dir_down", "ollie", "flip", "grab", "grind", "push", "restart", "pause"]  # 割り当てを変えられる動作(§9.1)

var path: String
var data: Dictionary = {}
var broken := false  # 起動した時に読めず、退避して新しく始めた(タイトルに 1 行出す)
var write_failed := false


func _init(p_path: String = PATH) -> void:
	path = p_path
	load_data()


static func defaults() -> Dictionary:
	return {"version": VERSION, "areas_open": 1, "courses": {},
		"settings": {"sfx": B.DEFAULT_SFX, "shake": "full", "flash": true}, "keymap": {}}


## 退避する先(save.json → save.broken.json)。
func broken_path() -> String:
	return path.get_base_dir().path_join(path.get_file().get_basename() + ".broken.json")


func load_data() -> void:
	data = defaults()
	broken = false
	if not FileAccess.file_exists(path):
		return
	var read: Variant = parse(FileAccess.get_file_as_string(path))
	if read != null:
		data = read
		return
	broken = true
	DirAccess.copy_absolute(path, broken_path())
	save_data()


## 保存の文字を決まった形に直す。読めない・辞書でない・version が違う時は null。中の値が変な時は、その値だけ既定に戻す。
static func parse(text: String) -> Variant:
	var j := JSON.new()
	if j.parse(text) != OK or not (j.data is Dictionary):
		return null
	var v: Dictionary = j.data
	if not _is_num(v.get("version")) or int(v["version"]) != VERSION:
		return null
	var out := defaults()
	if _is_num(v.get("areas_open")):
		out["areas_open"] = clampi(int(v["areas_open"]), 1, B.AREAS)
	var cs: Variant = v.get("courses")
	if cs is Dictionary:
		for id: Variant in cs:
			var r: Variant = cs[id]
			if id is String and r is Dictionary and r.get("rank") in RANKS and _is_num(r.get("best")):
				out["courses"][id] = {"best": maxi(int(r["best"]), 0), "rank": r["rank"],
					"stickers": _ints(r.get("stickers")), "tasks": _strs(r.get("tasks"))}
	var se: Variant = v.get("settings")
	if se is Dictionary:
		if _is_num(se.get("sfx")):
			out["settings"]["sfx"] = clampf(float(se["sfx"]), 0.0, 1.0)
		if se.get("shake") in B.SHAKE_LEVELS:
			out["settings"]["shake"] = se["shake"]
		if se.get("flash") is bool:
			out["settings"]["flash"] = se["flash"]
	var km: Variant = v.get("keymap")
	if km is Dictionary:
		for a: Variant in km:
			if a in ACTIONS and _is_num(km[a]) and int(km[a]) > 0:
				out["keymap"][a] = int(km[a])
	return out


static func _is_num(v: Variant) -> bool:
	return v is float or v is int


static func _ints(v: Variant) -> Array:
	var out: Array = []
	if v is Array:
		for x: Variant in v:
			if _is_num(x) and not int(x) in out:
				out.append(int(x))
	out.sort()
	return out


static func _strs(v: Variant) -> Array:
	var out: Array = []
	if v is Array:
		for x: Variant in v:
			if x is String and not x in out:
				out.append(x)
	out.sort()
	return out


func save_data() -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	write_failed = f == null
	if f != null:
		f.store_string(JSON.stringify(data, "  ", false))
		f.close()
	return not write_failed


func best(course_id: String) -> Variant:
	return data["courses"].get(course_id, null)


static func rank_at_least(rank: String, want: String) -> bool:
	return RANKS.find(rank) >= RANKS.find(want)


## コースが開いているか。区域が開いていて、1 つ目か、前のコースで評価 B 以上。
func is_open(area: int, number: int) -> bool:
	if area < 1 or area > areas_open():
		return false
	if number <= 1:
		return true
	var prev: Variant = best("%d-%d" % [area, number - 1])
	return prev is Dictionary and rank_at_least(prev["rank"], OPEN_RANK)


## 走りが終わった時に呼ぶ。result は world.result()({score, rank, stickers, tasks})。最高点・一番の評価は上がった時だけ置き換え、
## ステッカーとお題は走りをまたいで足す。区域の最後のコースで B 以上なら次の区域を開ける。
## {prev(前の記録 か null), new_best(点の更新), opened(この走りで開いたコースの id。無ければ ""), opened_area(開いた区域。無ければ 0)}
func record_course(area: int, number: int, result: Dictionary) -> Dictionary:
	var id := "%d-%d" % [area, number]
	var prev: Variant = best(id)
	var next_was_open := is_open(area, number + 1) if number < B.COURSES_PER_AREA else areas_open() > area
	var now := {"best": int(result["score"]), "rank": str(result["rank"]), "stickers": _ints(result["stickers"]), "tasks": _strs(result["tasks"])}
	var out := {"prev": prev.duplicate(true) if prev is Dictionary else null, "new_best": true, "opened": "", "opened_area": 0}
	if prev is Dictionary:
		out["new_best"] = now["best"] > int(prev["best"])
		now["best"] = maxi(now["best"], int(prev["best"]))
		if not rank_at_least(now["rank"], prev["rank"]):
			now["rank"] = prev["rank"]
		now["stickers"] = _ints(now["stickers"] + prev["stickers"])
		now["tasks"] = _strs(now["tasks"] + prev["tasks"])
	data["courses"][id] = now
	if number >= B.COURSES_PER_AREA and rank_at_least(now["rank"], OPEN_RANK) and area < B.AREAS and areas_open() < area + 1:
		data["areas_open"] = area + 1
		out["opened_area"] = area + 1
	if not next_was_open:
		if number < B.COURSES_PER_AREA and is_open(area, number + 1):
			out["opened"] = "%d-%d" % [area, number + 1]
		elif out["opened_area"] > 0:
			out["opened"] = "%d-1" % (area + 1)
	save_data()
	return out


func areas_open() -> int:
	return int(data["areas_open"])


func settings() -> Dictionary:
	return data["settings"]


## 設定を変えてすぐ書く(FR-17: すぐ効き、保存される。効かせるのは呼んだ側)。
func set_setting(key: String, value: Variant) -> void:
	data["settings"][key] = value
	save_data()


## キーボードの割り当て(動作 → physical_keycode)。書いていない動作は初期のまま(ui/input_setup.gd)。
func keymap() -> Dictionary:
	return data["keymap"]


func set_key(action: String, keycode: int) -> void:
	if keycode <= 0:
		data["keymap"].erase(action)
	else:
		data["keymap"][action] = keycode
	save_data()


func reset_keys() -> void:
	data["keymap"] = {}
	save_data()
