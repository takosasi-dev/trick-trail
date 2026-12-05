# 入力の記録(data/replays/<コース>.json)を、step() 1 回ごとの入力の列に広げる。テストと --smoke が使う。
# 記録の形: {"version": 1, "course": "1-1", "seed": 1, "inputs": [[回数, "文字"], ...]}。文字は L 左・R 右・U 上・D 下・O 跳ぶ・F 回す・G つかむ・N 手すり・P 押す・X 区間のやり直し。
# 回数は step() を呼ぶ回数(ヒットストップの間の step も 1 回に数える)。
extends RefCounted

const DIR := "res://data/replays"


static func input_of(keys: String) -> Dictionary:
	return {"x": (1 if "R" in keys else 0) - (1 if "L" in keys else 0), "y": (1 if "D" in keys else 0) - (1 if "U" in keys else 0),
		"ollie": "O" in keys, "flip": "F" in keys, "grab": "G" in keys, "grind": "N" in keys, "push": "P" in keys, "restart": "X" in keys}


static func keys_of(inp: Dictionary) -> String:
	var k := ""
	k += "L" if int(inp["x"]) < 0 else ("R" if int(inp["x"]) > 0 else "")
	k += "U" if int(inp["y"]) < 0 else ("D" if int(inp["y"]) > 0 else "")
	k += "O" if inp["ollie"] else ""
	k += "F" if inp["flip"] else ""
	k += "G" if inp.get("grab", false) else ""
	k += "N" if inp.get("grind", false) else ""
	k += "P" if inp["push"] else ""
	k += "X" if inp.get("restart", false) else ""
	return k


static func expand(segments: Array) -> Array:
	var out: Array = []
	for seg: Array in segments:
		var one := input_of(str(seg[1]))
		for i in int(seg[0]):
			out.append(one)
	return out


## 入力の列を [[回数, 文字], ...] に縮める。
static func compress(inputs: Array) -> Array:
	var out: Array = []
	for inp: Dictionary in inputs:
		var k := keys_of(inp)
		if not out.is_empty() and out[-1][1] == k:
			out[-1][0] += 1
		else:
			out.append([1, k])
	return out


## 読めなければ空の辞書。
static func load_replay(id: String) -> Dictionary:
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join(id + ".json")))
	if typeof(doc) != TYPE_DICTIONARY or int(doc.get("version", 0)) != 1:
		return {}
	return doc
