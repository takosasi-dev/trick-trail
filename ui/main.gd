# Phase 0 の画面: 題名と、Blender で描いた滑る人の 押す・跳ぶ・キックフリップ をシートから読んで並べて動かす(左向きも 1 体)。
# --smoke: 1 秒後に、全員のコマが進んだかを確かめて終わる(進んでいれば SMOKE_OK を出して終了コード 0、でなければ 1)。
# 写し元: knock-chain の ui/main.gd(コミット 242bcba)。
extends Node2D

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const Sprites := preload("res://ui/sprites.gd")
const Actor := preload("res://ui/actor.gd")
const FLOOR_Y := 520.0

var actors: Array = []
var marks_seen := 0


func _ready() -> void:
	_label(S.TITLE, Vector2(0, 90), 64)
	_label(S.SUBTITLE, Vector2(0, 170), 28)
	_label(S.PHASE0_NOTE, Vector2(0, 640), 20)
	var sheet := Sprites.load_sheet("skater")
	if sheet.is_empty():
		_label(S.SHEET_MISSING, Vector2(0, 360), 28)
	else:
		var row := [["push", 1], ["ollie", 1], ["kickflip", 1], ["kickflip", -1]]
		for i in row.size():
			var x := 1280.0 * (i + 1) / (row.size() + 1)
			var a: AnimatedSprite2D = Actor.new()
			a.position = Vector2(x, FLOOR_Y)
			add_child(a)
			a.setup(sheet, row[i][0], row[i][1])
			a.mark.connect(func(_m: String) -> void: marks_seen += 1)
			# 1 回で止まる動き(跳ぶ・キックフリップ)も、見比べられるように最初から繰り返す
			a.animation_finished.connect(func() -> void:
				a.frame = 0
				a.play())
			actors.append(a)
			var text: String = S.ANIM_LABELS[row[i][0]] + (S.LEFT if row[i][1] < 0 else "")
			_label(text, Vector2(x - 640, FLOOR_Y + 24), 22)
	if "--smoke" in OS.get_cmdline_user_args() or "--smoke" in OS.get_cmdline_args():
		get_tree().create_timer(B.SMOKE_SECONDS).timeout.connect(_smoke_end)


func _draw() -> void:
	draw_line(Vector2(80, FLOOR_Y), Vector2(1200, FLOOR_Y), Color(1, 1, 1, 0.25), 2.0)


func _label(text: String, pos: Vector2, size: int) -> void:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.size = Vector2(1280, size * 1.5)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	add_child(l)


func _smoke_end() -> void:
	var moved := actors.filter(func(a: AnimatedSprite2D) -> bool: return a.frames_seen > 0).size()
	var ok := not actors.is_empty() and moved == actors.size()
	print("SMOKE actors=%d moved=%d marks=%d" % [actors.size(), moved, marks_seen])
	if ok:
		print("SMOKE_OK")
	get_tree().quit(0 if ok else 1)
