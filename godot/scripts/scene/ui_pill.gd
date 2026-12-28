class_name UiPill
extends PanelContainer
## A small rounded label in the web game's style (.site-label, .shelf-stock, .event-chip): words in an ink-rimmed pill,
## touched only when they change.

var _words: Label
var _box: StyleBoxFlat


func _init(fill: Color, size: float, pad_x := 10.0, pad_y := 3.0) -> void:
	_box = UiTheme.panel(fill, 999, 2, 2)
	_box.content_margin_left = (pad_x + 2) * UiTheme.PX
	_box.content_margin_right = (pad_x + 2) * UiTheme.PX
	_box.content_margin_top = (pad_y + 1) * UiTheme.PX
	_box.content_margin_bottom = (pad_y + 2) * UiTheme.PX
	add_theme_stylebox_override("panel", _box)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_words = UiTheme.label("", size, UiTheme.NAVY)
	add_child(_words)


func say(text: String) -> void:
	if _words.text != text:
		_words.text = text


func words() -> String:
	return _words.text


## Another colour, rim, and colour of its words.
func paint(fill: Color, rim := UiTheme.INK, ink := UiTheme.NAVY) -> void:
	_words.add_theme_color_override("font_color", ink)
	_box.bg_color = fill
	_box.border_color = rim
	_box.shadow_color = rim
