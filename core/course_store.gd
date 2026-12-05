# コース(data/courses/<id>.json、§9.4)と技の一覧(data/tricks.json、§9.7)の読み込みと検査。検査で落ちた物は理由を返して使わない(§10)。
# Phase 1 の検査は地面・出発点・区間の始まり(sections)だけ(手すり・ステッカー 5 枚・お題の参照は Phase 2)。地面は「x の順・隣の線は同じ x で始まる・縦の区間なし」。
extends RefCounted

const DIR := "res://data/courses"
const TRICKS_PATH := "res://data/tricks.json"
const KINDS := ["flip", "grab", "grind", "manual", "spin"]
const DIRS := ["left", "right", "up", "down", "front", "back"]


static func list_ids() -> Array:
	var ids: Array = Array(DirAccess.get_files_at(DIR)).filter(func(f: String) -> bool: return f.ends_with(".json")).map(
		func(f: String) -> String: return f.get_basename())
	ids.sort()
	return ids


static func _read(path: String) -> Variant:
	var text := FileAccess.get_file_as_string(path)
	return null if text.is_empty() else JSON.parse_string(text)


## {course, errors}。errors が空でなければ course は使わない。
static func load_course(id: String) -> Dictionary:
	var doc: Variant = _read(DIR.path_join(id + ".json"))
	if typeof(doc) != TYPE_DICTIONARY:
		return {"course": {}, "errors": ["%s: json として読めない" % id]}
	var errors := validate_course(doc)
	if errors.is_empty() and doc["id"] != id:
		errors.append("%s: 中の id が %s(ファイルの名前と違う)" % [id, doc["id"]])
	return {"course": doc, "errors": errors}


## {tricks: Array, errors}
static func load_tricks() -> Dictionary:
	var doc: Variant = _read(TRICKS_PATH)
	if typeof(doc) != TYPE_DICTIONARY:
		return {"tricks": [], "errors": ["tricks.json: json として読めない"]}
	var errors := validate_tricks(doc)
	return {"tricks": doc["tricks"] if errors.is_empty() else [], "errors": errors}


static func _is_num(x: Variant) -> bool:
	return typeof(x) == TYPE_FLOAT or typeof(x) == TYPE_INT


static func _is_point(p: Variant) -> bool:
	return typeof(p) == TYPE_ARRAY and p.size() == 2 and _is_num(p[0]) and _is_num(p[1])


static func validate_course(c: Dictionary) -> Array:
	var e: Array = []
	if int(c.get("version", 0)) != 1:
		e.append("version が 1 でない")
	if typeof(c.get("id")) != TYPE_STRING:
		e.append("id が無い")
	var g: Variant = c.get("ground")
	if typeof(g) != TYPE_ARRAY or g.is_empty():
		e.append("ground が無い")
		return e
	var prev_end: Variant = null
	for i in g.size():
		var line: Variant = g[i]
		if typeof(line) != TYPE_ARRAY or line.size() < 2 or not line.all(_is_point):
			e.append("ground[%d] が 2 点以上の [x, y] の列でない" % i)
			return e
		for k in line.size() - 1:
			if float(line[k + 1][0]) <= float(line[k][0]):
				e.append("ground[%d] の点 %d→%d が x の順でない(縦の区間も不可)" % [i, k, k + 1])
		if prev_end != null and float(line[0][0]) != float(prev_end[0]):
			e.append("ground[%d] の始まりの x が前の線の終わりの x と違う(地面の無い所ができる)" % i)
		prev_end = line[-1]
	if not _is_point(c.get("start")):
		e.append("start が [x, y] でない")
	elif e.is_empty():
		var x0 := float(g[0][0][0])
		var x1 := float(g[-1][-1][0])
		var st: Array = c["start"]
		if float(st[0]) <= x0 or float(st[0]) >= x1:
			e.append("start がコースの外")
	var secs: Variant = c.get("sections", [])
	if typeof(secs) != TYPE_ARRAY or not secs.all(_is_num):
		e.append("sections が数の列でない")
	elif e.is_empty():
		for i in secs.size():
			if float(secs[i]) <= float(g[0][0][0]) or float(secs[i]) >= float(g[-1][-1][0]) or (i > 0 and float(secs[i]) <= float(secs[i - 1])):
				e.append("sections[%d] がコースの外か、x の順でない" % i)
	return e


static func validate_tricks(doc: Dictionary) -> Array:
	var e: Array = []
	if int(doc.get("version", 0)) != 1:
		e.append("version が 1 でない")
	if typeof(doc.get("tricks")) != TYPE_ARRAY or doc["tricks"].is_empty():
		e.append("tricks が無い")
		return e
	var names := {}
	var slots := {}
	for t: Variant in doc["tricks"]:
		if typeof(t) != TYPE_DICTIONARY:
			e.append("技が辞書でない")
			continue
		var n: String = str(t.get("name", ""))
		if n.is_empty() or names.has(n):
			e.append("名前が無いか重なっている: %s" % n)
		names[n] = true
		if not t.get("kind") in KINDS:
			e.append("%s の kind が知らない物: %s" % [n, t.get("kind")])
		if not t.get("dir") in DIRS:
			e.append("%s の dir が知らない物: %s" % [n, t.get("dir")])
		var slot := "%s/%s" % [t.get("kind"), t.get("dir")]
		if slots.has(slot):
			e.append("%s: 同じ種類と方向の技が 2 つ(%s)" % [n, slot])
		slots[slot] = true
		if str(t.get("label", "")).is_empty():
			e.append("%s の label が無い" % n)
		if not _is_num(t.get("points")) or int(t["points"]) <= 0:
			e.append("%s の points が正の数でない" % n)
		if t.get("kind") == "flip" and (not _is_num(t.get("ticks")) or int(t["ticks"]) <= 0):
			e.append("%s の ticks が正の数でない" % n)
	return e
