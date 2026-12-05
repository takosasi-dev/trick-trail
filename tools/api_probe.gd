# このプロジェクトで使う Godot の API 名が、この版の ClassDB に実在するかを確かめて印字する(仕様書 §0「推測で書かない」)。
# 実行: python tools/gd.py run res://tools/api_probe.gd   全部あれば API_OK、無ければ MISSING の行と終了コード 1。
# 写し元: knock-chain の tools/api_probe.gd(コミット 242bcba)。調べる名前はこのゲームの物。
extends SceneTree

const METHODS := {
	"SpriteFrames": ["add_animation", "remove_animation", "has_animation", "set_animation_speed", "set_animation_loop",
		"get_animation_loop", "add_frame", "get_frame_count", "get_animation_speed"],
	"AnimatedSprite2D": ["play", "pause", "is_playing"],
	"FileAccess": ["get_file_as_string", "open", "store_string", "close"],
	"JSON": ["parse_string", "stringify"],
	"RegEx": ["create_from_string", "search_all"],
	"SceneTree": ["create_timer", "quit"],
	"OS": ["get_cmdline_user_args", "get_cmdline_args", "get_environment", "has_environment"],
	"CanvasItem": ["draw_line", "draw_colored_polygon", "draw_polyline", "draw_string", "draw_string_outline", "queue_redraw", "draw_circle", "draw_rect"],
	"Font": ["get_string_size"],
	"DirAccess": ["get_files_at"],
	"Geometry2D": ["get_closest_point_to_segment"],
	"InputMap": ["add_action", "has_action", "action_add_event"],
	"Input": ["is_action_pressed"],
	"ShaderMaterial": ["set_shader_parameter"],
	"RenderingServer": ["set_default_clear_color"],
	"Engine": ["get_process_frames"],
	"AudioStreamPlayer": ["play"],
	"ResourceLoader": ["exists"],
	"Time": ["get_ticks_msec", "get_ticks_usec"],
}
const PROPS := {
	"AnimatedSprite2D": ["sprite_frames", "centered", "offset", "flip_h", "frame", "animation"],
	"AtlasTexture": ["atlas", "region"],
	"Shader": ["code"],
	"ShaderMaterial": ["shader"],
	"CanvasItem": ["material", "modulate"],
	"Node2D": ["position", "rotation"],
	"InputEventKey": ["physical_keycode"],
	"InputEventJoypadButton": ["button_index"],
	"InputEventJoypadMotion": ["axis", "axis_value"],
	"AudioStreamPlayer": ["stream", "pitch_scale", "volume_db"],
}
const SIGNALS := {
	"AnimatedSprite2D": ["frame_changed", "animation_finished"],
	"CanvasItem": ["draw"],
}


func _initialize() -> void:
	var missing := 0
	for cls: String in METHODS:
		for m: String in METHODS[cls]:
			if not ClassDB.class_has_method(cls, m):
				print("MISSING method %s.%s" % [cls, m])
				missing += 1
	for cls: String in PROPS:
		var names := ClassDB.class_get_property_list(cls).map(func(p: Dictionary) -> String: return p["name"])
		for p: String in PROPS[cls]:
			if not p in names:
				print("MISSING property %s.%s" % [cls, p])
				missing += 1
	for cls: String in SIGNALS:
		for s: String in SIGNALS[cls]:
			if not ClassDB.class_has_signal(cls, s):
				print("MISSING signal %s.%s" % [cls, s])
				missing += 1
	print("Godot %s" % Engine.get_version_info()["string"])
	if missing == 0:
		print("API_OK")
	quit(1 if missing else 0)
