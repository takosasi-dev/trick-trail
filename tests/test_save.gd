# 保存のテスト(save/save_store.gd): 無い時は既定・壊れた save.json は save.broken.json に退避して新しく始める(共通 §3・§10)・
# 最高点と一番の評価は上がった時だけ・ステッカーとお題は走りをまたいで足す・B 以上で次のコース、区域の 4 つ目で次の区域が開く(§9.9・FR-13)・設定とキーが残る。
# 写し元: parry-storm の tests/test_save.gd(コミット 1c0a1b5)の形。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const Save := preload("res://save/save_store.gd")

const PATH := "user://test_save.json"


func _clean() -> void:
	for p: String in [PATH, "user://test_save.broken.json"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _write(text: String) -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(text)
	f.close()


static func res(score: int, rank: String, stickers: Array = [], tasks: Array = []) -> Dictionary:
	return {"score": score, "rank": rank, "stickers": stickers, "tasks": tasks}


func test_missing_file_starts_with_defaults() -> bool:
	_clean()
	var s := Save.new(PATH)
	eq(s.data, Save.defaults(), "既定")
	ok(not s.broken, "壊れていない")
	ok(not FileAccess.file_exists(PATH), "読むだけでは書かない")
	ok(s.is_open(1, 1), "1-1 は最初から開いている")
	ok(not s.is_open(1, 2), "1-2 はまだ")
	ok(not s.is_open(2, 1), "区域 2 はまだ")
	_clean()
	return true


func test_broken_save_is_moved_aside_and_new_one_starts() -> bool:
	for text: String in ["{ これは json でない", "[1, 2]", "{\"version\": 99, \"areas_open\": 4}", ""]:
		_clean()
		_write(text)
		var s := Save.new(PATH)
		ok(s.broken, "壊れていると分かる: %s" % text)
		eq(s.broken_path(), "user://test_save.broken.json", "退避先の名前")
		ok(FileAccess.file_exists(s.broken_path()), "save.broken.json ができる")
		eq(FileAccess.get_file_as_string(s.broken_path()), text, "退避した物は元のまま")
		eq(Save.parse(FileAccess.get_file_as_string(PATH)), Save.defaults(), "新しい save.json は既定の形で読める")
		eq(s.areas_open(), 1, "新しく始まる")
	_clean()
	return true


func test_bad_values_fall_back_one_by_one() -> bool:
	_clean()
	_write(JSON.stringify({"version": 1, "areas_open": 9,
		"courses": {"1-1": {"best": 100, "rank": "Z"}, "1-2": {"best": 3000, "rank": "A", "stickers": [3, 1, "x", 3], "tasks": ["t", 5]}},
		"settings": {"sfx": 3, "shake": "big", "flash": "yes"}, "keymap": {"ollie": 75, "dance": 70, "flip": -1}}))
	var s := Save.new(PATH)
	ok(not s.broken, "形は読める")
	eq(s.areas_open(), B.AREAS, "区域は上限まで")
	eq(s.data["courses"].keys(), ["1-2"], "知らない評価の記録は捨てる")
	eq(s.best("1-2"), {"best": 3000, "rank": "A", "stickers": [1, 3], "tasks": ["t"]}, "ステッカーとお題の変な値は捨てる")
	eq(s.settings(), {"sfx": 1.0, "shake": "full", "flash": true}, "変な設定は既定に戻す(音量は切る)")
	eq(s.keymap(), {"ollie": 75}, "知らない動作と変な値は捨てる")
	_clean()
	return true


func test_best_score_rank_and_goals_merge() -> bool:
	_clean()
	var s := Save.new(PATH)
	var r := s.record_course(1, 2, res(5000, "B", [1, 2], ["a"]))
	ok(r["new_best"] and r["prev"] == null, "初めては最高")
	r = s.record_course(1, 2, res(3000, "C", [3], ["b"]))
	ok(not r["new_best"], "点が下なら更新でない")
	eq(s.best("1-2"), {"best": 5000, "rank": "B", "stickers": [1, 2, 3], "tasks": ["a", "b"]}, "最高と評価は残し、ステッカーとお題は足す")
	r = s.record_course(1, 2, res(4000, "A"))
	eq(s.best("1-2")["rank"], "A", "評価は上がった時だけ置き換える(点は下でも)")
	eq(s.best("1-2")["best"], 5000, "最高点はそのまま")
	eq(Save.new(PATH).best("1-2"), s.best("1-2"), "読み直しても残る")
	_clean()
	return true


func test_unlock_next_course_and_area() -> bool:
	_clean()
	var s := Save.new(PATH)
	var r := s.record_course(1, 1, res(500, "C"))
	eq(r["opened"], "", "C では次が開かない(§9.9)")
	ok(not s.is_open(1, 2), "1-2 は閉じたまま")
	r = s.record_course(1, 1, res(1500, "B"))
	eq(r["opened"], "1-2", "B で 1-2 が開く")
	r = s.record_course(1, 1, res(15000, "S"))
	eq(r["opened"], "", "もう開いている物は開いたと言わない")
	s.record_course(1, 2, res(5000, "A"))
	s.record_course(1, 3, res(5000, "B"))
	ok(s.is_open(1, 4), "1-4 が開く")
	r = s.record_course(1, 4, res(100, "C"))
	eq(r["opened_area"], 0, "4 つ目が C では区域は開かない")
	r = s.record_course(1, 4, res(9000, "B"))
	eq(r["opened_area"], 2, "4 つ目で B 以上なら区域 2")
	eq(r["opened"], "2-1", "区域 2 の 1 つ目")
	ok(s.is_open(2, 1), "2-1 が開く")
	eq(Save.new(PATH).areas_open(), 2, "読み直しても開いている")
	s.data["areas_open"] = 4
	eq(s.record_course(4, 4, res(9000, "S"))["opened_area"], 0, "区域 4 の先は無い")
	eq(s.areas_open(), 4, "区域の数を超えない")
	_clean()
	return true


func test_settings_and_keys_persist() -> bool:
	_clean()
	var s := Save.new(PATH)
	s.set_setting("shake", "off")
	s.set_setting("flash", false)
	s.set_setting("sfx", 0.3)
	s.set_key("flip", KEY_U)
	var t := Save.new(PATH)
	eq(t.settings(), {"sfx": 0.3, "shake": "off", "flash": false}, "設定が残る")
	eq(t.keymap(), {"flip": KEY_U}, "割り当てが残る")
	t.reset_keys()
	eq(Save.new(PATH).keymap(), {}, "初期に戻す")
	_clean()
	return true
