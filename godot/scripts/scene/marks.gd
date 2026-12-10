class_name Marks
extends RefCounted
## The flat signs pinned over the lot: each station's progress ring (src/systems/stations.ts), the mood bubble over a
## waiting car (src/ui/carBubbles.ts), the tutorial's bouncing hand and its few words (src/systems/guide.ts GuideHand)
## and the "+$15"s that float up and fade (Floaters). All drawn as interface on WorldLabels.

const BUBBLE_HEIGHT := 2.6
const FLOAT_LIFE := 1.1
const GUIDE_HEIGHT := 3.2


## A progress ring: a pale disc with a dark rim, a mint arc filling clockwise from the top (34 CSS px).
class Ring:
	extends Control
	var fill := 0.0
	var empty := false
	var hurry := false
	var _time := 0.0
	## What it was last drawn with (it's drawn again only when that changes).
	var _drawn := ""

	func _init() -> void:
		custom_minimum_size = Vector2.ONE * 34 * UiTheme.PX
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func tick(dt: float) -> void:
		_time += dt
		# The driver losing patience: the ring shakes.
		rotation = sin(_time * TAU / 0.5) * deg_to_rad(7) if hurry else 0.0
		pivot_offset = size / 2
		var key := "%d%s%s" % [roundi(fill * 100), empty, hurry]
		if key != _drawn:
			_drawn = key
			queue_redraw()

	func _draw() -> void:
		var px := UiTheme.PX
		var c := size / 2
		var r := 14.0 / 36.0 * size.x
		var track := Color("#ff5c6c") if empty else (Color(1, 0.36, 0.42, 0.55) if hurry else Color(1, 1, 1, 0.35))
		draw_circle(c + Vector2(0, px), r + 2.5 * px, Color(0, 0, 0, 0.12))
		draw_circle(c, r, track)
		draw_arc(c, r, 0, TAU, 48, Color(45 / 255.0, 52 / 255.0, 64 / 255.0, 0.45), 5.0 / 36.0 * size.x, true)
		if fill > 0.0:
			draw_arc(c, r, -PI / 2, -PI / 2 + TAU * fill, maxi(4, int(48 * fill)), UiTheme.MINT, 5.0 / 36.0 * size.x, true)


## A car's mood: a face over a patience bar, in a white bubble (gold for a VIP, with a crown).
class Bubble:
	extends PanelContainer
	var left := 1.0
	var mood := "happy"
	var vip := false
	var _face: Control
	var _bar: Control
	var _time := 0.0
	var _key := ""
	var _fill := -1

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", int(2 * UiTheme.PX))
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		_face = Control.new()
		_face.custom_minimum_size = Vector2(30, 18) * UiTheme.PX
		_face.draw.connect(_draw_face)
		box.add_child(_face)
		var bar := Control.new()
		bar.custom_minimum_size = Vector2(30, 5) * UiTheme.PX
		bar.draw.connect(_draw_bar.bind(bar))
		box.add_child(bar)
		_bar = bar
		add_child(box)
		_style()

	func _style() -> void:
		var edge := UiTheme.SUN_DEEP if vip else UiTheme.INK
		var box := UiTheme.panel(Color("#fff3c4") if vip else Color.WHITE, 12, 2, 2, edge)
		box.content_margin_left = 7 * UiTheme.PX
		box.content_margin_right = 7 * UiTheme.PX
		box.content_margin_top = 5 * UiTheme.PX
		box.content_margin_bottom = 6 * UiTheme.PX
		add_theme_stylebox_override("panel", box)

	func tick(dt: float) -> void:
		_time += dt
		pivot_offset = size / 2
		rotation = sin(_time * TAU / 0.5) * deg_to_rad(7) if mood == "grumpy" else 0.0
		var key := "%s%s" % [mood, vip]
		if key != _key:
			_key = key
			_style()
			_face.queue_redraw()
			_bar.queue_redraw()
		# The patience bar, drawn again only when it's moved a whole step (a hundredth).
		var fill := roundi(clampf(left, 0, 1) * 100)
		if fill != _fill:
			_fill = fill
			_bar.queue_redraw()

	func _draw_face() -> void:
		var s := _face.size
		var c := s / 2
		var r := s.y / 2 - 1
		if vip:
			var crown := Icons.texture("crown", int(18 * UiTheme.PX * 1.5))
			_face.draw_texture_rect(crown, Rect2(c - Vector2(r, r), Vector2(r, r) * 2), false)
			return
		var skin := Color("#ffd24a")
		_face.draw_circle(c, r, skin)
		_face.draw_arc(c, r, 0, TAU, 32, UiTheme.INK, 1.5 * UiTheme.PX, true)
		var eye := r * 0.14
		var ex := r * 0.36
		var ey := -r * 0.18
		_face.draw_circle(c + Vector2(-ex, ey), eye, UiTheme.INK)
		_face.draw_circle(c + Vector2(ex, ey), eye, UiTheme.INK)
		var w := 1.4 * UiTheme.PX
		match mood:
			"happy":
				_face.draw_arc(c + Vector2(0, r * 0.05), r * 0.5, 0.25 * PI, 0.75 * PI, 12, UiTheme.INK, w, true)
			"waiting":
				_face.draw_line(c + Vector2(-r * 0.35, r * 0.4), c + Vector2(r * 0.35, r * 0.4), UiTheme.INK, w, true)
			_:
				_face.draw_arc(c + Vector2(0, r * 0.75), r * 0.4, 1.2 * PI, 1.8 * PI, 12, UiTheme.INK, w, true)
				# Cross brows.
				_face.draw_line(c + Vector2(-ex - eye * 1.6, ey - eye * 2.6), c + Vector2(-ex + eye * 1.6, ey - eye * 1.4), UiTheme.INK, w, true)
				_face.draw_line(c + Vector2(ex + eye * 1.6, ey - eye * 2.6), c + Vector2(ex - eye * 1.6, ey - eye * 1.4), UiTheme.INK, w, true)

	func _draw_bar(bar: Control) -> void:
		var s := bar.size
		bar.draw_rect(Rect2(Vector2.ZERO, s), Color(45 / 255.0, 52 / 255.0, 64 / 255.0, 0.2))
		var colour := Color("#5cc45c") if mood == "happy" else (Color("#ffb800") if mood == "waiting" else Color("#ff5c6c"))
		if left > 0.0:
			bar.draw_rect(Rect2(Vector2.ZERO, Vector2(s.x * clampf(left, 0, 1), s.y)), colour)


