class_name PadView
extends Node3D
## The unlock pad on show: a dashed white square on the ground whose mint fill grows left to right as cash drains in,
## pulsing gently so it reads as "stand here", with a card under it: what it builds, what's left to pay, and "Hop on
## to build it!". The web game's src/render/models/padModel.ts and padCard() in src/systems/pads.ts.

const SIZE := 2.3
const DASHES := 5
## How high the pad's square sits (above every painted ground); the dashes reach down to the ground.
const TOP := 0.1
const HINT := "Hop on to build it!"

var _pads: PadSystem
var _labels: WorldLabels
var _base := MeshInstance3D.new()
static var _filling: StandardMaterial3D

var _fill := MeshInstance3D.new()
var _outline := MeshInstance3D.new()
var _base_material := StandardMaterial3D.new()
var _time := 0.0
var _shown_id := ""
var _card: PanelContainer
var _amount: Label
var _name: Label
var _pin: WorldLabels.Pin
var _pointer: Control
var _pushed := 0.0


func _init(pads: PadSystem, labels: WorldLabels) -> void:
	_pads = pads
	_labels = labels
	_base_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_base_material.albedo_color = Color("#3a3f4a", 0.25)
	_base_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_base.mesh = plane()
	_base.material_override = _base_material
	_base.scale = Vector3(SIZE, 1, SIZE)
	_base.position.y = TOP - 0.01
	_fill.mesh = plane()
	_fill.material_override = filling()
	_fill.position.y = TOP - 0.005
	_outline.mesh = dashes()
	_outline.material_override = Kit.flat
	for m in [_base, _fill, _outline]:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
	_card = _make_card()
	_pin = _labels.add(_card, Vector3.ZERO, WorldLabels.Anchor.TOP)
	# Hangs 14 px under its spot, as the web card's margin.
	_pin.offset = Vector2(0, 14 * UiTheme.PX)
	# Kept on screen when the pad is near an edge (its pointer still shows where the pad is).
	_pin.keep_on_screen = true
	_pin.shown = false
	visible = false


func update(dt: float) -> void:
	var pad := _pads.current
	visible = not pad.is_empty()
	_pin.shown = visible
	if not visible:
		_shown_id = ""
		return
	if pad.id != _shown_id:
		_shown_id = pad.id
		_name.text = pad.name
	position = Vector3(_pads.at.x, 0, _pads.at.y)
	_pin.at = Vector3(_pads.at.x, 0.2, _pads.at.y + 1.6)
	_amount.text = Economy.format_cash(ceilf(maxf(0.0, _pads.owed())))
	_set_progress(_pads.paid_share())
	if _pin.pushed != _pushed:
		_pushed = _pin.pushed
		_pointer.queue_redraw()
	_time += dt
	var active := _pads.standing
	var pulse := 1.06 if active else 1.0 + sin(_time * 4.0) * 0.03
	_outline.scale = Vector3(pulse, 1, pulse)
	_base_material.albedo_color.a = 0.4 if active else 0.25


func _set_progress(fraction: float) -> void:
	var inner := SIZE - 0.3
	var f := clampf(fraction, 0.0, 1.0)
	_fill.visible = f > 0.0
	_fill.scale = Vector3(maxf(0.001, inner * f), 1, inner)
	_fill.position.x = -inner / 2 + inner * f / 2


## The card under the pad: its name, a sunny pill with a note and what's left to pay, and the hint.
func _make_card() -> PanelContainer:
	var px := UiTheme.PX
	var card := PanelContainer.new()
	var box := UiTheme.panel(Color.WHITE, 20, 3, 4)
	# (Godot's margins include the 3 px rim, the web's padding doesn't.)
	box.content_margin_left = 15 * px
	box.content_margin_right = 15 * px
	box.content_margin_top = 10 * px
	box.content_margin_bottom = 11 * px
	card.add_theme_stylebox_override("panel", box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(4 * px))
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	_name = UiTheme.label("", 17, UiTheme.NAVY)
	column.add_child(_name)
	var pill := PanelContainer.new()
	var pill_box := UiTheme.panel(UiTheme.SUN, 999, 2, 0, UiTheme.SUN_DEEP)
	pill_box.content_margin_left = 4 * px
	pill_box.content_margin_right = 14 * px
	pill.add_theme_stylebox_override("panel", pill_box)
	pill.custom_minimum_size.y = 28 * px
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(5 * px))
	row.add_child(Icons.rect("cash", 24))
	_amount = UiTheme.label("", 18, Color("#6b4300"))
	row.add_child(_amount)
	pill.add_child(row)
	column.add_child(pill)
	column.add_child(UiTheme.label(HINT, 12, UiTheme.SOFT, false))
	card.add_child(column)
	# The card's pointer up to its pad (drawn from the content's corner: the card's inner edge is 7 px above).
	var pointer := Control.new()
	pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pointer.draw.connect(func() -> void:
		# Still under the pad when the card's pushed in from the screen's edge.
		var w := clampf(pointer.size.x / 2 - _pushed, 6 * px, pointer.size.x - 6 * px)
		var top := -7 * px
		pointer.draw_colored_polygon(PackedVector2Array([Vector2(w - 11 * px, top - 2 * px), Vector2(w + 11 * px, top - 2 * px), Vector2(w, top - 15 * px)]), UiTheme.INK))
	card.add_child(pointer)
	pointer.resized.connect(pointer.queue_redraw)
	_pointer = pointer
	return card


## What a pad fills up with.
static func filling() -> StandardMaterial3D:
	if _filling == null:
		_filling = StandardMaterial3D.new()
		_filling.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_filling.albedo_color = UiTheme.MINT
	return _filling


static func plane() -> PlaneMesh:
	var p := PlaneMesh.new()
	p.size = Vector2.ONE
	return p


## The dashed outline: five white dashes a side, reaching down to the ground.
static func dashes() -> ArrayMesh:
	var parts := []
	var dash := SIZE / (DASHES * 2 - 1)
	for i in DASHES:
		var offset := -SIZE / 2 + dash / 2 + i * dash * 2
		for side in [-1, 1]:
			parts.append({"box": Vector3(dash, TOP + 0.02, 0.14), "color": "#ffffff", "at": Vector3(offset, TOP / 2, side * SIZE / 2)})
			parts.append({"box": Vector3(0.14, TOP + 0.02, dash), "color": "#ffffff", "at": Vector3(side * SIZE / 2, TOP / 2, offset)})
	return Kit.mesh(parts)
