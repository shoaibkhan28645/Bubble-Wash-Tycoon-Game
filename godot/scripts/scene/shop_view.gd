class_name ShopView
extends Control
## The Bubble Shop (the web game's src/ui/shopPanel.ts, and its looks in src/ui/meta.css): the hero's outfits, hats and
## trails, the business's brand colour and the towns' decorations, bought with gems; today's picks, what's working for
## the hero here and the saved loadouts; the sets and the things only earned; and the gem boosts. It fills the screen:
## a window (at the top, or beside the shelves on a phone held sideways) shows what's picked up close before it's
## bought.

## Each tab: its name, its icon and its label's key.
const TABS := [
	["today", "star", "shopToday"], ["outfit", "shirt", "shopOutfits"], ["hat", "hat", "shopHats"],
	["trail", "sparkle", "shopTrails"], ["brand", "palette", "shopBrand"], ["decor", "flower", "shopDecor"],
	["sets", "book", "shopSets"], ["boosts", "bolt", "shopBoosts"],
]
## The tabs that are lists: they take the whole page, with no close-up.
const FLAT := ["today", "sets", "boosts"]
## The Perks filter: what each kind of perk helps with.
const FAMILIES := {
	"walk": ["walk", "walkLoaded", "reach", "magnet", "litter"],
	"work": ["handWork", "livestock", "grow", "fruit", "milk", "rideFill"],
	"carry": ["carry"],
	"pay": ["pickupValue", "tenthDouble", "tips", "vipPay", "monster", "contracts", "rushPay", "rideTickets", "perfectLaunch", "onTime", "takeoff", "martSpend", "tipsAll", "carOfDay", "buyerOfDay", "perfectDay", "shopSpend", "onTimePay", "setPay"],
	"time": ["rushTime", "buildTime", "boost", "flightSlack"],
	"staff": ["staffWalk", "breaks", "staffCarry", "staffTips", "staffWork", "offline"],
	"customers": ["vipChance", "patience", "arrivals", "eveningArrivals", "litterDrop"],
}
const BOOST_ICONS := {"speed": "bolt", "convoy": "crown", "refill": "bottle", "fix": "wrench", "build": "cone", "finish": "crane"}
const HINTS := {"brand": "shopBrandHint", "decor": "shopDecorHint"}
const QUIET := Color("#8ea5af")
const PALE_EDGE := Color("#b9cfd6")
## The widest the shop gets on a screen held upright, and its lists on one held sideways (CSS px).
const WIDEST := 560.0
const WIDEST_LIST := 760.0
## The window's white frame and its ink rim (CSS px).
const FRAME := 10.0
const RIM := 3.0

## The 3D close-up's picture, and what draws it: `on_view(open, size)` hears when the shop opens and closes and how big
## the window is (screen units; zero while nothing's shown in it).
var close_up: Texture2D
var on_view: Callable = func(_open: bool, _size: Vector2) -> void: pass
var _rules: TownRules
var _dresser: Dresser
var _state: GameState
var _tab := "today"
## The Perks filter ("": everything), kept from tab to tab.
var _family := ""
## How far its chips are slid along.
var _filter_at := 0
## The item picked on this tab ("": the slot's "none").
var _picked := ""
## What was worn as the shop opened: anything put on by the time it closes gets a word about its perk.
var _worn_at_open := {}
var _head := HBoxContainer.new()
var _title: Label
var _close: Button
var _gems: Label
## The gem counter's "+", and the gem packs' heading it leads to (on Today).
var _more: Label
var _store_at: Control
var _window := Control.new()
var _rim_box: StyleBoxFlat
var _back := Panel.new()
var _view := TextureRect.new()
var _photo := CenterContainer.new()
var _frame := Panel.new()
var _caption := PanelContainer.new()
var _caption_name: Label
var _caption_tag: Label
var _caption_box: StyleBoxFlat
var _tabs := HBoxContainer.new()
var _tab_buttons := {}
var _scroll := ScrollContainer.new()
var _beside_bar := MarginContainer.new()
var _body := VBoxContainer.new()
var _foot := VBoxContainer.new()
var _offer: Sheet
var _offer_icon := CenterContainer.new()
var _offer_title: Label
var _offer_words: Label
var _offer_yes: Button
var _offer_ad: Button
## What the offer that's open is about: {"reward", "gems", "earned"} (see `ask`).
var _offered := {}
## The ads that pay for a boost, by its kind (the web's reward ids, for the ad reports).
const BOOST_REWARDS := {"speed": "speed-boost", "convoy": "vip-convoy", "refill": "instant-supply", "fix": "fix-rides", "build": "halve-build", "finish": "finish-pad"}
## A phone held sideways: the close-up down the left side, everything a size smaller.
var _wide := false
## How wide the shelves are (CSS px), and the size of the window last told to `on_view`.
var _shelf := 320.0
var _told := Vector2(-1, -1)
## Words on the page that change with the clock, looked at once a second.
var _live: Array[Callable] = []
var _live_in := 0.0


func _init(rules: TownRules, dresser: Dresser, sheets: Sheet.Layer) -> void:
	_rules = rules
	_state = rules.state
	_dresser = dresser
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# (The game behind it hears no taps.)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()
	_build_offer(sheets)
	resized.connect(_place_soon)
	_foot.minimum_size_changed.connect(_place_soon)
	_body.minimum_size_changed.connect(_place_soon)
	_rules.purchases.changed.connect(func() -> void:
		if visible:
			_fill.call_deferred())
	set_process(false)


# --- Opening and closing ----------------------------------------------------------------------------------------------

## Opens the shop on a tab, maybe with one thing picked (a suggestion in the game).
func open(tab := "today", item := "") -> void:
	if visible:
		return
	_rules.enter_shop()
	_rules.stats.event("shop_opened", {"town": _state.current_town, "tab": tab})
	_worn_at_open = (_state.wardrobe.equipped as Dictionary).duplicate()
	_dresser.pose()
	visible = true
	_told = Vector2(-1, -1)
	_lay_out()
	if item != "":
		_jump(item)
	else:
		_show_tab(tab)
	_rules.fx.sound("open")


## Where the short messages go (screen units from the top): on the close-up, or over the top of a list.
func toast_at() -> float:
	return _window.position.y + 8 * UiTheme.PX if _window.visible and not _wide else _scroll.position.y + 6 * UiTheme.PX


func close() -> void:
	if not visible:
		return
	visible = false
	_live.clear()
	_dresser.rest()
	on_view.call(false, Vector2.ZERO)
	# What each thing newly put on does (a toast or two).
	var changed: Array = Wardrobe.WORN_SLOTS.filter(func(slot: String) -> bool:
		var now: Dictionary = Wardrobe.equipped(_state, slot)
		return not now.is_empty() and now.id != _worn_at_open.get(slot, ""))
	for slot: String in changed:
		var item := Wardrobe.equipped(_state, slot)
		_rules.stats.event("item_equipped", {"item_id": item.id, "slot": slot, "town": _state.current_town})
		if item.has("perk") and changed.size() <= 2:
			_rules.toasts.append("👕 " + Words.t("perkNowWorn", {"name": item.name, "perk": Words.perk_short(_perk_now(item))}))


## The first showing of each part costs a moment: the loading screen covers it. (The 3D picture stays the town's.)
var _warming := false


func warm(on: bool) -> void:
	_warming = on
	visible = on
	if on:
		_lay_out()
		_show_tab("hat", false)
	else:
		_live.clear()