var _labels: WorldLabels
var _rules: RoadsideRules
## Each station's ring: Station -> {"ring": Ring, "pin": Pin}.
var _rings := {}
## Each waiting car's bubble: Car -> {"bubble": Bubble, "pin": Pin}.
var _bubbles := {}
var _hand: TextureRect
var _hand_pin: WorldLabels.Pin
var _words: Label
var _words_box: PanelContainer
var _words_pin: WorldLabels.Pin
var _shown_text := ""
var _time := 0.0
## The contracts board's sign over its spot, with how many are done and waiting.
var _board_pin: WorldLabels.Pin
var _board_text: Label
## [{"pin", "control", "age"}]
var _floaters: Array[Dictionary] = []


func _init(labels: WorldLabels, rules: RoadsideRules) -> void:
	_labels = labels
	_rules = rules
	_hand = Icons.rect("down", 44)
	_hand_pin = _labels.add(_hand, Vector3.ZERO)
	_words_box = PanelContainer.new()
	var box := UiTheme.panel(Color.WHITE, 18, 3, 4)
	box.content_margin_left = 16 * UiTheme.PX
	box.content_margin_right = 16 * UiTheme.PX
	box.content_margin_top = 9 * UiTheme.PX
	box.content_margin_bottom = 10 * UiTheme.PX
	_words_box.add_theme_stylebox_override("panel", box)
	_words = UiTheme.label("", 17, UiTheme.NAVY)
	_words_box.add_child(_words)
	# Its pointer down to the hand.
	var pointer := Control.new()
	pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pointer.draw.connect(func() -> void:
		var px := UiTheme.PX
		var w := pointer.size.x / 2
		var bottom := pointer.size.y + 7 * px
		pointer.draw_colored_polygon(PackedVector2Array([Vector2(w - 10 * px, bottom), Vector2(w + 10 * px, bottom), Vector2(w, bottom + 12 * px)]), UiTheme.INK))
	_words_box.add_child(pointer)
	pointer.resized.connect(pointer.queue_redraw)
	_words_pin = _labels.add(_words_box, Vector3.ZERO, WorldLabels.Anchor.BOTTOM)
	_words_pin.keep_on_screen = true
	_hand_pin.shown = false
	_words_pin.shown = false


func update(dt: float) -> void:
	_time += dt
	_update_rings(dt)
	_update_bubbles(dt)
	_update_guide()
	_update_floaters(dt)
	_update_board()


## The board's sign ("📋 Contracts", with a badge of the finished ones), once it's built.
func _update_board() -> void:
	var spot: Variant = _rules.board_spot
	if spot == null:
		return
	if _board_pin == null:
		var box := PanelContainer.new()
		var style := UiTheme.panel(UiTheme.SUN, 14, 3, 3)
		style.content_margin_left = 10 * UiTheme.PX
		style.content_margin_right = 10 * UiTheme.PX
		style.content_margin_top = 4 * UiTheme.PX
		style.content_margin_bottom = 5 * UiTheme.PX
		box.add_theme_stylebox_override("panel", style)
		_board_text = UiTheme.label("📋 Contracts", 15, UiTheme.NAVY)
		box.add_child(_board_text)
		_board_pin = _labels.add(box, Vector3(spot.x, 0.3, spot.y + 1.0))
	var ready := Contracts.ready_count(_rules.state)
	var text := "📋 Contracts" + (" (%d)" % ready if ready > 0 else "")
	if _board_text.text != text:
		_board_text.text = text


