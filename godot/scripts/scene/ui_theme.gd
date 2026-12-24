class_name UiTheme
## The web game's "Bubble Pop" look (src/ui/base.css): its colours, its two fonts and its rounded, ink-rimmed panels
## with a solid drop under them. Sizes are the web game's CSS pixels times PX (the screen is 720 wide in Godot's
## units, a phone's is about 360 CSS pixels).

const PX := 2.0

const INK := Color("#0e5f73")
const NAVY := Color("#17324d")
const SOFT := Color("#3d5a6c")
const AQUA := Color("#22c3c9")
const PINK := Color("#ff5fa8")
const PINK_DEEP := Color("#c93a80")
const SUN := Color("#ffd24a")
const SUN_DEEP := Color("#c98a00")
const MINT := Color("#7ee0c3")
const SKY := Color("#c9f5f6")
const WHITE := Color.WHITE
## The green note the interface draws money with.
const NOTE := Color("#5cc977")
const NOTE_DARK := Color("#2f9e57")

## Pretends the screen has these unsafe edges (screen units: left, top, right, bottom), for pictures on a computer.
static var pretend_edges := Vector4.ZERO
static var display: FontFile = load("res://fonts/lilita-one.woff2")
static var body: FontFile = load("res://fonts/nunito-900.woff2")


## A rounded panel: `fill` inside an ink rim `rim` CSS px wide, with a solid ink drop `drop` px under it.
static func panel(fill: Color, radius := 20.0, rim := 3.0, drop := 4.0, border := INK) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(int(radius * PX))
	box.set_border_width_all(int(rim * PX))
	box.border_color = border
	box.shadow_color = border if drop > 0.0 else Color.TRANSPARENT
	box.shadow_size = 0
	box.shadow_offset = Vector2(0, drop * PX)
	box.anti_aliasing = true
	return box


## A label in the display font (Lilita One) or the body font (Nunito Black), `size` CSS px, with an ink outline if
## `outline` > 0.
static func label(text: String, size: float, colour: Color, display_font := true, outline := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", display if display_font else body)
	l.add_theme_font_size_override("font_size", int(size * PX))
	l.add_theme_color_override("font_color", colour)
	if outline > 0.0:
		l.add_theme_constant_override("outline_size", int(outline * PX * 2))
		l.add_theme_color_override("font_outline_color", INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## How wide words come out on one line (CSS px), whether or not they're on screen yet (a control doesn't know its font
## until it is).
static func width(text: String, size: float, display_font := true) -> float:
	return (display if display_font else body).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(size * PX)).x / PX


## The part of a `view` (screen units) clear of the screen's cut-outs: the camera hole, the status bar, round corners.
static func clear_area(view: Vector2) -> Rect2:
	var edges := pretend_edges
	var safe := DisplayServer.get_display_safe_area()
	var window := DisplayServer.window_get_size()
	if OS.has_feature("mobile") and window.x > 0 and window.y > 0 and safe.size.x > 0 and safe.size.y > 0:
		var k := view / Vector2(window)
		edges = Vector4(maxf(0.0, safe.position.x * k.x), maxf(0.0, safe.position.y * k.y), maxf(0.0, (window.x - safe.end.x) * k.x), maxf(0.0, (window.y - safe.end.y) * k.y))
	return Rect2(edges.x, edges.y, view.x - edges.x - edges.z, view.y - edges.y - edges.w)