func _process(dt: float) -> void:
	if _place_wanted:
		_place_wanted = false
		_lay_out()
	_live_in -= dt
	if _live_in <= 0.0:
		_live_in = 1.0
		for refresh in _live:
			refresh.call()
	if _find_in >= 0:
		_find_in -= 1
		if _find_in < 0 and is_instance_valid(_picked_tile):
			_scroll.ensure_control_visible(_picked_tile)
			# (And the line round it.)
			if _scroll.scroll_vertical > 0:
				_scroll.scroll_vertical += int(9 * UiTheme.PX)
	if not visible or (_live.is_empty() and not _place_wanted and _find_in < 0):
		set_process(false)


var _place_wanted := false
## Frames until the picked tile is brought into view (once the shelves are laid out; -1: it isn't), and that tile.
var _find_in := -1
var _picked_tile: ShopTile = null


## Lays the page out once on the next frame, however many things changed.
func _place_soon() -> void:
	_place_wanted = true
	set_process(true)


# --- The page ---------------------------------------------------------------------------------------------------------

func _build() -> void:
	var px := UiTheme.PX
	_head.add_theme_constant_override("separation", int(8 * px))
	_close = Button.new()
	_close.focus_mode = Control.FOCUS_NONE
	_close.icon = Icons.texture("close", int(22 * px))
	_close.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_close.pressed.connect(func() -> void:
		_click()
		close())
	_style(_close, Color.WHITE, 23, 3, 4)
	_head.add_child(_close)
	_title = UiTheme.label(Words.t("shopTitle"), 25, Color.WHITE, true, 2.0)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head.add_child(_title)
	var pill := PanelContainer.new()
	var pill_box := UiTheme.panel(Color.WHITE, 20, 3, 4)
	pill_box.content_margin_left = 10 * px
	pill_box.content_margin_right = 15 * px
	pill.add_theme_stylebox_override("panel", pill_box)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.custom_minimum_size.y = 38 * px
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(4 * px))
	row.add_child(Icons.rect("gem", 24))
	_gems = UiTheme.label("0", 19, UiTheme.NAVY)
	row.add_child(_gems)
	_more = UiTheme.label("+", 21, UiTheme.NOTE_DARK)
	row.add_child(_more)
	pill.add_child(row)
	var tap := Button.new()
	tap.flat = true
	tap.focus_mode = Control.FOCUS_NONE
	tap.pressed.connect(_to_store)
	pill.add_child(tap)
	_head.add_child(pill)
	add_child(_head)

	# The window: an ink rim, the close-up (or a picture), and a white frame whose round corners cover the picture's.
	_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rim_box = StyleBoxFlat.new()
	_rim_box.bg_color = UiTheme.INK
	_rim_box.set_corner_radius_all(int((22 + FRAME + RIM) * px))
	_rim_box.shadow_color = UiTheme.INK
	_rim_box.shadow_offset = Vector2(0, 6 * px)
	_back.add_theme_stylebox_override("panel", _rim_box)
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	var frame_box := StyleBoxFlat.new()
	frame_box.draw_center = false
	frame_box.border_color = Color.WHITE
	frame_box.set_border_width_all(int(FRAME * px))
	frame_box.set_corner_radius_all(int((22 + FRAME) * px))
	_frame.add_theme_stylebox_override("panel", frame_box)
	var photo_back := StyleBoxFlat.new()
	photo_back.bg_color = Color("#e6fafb")
	var photo_panel := Panel.new()
	photo_panel.add_theme_stylebox_override("panel", photo_back)
	for part: Control in [_back, photo_panel, _photo, _view, _frame]:
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_window.add_child(part)
	photo_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_photo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_grow(_back, FRAME + RIM)
	_grow(_frame, FRAME)
	add_child(_window)
	_caption_box = UiTheme.panel(Color.WHITE, 20, 3, 4)
	_caption_box.content_margin_left = 16 * px
	_caption_box.content_margin_right = 9 * px
	_caption_box.content_margin_top = 5 * px
	_caption_box.content_margin_bottom = 6 * px
	_caption.add_theme_stylebox_override("panel", _caption_box)
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var words := HBoxContainer.new()
	words.add_theme_constant_override("separation", int(6 * px))
	_caption_name = UiTheme.label("", 19, UiTheme.NAVY)
	words.add_child(_caption_name)
	var tag := PanelContainer.new()
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_caption_tag = UiTheme.label("", 12, UiTheme.SOFT, false)
	_caption_tag.uppercase = true
	tag.add_child(_caption_tag)
	words.add_child(tag)
	_caption.add_child(words)
	add_child(_caption)

	_tabs.add_theme_constant_override("separation", int(4 * px))
	for t: Array in TABS:
		var b := _tab_button(t[1], Words.t(t[2]))
		b.pressed.connect(func() -> void:
			_click()
			_show_tab(t[0]))
		_tabs.add_child(b)
		_tab_buttons[t[0]] = b
	add_child(_tabs)

	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_beside_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: Array in [["left", 6], ["right", 6], ["top", 10], ["bottom", 8]]:
		_beside_bar.add_theme_constant_override("margin_" + side[0], int(side[1] * px))
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", int(10 * px))
	_beside_bar.add_child(_body)
	_scroll.add_child(_beside_bar)
	add_child(_scroll)
	_foot.add_theme_constant_override("separation", int(8 * px))
	add_child(_foot)


## Fills its parent, and `out` CSS px beyond it on every side.
static func _grow(part: Control, out: float) -> void:
	part.set_anchors_preset(Control.PRESET_FULL_RECT)
	part.offset_left = -out * UiTheme.PX
	part.offset_top = -out * UiTheme.PX
	part.offset_right = out * UiTheme.PX
	part.offset_bottom = out * UiTheme.PX


## The page: sky blue, with a few bubbles drifting on it.
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiTheme.SKY)
	for bubble: Array in [[0.04, 0.58, 47.0], [0.96, 0.70, 33.0], [0.70, 0.96, 25.0]]:
		draw_arc(size * Vector2(bubble[0], bubble[1]), bubble[2] * UiTheme.PX, 0, TAU, 48, Color(1, 1, 1, 0.75), 4 * UiTheme.PX, true)


## A rounded button's looks: `fill` with a `rim`, `drop` px deep, pressed down when tapped, `off` when it can't be.
static func _style(b: Button, fill: Color, radius: float, rim: float, drop: float, off := Color("#b7c6cd"), words := Color.WHITE, off_words := Color("#f4f8fa"), off_rim := UiTheme.INK) -> void:
	for state in ["normal", "hover", "focus"]:
		b.add_theme_stylebox_override(state, UiTheme.panel(fill, radius, rim, drop))
	var down := UiTheme.panel(fill, radius, rim, 1)
	b.add_theme_stylebox_override("pressed", down)
	b.add_theme_stylebox_override("disabled", UiTheme.panel(off, radius, rim, drop if off_rim == UiTheme.INK else 0.0, off_rim))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, words)
	b.add_theme_color_override("font_disabled_color", off_words)


