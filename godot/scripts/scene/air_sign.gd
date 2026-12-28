class_name AirSign
## The airport's signs: words painted on a plain board, bright by day and night (the web game's signBoard,
## src/render/models/airport.ts).

const NAVY := Color("#17324d")
const SUN := Color("#ffd24a")
const PINK := Color("#ff5fa8")
const AQUA := Color("#22c3c9")
## The words' height and how far across they may go, as shares of the board's; and the size they're drawn at.
const TALL := 0.68
const ACROSS := 0.92
const FONT_SIZE := 96

## A board's colour -> its material.
static var _paints := {}


## A sign `width` x `height` metres, facing +z.
static func make(text: String, width: float, height: float, board: Color, ink := Color.WHITE) -> Node3D:
	var sign_ := Node3D.new()
	var face := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(width, height)
	face.mesh = quad
	face.material_override = _paint(board)
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sign_.add_child(face)
	var words := Label3D.new()
	words.text = text
	words.font = UiTheme.display
	words.font_size = FONT_SIZE
	words.outline_size = 0
	words.modulate = ink
	words.shaded = false
	words.double_sided = false
	words.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var size := height * TALL
	var long := words.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x / FONT_SIZE * size
	words.pixel_size = size * minf(1.0, width * ACROSS / maxf(0.01, long)) / FONT_SIZE
	words.position = Vector3(0, -height * 0.02, 0.012)
	sign_.add_child(words)
	return sign_


static func _paint(colour: Color) -> StandardMaterial3D:
	if not _paints.has(colour):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = colour
		_paints[colour] = m
	return _paints[colour]


## Puts a sign on a model where its marker is, `out` metres in front of it; `behind`: on the back of what it's on
## instead, that far behind the marker.
static func on(model: Node3D, marker: String, sign_: Node3D, out := 0.02, behind := 0.0) -> Node3D:
	var at := Vector3.ZERO
	if model is JointedModel:
		at = (model as JointedModel).spots[marker]
	else:
		at = TownModels.within(model, model.find_child("*_" + marker, true, false) as Node3D).origin
	sign_.position = at + Vector3(0, 0, -behind if behind > 0.0 else out)
	if behind > 0.0:
		sign_.rotation.y = PI
	model.add_child(sign_)
	return sign_
