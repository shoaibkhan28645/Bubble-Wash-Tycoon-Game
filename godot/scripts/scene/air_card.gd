class_name AirCard
extends Sheet
## What the airport's two cards share (the web game's src/ui/airportPanels.ts): rows with an icon in a ring, a few words, a
## tag and a button.

const WIDE := 290.0
const RING := 44.0

var _list := VBoxContainer.new()


func _init(title: String, words: String) -> void:
	super._init(title, words, WIDE)
	_list.add_theme_constant_override("separation", int(8 * UiTheme.PX))
	body.add_child(_list)
	var ok := Sheet.button("OK")
	ok.pressed.connect(close)
	foot.add_child(ok)


func open() -> void:
	fill()
	super.open()


func fill() -> void:
	pass


func _clear() -> void:
	for old in _list.get_children():
		_list.remove_child(old)
		old.queue_free()


static func _left(label: Label) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return label


## Small grey words across the card.
func _say(words: String, size := 12.0) -> void:
	_list.add_child(_left(Sheet.text(words, size, UiTheme.SOFT, WIDE)))


func _row(icon: String, head: String, words: String, tag: String, button_words: String, off: bool, on_tap: Callable) -> void:
	var px := UiTheme.PX
	var card := PanelContainer.new()
	var box := UiTheme.panel(Color("#f1f8fa"), 18, 2, 0, Color("#cfe3e8"))
	box.set_content_margin_all(10 * px)
	card.add_theme_stylebox_override("panel", box)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var across := HBoxContainer.new()
	across.add_theme_constant_override("separation", int(10 * px))
	across.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(across)
	var ring := PanelContainer.new()
	ring.add_theme_stylebox_override("panel", UiTheme.panel(Color.WHITE, roundi(RING / 2.0), 2, 0))
	ring.custom_minimum_size = Vector2.ONE * RING * px
	ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.add_child(UiTheme.label(icon, 22, UiTheme.NAVY))
	across.add_child(ring)
	var button := Sheet.button(button_words, UiTheme.SUN, 15)
	button.disabled = off
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(on_tap)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", int(2 * px))
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var wide := WIDE - RING - 48.0 - button.get_combined_minimum_size().x / px
	lines.add_child(_left(Sheet.text(head, 12, UiTheme.SOFT, wide)))
	var what := UiTheme.label(words, 16, UiTheme.NAVY)
	what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	what.custom_minimum_size.x = wide * px
	lines.add_child(_left(what))
	lines.add_child(_left(Sheet.text(tag, 12, UiTheme.SOFT, wide)))
	across.add_child(lines)
	across.add_child(button)
	_list.add_child(card)