static func _tab_button(icon: String, label: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var picture := Icons.rect(icon, 24)
	picture.name = "picture"
	picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(picture)
	var words := UiTheme.label(label, 10, UiTheme.NAVY, false)
	words.name = "words"
	words.clip_text = true
	column.add_child(words)
	column.name = "column"
	b.add_child(column)
	return b


## Puts every part in its place for the screen's shape: one under the other, or the window down the left side.
func _lay_out() -> void:
	var px := UiTheme.PX
	var clear := UiTheme.clear_area(size)
	var was_shelf := _shelf
	_wide = size.x > size.y
	var short := _wide and size.y < 420.0 * px or not _wide and size.y < 700.0 * px
	var small := _wide and short
	var flat := FLAT.has(_tab)
	var gap := (7.0 if small else 10.0) * px
	var pad := Vector2(16 if _wide else 12, 8 if small else 12) * px
	var area := Rect2(clear.position + pad, clear.size - pad - Vector2(pad.x, (10 if small else 14) * px))
	if not _wide:
		var w := minf(WIDEST * px, area.size.x)
		area = Rect2(area.position.x + (area.size.x - w) / 2.0, area.position.y, w, area.size.y)
	# The head.
	var head := (40.0 if small else 46.0) * px
	_close.custom_minimum_size = Vector2.ONE * head
	_title.add_theme_font_size_override("font_size", int((21 if small else 25) * px))
	_head.position = area.position
	_head.size = Vector2(area.size.x, head)
	var y := area.position.y + head + gap
	# The window, and what's left for the shelves.
	var shelf := Rect2(area.position.x, y, area.size.x, area.end.y - y)
	var frame := (FRAME + RIM) * px
	if not flat:
		if _wide:
			var left := (area.size.x - 18.0 * px) * 0.8 / 1.8
			_window.position = Vector2(area.position.x + frame, y + frame - 5 * px)
			_window.size = Vector2(left - 2.0 * frame, area.end.y - y - 2.0 * frame - 16 * px)
			shelf.position.x += left + 18.0 * px
			shelf.size.x -= left + 18.0 * px
		else:
			var h := clampf(size.y * (0.22 if short else 0.27), (120 if short else 150) * px, (170 if short else 270) * px)
			var w := minf(534 * px, area.size.x - 26 * px)
			_window.position = Vector2(area.position.x + (area.size.x - w) / 2.0, y + 7 * px)
			_window.size = Vector2(w, h)
			shelf.position.y += h + 37 * px
			shelf.size.y -= h + 37 * px
	elif _wide:
		var w := minf(WIDEST_LIST * px, shelf.size.x)
		shelf.position.x += (shelf.size.x - w) / 2.0
		shelf.size.x = w
	_window.visible = not flat
	_caption.visible = not flat
	_place_caption()
	# The tabs, the shelves and the foot.
	var tab_height := (46.0 if small else 50.0 if short else 56.0) * px
	for id: String in _tab_buttons:
		var b: Button = _tab_buttons[id]
		(b.get_node("column/picture") as Control).custom_minimum_size = Vector2.ONE * (20 if small else 24) * px
		(b.get_node("column/words") as Label).add_theme_font_size_override("font_size", int((9 if small else 10) * px))
		b.custom_minimum_size.y = tab_height
	_tabs.position = shelf.position
	_tabs.size = Vector2(shelf.size.x, tab_height)
	_shelf = shelf.size.x / px - 12.0
	_foot.visible = _foot.get_child_count() > 0
	_foot.custom_minimum_size.x = shelf.size.x
	_foot.size = Vector2(shelf.size.x, 0)
	var foot := _foot.get_combined_minimum_size().y if _foot.visible else 0.0
	_foot.position = Vector2(shelf.position.x, shelf.end.y - foot - 6 * px)
	var top := _tabs.position.y + tab_height + 4 * px
	_scroll.position = Vector2(shelf.position.x, top)
	_scroll.size = Vector2(shelf.size.x, maxf(40 * px, (_foot.position.y - gap if _foot.visible else shelf.end.y) - top))
	_tell_view()
	queue_redraw()
	# (The shelves hold more or less across: they're filled again.)
	if absf(was_shelf - _shelf) > 0.5 and _tab != "" and visible:
		_fill()


func _place_caption() -> void:
	_caption.reset_size()
	var middle := _window.position.x + _window.size.x / 2.0
	_caption.position = Vector2(middle - _caption.size.x / 2.0, _window.position.y + _window.size.y + 29 * UiTheme.PX - _caption.size.y)


## Tells the scene what to draw: the close-up at the window's size, or nothing.
func _tell_view() -> void:
	_view.texture = close_up
	var want := _window.size if _window.visible and _view.visible else Vector2.ZERO
	if want == _told or not visible or _warming:
		return
	_told = want
	on_view.call(true, want)


func _click() -> void:
	_rules.fx.sound("click")


# --- Tabs and picking -------------------------------------------------------------------------------------------------

func _show_tab(tab: String, tries := true) -> void:
	_tab = tab
	_picked = ""
	if tab == "decor":
		for d in Wardrobe.slot_items("decor"):
			if d.town == _state.current_town:
				_picked = d.id
				break
	elif not FLAT.has(tab):
		_picked = Wardrobe.equipped(_state, tab).get("id", "")
		if _picked == "" and tab in ["outfit", "brand"]:
			_picked = Wardrobe.slot_items(tab)[0].id
	for id: String in _tab_buttons:
		var on := id == tab
		_style(_tab_buttons[id], UiTheme.AQUA if on else Color.WHITE, 16, 2, 1 if on else 3)
		((_tab_buttons[id] as Button).get_node("column/words") as Label).add_theme_color_override("font_color", Color.WHITE if on else UiTheme.NAVY)
	if tries:
		_try_on()
	_lay_out()
	_fill()
	_scroll.scroll_vertical = 0


## Goes to an item's own tab, picked (from Today or a set).
func _jump(id: String) -> void:
	_show_tab(Wardrobe.items[id].slot)
	_pick(id)
	_find_in = 3


## Something owned is put on straight away; something else is only tried on until it's bought. A decoration is only
## picked: the button under the shelves puts it away or back up.
func _pick(id: String) -> void:
	_picked = id
	if _tab != "decor":
		var on: String = Wardrobe.equipped(_state, _tab).get("id", "")
		if id == "" and on != "" and _tab != "outfit":
			Wardrobe.unequip(_state, _tab)
			_changed()
		elif id != "" and on != id and Wardrobe.owns(_state, id):
			Wardrobe.equip(_state, id)
			_changed()
	_try_on()
	_fill()


## Shows the picked item (bought or not) and points the close-up at it; one that can't be seen from this town (its
## decoration goes up in another) shows its picture.
func _try_on() -> void:
	if FLAT.has(_tab):
		_dresser.try_on("", "")
		return
	var seen := _dresser.try_on(_tab, _picked)
	_view.visible = seen
	for old in _photo.get_children():
		_photo.remove_child(old)
		old.queue_free()
	if not seen:
		_photo.add_child(ShopTile.picture(Wardrobe.items[_picked], minf(_window.size.x, _window.size.y) / UiTheme.PX * 0.8))
	_tell_view()


## Something was put on, off, up or away: it's saved, and may finish a set.
func _changed() -> void:
	_rules.save_asked = true
	_rules.check_earned()


# --- What's on the shelves --------------------------------------------------------------------------------------------

func _fill() -> void:
	_gems.text = str(int(_state.gems))
	_more.visible = not _rules.purchases.on_sale().is_empty()
	for part: Control in [_body, _foot]:
		for old in part.get_children():
			part.remove_child(old)
			old.queue_free()
	_live.clear()
	match _tab:
		"today":
			_fill_today()
		"sets":
			_fill_sets()
		"boosts":
			_fill_boosts()
		_:
			_fill_items()
	_place_soon()


## How many tiles go across, and how wide each is (CSS px): three (four of a set's) upright, as many as fit sideways.
func _grid(small := false) -> Array:
	var gap := 8.0 if small else 10.0
	var least := 84.0 if small else 104.0
	var across := floori((_shelf + gap) / (least + gap)) if _wide else (4 if small else 3)
	return [across, (_shelf - gap * (across - 1)) / across]


func _add_grid(small := false) -> GridContainer:
	var g := GridContainer.new()
	g.columns = _grid(small)[0]
	g.add_theme_constant_override("h_separation", int((8 if small else 10) * UiTheme.PX))
	g.add_theme_constant_override("v_separation", int((10 if small else 14) * UiTheme.PX))
	_body.add_child(g)
	return g


## A row that isn't full keeps its tiles the size of the others'.
func _fill_row(g: GridContainer) -> void:
	while g.get_child_count() % g.columns != 0:
		var space := Control.new()
		space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		space.mouse_filter = Control.MOUSE_FILTER_IGNORE
		g.add_child(space)


func _perk_now(item: Dictionary) -> Dictionary:
	return Perks.leveled(item.perk, Wardrobe.item_level(_state, item.id) if Wardrobe.owns(_state, item.id) else 1)


## A tile for an item ({}: the slot's "none").
func _tile(item: Dictionary, slot: String, worn: bool, small := false) -> ShopTile:
	var owned: bool = item.is_empty() or Wardrobe.owns(_state, item.id)
	var t := ShopTile.new(item.get("rarity", "common"), _grid(small)[1], small)
	t.add_picture(item, 64.0 if _wide and size.y < 420.0 * UiTheme.PX else 84.0)
	t.add_line(item.name if not item.is_empty() else Words.t("shopNoHat" if slot == "hat" else "shopNoTrail"), 12 if small else 15, UiTheme.NAVY)
	# What it does while worn, dimmed where it doesn't work (a town's own perk, seen from another town).
	if item.has("perk") and not small:
		var works := Perks.works_in(item.perk, _state.current_town)
		t.add_tag(Words.perk_short(_perk_now(item)), 11, Color("#187a4e") if works else QUIET, Color("#e1f6ea") if works else Color("#eef2f4"))
		var level := Wardrobe.item_level(_state, item.id) if owned else 1
		if level > 1:
			t.add_line("★".repeat(level), 12, UiTheme.SUN_DEEP if level >= Wardrobe.MAX_LEVEL else Color("#2f80d1"), false)
		if item.perk.get("town", "") == _state.current_town:
			t.badge("📍", "", false)
		if owned and level >= Wardrobe.MAX_LEVEL:
			t.gild()
	if owned:
		# On (worn, in use, up), or that it's the player's.
		var says := ""
		if worn:
			says = Words.t("shopUp" if slot == "decor" else "shopUsing" if slot == "brand" else "shopOn")
		elif not item.is_empty():
			says = Words.t("shopFree" if item.gems == 0 and not item.has("earn") else "shopOwned")
		if says != "":
			t.add_tag(says, 11 if small else 12, Color.WHITE if worn else UiTheme.SOFT, UiTheme.AQUA if worn else Color("#dbe9ee"))
	elif item.has("earn"):
		t.add_icon("lock", 18)
	else:
		var cost := Wardrobe.price_of(_state, item.id, _rules.today())
		t.add_price(cost, int(item.gems), _state.gems < cost)
		var featured: Dictionary = _state.wardrobe.featured
		if featured.date == _rules.today() and featured.ids.has(item.id) and not small:
			if featured.sale == item.id:
				t.badge("−%d%%" % roundi(Data.shop.featured.discount * 100.0))
			else:
				t.badge("", "star")
	return t


## The items' tabs: the Perks filter, the tiles (the decorations under their towns, this one's first), a hint, and the
## picked item's name, what it does and its button.
func _fill_items() -> void:
	var slot := _tab
	_body.add_child(_filter_row())
	var shown := Wardrobe.slot_items(slot).filter(func(item: Dictionary) -> bool: return _family == "" or (item.has("perk") and FAMILIES[_family].has(item.perk.kind)))
	if slot == "decor":
		var towns: Array[String] = [_state.current_town]
		for item: Dictionary in Wardrobe.slot_items("decor"):
			if not towns.has(item.town):
				towns.append(item.town)
		for town in towns:
			var here := shown.filter(func(item: Dictionary) -> bool: return item.town == town)
			if here.is_empty():
				continue
			_add_heading(Words.town_name(town))
			var g := _add_grid()
			for item: Dictionary in here:
				g.add_child(_item_tile(item))
			_fill_row(g)
	else:
		var g := _add_grid()
		if slot in ["hat", "trail"] and _family == "":
			g.add_child(_item_tile({}))
		for item: Dictionary in shown:
			g.add_child(_item_tile(item))
		_fill_row(g)
	_add_hint("%s %s" % [Words.t(HINTS.get(slot, "shopHint")), Words.t("shopEarn")])
	var item: Dictionary = Wardrobe.items.get(_picked, {})
	_fill_caption(item)
	_fill_foot(item)


func _item_tile(item: Dictionary) -> ShopTile:
	var id: String = item.get("id", "")
	var on: String = Wardrobe.equipped(_state, _tab).get("id", "") if _tab != "decor" else ""
	var worn := false
	if _tab == "decor":
		worn = Wardrobe.decor_shown(_state, id)
	else:
		# (With nothing chosen, the free outfit and brand are the ones on.)
		worn = on == id or (on == "" and id != "" and _tab in ["outfit", "brand"] and item.gems == 0)
	var t := _tile(item, _tab, worn)
	if id == _picked:
		t.ring()
		_picked_tile = t
	t.tapped.connect(func() -> void:
		_click()
		_pick(id))
	return t


## Under the close-up: what's picked, and how rare it is (or how much has been collected).
func _fill_caption(item: Dictionary) -> void:
	var px := UiTheme.PX
	var tag := StyleBoxFlat.new()
	tag.set_corner_radius_all(int(12 * px))
	tag.set_border_width_all(int(2 * px))
	tag.content_margin_left = 9 * px
	tag.content_margin_right = 9 * px
	var looks := [Color("#b9cfd6"), Color("#f1f8fa"), UiTheme.SOFT]
	if item.is_empty():
		_caption_name.text = Words.t("shopNoHat" if _tab == "hat" else "shopNoTrail")
		var c := Wardrobe.collection(_state)
		_caption_tag.text = Words.t("shopCollection", {"owned": c.owned, "total": c.total})
	else:
		_caption_name.text = item.name
		_caption_tag.text = Words.t("rarity_" + item.rarity)
		match item.rarity:
			"rare":
				looks = [Color("#2f80d1"), Color("#e3f1ff"), Color("#1d5d9e")]
			"epic":
				looks = [Color("#8a4fd8"), Color("#f3e9ff"), Color("#5e2fa3")]
			"legendary":
				looks = [UiTheme.SUN_DEEP, UiTheme.SUN, Color("#6b4300")]
	tag.border_color = looks[0]
	tag.bg_color = looks[1]
	_caption_tag.add_theme_color_override("font_color", looks[2])
	(_caption_tag.get_parent() as PanelContainer).add_theme_stylebox_override("panel", tag)


## Under the shelves: a line of anything to know, and the one big button ("No hat" needs none: tapping its tile already
## took the hat off).
func _fill_foot(item: Dictionary) -> void:
	if item.is_empty():
		return
	var id: String = item.id
	var owned := Wardrobe.owns(_state, id)
	var here := _state.current_town
	var notes: Array[String] = []
	var level := Wardrobe.item_level(_state, id) if owned else 1
	if item.has("perk"):
		notes.append(Words.perk_long(_perk_now(item)) + ("" if Perks.works_in(item.perk, here) else " (%s)" % Words.t("perkNotHere")))
	# An owned item with a perk can be raised a level: what the next one gives, and a button for it.
	var up_cost := Wardrobe.level_up_cost(_state, id)
	var level_button: Button = null
	if up_cost >= 0:
		notes.append(Words.t("levelNext", {"level": level + 1, "perk": Words.perk_short(Perks.leveled(item.perk, level + 1))}))
		level_button = _action(Words.t("levelUp", {"gems": up_cost}), Color("#2f80d1"), Color.WHITE, false, item.slot == "decor" and not _wide)
		level_button.disabled = _state.gems < up_cost
		level_button.pressed.connect(func() -> void: _level_up(item))
	elif item.has("perk") and owned and level >= Wardrobe.MAX_LEVEL:
		notes.append(Words.t("levelTop"))
	# A decoration for another town goes up there, not here.
	if item.slot == "decor" and item.town != here:
		notes.append(Words.t("shopElsewhere", {"town": Words.town_name(item.town)}))
	var action: Button
	if item.slot == "decor" and owned:
		var up := Wardrobe.decor_shown(_state, id)
		action = _action(Words.t("shopPutAway" if up else "shopPutUp"), Color.WHITE if up else UiTheme.AQUA, UiTheme.NAVY if up else Color.WHITE, false, level_button != null and not _wide)
		action.pressed.connect(func() -> void:
			_click()
			Wardrobe.toggle_decor(_state, id)
			_changed()
			_try_on()
			_fill())
	elif item.has("earn") and not owned:
		notes.append(Words.earn_text(item.earn))
		action = _action("🔒 " + Words.t("shopEarned"), UiTheme.AQUA)
		action.disabled = true
	elif not owned:
		var cost := Wardrobe.price_of(_state, id, _rules.today())
		action = _action(Words.t("shopGet", {"gems": cost}), UiTheme.PINK)
		action.disabled = _state.gems < cost
		if action.disabled:
			notes.append(Words.t("shopNeed", {"gems": cost - int(_state.gems)}))
		action.pressed.connect(func() -> void: _buy(item))
	elif level_button == null:
		# (With a level still to buy, that's the one button: the tile says it's worn.)
		action = _action(Words.t("shopInUse" if item.slot == "brand" else "shopWearing"), UiTheme.MINT, UiTheme.NAVY, true)
		action.disabled = true
	if not notes.is_empty():
		_foot.add_child(_words(" · ".join(notes), 14, _shelf + 12.0))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", int(8 * UiTheme.PX))
	for b: Button in [action, level_button]:
		if b != null:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			# (Two share the line as their words need.)
			b.size_flags_stretch_ratio = b.custom_minimum_size.x
			buttons.add_child(b)
	_foot.add_child(buttons)


func _buy(item: Dictionary) -> void:
	if Wardrobe.buy(_state, item.id, _rules.today()) != "bought":
		return
	_rules.check_earned()
	_rules.stats.event("item_bought", {"item_id": item.id, "slot": item.slot, "rarity": item.rarity, "gems": item.gems, "town": _state.current_town})
	_cheer("confetti", "🛍️ %s%s" % [Words.t("shopBought", {"name": item.name}), " " + Words.perk_short(item.perk) if item.has("perk") else ""])


func _level_up(item: Dictionary) -> void:
	if not Wardrobe.level_up(_state, item.id):
		return
	_rules.stats.event("item_leveled", {"item_id": item.id, "level": Wardrobe.item_level(_state, item.id), "town": _state.current_town})
	_cheer("sparkle", "⭐ " + Words.t("levelReached", {"name": item.name, "level": Wardrobe.item_level(_state, item.id)}))


func _cheer(kind: String, words: String) -> void:
	_rules.fx.sound("reward")
	var at := _rules.hero.position
	_rules.fx.burst(kind, Vector3(at.x, 2.2, at.y), 24, 3.5, 0.6)
	_rules.toasts.append(words)
	_rules.save_asked = true
	_try_on()
	_fill()


## The big button under the shelves (`shares`: there's another beside it). The emoji in its words are drawn (a gem, a
## lock).
func _action(words: String, fill: Color, ink := Color.WHITE, done := false, shares := false) -> Button:
	var px := UiTheme.PX
	var small := _wide and size.y < 420.0 * px
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = (48 if small else 62) * px
	_style(b, fill, 20 if small else 24, 4, 4 if small else 6, fill if done else Color("#b7c6cd"), ink, ink if done else Color("#f4f8fa"))
	_say(b, words, 19 if shares else 21 if small else 26, ink, 10.0 if shares else 14.0)
	return b


## Puts words on a button, with the icons in them drawn, `pad` CSS px from its ends.
static func _say(b: Button, words: String, css: float, ink: Color, pad := 14.0) -> void:
	for old in b.get_children():
		b.remove_child(old)
		old.queue_free()
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", int(css * 0.25 * UiTheme.PX))
	var drawn := {"💎": "gem", "🔒": "lock"}
	var plain := ""
	var long := 2.0 * pad
	for word in Array(words.split(" ")) + [""]:
		if word != "" and not drawn.has(word):
			plain += ("" if plain == "" else " ") + word
			continue
		if plain != "":
			row.add_child(UiTheme.label(plain, css, ink))
			long += UiTheme.width(plain, css) + css * 0.25
			plain = ""
		if word != "":
			row.add_child(Icons.rect(drawn[word], css * 1.1))
			long += css * 1.35
	b.add_child(row)
	b.custom_minimum_size.x = maxf(b.custom_minimum_size.x, long * UiTheme.PX)


# --- Pieces -----------------------------------------------------------------------------------------------------------

## The Perks filter: a row of chips that slides sideways, one for each family (and All).
func _filter_row() -> Control:
	var slide := ScrollContainer.new()
	slide.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	slide.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	slide.mouse_filter = Control.MOUSE_FILTER_PASS
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(6 * UiTheme.PX))
	slide.add_child(row)
	for f: String in [""] + FAMILIES.keys():
		var b := _chip(Words.t("pf_" + f) if f != "" else Words.t("perkFilterAll"), _family == f)
		b.pressed.connect(func() -> void:
			_click()
			_family = f
			_filter_at = slide.scroll_horizontal
			_fill())
		row.add_child(b)
	# (Filled again, it stays where it was slid to.)
	slide.ready.connect(func() -> void: slide.set_deferred("scroll_horizontal", _filter_at))
	return slide


