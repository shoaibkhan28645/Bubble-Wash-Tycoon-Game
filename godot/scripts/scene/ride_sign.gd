class_name RideSign
extends MarginContainer
## The sign over a ride (the web game's .ride-sign): how full it is, or what's the matter with it, over a gauge of how
## worn it is. Full and waiting for its lever, it's gold and pulsing.

## The gauge moves in steps of a twentieth; it's amber from half worn.
const STEPS := 20
const HALF_WORN := 10
const FINE := Color("#5cc45c")
const USED := Color("#ffb800")
const WORN := Color("#ff5c6c")
const GAUGE_BACK := Color(45 / 255.0, 52 / 255.0, 64 / 255.0, 0.18)
const PULSE_SECONDS := 0.5
const PULSE := 0.12

var _panel := PanelContainer.new()
var _box: StyleBoxFlat
var _words := UiTheme.label("", 14, UiTheme.NAVY)
var _gauge := Control.new()
var _bar := StyleBoxFlat.new()
var _back := StyleBoxFlat.new()
var _worn := -1
var _state := ""
var _time := 0.0


func _init() -> void:
	_box = UiTheme.panel(Color.WHITE, 999, 2, 2)
	_box.content_margin_left = 11 * UiTheme.PX
	_box.content_margin_right = 11 * UiTheme.PX
	_box.content_margin_top = 4 * UiTheme.PX
	_box.content_margin_bottom = 6 * UiTheme.PX
	_panel.add_theme_stylebox_override("panel", _box)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", int(3 * UiTheme.PX))
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(rows)
	rows.add_child(_words)
	_gauge.custom_minimum_size.y = 4 * UiTheme.PX
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gauge.draw.connect(_draw_gauge)
	rows.add_child(_gauge)
	for bar: StyleBoxFlat in [_bar, _back]:
		bar.set_corner_radius_all(int(2 * UiTheme.PX))
	_back.bg_color = GAUGE_BACK


func _draw_gauge() -> void:
	_gauge.draw_style_box(_back, Rect2(Vector2.ZERO, _gauge.size))
	if _worn > 0:
		_gauge.draw_style_box(_bar, Rect2(Vector2.ZERO, Vector2(_gauge.size.x * _worn / STEPS, _gauge.size.y)))


## One frame. `full`: waiting for its lever with every seat taken; `broken`: it needs fixing; `worn`: 0..1.
func show_as(text: String, full: bool, broken: bool, worn: float, dt: float) -> void:
	if _words.text != text:
		_words.text = text
	var state := "broken" if broken else "full" if full else ""
	if state != _state:
		_state = state
		var fill := Color("#fff1d6") if broken else UiTheme.SUN if full else Color.WHITE
		var rim := Color("#c9521f") if broken else UiTheme.SUN_DEEP if full else UiTheme.INK
		_box.bg_color = fill
		_box.border_color = rim
		_box.shadow_color = rim
		_words.add_theme_color_override("font_color", Color("#b4521f") if broken else Color("#5a3a00") if full else UiTheme.NAVY)
		_panel.scale = Vector2.ONE
	var step := STEPS if broken else mini(STEPS, roundi(worn * STEPS))
	if step != _worn:
		_worn = step
		_bar.bg_color = WORN if step >= Data.tuning.park.rides.serviceAt * STEPS else USED if step >= HALF_WORN else FINE
		_gauge.queue_redraw()
	if full:
		_time += dt
		_panel.pivot_offset = _panel.size / 2.0
		_panel.scale = Vector2.ONE * (1.0 + PULSE * (0.5 - 0.5 * cos(PI * _time / PULSE_SECONDS)))
