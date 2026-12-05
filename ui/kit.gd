# 画面の色の表。art_src/palette.py の PALETTE と同じ値を持つ(共通 §5.2。tests/test_art.gd が食い違いを見る)。
# 写し元: knock-chain の ui/kit.gd(コミット 242bcba)。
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