## A small rounded switch.
func _chip(words: String, on: bool, css := 13.0) -> Button:
	var px := UiTheme.PX
	var b := Button.new()
	b.text = words
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.add_theme_font_override("font", UiTheme.body)
	b.add_theme_font_size_override("font_size", int(css * px))
	var box := StyleBoxFlat.new()
	box.bg_color = UiTheme.AQUA if on else Color.WHITE
	box.border_color = UiTheme.INK if on else PALE_EDGE
	box.set_border_width_all(int(2 * px))
	box.set_corner_radius_all(int(16 * px))
	box.content_margin_left = 13 * px
	box.content_margin_right = 13 * px
	box.content_margin_top = 5 * px
	box.content_margin_bottom = 5 * px
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, box)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, Color.WHITE if on else UiTheme.NAVY)
	return b


## Words that wrap at `width` CSS px (the shelves' own if not given), in the middle or from the left.
func _words(text: String, css: float, width := 0.0, colour := UiTheme.SOFT, middle := true, display := false) -> Label:
	var l := UiTheme.label(text, css, colour, display)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = (width if width > 0.0 else _shelf) * UiTheme.PX
	l.size.x = l.custom_minimum_size.x
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if middle else HORIZONTAL_ALIGNMENT_LEFT
	return l


func _add_hint(text: String) -> void:
	_body.add_child(_words(text, 13))


