class_name Sheet
extends PanelContainer
## A pop-up in the middle of the screen, in the web game's style (src/ui/dialog.ts): a title, what it's about, and its
## buttons at the foot. Whatever the screen's shape it fits: on a phone held sideways, what's between the title and
## the buttons scrolls. Closes with close(), the back button (unless `keeps`) or its own buttons.

## Clear of the screen's edges, top and bottom (CSS px); and the least of the middle ever shown.
const EDGE := 10.0
const LEAST := 60.0

## The middle (scrolls when there isn't room), and the foot, always in sight.
var body := VBoxContainer.new()
var foot := VBoxContainer.new()
## The back button doesn't close it (a choice has to be made).
var keeps := false
## The game behind it is darkened (not for the settings: they show in it).
var dims := true
## Runs when it's closed by the back button (its own buttons do what they do).
var on_back: Callable = close
var _scroll := ScrollContainer.new()
var _beside_bar := MarginContainer.new()


## Holds every pop-up, over the rest of the interface, with the game darkened behind them (which takes the taps that
## miss). The one opened last is on top.
class Layer:
	extends Control
	var _dim := ColorRect.new()

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
		_dim.visible = false
		add_child(_dim)

	## The pop-ups that are open, the top one last.
	func opened() -> Array[Sheet]:
		var found: Array[Sheet] = []
		for child in get_children():
			if child is Sheet and child.visible:
				found.append(child)
		return found

	func is_open() -> bool:
		return not opened().is_empty()

	## The back button: closes the top one. False if none was open.
	func back() -> bool:
		var open_now := opened()
		return not open_now.is_empty() and open_now.back().back()

	## Shows or hides them all (the first showing of each costs a moment: the loading screen covers it).
	func warm(on: bool) -> void:
		for child in get_children():
			if child is Sheet:
				child.visible = on

	func refresh() -> void:
		var open_now := opened()
		_dim.visible = not open_now.is_empty()
		_dim.color = Color(UiTheme.INK, 0.6 if open_now.any(func(sheet: Sheet) -> bool: return sheet.dims) else 0.0)


## `title`: "" for none; `words`: what it's about, `width` CSS px wide.
func _init(title := "", words := "", width := 290.0) -> void:
	var px := UiTheme.PX
	var box := UiTheme.panel(Color.WHITE, 20, 3, 4)
	box.set_content_margin_all(16 * px)
	add_theme_stylebox_override("panel", box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(8 * px))
	add_child(column)
	if title != "":
		column.add_child(UiTheme.label(title, 22, UiTheme.NAVY))
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_theme_constant_override("separation", int(8 * px))
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.custom_minimum_size.x = width * px
	_beside_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_beside_bar.add_child(body)
	_scroll.add_child(_beside_bar)
	column.add_child(_scroll)
	if words != "":
		body.add_child(text(words, 14, UiTheme.SOFT, width))
	foot.add_theme_constant_override("separation", int(8 * px))
	column.add_child(foot)
	visible = false
	# (Words that wrap know how tall they are only once they have a width: it's fitted again on the next frame.)
	body.minimum_size_changed.connect(_refit_soon)
	foot.minimum_size_changed.connect(_refit_soon)
	visibility_changed.connect(func() -> void:
		if get_parent() is Layer:
			(get_parent() as Layer).refresh())
	visibility_changed.connect(_refit_soon)


func _ready() -> void:
	(get_parent() as Control).resized.connect(_refit_soon)
	_refit_soon()


## Fits it once on the next frame, however many things changed (never within the same layout pass: a change that
## changes itself back would go round for ever).
func _refit_soon() -> void:
	set_process(true)


func _process(_dt: float) -> void:
	set_process(false)
	if visible:
		fit()


func open() -> void:
	_scroll.scroll_vertical = 0
	move_to_front()
	visible = true
	fit()


func close() -> void:
	visible = false


## The back button: closes it, unless a choice has to be made. False if it wasn't open.
func back() -> bool:
	if not visible:
		return false
	if not keeps:
		on_back.call()
	return true


## As tall as what's in it, up to the screen, in the middle of what's clear of the screen's cut-outs.
func fit() -> void:
	var parent := get_parent() as Control
	if parent == null:
		return
	var clear := UiTheme.clear_area(parent.size)
	var content := body.get_combined_minimum_size().y
	var chrome := get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y
	var room := maxf(LEAST * UiTheme.PX, clear.size.y - 2.0 * EDGE * UiTheme.PX - chrome)
	var height := minf(content, room)
	scroll_bar(_scroll, _beside_bar, content > room + 0.5)
	if absf(_scroll.custom_minimum_size.y - height) > 0.5:
		_scroll.custom_minimum_size.y = height
	reset_size()
	position = (clear.position + (clear.size - size) / 2.0).round()


## Shows a list's scroll bar, with a gap beside it, or not. (Said outright: left to itself, the bar's own width can make
## it come and go for ever.)
static func scroll_bar(list: ScrollContainer, padding: MarginContainer, on: bool) -> void:
	list.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS if on else ScrollContainer.SCROLL_MODE_SHOW_NEVER
	padding.add_theme_constant_override("margin_right", int(6 * UiTheme.PX) if on else 0)


## Words `size` CSS px, wrapped at `width`.
static func text(words: String, size: float, colour: Color, width: float) -> Label:
	var l := UiTheme.label(words, size, colour, false)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = width * UiTheme.PX
	return l


## A big rounded button. (A drag that starts on it scrolls the list it's in.)
static func button(words: String, fill := UiTheme.SKY, size := 17.0) -> Button:
	var px := UiTheme.PX
	var b := Button.new()
	b.text = words
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UiTheme.display)
	b.add_theme_font_size_override("font_size", int(size * px))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, UiTheme.NAVY)
	b.add_theme_color_override("font_disabled_color", Color("#8a99a5"))
	var normal := UiTheme.panel(fill, 14, 2, 3)
	var pressed := UiTheme.panel(UiTheme.MINT if fill == UiTheme.SKY else fill, 14, 2, 1)
	var off := UiTheme.panel(Color("#e6ebef"), 14, 2, 1, Color("#9aa9b4"))
	for box: StyleBoxFlat in [normal, pressed, off]:
		box.set_content_margin_all(9 * px)
	for state in ["normal", "hover", "focus"]:
		b.add_theme_stylebox_override(state, normal)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", off)
	return b


## A thin progress bar, `share` 0..1 full.
static func progress(share: float, width := 150.0) -> ProgressBar:
	var px := UiTheme.PX
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(width, 8) * px
	bar.max_value = 1.0
	bar.value = clampf(share, 0.0, 1.0)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for part in [["background", Color("#e3f1f3")], ["fill", UiTheme.MINT]]:
		var box := StyleBoxFlat.new()
		box.bg_color = part[1]
		box.set_corner_radius_all(int(4 * px))
		bar.add_theme_stylebox_override(part[0], box)
	return bar