## Floating texts asked for by the rules this frame.
func floater(text: String, at: Vector3, style: String) -> void:
	var size := {"cash": 23, "tip": 18, "star": 26, "combo": 19}.get(style, 23) as int
	var colour := UiTheme.SUN
	if style == "tip":
		colour = Color.WHITE
	elif style == "combo":
		colour = Color("#ff9fcc")
	var label := UiTheme.label(text, size, colour, true, 2)
	label.add_theme_constant_override("shadow_offset_y", int(4 * UiTheme.PX))
	label.add_theme_color_override("font_shadow_color", UiTheme.INK)
	label.add_theme_constant_override("shadow_outline_size", int(4 * UiTheme.PX))
	_floaters.append({"pin": _labels.add(label, at), "control": label, "age": 0.0})


func _update_floaters(dt: float) -> void:
	for i in range(_floaters.size() - 1, -1, -1):
		var f: Dictionary = _floaters[i]
		f.age += dt
		(f.pin as WorldLabels.Pin).at.y += dt * 1.6
		(f.control as Control).modulate.a = maxf(0.0, 1.0 - pow(f.age / FLOAT_LIFE, 2))
		if f.age >= FLOAT_LIFE:
			_labels.remove(f.pin)
			_floaters.remove_at(i)


func _update_rings(dt: float) -> void:
	for s: Station in _rules.traffic.all():
		var entry: Dictionary = _rings.get(s, {})
		if entry.is_empty():
			var ring := Ring.new()
			entry = {"ring": ring, "pin": _labels.add(ring, _ring_spot(s))}
			_rings[s] = entry
		var pin: WorldLabels.Pin = entry.pin
		var ring: Ring = entry.ring
		pin.shown = s.ring_visible
		ring.fill = s.ring_fill
		ring.empty = s.ring_empty
		ring.hurry = s.ring_hurry
		if s.ring_visible:
			ring.tick(dt)


static func _ring_spot(s: Station) -> Vector3:
	match s.def.get("ring", "beside"):
		"arch":
			return Vector3(s.at.x, 3.4, s.at.y)
		"gauge":
			return Vector3(s.at.x, 1.9, s.at.y)
	return Vector3(s.at.x - s.size.x / 2 - 0.8, 1.8, s.at.y)


func _update_bubbles(dt: float) -> void:
	var now := {}
	var rules: Dictionary = Data.tuning.customers
	for m: Dictionary in _rules.traffic.moods:
		var car: Car = m.car
		var entry: Dictionary = _bubbles.get(car, {})
		if entry.is_empty():
			var b := Bubble.new()
			entry = {"bubble": b, "pin": _labels.add(b, Vector3.ZERO)}
			_bubbles[car] = entry
		var left := car.patience / car.patience_max
		var bubble: Bubble = entry.bubble
		bubble.left = left
		bubble.mood = "happy" if left > rules.moodHappy else ("waiting" if left > rules.moodGrumpy else "grumpy")
		bubble.vip = car.vip
		var p := car.position
		var x: float = p.x + car.def.size[0] / 2.0 + 0.9 if m.beside else p.x
		var pin: WorldLabels.Pin = entry.pin
		pin.at = Vector3(x, BUBBLE_HEIGHT, p.y)
		pin.shown = true
		bubble.tick(dt)
		now[car] = true
	for car in _bubbles:
		if not now.has(car):
			(_bubbles[car].pin as WorldLabels.Pin).shown = false


func _update_guide() -> void:
	var hint := _rules.hint
	var on := not hint.is_empty()
	_hand_pin.shown = on
	_words_pin.shown = on
	if not on:
		return
	var at: Vector2 = hint.at
	# The hand bobs (0.7 s), its words just above it.
	var bob := (1.0 - cos(_time * TAU / 0.7)) / 2.0 * 12.0 * UiTheme.PX
	_hand_pin.at = Vector3(at.x, GUIDE_HEIGHT, at.y)
	_hand_pin.offset = Vector2(0, bob)
	_words_pin.at = _hand_pin.at
	_words_pin.offset = Vector2(0, -40 * UiTheme.PX)
	if hint.text != _shown_text:
		_shown_text = hint.text
		_words.text = Guide.TEXT.get(hint.text, hint.text)