## A small heading over part of a tab, with a word at its other end.
func _add_heading(text: String, side := "") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(8 * UiTheme.PX))
	var most := _shelf - (90.0 if side != "" else 0.0)
	var l := ShopTile.line(text, 18, UiTheme.NAVY, most)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(l)
	if side != "":
		var s := _words(side, 12, _shelf - minf(most, UiTheme.width(text, 18)) - 10.0)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(s)
	_body.add_child(row)


## A white card: a picture, words, and maybe a button.
func _add_card(picture: Control, title: String, words: String, button: Button = null) -> Label:
	var px := UiTheme.PX
	var card := PanelContainer.new()
	var box := UiTheme.panel(Color.WHITE, 20, 3, 4)
	box.content_margin_left = 13 * px
	box.content_margin_right = 13 * px
	box.content_margin_top = 11 * px
	box.content_margin_bottom = 12 * px
	card.add_theme_stylebox_override("panel", box)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(10 * px))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(picture)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	column.add_theme_constant_override("separation", int(1 * px))
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var beside := _shelf - 26.0 - 48.0 - 10.0 - (button.custom_minimum_size.x / px + 10.0 if button != null else 0.0)
	column.add_child(_words(title, 16, beside, UiTheme.NAVY, false, true))
	var what := _words(words, 13, beside, UiTheme.SOFT, false)
	column.add_child(what)
	row.add_child(column)
	if button != null:
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(button)
	card.add_child(row)
	_body.add_child(card)
	return what


