class_name UpgradePanel
extends PanelContainer
## The bottom sheet listing an upgrade pad's upgrades (the web game's src/ui/upgradePanel.ts): each with its name,
## what it does, its level and a buy button with the price (grey when it's too dear, MAX at the top level). Opens on
## stepping onto an upgrade pad; closes with ✕ or by walking away. Redrawn only when a level, a price or what's
## affordable changes.

## The panel's width at most, and how much of the screen's height it may take (CSS px and a share).
const WIDTH := 430.0
const MAX_HEIGHT := 0.58

## The upgrade pad it's open for ("" when closed).
var open_id := ""
## A buy button was tapped: `on_buy(key)`.
var on_buy: Callable = func(_key: String) -> void: pass
## ✕ was tapped.
var on_close: Callable = func() -> void: pass
var _rows: Callable = func() -> Array[Dictionary]: return []
var _cash: Callable = func() -> float: return 0.0
var _title: Label
var _scroll: ScrollContainer
var _list: VBoxContainer
var _beside_bar := MarginContainer.new()
var _last := ""


func _init() -> void:
	var px := UiTheme.PX
	var box := UiTheme.panel(Color.WHITE, 28, 4, 6)
	box.content_margin_left = 14 * px
	box.content_margin_right = 14 * px
	box.content_margin_top = 12 * px
	box.content_margin_bottom = 14 * px
	add_theme_stylebox_override("panel", box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(6 * px))
	var header := HBoxContainer.new()
	_title = UiTheme.label("", 21, UiTheme.NAVY)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	var close_button := Button.new()
	close_button.text = "✕"
	close_button.custom_minimum_size = Vector2(44, 44) * px
	close_button.add_theme_font_override("font", UiTheme.display)
	close_button.add_theme_font_size_override("font_size", int(18 * px))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		close_button.add_theme_color_override(state, UiTheme.NAVY)
	var round_box := UiTheme.panel(Color.WHITE, 22, 3, 2)
	for state in ["normal", "hover", "focus", "pressed"]:
		close_button.add_theme_stylebox_override(state, round_box)
	close_button.pressed.connect(close)
	header.add_child(close_button)
	column.add_child(header)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 0)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_beside_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_beside_bar.add_child(_list)
	_scroll.add_child(_beside_bar)
	column.add_child(_scroll)
	add_child(column)
	visible = false
	_list.resized.connect(_place)


func _ready() -> void:
	get_parent().resized.connect(_place)


## Opens for upgrade pad `id`: `rows() -> [{"key", "title", "effect", "level", "max", "cost"}]`, `cash() -> float`.
func open(id: String, title: String, rows: Callable, cash: Callable) -> void:
	open_id = id
	_title.text = title
	_rows = rows
	_cash = cash
	# Never matches a list, so the first refresh always draws this pad's rows.
	_last = "?"
	visible = true
	refresh()


func close() -> void:
	if open_id == "":
		return
	open_id = ""
	visible = false
	on_close.call()


## Redraws only when levels, prices or what's affordable change.
func refresh() -> void:
	if open_id == "":
		return
	var cash: float = _cash.call()
	var rows: Array = _rows.call()
	var signature := "|".join(rows.map(func(r: Dictionary) -> String: return "%s:%d:%d:%s" % [r.key, r.level, r.cost, cash >= r.cost]))
	if signature == _last:
		return
	_last = signature
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for i in rows.size():
		_list.add_child(_row(rows[i], cash, i > 0))
	_place()


func _row(row: Dictionary, cash: float, rule_above: bool) -> Control:
	var px := UiTheme.PX
	var holder := VBoxContainer.new()
	holder.add_theme_constant_override("separation", 0)
	if rule_above:
		var rule := ColorRect.new()
		rule.color = Color("#e3f1f3")
		rule.custom_minimum_size.y = 2 * px
		holder.add_child(rule)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", int(10 * px))
	var gap := MarginContainer.new()
	gap.add_theme_constant_override("margin_top", int(9 * px))
	gap.add_theme_constant_override("margin_bottom", int(9 * px))
	gap.add_child(line)
	holder.add_child(gap)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", int(1 * px))
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name := UiTheme.label(row.title, 16, UiTheme.NAVY)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	text.add_child(name)
	var effect := UiTheme.label(row.effect, 13, UiTheme.SOFT, false)
	effect.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	effect.custom_minimum_size.x = 150 * px
	text.add_child(effect)
	var level := UiTheme.label("Lv %d/%d" % [row.level, row.max], 13, Color("#14959b"), false)
	level.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	text.add_child(level)
	line.add_child(text)
	var maxed: bool = row.level >= row.max
	var buy := Button.new()
	buy.custom_minimum_size = Vector2(98, 48) * px
	buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	buy.disabled = maxed or cash < row.cost
	# (A drag that starts on it scrolls the list.)
	buy.mouse_filter = Control.MOUSE_FILTER_PASS
	var on := UiTheme.panel(UiTheme.AQUA, 18, 3, 4)
	var off := UiTheme.panel(Color("#c9d6dc"), 18, 3, 4)
	for state in ["normal", "hover", "focus"]:
		buy.add_theme_stylebox_override(state, on)
	buy.add_theme_stylebox_override("pressed", UiTheme.panel(UiTheme.AQUA, 18, 3, 1))
	buy.add_theme_stylebox_override("disabled", off)
	# The price with the cash icon (or MAX), drawn over the button.
	var face := HBoxContainer.new()
	face.alignment = BoxContainer.ALIGNMENT_CENTER
	face.add_theme_constant_override("separation", int(4 * px))
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.set_anchors_preset(Control.PRESET_FULL_RECT)
	if not maxed:
		var bill := Icons.rect("cash", 24)
		bill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.add_child(bill)
	var price := UiTheme.label("MAX" if maxed else Economy.format_cash(row.cost), 18, Color.WHITE if not buy.disabled else Color("#f4f8fa"))
	price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_child(price)
	buy.add_child(face)
	var key: String = row.key
	buy.pressed.connect(func() -> void: on_buy.call(key))
	line.add_child(buy)
	return holder


## Bottom middle, above the screen's safe edge; as tall as its rows, up to MAX_HEIGHT of the screen (then it scrolls).
func _place() -> void:
	var parent := get_parent() as Control
	if parent == null:
		return
	var px := UiTheme.PX
	var clear := UiTheme.clear_area(parent.size)
	var view := clear.size
	var width := minf(WIDTH * px, view.x - 20 * px)
	var chrome := 12 * px + 14 * px + 44 * px + 6 * px
	var content := _list.get_combined_minimum_size().y
	var room := view.y * MAX_HEIGHT - chrome
	_scroll.custom_minimum_size = Vector2(0, minf(content, room))
	Sheet.scroll_bar(_scroll, _beside_bar, content > room + 0.5)
	custom_minimum_size.x = width
	size = Vector2(width, 0)
	reset_size()
	position = clear.position + Vector2((view.x - width) / 2, view.y - size.y - 12 * px)
