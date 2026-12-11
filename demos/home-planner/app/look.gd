extends RefCounted
## Dolly's look: its ground, its text, one yellow, flat and square; the pen's colours.

const GROUND := Color("262626")
const PANEL := Color("1d1d1c")
const TEXT := Color("e8e3d7")
const YELLOW := Color("f2d45c")
const GREY := Color("77736c")
const LINE := Color("3a3835")
## The pen's colours, by the names the person and the agent use for them.
const PENS := {"red": Color("ff4632"), "blue": Color("3d8bff"), "green": Color("2fc45a")}
const GLASS := Color("8fc6e8")
const FONT_FILES := ["/usr/share/fonts/IosevkaTerm-SemiBold.ttf"]

## Rooms' floors in the plan and in 3D, by their order.
const FLOORS := [Color("3b352c"), Color("2f3a36"), Color("3a3140"), Color("2d3442"), Color("40382b"), Color("33402f")]
## A piece in the plan and the object view: its fill (piece(), faint), its edge, its kind's parts.
const EDGE := Color(YELLOW, 0.75)
const KIND := Color(YELLOW, 0.6)
## Items' colours in 3D, by their names.
const PIECES := [Color("b89c6e"), Color("8ba3a0"), Color("a7867a"), Color("8f9a6b"), Color("9b8fb0"), Color("c2b28c"), Color("7f97b5")]


static func piece(name: String) -> Color:
	return PIECES[absi(name.to_lower().hash()) % PIECES.size()]


static func fill(name: String) -> Color:
	return Color(piece(name), 0.35)


static func pen(name: Variant) -> Color:
	return PENS.get(str(name), PENS["red"])


static func font() -> Font:
	for path: String in FONT_FILES:
		if FileAccess.file_exists(path):
			var file := FontFile.new()
			if file.load_dynamic_font(path) == OK:
				return file
	return ThemeDB.fallback_font