## An icon in a pale circle, for a card.
static func _disc(icon: String) -> Control:
	var px := UiTheme.PX
	var disc := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color("#eef4f6")
	box.set_corner_radius_all(int(24 * px))
	box.set_content_margin_all(9 * px)
	disc.add_theme_stylebox_override("panel", box)
	disc.custom_minimum_size = Vector2.ONE * 48 * px
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.add_child(Icons.rect(icon, 30))
	return disc


## A button on a card or a row ("💎 15", "Wear").
func _use_button(words: String, on_tap: Callable, off := false) -> Button:
	var px := UiTheme.PX
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.custom_minimum_size = Vector2(76, 46) * px
	_style(b, UiTheme.AQUA, 18, 3, 4, Color("#e3eef1"), Color.WHITE, QUIET, PALE_EDGE)
	b.disabled = off
	_say(b, words, 18, QUIET if off else Color.WHITE)
	b.pressed.connect(func() -> void:
		_click()
		on_tap.call())
	return b


## A rounded box with a pale edge: a working perk, a loadout.
static func _pale_box(fill: Color, edge: Color, radius: float) -> PanelContainer:
	var px := UiTheme.PX
	var p := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(int(2 * px))
	box.set_corner_radius_all(int(radius * px))
	box.content_margin_left = 13 * px
	box.content_margin_right = 13 * px
	box.content_margin_top = 8 * px
	box.content_margin_bottom = 9 * px
	p.add_theme_stylebox_override("panel", box)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


# --- Today ------------------------------------------------------------------------------------------------------------

## What's working for the hero here, the loadouts, today's picks (one of them a deal), and next week's gift.
func _fill_today() -> void:
	_fill_perks()
	_fill_loadouts()
	_add_heading("⭐ " + Words.t("shopTodayPicks"), Words.t("shopNewPicks", {"time": _until_midnight()}))
	var picks := Wardrobe.featured_today(_state, _rules.today())
	if picks.is_empty():
		_add_hint(Words.t("shopAllOwned"))
	else:
		var g := _add_grid()
		for item: Dictionary in picks:
			var t := _tile(item, item.slot, false)
			t.add_line(Words.t(TABS.filter(func(tab: Array) -> bool: return tab[0] == item.slot)[0][2]).to_upper(), 10, UiTheme.SOFT, false)
			t.tapped.connect(func() -> void:
				_click()
				_jump(item.id))
			g.add_child(t)
		_fill_row(g)
	if _rules.ads.has_rewarded():
		var left := Wardrobe.ad_gems_left(_state, _rules.today())
		var gems := int(Data.ads.gemAd.gems)
		var b := _use_button(_rules.ads.label("+%d 💎" % gems), func() -> void: watch("gems", func() -> void:
			_rules.claim_ad_gems()
			_changed()), left <= 0)
		_add_card(_disc("gem"), Words.t("freeGemsTitle" if _rules.purchases.no_ads() else "shopAdTitle", {"gems": gems}), Words.t("shopAdLeft", {"n": left}) if left > 0 else Words.t("shopAdDone"), b)
	_fill_store()
	var gift := Wardrobe.next_gift(_state)
	if not gift.is_empty():
		var days := Daily.days_to_gift(_state, _rules.today())
		var key := "shopGiftToday" if days <= 0 else "shopGiftTomorrow" if days == 1 else "shopGiftDays"
		_add_card(_disc("gift"), Words.t("shopGiftTitle"), Words.t(key, {"name": gift.name, "n": days}))
	_add_hint(Words.t("shopEarn"))


## The gem counter tapped: to the gem packs, if there are any.
func _to_store() -> void:
	if not _more.visible:
		return
	_click()
	if _tab != "today":
		_show_tab("today")
	# (Once the page has its shape.)
	for i in 3:
		await get_tree().process_frame
	if is_instance_valid(_store_at) and _store_at.is_inside_tree():
		_scroll.scroll_vertical = int(_store_at.position.y)


## What's sold for money: the "no ads" pack and the gem packs, at the store's own prices (nothing while it has none).
func _fill_store() -> void:
	var store := _rules.purchases
	var sold := store.on_sale()
	if store.no_ads():
		_add_card(_disc("crown"), Words.t("storeNoAds"), Words.t("storeNoAdsOwned"))
	if sold.is_empty():
		return
	_add_heading(Words.t("storeTitle"))
	_store_at = _body.get_child(-1)
	for p in sold:
		var b := _use_button(p.price, func() -> void: store.buy(p.id), store.buying != "")
		if store.buying == "":
			_style(b, UiTheme.NOTE_DARK, 18, 3, 4)
		if p.id == Purchases.NO_ADS:
			_add_card(_disc("crown"), Words.t("storeNoAds"), Words.t("storeNoAdsWords"), b)
		else:
			_add_card(_disc("gem"), Words.t("storeGems", {"gems": p.gems}), Words.t(p.words), b)


## Hours and minutes until midnight (when the picks change).
static func _until_midnight() -> String:
	var now := Time.get_datetime_dict_from_system()
	var minutes := maxi(1, 1440 - (int(now.hour) * 60 + int(now.minute)))
	return "%dh %02dm" % [minutes / 60, minutes % 60]


