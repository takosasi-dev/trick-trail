# コース(data/courses/<id>.json、§9.4)と技の一覧(data/tricks.json、§9.7)の読み込みと検査。検査で落ちた物は理由を返して使わない(§10)。
# 地面は「x の順・隣の線は同じ x で始まる・縦の区間なし」。手すりは x の順で地面より上。ステッカーは 5 枚、お題は 2 つで参照先がある、点の 3 段は小さい順。
extends RefCounted

const Ground := preload("res://core/ground.gd")
const STICKERS := 5  # ステッカーの数(§9.4)
const TASKS := 2  # お題の数(§3)
const TASK_KINDS := ["grind_full", "combo_count"]

const DIR := "res://data/courses"
const TRICKS_PATH := "res://data/tricks.json"
const KINDS := ["flip", "grab", "grind", "manual", "spin"]
const DIRS := {  # 技の種類ごとに使える方向。none は方向なし(手すりで上下を押さずに乗った時)
	"flip": ["left", "right", "up", "down"], "grab": ["left", "right", "up", "down"],
	"grind": ["none", "up", "down"], "manual": ["up", "down"], "spin": ["front", "back"],
}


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
	if not _is_num(c.get("time_seconds")) or float(c["time_seconds"]) < 0.0 or float(c["time_seconds"]) != floorf(float(c["time_seconds"])):
		e.append("time_seconds が 0 以上の整数でない(0 は制限時間なし。練習の公園)")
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
	if e.is_empty():
		e.append_array(_validate_parts(c))
	var secs: Variant = c.get("sections", [])
	if typeof(secs) != TYPE_ARRAY or not secs.all(_is_num):
		e.append("sections が数の列でない")
	elif e.is_empty():
		for i in secs.size():
			if float(secs[i]) <= float(g[0][0][0]) or float(secs[i]) >= float(g[-1][-1][0]) or (i > 0 and float(secs[i]) <= float(secs[i - 1])):
				e.append("sections[%d] がコースの外か、x の順でない" % i)
	return e


## 手すり・ステッカー・目標(地面が正しい時だけ呼ぶ)。
static func _validate_parts(c: Dictionary) -> Array:
	var e: Array = []
	var gr := Ground.new(c["ground"])
	var rail_ids := {}
	var rails: Variant = c.get("rails", [])
	if typeof(rails) != TYPE_ARRAY:
		return ["rails が列でない"]
	for i in rails.size():
		var r: Variant = rails[i]
		if typeof(r) != TYPE_DICTIONARY or typeof(r.get("id")) != TYPE_STRING or rail_ids.has(r["id"]):
			e.append("rails[%d] の id が無いか重なっている" % i)
			continue
		rail_ids[r["id"]] = true
		var pts: Variant = r.get("points")
		if typeof(pts) != TYPE_ARRAY or pts.size() < 2 or not pts.all(_is_point):
			e.append("手すり %s の points が 2 点以上の [x, y] の列でない" % r["id"])
			continue
		for k in pts.size():
			if k > 0 and float(pts[k][0]) <= float(pts[k - 1][0]):
				e.append("手すり %s の点 %d が x の順でない" % [r["id"], k])
			var sf := gr.surface(float(pts[k][0]))
			if sf.is_empty() or float(pts[k][1]) >= float(sf["y"]):
				e.append("手すり %s の点 %d が地面より上でない" % [r["id"], k])
	var st: Variant = c.get("stickers")
	if typeof(st) != TYPE_ARRAY or st.size() != STICKERS:
		e.append("stickers が %d 枚でない" % STICKERS)
	else:
		var ids := {}
		for s: Variant in st:
			if typeof(s) != TYPE_DICTIONARY or not _is_num(s.get("id")) or ids.has(int(s["id"])) or not _is_point(s.get("pos")):
				e.append("ステッカーの id か pos が無いか、id が重なっている: %s" % [s])
				continue
			ids[int(s["id"])] = true
			if gr.surface(float(s["pos"][0])).is_empty():
				e.append("ステッカー %d がコースの外" % int(s["id"]))
	var g: Variant = c.get("goals")
	if typeof(g) != TYPE_DICTIONARY:
		e.append("goals が無い")
		return e
	var sc: Variant = g.get("scores")
	if typeof(sc) != TYPE_ARRAY or sc.size() != 3 or not sc.all(_is_num) or not (0 < int(sc[0]) and int(sc[0]) < int(sc[1]) and int(sc[1]) < int(sc[2])):
		e.append("goals.scores が 正の数 3 つの小さい順でない")
	var tasks: Variant = g.get("tasks")
	if typeof(tasks) != TYPE_ARRAY or tasks.size() != TASKS:
		e.append("goals.tasks が %d つでない" % TASKS)
		return e
	var tids := {}
	for t: Variant in tasks:
		if typeof(t) != TYPE_DICTIONARY or typeof(t.get("id")) != TYPE_STRING or tids.has(t["id"]) or t["id"] in ["score1", "score2", "score3", "stickers"]:
			e.append("お題の id が無いか重なっている: %s" % [t])
			continue
		tids[t["id"]] = true
		match t.get("kind"):
			"grind_full":
				if not rail_ids.has(t.get("rail")):
					e.append("お題 %s の手すり %s が無い" % [t["id"], t.get("rail")])
			"combo_count":
				if not _is_num(t.get("count")) or int(t["count"]) < 2:
					e.append("お題 %s の count が 2 以上の数でない" % t["id"])
			_:
				e.append("お題 %s の kind が知らない物: %s" % [t["id"], t.get("kind")])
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
		var kind: Variant = t.get("kind")
		if not kind in KINDS:
			e.append("%s の kind が知らない物: %s" % [n, kind])
		elif not t.get("dir") in DIRS[kind]:
			e.append("%s の dir がこの kind で使えない: %s" % [n, t.get("dir")])
		var slot := "%s/%s" % [t.get("kind"), t.get("dir")]
		if slots.has(slot):
			e.append("%s: 同じ種類と方向の技が 2 つ(%s)" % [n, slot])
		slots[slot] = true
		if str(t.get("label", "")).is_empty():
			e.append("%s の label が無い" % n)
		if not _is_num(t.get("points")) or int(t["points"]) <= 0:
			e.append("%s の points が正の数でない" % n)
		if kind == "flip" and (not _is_num(t.get("ticks")) or int(t["ticks"]) <= 0):
			e.append("%s の ticks が正の数でない" % n)
		if kind == "grab" and (not _is_num(t.get("ticks_min")) or int(t["ticks_min"]) <= 0):
			e.append("%s の ticks_min が正の数でない" % n)
		if kind in ["grab", "grind", "manual"] and (not _is_num(t.get("points_per_sec")) or float(t["points_per_sec"]) < 0.0):
			e.append("%s の points_per_sec が 0 以上の数でない" % n)
	return e
