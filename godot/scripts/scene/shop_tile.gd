class_name ShopTile
extends PanelContainer
## One thing on the shop's shelves (the web game's src/ui/shopPanel.ts `tileFace`, and its looks in src/ui/meta.css): its
## picture in a circle, its name, what it does while worn, and its price or a tag saying it's the player's. The rarer
## it is, the richer its colours.

signal tapped

const PICTURES := "res://exported/shop/%s.png"
## Each rarity's edge, the drop under it, its face and the circle behind the picture.
const COLOURS := {
	"common": ["#0e5f73", "#0e5f73", "#ffffff", "#eef4f6"],
	"rare": ["#2f80d1", "#1d5d9e", "#e3f1ff", "#c8e3ff"],
	"epic": ["#8a4fd8", "#5e2fa3", "#f3e9ff", "#e2cdfb"],
	"legendary": ["#e0a800", "#a87a00", "#fff5d6", "#ffe7a0"],
}
## The classic brand's polo colour (art/blender/kenney_staff.py).
const CLASSIC_POLO := "#22c3c9"
const CLASSIC_VEHICLE := "#3f7a5a"
const LINE := "stroke=\"#000000\" stroke-opacity=\"0.25\" stroke-width=\"1\""
const SUIT := "<path d=\"M7 38V15q0-6 7-8l6 5 6-5q7 2 7 8v23z\" fill=\"{suit}\" %s/><path d=\"M14 7l6 15 6-15-6 5z\" fill=\"{shirt}\"/><path d=\"M18.6 12h2.8l1.3 12-2.7 3.4-2.7-3.4z\" fill=\"{tie}\"/><path d=\"M14 7l3 12 3-7M26 7l-3 12-3-7\" fill=\"none\" stroke=\"#000000\" stroke-opacity=\"0.28\" stroke-width=\"1.2\"/>" % LINE
const POLO := "<path d=\"M13 6l-9 6 4 7 4-2v19h16V17l4 2 4-7-9-6q-3 4-7 4t-7-4z\" fill=\"{main}\" %s/><path d=\"M13 6q3 4 7 4t7-4l-3-1q-4 3-8 0z\" fill=\"#f6f8fb\"/><rect x=\"12\" y=\"29\" width=\"16\" height=\"4\" fill=\"{stripe}\"/><circle cx=\"24\" cy=\"16\" r=\"2\" fill=\"#f6f8fb\"/>" % LINE
## "Nothing": a ring with a line through it, for the tile that takes a hat or a trail off.
const NONE := "<circle cx=\"20\" cy=\"20\" r=\"12\" fill=\"none\" stroke=\"#9fb3bd\" stroke-width=\"4\"/><path d=\"M11.5 28.5l17-17\" stroke=\"#9fb3bd\" stroke-width=\"4\" stroke-linecap=\"round\"/>"

## What's in it, top to bottom, and the corners' badges over it.
var _column := VBoxContainer.new()
var _over := Control.new()
var _wide: float


## `wide`: the tile's width, CSS px; `dashed` marks a set's reward (a fainter edge).
func _init(rarity: String, wide: float, small := false) -> void:
	var px := UiTheme.PX
	_wide = wide - (12.0 if small else 14.0)
	var colours: Array = COLOURS.get(rarity, COLOURS.common)
	var box := UiTheme.panel(Color(colours[2]), 18 if small else 22, 3, 4, Color(colours[1]))
	box.border_color = Color(colours[0])
	box.set_content_margin_all((6 if small else 7) * px)
	box.content_margin_top = (8 if small else 9) * px
	box.content_margin_bottom = (9 if small else 11) * px
	add_theme_stylebox_override("panel", box)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.add_theme_constant_override("separation", int(2 * px))
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_column)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_over)
	# (A drag that starts on it scrolls the shelf.)
	var tap := Button.new()
	tap.flat = true
	tap.focus_mode = Control.FOCUS_NONE
	tap.mouse_filter = Control.MOUSE_FILTER_PASS
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		tap.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	tap.pressed.connect(func() -> void: tapped.emit())
	add_child(tap)


## A thing's picture in its circle, `css` CSS px across ({}: "nothing").
static func picture(item: Dictionary, css: float) -> Control:
	var px := UiTheme.PX
	var disc := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(COLOURS.get(item.get("rarity", "common"), COLOURS.common)[3])
	box.set_corner_radius_all(int(css * px / 2.0))
	disc.add_theme_stylebox_override("panel", box)
	disc.custom_minimum_size = Vector2.ONE * css * px
	disc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	disc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var texture := texture_of(item, int(css * px * 0.66))
	if texture == null:
		disc.add_child(UiTheme.label(item.get("icon", ""), css * 0.52, UiTheme.NAVY, false))
		return disc
	var r := TextureRect.new()
	r.texture = texture
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# (A model's picture fills the circle; a drawing sits in the middle of it.)
	if not _has_photo(item):
		var gap := int(css * px * 0.17)
		box.set_content_margin_all(gap)
	disc.add_child(r)
	return disc


static func _has_photo(item: Dictionary) -> bool:
	return item.get("slot", "") in ["hat", "decor"] and ResourceLoader.exists(PICTURES % item.id)