## Each thing worn or up with a perk that works in this town, and any set complete.
func _fill_perks() -> void:
	var town := _state.current_town
	_add_heading("✨ " + Words.t("myPerks", {"town": Words.town_name(town)}))
	var here := Perks.sources(_state).filter(func(s: Dictionary) -> bool: return Perks.works_in(s.perk, town))
	if here.is_empty():
		_add_hint(Words.t("myPerksNone"))
	else:
		var list := GridContainer.new()
		list.columns = 2 if _wide else 1
		list.add_theme_constant_override("h_separation", int(8 * UiTheme.PX))
		list.add_theme_constant_override("v_separation", int(6 * UiTheme.PX))
		var width := (_shelf - 8.0 * (list.columns - 1)) / list.columns - 26.0
		for s: Dictionary in here:
			var box := _pale_box(Color("#effaf4"), Color("#bfe7d1"), 14)
			var column := VBoxContainer.new()
			column.add_theme_constant_override("separation", 0)
			column.add_child(_words(("📖 " if s.set else "") + s.name, 15, width, UiTheme.NAVY, false, true))
			column.add_child(_words(Words.perk_long(s.perk, false), 13, width, UiTheme.NAVY, false))
			box.add_child(column)
			list.add_child(box)
		_body.add_child(list)
	if Perks.pay_capped(_state, town):
		_add_hint(Words.t("myPerksCapped"))


## The saved loadouts: put one on, keep what's worn as one, and choose the one that goes on by itself in this town.
func _fill_loadouts() -> void:
	var px := UiTheme.PX
	var town := _state.current_town
	var list: Array = _state.wardrobe.loadouts
	_add_heading("🎽 " + Words.t("loadouts"), Words.t("loadoutAutoHere") if Wardrobe.auto_loadout(_state, town) >= 0 else "")
	var keep := func(i: int) -> void:
		Wardrobe.save_loadout(_state, i, Words.t("loadout_" + town), town)
		_changed()
		_fill()
	for i in list.size():
		var loadout: Dictionary = list[i]
		var worn := Wardrobe.loadout_worn(_state, i)
		var box := _pale_box(Color("#e6fafb") if worn else Color.WHITE, UiTheme.AQUA if worn else PALE_EDGE, 16)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", int(8 * px))
		var wear := _use_button(Words.t("loadoutWorn" if worn else "loadoutWear"), func() -> void:
			if Wardrobe.wear_loadout(_state, i):
				_rules.stats.event("loadout_worn", {"town": town, "auto": 0})
				_changed()
			_try_on()
			_fill(), worn)
		var save := _use_button(Words.t("loadoutSave"), keep.bind(i))
		var width := _shelf - 26.0 - (wear.custom_minimum_size.x + save.custom_minimum_size.x) / px - 16.0
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", int(3 * px))
		column.add_child(_words(loadout.name if loadout.name != "" else Words.t("loadoutNumber", {"n": i + 1}), 15, width, UiTheme.NAVY, false, true))
		var names: Array = loadout.items.values().map(func(id: String) -> String: return Wardrobe.items.get(id, {}).get("name", "")).filter(func(n: String) -> bool: return n != "")
		column.add_child(_words(" · ".join(names), 12, width, UiTheme.NAVY, false))
		var auto := _chip("📍 " + Words.t("loadoutAuto", {"town": Words.town_name(loadout.town)}) if loadout.auto else Words.t("loadoutAutoOff"), loadout.auto, 11)
		auto.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		auto.pressed.connect(func() -> void:
			_click()
			if loadout.auto and loadout.town == town:
				loadout.auto = false
			else:
				# One per town: this one now, any other for here off.
				for other: Dictionary in list:
					if other.town == town:
						other.auto = false
				loadout.auto = true
				loadout.town = town
			_changed()
			_fill())
		row.add_child(column)
		row.add_child(wear)
		row.add_child(save)
		var all := VBoxContainer.new()
		all.add_theme_constant_override("separation", int(6 * px))
		all.add_child(row)
		all.add_child(auto)
		box.add_child(all)
		_body.add_child(box)
	if list.size() < Wardrobe.LOADOUT_SLOTS:
		_body.add_child(_use_button("➕ " + Words.t("loadoutNew"), keep.bind(list.size())))


# --- The sets ---------------------------------------------------------------------------------------------------------

## The collection book: everything owned so far, the titles, the sets, and the things only earned.
func _fill_sets() -> void:
	var px := UiTheme.PX
	var c := Wardrobe.collection(_state)
	var book := PanelContainer.new()
	var book_box := UiTheme.panel(Color.WHITE, 20, 3, 4)
	book_box.content_margin_left = 17 * px
	book_box.content_margin_right = 17 * px
	book_box.content_margin_top = 12 * px
	book_box.content_margin_bottom = 14 * px
	book.add_theme_stylebox_override("panel", book_box)
	book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(7 * px))
	column.add_child(_words("📖 " + Words.t("shopCollection", {"owned": c.owned, "total": c.total}), 18, _shelf - 34.0, UiTheme.NAVY, false, true))
	column.add_child(Sheet.progress(float(c.owned) / maxf(1.0, c.total), 100))
	book.add_child(column)
	_body.add_child(book)
	# Titles to wear.
	var earned := Wardrobe.titles(_state)
	if not earned.is_empty():
		_add_heading(Words.t("shopTitles"))
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", int(8 * px))
		row.add_theme_constant_override("v_separation", int(8 * px))
		for s: Dictionary in [{}] + earned:
			var id: String = s.get("id", "")
			var b := _chip("%s %s" % [s.icon, s.title] if id != "" else Words.t("shopNoTitle"), _state.wardrobe.title == id, 15)
			b.pressed.connect(func() -> void:
				_click()
				if Wardrobe.choose_title(_state, id):
					_changed()
				_fill())
			row.add_child(b)
		_body.add_child(row)
	var active := Wardrobe.active_sets(_state)
	for s: Dictionary in Data.shop.sets:
		var progress := Wardrobe.set_progress(_state, s)
		_add_heading("%s %s" % [s.icon, s.name], "✓ " + s.title if progress.done else "%d/%d · %s" % [progress.owned, progress.total, Words.t("shopSetTitle", {"title": s.title})])
		# What it does worn (and up) all together, and whether it's doing it now.
		if s.has("bonus"):
			var on: bool = active.has(s) and Perks.works_in(s.bonus, _state.current_town)
			_body.add_child(_words(Words.t("setBonus", {"perk": Words.perk_long(s.bonus)}) + (" · " + Words.t("setBonusOn") if on else ""), 13, 0.0, Color("#187a4e") if on else UiTheme.SOFT, false))
		var g := _add_grid(true)
		for id: String in s.items + [s.reward]:
			var item: Dictionary = Wardrobe.items.get(id, {})
			if item.is_empty():
				continue
			var t := _tile(item, item.slot, false, true)
			t.tapped.connect(func() -> void:
				_click()
				_jump(id))
			g.add_child(t)
		_fill_row(g)
	# The things only earned (not a set's reward): finishing a town, a rank, a prize ribbon.
	_add_heading("🏅 " + Words.t("shopEarnedOnly"))
	for slot: String in ["hat", "trail", "decor"]:
		for item in Wardrobe.slot_items(slot):
			if not item.has("earn") or item.earn.has("set"):
				continue
			var got := Wardrobe.owns(_state, item.id)
			var b := _use_button("", func() -> void: _jump(item.id), not got)
			var mark := Icons.rect("check" if got else "lock", 22)
			mark.set_anchors_preset(Control.PRESET_FULL_RECT)
			b.add_child(mark)
			_add_card(ShopTile.picture(item, 48), item.name, Words.earn_text(item.earn), b)


