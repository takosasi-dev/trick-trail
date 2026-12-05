# シートの絵を足元の点で立たせる AnimatedSprite2D。ノードの位置 = 足元、回転の中心も足元。左向きは flip_h(足元の点も左右を返す)。
# 繰り返す動きは絵の時計で流し(show_loop)、技・転ぶなど core の時間に合わせる動きはコマを直に置く(show_frame)。白い光は材質で塗る。
# 写し元: knock-chain の ui/actor.gd(コミット 39fae28)。コマを直に置く口と白い光を足した。
extends AnimatedSprite2D

signal mark(name: String)

# fragment の COLOR は絵の色(TEXTURE)が掛かった後の色。白へ寄せるだけ。材質は光っている間だけ付ける(普段の絵はこれを通らない)
const FLASH_SHADER := "shader_type canvas_item;\nuniform float flash = 0.0;\nvoid fragment() {\n\tCOLOR = vec4(mix(COLOR.rgb, vec3(1.0), flash), COLOR.a);\n}\n"

var sheet: Dictionary = {}
var frames_seen := 0  # コマが切り替わった回数(--smoke で「動いた」を確かめる)
var _flash_mat: ShaderMaterial


func setup(data: Dictionary, anim: String, facing: int = 1) -> void:
	sheet = data
	sprite_frames = data["frames"]
	centered = false
	scale = Vector2.ONE * float(data["scale"])
	flip_h = facing < 0
	var sh := Shader.new()
	sh.code = FLASH_SHADER
	_flash_mat = ShaderMaterial.new()
	_flash_mat.shader = sh
	frame_changed.connect(_on_frame_changed)
	play(anim)
	_place()


## 繰り返す動き(普段・押す・空中)。同じ動きなら流し続ける。
func show_loop(anim: String, facing: int) -> void:
	flip_h = facing < 0
	if anim != animation or not is_playing():
		play(anim)
	_place()


## コマを直に置く(core の時間に合わせる動き)。index はコマの数の中に丸める。
func show_frame(anim: String, facing: int, index: int) -> void:
	flip_h = facing < 0
	if anim != animation or is_playing():
		play(anim)
		pause()
	frame = clampi(index, 0, sprite_frames.get_frame_count(anim) - 1)
	_place()


func set_flash(amount: float) -> void:
	_flash_mat.set_shader_parameter("flash", amount)
	material = _flash_mat if amount > 0.0 else null


func _on_frame_changed() -> void:
	frames_seen += 1
	_place()
	for m: String in sheet["marks"][animation][frame]:
		mark.emit(m)


func _place() -> void:
	var pivot: Vector2 = sheet["pivots"][animation][frame]
	var size: Vector2 = sheet["size"][animation][frame]
	offset = Vector2(-(size.x - pivot.x) if flip_h else -pivot.x, -pivot.y)