## Its model's picture, a suit or a polo drawn in its colours, or null (it only has an emoji).
static func texture_of(item: Dictionary, px: int) -> Texture2D:
	if item.is_empty():
		return _drawn("none", NONE, px)
	match item.slot:
		"outfit":
			return _drawn(item.id, SUIT.format({"suit": item.suit, "tie": item.tie, "shirt": item.get("shirt", Data.shop.hero.shirt)}), px)
		"brand":
			return _drawn(item.id, POLO.format({"main": item.get("main", CLASSIC_POLO), "stripe": item.get("vehicle", CLASSIC_VEHICLE)}), px)
	return load(PICTURES % item.id) if _has_photo(item) else null


static func _drawn(key: String, shapes: String, px: int) -> Texture2D:
	return Icons.drawing("shop_" + key, "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 40 40\" width=\"40\" height=\"40\">%s</svg>" % shapes, 40.0, px)


func add_picture(item: Dictionary, css: float) -> void:
	_column.add_child(picture(item, minf(css, _wide)))


## A line of words, cut short with "…" if it's wider than the tile.
func add_line(text: String, size: float, colour: Color, display := true) -> void:
	_column.add_child(line(text, size, colour, _wide, display))


## Words on one line, at most `most` CSS px wide: smaller when they're too long (down to three quarters), then cut short.
static func line(text: String, size: float, colour: Color, most: float, display := true) -> Label:
	var long := UiTheme.width(text, size, display)
	if long > most:
		size = maxf(size * 0.75, floorf(size * most / long * 2.0) / 2.0)
	var l := UiTheme.label(text, size, colour, display)
	if UiTheme.width(text, size, display) > most:
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.clip_text = true
		l.custom_minimum_size.x = most * UiTheme.PX
	l.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return l


## Words in a rounded tag (what it does; "Wearing").
func add_tag(text: String, size: float, colour: Color, fill: Color) -> void:
	_column.add_child(tag(text, size, colour, fill, _wide))


static func tag(text: String, size: float, colour: Color, fill: Color, most: float) -> PanelContainer:
	var px := UiTheme.PX
	var p := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(int(20 * px))
	box.content_margin_left = 5 * px
	box.content_margin_right = 5 * px
	box.content_margin_top = 1 * px
	box.content_margin_bottom = 1 * px
	p.add_theme_stylebox_override("panel", box)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.add_child(line(text, size, colour, most - 10.0, false))
	return p


## Its price: today's, with the usual one struck through on a deal, greyed when the gems are short.
func add_price(cost: int, usual: int, short: bool) -> void:
	var px := UiTheme.PX
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(3 * px))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if cost < usual:
		var old := UiTheme.label(str(usual), 12, Color("#7a8a99"))
		var strike := ColorRect.new()
		strike.color = Color("#7a8a99")
		strike.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
		strike.offset_top = -1 * px / 2.0
		strike.offset_bottom = 1 * px / 2.0
		strike.mouse_filter = Control.MOUSE_FILTER_IGNORE
		old.add_child(strike)
		row.add_child(old)
	row.add_child(Icons.rect("gem", 16))
	row.add_child(UiTheme.label(str(cost), 15, Color("#8ea5af") if short else Color("#1e7fb8")))
	_column.add_child(row)


## An icon in the place of the price (a lock: it's earned, not sold).
func add_icon(icon: String, css: float) -> void:
	var r := Icons.rect(icon, css)
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_column.add_child(r)


## Picked: a pink line round it.
func ring() -> void:
	_edge(UiTheme.PINK, 4, 2)


## At the top level: a gold rim.
func gild() -> void:
	_edge(UiTheme.SUN, 3, 0)


func _edge(colour: Color, thick: float, gap: float) -> void:
	var px := UiTheme.PX
	var p := Panel.new()
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = colour
	box.set_border_width_all(int(thick * px))
	box.set_corner_radius_all(int((22 + gap + thick) * px))
	p.add_theme_stylebox_override("panel", box)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin(p, func() -> void:
		# (The overlay lies inside the tile's margins.)
		var out := (gap + thick) * px
		p.position = -_over.position - Vector2.ONE * out
		p.size = size + Vector2.ONE * 2.0 * out)


## A badge on a corner: today's pick (a star, or the deal's "−20%") top left, tilted; "made for this town" top right.
func badge(text: String, icon := "", left := true) -> void:
	var px := UiTheme.PX
	var p := PanelContainer.new()
	var box := UiTheme.panel(UiTheme.PINK if left else Color("#e1f6ea"), 14, 2, 0, Color.WHITE if left else UiTheme.INK)
	box.content_margin_left = 6 * px
	box.content_margin_right = 6 * px
	p.add_theme_stylebox_override("panel", box)
	p.custom_minimum_size = Vector2(28, 24 if left else 28) * px
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon != "":
		p.add_child(Icons.rect(icon, 14))
	else:
		p.add_child(UiTheme.label(text, 13, Color.WHITE))
	p.rotation = deg_to_rad(-8.0) if left else 0.0
	_pin(p, func() -> void:
		p.position = -_over.position + (Vector2(-6, -10) * px if left else Vector2(size.x - 22 * px, -8 * px)))


## Something over the tile, put back in its place as the tile's size changes.
func _pin(what: Control, place: Callable) -> void:
	_over.add_child(what)
	_over.resized.connect(place)
	_over.item_rect_changed.connect(place)