# --- The boosts -------------------------------------------------------------------------------------------------------

func _fill_boosts() -> void:
	for kind: String in Boosts.KINDS:
		if not _rules.boosts.out(kind):
			continue
		var gems := _rules.boosts.gems(kind)
		var words := _boost_words(kind)
		var ad := _boost_by_ad(kind)
		var use := _use_button(Words.t("free") if ad and _rules.purchases.no_ads() else ("📺 / 💎 %d" % gems if ad else "💎 %d" % gems) if gems > 0 else "📺" if ad else "💎", func() -> void: offer_boost(kind), not _rules.boosts.ready(kind))
		var what := _add_card(_disc(BOOST_ICONS[kind]), words[0], words[2] if words[2] != "" else words[1], use)
		if words[2] != "":
			what.add_theme_color_override("font_color", Color("#12858b"))
		# The times on it tick; once it's running or ready again, the card changes.
		var was_ready := _rules.boosts.ready(kind)
		_live.append(func() -> void:
			if _rules.boosts.ready(kind) != was_ready:
				_fill.call_deferred()
				return
			var now := _boost_words(kind)
			what.text = now[2] if now[2] != "" else now[1])
	_add_hint((Words.t("freeBoosts" if _rules.purchases.no_ads() else "boostsNote") + " " if _rules.ads.has_rewarded() else "") + Words.t("shopEarn"))
	set_process(true)


## A boost's title, what it does, and why it can't be used right now ("" if it can).
func _boost_words(kind: String) -> Array:
	var b := _rules.boosts
	match kind:
		"speed":
			var here := "" if _rules.kind() == "carWash" else "_" + _rules.kind()
			return [Words.t("speedTitle" + here), Words.t("speedBody" + here), "" if b.ready(kind) else Words.t("boostOn", {"time": Words.clock(b.left(kind))})]
		"convoy":
			return [Words.t("convoyTitle"), Words.t("convoyBody"), "" if b.ready(kind) else Words.t("boostWait", {"time": Words.clock(b.left(kind))})]
		"refill":
			return [Words.t("refillTitle"), Words.t("refillBody"), "" if b.ready(kind) else Words.t("boostFull")]
		"fix":
			return [Words.t("fixTitle"), Words.t("fixBody"), "" if b.ready(kind) else Words.t("boostNoFix")]
		"build":
			if b.building() == "":
				return [Words.t("boostBuild"), Words.t("boostBuildBody"), Words.t("boostNoBuild")]
			return [Words.t("buildTitle", {"name": _pad_name(b.building())}), Words.t("buildBodyHalved" if not _boost_by_ad(kind) else "freeBuildBody" if _rules.purchases.no_ads() else "buildBody", {"time": Words.clock(b.left(kind))}), ""]
	return [Words.t("finishTitle"), Words.t("finishBody", {"pad": _rules.pads.current.get("name", "")}), "" if b.ready(kind) else Words.t("boostNoFinish")]


static func _pad_name(id: String) -> String:
	for pad: Dictionary in Data.pads:
		if pad.id == id:
			return pad.name
	return id


func _build_offer(sheets: Sheet.Layer) -> void:
	_offer = Sheet.new("", "", 260)
	_offer.body.add_child(_offer_icon)
	_offer_title = UiTheme.label("", 22, UiTheme.NAVY)
	_offer_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_offer_title.custom_minimum_size.x = 260 * UiTheme.PX
	_offer.body.add_child(_offer_title)
	_offer_words = Sheet.text("", 14, UiTheme.SOFT, 260)
	_offer.body.add_child(_offer_words)
	_offer_ad = Sheet.button("📺 " + Words.t("watchAd"), UiTheme.SUN)
	_offer_ad.pressed.connect(func() -> void:
		_offer.close()
		var offered := _offered
		watch(offered.reward, func() -> void: offered.earned.call(true)))
	_offer.foot.add_child(_offer_ad)
	_offer_yes = Sheet.button("", UiTheme.PINK)
	_offer_yes.pressed.connect(func() -> void:
		_offer.close()
		if _state.gems >= _offered.gems:
			_offered.earned.call(false))
	_offer.foot.add_child(_offer_yes)
	var no := Sheet.button(Words.t("notNow"))
	no.pressed.connect(_offer.close)
	_offer.foot.add_child(no)
	sheets.add_child(_offer)


## Whether an ad can pay for a boost now (a building's wait is halved by one only once).
func _boost_by_ad(kind: String) -> bool:
	return _rules.ads.has_rewarded() and not (kind == "build" and _rules.boosts.halved())


## Closes the shop and offers a boost for an ad or gems (it shows in the town).
func offer_boost(kind: String) -> void:
	if not _rules.boosts.ready(kind):
		return
	close()
	var words := _boost_words(kind)
	ask(BOOST_ICONS[kind], words[0], words[1], _rules.boosts.gems(kind), BOOST_REWARDS[kind], func(by_ad: bool) -> void:
		if _rules.boosts.use(kind, by_ad):
			_rules.fx.sound("reward")
			_rules.save_asked = true, _boost_by_ad(kind))


## The pay of a golden job again, for an ad or gems.
func offer_double(pay: float) -> void:
	var gems := int(Data.ads.jobDouble.gems)
	ask("star", Words.t("jobDoubleTitle"), Words.t("freeDoubleBody" if _rules.purchases.no_ads() else "jobDoubleBody", {"cash": Economy.format_cash(pay)}), gems, "double-job", func(by_ad: bool) -> void:
		if not by_ad:
			_state.gems -= gems
		_rules.double_job(pay))


## "Watch an ad, or pay gems, or not now" (src/ui/dialog.ts `offer`). `earned(by_ad)` runs if it's paid for: with
## gems, it takes them itself.
func ask(icon: String, title: String, words: String, gems: int, reward_id: String, earned: Callable, by_ad := true) -> void:
	if _offer.visible or _rules.ads.busy:
		return
	_offered = {"reward": reward_id, "gems": gems, "earned": earned}
	for old in _offer_icon.get_children():
		_offer_icon.remove_child(old)
		old.queue_free()
	_offer_icon.add_child(Icons.rect(icon, 56))
	_offer_title.text = title
	_offer_words.text = words
	_offer_ad.visible = by_ad and _rules.ads.has_rewarded()
	_offer_ad.text = Words.t("free") if _rules.purchases.no_ads() else "📺 " + Words.t("watchAd")
	# (Nothing to pay gems for when it's free, but a building: they finish it, where an ad only halves the wait.)
	_offer_yes.visible = not (_offer_ad.visible and _rules.purchases.no_ads()) or reward_id == BOOST_REWARDS.build
	_offer_yes.text = "💎 %d" % gems
	_offer_yes.disabled = _state.gems < gems
	_offer.open()


## Plays an ad, then `rewarded()` if it was watched to the end; if there was none to watch, says so.
func watch(reward_id: String, rewarded: Callable) -> void:
	if _rules.ads.busy:
		return
	_rules.ads.rewarded(reward_id, func(watched: bool) -> void:
		if watched:
			rewarded.call()
		else:
			_rules.toasts.append(Words.t("adFailed")))
