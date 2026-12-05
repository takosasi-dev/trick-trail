# このプロジェクトで使う Godot の API 名が、この版の ClassDB に実在するかを確かめて印字する(仕様書 §0「推測で書かない」)。
# 実行: python tools/gd.py run res://tools/api_probe.gd   全部あれば API_OK、無ければ MISSING の行と終了コード 1。
# 写し元: knock-chain の tools/api_probe.gd(コミット 242bcba)。調べる名前はこのゲームの物。
extends SceneTree

const METHODS := {
	"SpriteFrames": ["add_animation", "remove_animation", "has_animation", "set_animation_speed", "set_animation_loop",
		"get_animation_loop", "add_frame", "get_frame_count", "get_animation_speed"],
	"AnimatedSprite2D": ["play", "pause", "is_playing"],
			"RegEx": ["create_from_string", "search_all"],
	"SceneTree": ["create_timer", "quit"],
	"OS": ["get_cmdline_user_args", "get_cmdline_args", "get_environment", "has_environment", "get_keycode_string", "is_debug_build"],
	"CanvasItem": ["draw_line", "draw_colored_polygon", "draw_polyline", "draw_string", "draw_string_outline", "queue_redraw", "draw_circle", "draw_rect"],
			"Geometry2D": ["get_closest_point_to_segment"],
			"ShaderMaterial": ["set_shader_parameter"],
	"RenderingServer": ["set_default_clear_color"],
	"Engine": ["get_process_frames"],
	"AudioStreamPlayer": ["play"],
	"ResourceLoader": ["exists"],
	"Time": ["get_ticks_msec", "get_ticks_usec"],
	# Phase 3: 保存・画面・設定・キーの割り当て・字体・smoke
	"AudioServer": ["set_bus_volume_db", "set_bus_mute", "get_bus_volume_db", "is_bus_mute"],
	"DirAccess": ["get_files_at", "copy_absolute", "remove_absolute"],
	"FileAccess": ["get_file_as_string", "open", "store_string", "close", "file_exists"],
	"JSON": ["parse_string", "stringify", "parse"],
	"InputMap": ["add_action", "has_action", "action_add_event", "erase_action", "action_get_events", "action_erase_event", "load_from_project_settings"],
	"Input": ["is_action_pressed", "parse_input_event", "action_press", "action_release"],
	"InputEvent": ["is_action_pressed", "is_echo"],
	"Font": ["get_string_size", "has_char"],
	"Control": ["grab_focus", "has_focus", "add_theme_font_size_override", "add_theme_color_override", "add_theme_constant_override", "get_theme_font", "get_global_rect"],
	"Viewport": ["gui_get_focus_owner", "set_input_as_handled", "push_input"],
	"Range": ["set_value_no_signal"],
	"ProjectSettings": ["get_setting"],
	"Node": ["queue_free", "add_child", "get_children"],
}
const PROPS := {
	"AnimatedSprite2D": ["sprite_frames", "centered", "offset", "flip_h", "frame", "animation"],
	"AtlasTexture": ["atlas", "region"],
	"Shader": ["code"],
	"ShaderMaterial": ["shader"],
		"Node2D": ["position", "rotation"],
	"InputEventKey": ["physical_keycode"],
	"InputEventJoypadButton": ["button_index"],
	"InputEventJoypadMotion": ["axis", "axis_value"],
	"AudioStreamPlayer": ["stream", "pitch_scale", "volume_db"],
	"Theme": ["default_font", "default_font_size"],
	"Label": ["text", "horizontal_alignment", "vertical_alignment", "autowrap_mode"],
	"BaseButton": ["button_pressed", "disabled", "focus_mode"],
	"Button": ["text", "alignment"],
	"Range": ["min_value", "max_value", "step", "value"],
	"Node": ["process_mode"],
	"CanvasItem": ["material", "modulate", "visible"],
	"Control": ["custom_minimum_size", "mouse_filter", "theme", "size"],
	"GridContainer": ["columns"],
	"InputEventAction": ["action", "pressed"],
	"ColorRect": ["color"],
}
const SIGNALS := {
	"AnimatedSprite2D": ["frame_changed", "animation_finished"],
	"CanvasItem": ["draw"],
	"Input": ["joy_connection_changed"],
	"BaseButton": ["pressed", "toggled"],
	"Range": ["value_changed"],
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
