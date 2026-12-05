# 画面の色の表。art_src/palette.py の PALETTE と同じ値を持つ(共通 §5.2。tests/test_art.gd が食い違いを見る)。
# 写し元: knock-chain の ui/kit.gd(コミット 242bcba)。メニューの部品(Phase 3)は parry-storm の ui/kit.gd(コミット 1c0a1b5)。
extends RefCounted

const PALETTE := {
	"skin": "#E9B48F",
	"hair": "#2E2433",
	"hoodie": "#F0892E",
	"pants": "#355C7D",
	"shoe": "#EDE6D6",
	"grip": "#2B2A33",
	"deck": "#2BB3A3",
	"truck": "#A9B1BA",
	"wheel": "#F3E7C4",
	"line": "#1A1420",
	"eye": "#1A1420",
}

# 画面だけの色(地面・字)。地面の絵は Phase 4〜5(FR-20)。それまでは折れ線を塗るだけ
const C_SKY := Color("#2E2A3A")
const C_GROUND := Color("#4A4458")
const C_GROUND_TOP := Color("#B8AFC9")
const C_GROUND_MARK := Color("#5C556C")
const C_TEXT := Color("#F6F1E7")
const C_DIM := Color("#B8AFC9")
const C_LINE := Color("#1A1420")
const C_BANK := Color("#F4D23C")
const C_BAIL := Color("#E8553D")
const C_RAIL := Color("#D9DEE6")
const C_RAIL_POST := Color("#7D8594")
const C_STICKER := Color("#F05A9B")
const C_REPEAT := Color("#8F879E")  # くり返しで減った技(FR-10)
const C_BALANCE_OK := Color("#6CCB7A")


static func color(key: String) -> Color:
	return Color(PALETTE[key])


# ---------- メニューの画面(Phase 3)。写し元: parry-storm の ui/kit.gd(コミット 1c0a1b5) ----------

const C_BG := Color("#1F1B29")
const C_WARN := Color("#F4D23C")
const C_ACCENT := Color("#6FD3E0")
const FONT := "res://assets/fonts/NotoSansJP-Subset.ttf"  # 同梱の字体(tools/subset_font.py で strings.gd などの字に絞る)
static var _font: Font = null
static var _theme: Theme = null


## 画面の字体。project.godot の gui/theme/custom_font と同じ物(_draw で字を描く時に使う)。
static func font() -> Font:
	if _font == null:
		_font = load(FONT) if ResourceLoader.exists(FONT) else ThemeDB.fallback_font
	return _font


## 画面(メニュー)の Theme: 同梱の字体と、読める大きさの既定の字の大きさ。
static func theme() -> Theme:
	if _theme == null:
		_theme = Theme.new()
		_theme.default_font = font()
		_theme.default_font_size = 26
	return _theme


## メニューの画面の土台: 1280×720 を覆う Control に Theme を付ける。bg が透明でなければ塗る。
static func fill(c: Control, bg: Color = C_BG) -> void:
	c.position = Vector2.ZERO
	c.size = Vector2(1280, 720)
	c.theme = theme()
	if bg.a > 0.0:
		var r := ColorRect.new()
		r.color = bg
		r.size = c.size
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(r)


## 縦に並べるボタンの箱。pos は左上、width は幅。
static func menu(parent: Node, pos: Vector2, width: float) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.position = pos
	box.size = Vector2(width, 0)
	box.add_theme_constant_override("separation", 12)
	parent.add_child(box)
	return box


static func button(parent: Node, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


## ゲームパッドでメニューを押せるようにする: ui_accept に A、ui_cancel に B を足す(Godot 4.7 の既定には無い)。何度呼んでも 1 つずつ。
static func add_pad_menu_keys() -> void:
	for pair: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var has := InputMap.action_get_events(pair[0]).any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton and e.button_index == pair[1])
		if not has:
			var e := InputEventJoypadButton.new()
			e.button_index = pair[1]
			InputMap.action_add_event(pair[0], e)


## 動作の今のキーボードのキーの名前(無ければ "-")。
static func key_name(action: String) -> String:
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventKey:
			return OS.get_keycode_string((e as InputEventKey).physical_keycode)
	return "-"


## 横幅 1280 の中で揃える文字。align は HORIZONTAL_ALIGNMENT_*。
static func label(parent: Node, text: String, pos: Vector2, font_size: int, col: Color = C_TEXT,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER, width: float = 1280.0) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.size = Vector2(width, font_size * 1.5)
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l
