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


static func color(key: String) -> Color:
	return Color(PALETTE[key])
