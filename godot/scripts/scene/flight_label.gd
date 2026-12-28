class_name FlightLabel
extends PanelContainer
## What's over a plane on its stand (the web game's .flight-label): a dial that empties as its departure time comes, and
## a chip for each thing it's waiting for, mint once that's done, sunny when there's something to do now. Its parts are
## kept and touched only when they change.

const DIAL := 34.0
const DIAL_RING := 0.44
const FADED := 0.28

## The dial at the start of the label.
class Dial:
	extends Control
	var share := 1.0
	var text := ""
	var low := false
	var late := false

	func _init() -> void:
		custom_minimum_size = Vector2.ONE * DIAL * UiTheme.PX

	func show_time(its_share: float, its_text: String, is_late: bool, low_at: float) -> void:
		if text == its_text and absf(share - its_share) < 0.01 and late == is_late:
			return
		share = its_share
		text = its_text
		late = is_late
		low = share < low_at
		queue_redraw()

	func _draw() -> void:
		var r := size.x / 2.0
		var middle := size / 2.0
		draw_circle(middle, r, UiTheme.INK, true, -1.0, true)
		var inner := r - 2.0 * UiTheme.PX
		if late:
			draw_circle(middle, inner, AirSign.PINK, true, -1.0, true)
		else:
			draw_circle(middle, inner, Color("#ffe1ee") if low else Color("#e3eef2"), true, -1.0, true)
			if share > 0.0:
				var wedge := PackedVector2Array([middle])
				for i in 33:
					wedge.append(middle + Vector2.from_angle(-PI / 2.0 + TAU * clampf(share, 0.0, 1.0) * i / 32.0) * inner)
				draw_colored_polygon(wedge, AirSign.PINK if low else UiTheme.AQUA)
			draw_circle(middle, inner * 0.57, Color.WHITE, true, -1.0, true)
		var ink := Color.WHITE if late else Color("#c2185b") if low else UiTheme.NAVY
		var points := roundi(15.0 * UiTheme.PX)
		var wide := UiTheme.display.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
		draw_string(UiTheme.display, Vector2(middle.x - wide / 2.0, middle.y + (UiTheme.display.get_ascent(points) - UiTheme.display.get_descent(points)) / 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, points, ink)


var _row := HBoxContainer.new()
var _dial := Dial.new()
var _chips: Array[UiPill] = []


func _init() -> void:
	var box := UiTheme.panel(Color.WHITE, 999, 2, 2)
	box.content_margin_left = 6 * UiTheme.PX
	box.content_margin_right = 10 * UiTheme.PX
	box.content_margin_top = 5 * UiTheme.PX
	box.content_margin_bottom = 7 * UiTheme.PX
	add_theme_stylebox_override("panel", box)
	_row.add_theme_constant_override("separation", roundi(4 * UiTheme.PX))
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dial.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_row.add_child(_dial)
	add_child(_row)


## `clock`: {"share", "text", "late", "low_at"} or {}; `chips`: [[words, "" | "done" | "go"], ...].
func say(clock: Dictionary, chips: Array) -> void:
	_dial.visible = not clock.is_empty()
	if not clock.is_empty():
		_dial.show_time(clock.share, clock.text, clock.get("late", false), clock.get("low_at", 0.25))
	while _chips.size() < chips.size():
		var chip := UiPill.new(Color("#e8f7fb"), 13, 5, 1)
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_row.add_child(chip)
		_chips.append(chip)
	for i in _chips.size():
		_chips[i].visible = i < chips.size()
		if i < chips.size():
			_chips[i].say(chips[i][0])
			_chips[i].paint({"": Color("#dff4fb"), "done": UiTheme.MINT, "go": UiTheme.SUN}[chips[i][1]])


## Lets the hero show through while it's over them.
func clear_of(hero_on_screen: Vector2, dt: float) -> void:
	var over := Rect2(position, size).grow(6.0 * UiTheme.PX).intersects(Rect2(hero_on_screen - Vector2(22, 46) * UiTheme.PX, Vector2(44, 62) * UiTheme.PX))
	modulate.a = move_toward(modulate.a, FADED if over else 1.0, dt * 4.0)
