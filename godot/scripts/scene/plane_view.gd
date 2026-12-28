class_name PlaneView
extends JointedModel
## A plane as drawn (the web game's PlaneModel, src/render/models/airport.ts), nose to +z, in its airline's two colours:
## the propellers (or fans) spin, with a blur over them at speed; the doors open, the flaps lower, the gear folds away
## after take-off and the wheels roll; the beacon blinks while the engines run, the wingtips glow red and green and the
## tail flashes in the air. A shadow in its own shape lies on the ground, further off and fainter the higher it flies.

## The paints the airliners are modelled in where their airline's colours go, and how near a colour is to one (0..255).
const PAINTS := ["#e8493f", "#ffc21a"]
const PAINT_NEAR := 9.0
## Each plane from above: its wing and tailplane (span, root chord, tip chord, how far back the tips are swept), how far
## forward of its middle each one's leading edge meets the fuselage, and its scale.
const OUTLINES := {
	"prop": {"wing": [10.6, 1.9, 1.15, 0.28], "wing_z": 1.0, "tail": [4.3, 1.15, 0.68, 0.45], "tail_z": -3.5, "scale": 1.0},
	"jet": {"wing": [14.4, 3.2, 1.05, 3.15], "wing_z": 1.7, "tail": [5.8, 1.6, 0.75, 1.25], "tail_z": -5.0, "scale": 1.0},
	"wide": {"wing": [14.4, 3.2, 1.05, 3.15], "wing_z": 1.7, "tail": [5.8, 1.6, 0.75, 1.25], "tail_z": -5.0, "scale": 20.0 / 14.0},
	"freighter": {"wing": [14.4, 3.2, 1.05, 3.15], "wing_z": 1.7, "tail": [5.8, 1.6, 0.75, 1.25], "tail_z": -5.0, "scale": 20.0 / 14.0},
	"queen": {"wing": [12.4, 3.7, 1.1, 3.3], "wing_z": 2.0, "tail": [6.8, 1.85, 0.85, 1.4], "tail_z": -4.95, "scale": 24.0 / 14.0},
	"private": {"wing": [10.4, 2.3, 0.85, 2.1], "wing_z": 0.6, "tail": [3.7, 1.05, 0.55, 0.6], "tail_z": -4.95, "scale": 1.0},
}
const SHADOW_COLOUR := Color(0.043, 0.122, 0.18, 0.24)
## How see-through a propeller's blur is, and a fan's; and how hard the engines run when it shows.
const BLUR := {"prop": 0.22, "fan": 0.3}
const BLUR_FROM := {"prop": 0.45, "fan": 0.6}
## Which of its lamps is which.
enum { NAV_LEFT, NAV_RIGHT, BEACON, STROBE, TAXI }
const LAMPS := [["navl", 0.11, "#ff3b30"], ["navr", 0.11, "#35d06a"], ["beacon", 0.13, "#ff3b30"], ["strobe", 0.14, "#ffffff"], ["taxi", 0.1, "#fff6c8"]]
## A jump further than this in a frame isn't rolling.
const JUMP := 3.0

static var _plane_shader: Shader = load("res://shaders/plane.gdshader")
static var _revealed_shader: Shader = load("res://shaders/plane_revealed.gdshader")
## Kind -> {"mesh" (its paints marked), "discs" (the blurs), "shadow"}, made once each; and the blurs' paint.
static var _shapes := {}
static var _blur_paint := {}

var kind: String
var _plane: Dictionary
var _lamps: AirLamps
var _discs := MeshInstance3D.new()
var _ground := MeshInstance3D.new()
var _ground_paint := StandardMaterial3D.new()
var _fans := PackedInt32Array()
var _door := 0.0
var _hold := 0.0
var _galley := 0.0
var _flaps := 0.0
var _gear := 1.0
var _nose := 0.0
var _whirl := 0.0
var _rolled := 0.0
var _time := randf() * 3.0
var _last := Vector3.INF
var _last_heading := 0.0


## `colours`: {"accent", "accent2"}; `revealed`: she's shown bit by bit (see `reveal`).
func _init(its_kind: String, colours: Dictionary, revealed := false) -> void:
	super(Data.airport().planes[its_kind].model)
	kind = its_kind
	_plane = Data.airport().planes[its_kind]
	var shapes := PlaneView._shapes_of(its_kind)
	mesh = shapes.mesh
	custom_aabb = box.grow(1.6)
	_material.shader = _revealed_shader if revealed else _plane_shader
	paint(colours)
	_lamps = AirLamps.new(LAMPS.map(func(lamp: Array) -> Array: return [spots[lamp[0]], lamp[1], lamp[2]]))
	_lamps.visible = not revealed
	add_child(_lamps)
	_discs.mesh = shapes.discs
	_discs.material_override = PlaneView._blur_of(_plane.spinner)
	_discs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_discs.visible = false
	add_child(_discs)
	_ground.mesh = shapes.shadow
	_ground_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ground_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ground_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ground_paint.albedo_color = SHADOW_COLOUR
	_ground_paint.render_priority = 1
	_ground.material_override = _ground_paint
	_ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground.top_level = true
	_ground.visible = not revealed
	add_child(_ground)
	for side: String in _plane.fans:
		_fans.append(ids[_plane.spinner + side])


## Its airline's colours.
func paint(colours: Dictionary) -> void:
	for name_: String in ["accent", "accent2"]:
		var c := Color(colours[name_])
		_material.set_shader_parameter(name_, Vector3(c.r, c.g, c.b))


## Shows only what's further forward than `from` metres along her (the Sky Queen as she's built).
func reveal(from: float) -> void:
	_material.set_shader_parameter("shown_from", from)


static func _eased(from: float, to: float, dt: float, rate: float) -> float:
	return from + (to - from) * (1.0 - exp(-dt * rate))


## One frame of a flight: where the rules have it, its doors, flaps, gear and lights as it needs them. `seen`: it's on
## the screen (its parts move on when it isn't, but it's not drawn).
func show_flight(f: AirFlight, dt: float, seen: bool) -> void:
	visible = seen
	position = Vector3(f.x, f.y, f.z)
	rotation = Vector3(-f.pitch, f.heading, -f.bank)
	var open := f.phase == AirFlight.PARKED and not f.cleared and f.gate != "jetwash"
	var flaps := 0.0
	match f.phase:
		AirFlight.APPROACH, AirFlight.ROLLOUT:
			flaps = 1.0
		AirFlight.TAXI_OUT, AirFlight.HOLD, AirFlight.LINEUP, AirFlight.TAKEOFF:
			flaps = 0.5
		AirFlight.CLIMB:
			flaps = 0.5 if f.y < 14.0 else 0.0
	var gear := 0.0 if (f.phase == AirFlight.CLIMB and f.y > 5.0) or (f.phase == AirFlight.APPROACH and f.approach < 0.2) else 1.0
	# How far it rolled along its nose, and its nose wheel turned into the bend.
	var roll := 0.0
	var steer := 0.0
	if _last != Vector3.INF and dt > 0.0:
		var moved := position - _last
		roll = moved.x * sin(f.heading) + moved.z * cos(f.heading)
		if absf(roll) > JUMP:
			roll = 0.0
		if f.y < 0.1:
			steer = clampf(Geo.turn(_last_heading, f.heading) / dt * 0.9 * signf(roll), -0.6, 0.6)
	_last = position
	_last_heading = f.heading
	stand(dt, {
		"engines": f.engines, "door": 1.0 if open else 0.0, "hold": 1.0 if open and f.needs_cases > 0 else 0.0,
		"galley": 1.0 if open and f.needs_meals > 0 else 0.0, "flaps": flaps, "gear": gear, "steer": steer, "roll": roll,
		"taxi": f.y < 0.1 and f.phase != AirFlight.PARKED and f.engines > 0.1})


## One frame of its parts: {"engines", "door", "hold", "galley", "flaps", "gear", "steer", "roll", "taxi"}.
func stand(dt: float, to: Dictionary) -> void:
	_time += dt
	_door = _eased(_door, to.door, dt, 2.2)
	_hold = _eased(_hold, to.hold, dt, 2.2)
	_galley = _eased(_galley, to.galley, dt, 2.2)
	_flaps = _eased(_flaps, to.flaps, dt, 1.4)
	_gear = _eased(_gear, to.gear, dt, 1.1)
	_nose = _eased(_nose, to.steer, dt, 6.0)
	var engines: float = to.engines
	# A turn you can see while they wind up and down; at speed, a blur over a steady whirl.
	var blurred: bool = engines > BLUR_FROM[_plane.spinner]
	_whirl = fmod(_whirl + dt * (9.0 if blurred else (2.0 + engines * 20.0) * minf(1.0, engines * 6.0)), TAU)
	_rolled += to.roll
	if not is_visible_in_tree():
		return
	for i in _fans.size():
		turn[_fans[i]] = Basis(Vector3.BACK, _whirl if i > 0 else -_whirl)
	_discs.visible = blurred
	if _plane.airstair:
		spin("door", Vector3(0, 0, -1.78 * _door))
	elif _plane.cargoDoor:
		spin("door", Vector3(0, 0, 1.55 * _door))
	else:
		spin("door", Vector3(0, -2.7 * _door, 0))
	spin("hold", Vector3(0, 0, -1.45 * _hold))
	if ids.has("galley"):
		spin("galley", Vector3(0, -2.7 * _galley, 0))
	for side in ["l", "r"]:
		spin("flap" + side, Vector3(-0.5 * _flaps, 0, 0))
		spin("gear" + side, Vector3(-1.55 * (1.0 - _gear), 0, 0))
		spin("wheel_" + side, Vector3(fmod(_rolled / _plane.wheel.main, TAU), 0, 0))
	spin("gearn", Vector3(1.55 * (1.0 - _gear), 0, 0))
	spin("nose", Vector3(0, _nose, 0))
	spin("wheel_n", Vector3(fmod(_rolled / _plane.wheel.nose, TAU), 0, 0))
	pose()
	var lit := 1 << NAV_LEFT | 1 << NAV_RIGHT
	if engines > 0.02 and fmod(_time, 1.1) < 0.16:
		lit |= 1 << BEACON
	if engines > 0.6 and fmod(_time, 1.3) < 0.07:
		lit |= 1 << STROBE
	if to.taxi:
		lit |= 1 << TAXI
	_lamps.lit = lit
	# (The sun's in the south-west: the shadow slips away from under it as it climbs.)
	var up := position.y
	_ground.transform = Transform3D(Basis(Vector3.UP, rotation.y) * Basis.from_scale(Vector3.ONE * (1.0 + up * 0.012)), Vector3(position.x + up * 0.45, 0.04, position.z - up * 0.25))
	_ground_paint.albedo_color.a = SHADOW_COLOUR.a / (1.0 + up * 0.09)


static func forget_shapes() -> void:
	_shapes.clear()
	_blur_paint.clear()


static func _shapes_of(its_kind: String) -> Dictionary:
	if not _shapes.has(its_kind):
		var plane: Dictionary = Data.airport().planes[its_kind]
		var made := JointedModel._model_of(plane.model)
		_shapes[its_kind] = {"mesh": _marked(made.mesh) if plane.livery else made.mesh, "discs": _blurs(made.spots, plane), "shadow": _outline(its_kind, plane)}
	return _shapes[its_kind]


## The model with the vertices in either of its paints marked: the paint's number over the joint's, and only its shade
## in the colour.
static func _marked(from: ArrayMesh) -> ArrayMesh:
	var arrays := from.surface_get_arrays(0)
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var paints := PAINTS.map(func(hex: String) -> Color: return Color(hex))
	for i in colours.size():
		var c := colours[i]
		for p in paints.size():
			var base: Color = paints[p]
			if absf(c.r - base.r) * 255.0 < PAINT_NEAR and absf(c.g - base.g) * 255.0 < PAINT_NEAR and absf(c.b - base.b) * 255.0 < PAINT_NEAR:
				var shade := minf(1.0, pow(c.srgb_to_linear().get_luminance() / base.srgb_to_linear().get_luminance(), 1.0 / 2.2))
				colours[i] = Color(shade, shade, shade, c.a + (p + 1) * 64.0 / 255.0)
				break
	arrays[Mesh.ARRAY_COLOR] = colours
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


static func _blur_of(spinner: String) -> StandardMaterial3D:
	if not _blur_paint.has(spinner):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = Color(1, 1, 1, BLUR[spinner])
		_blur_paint[spinner] = m
	return _blur_paint[spinner]


static func _blurs(at: Dictionary, plane: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: String in plane.fans:
		var middle: Vector3 = at["blur" + side] + Vector3(0, 0, 0.02)
		for i in 24:
			for p in [Vector2.ZERO, Vector2.from_angle(TAU * i / 24.0), Vector2.from_angle(TAU * (i + 1) / 24.0)]:
				st.add_vertex(middle + Vector3(p.x, p.y, 0) * plane.blur)
	return st.commit()


## Its shadow: its wing, its tailplane and its fuselage from above.
static func _outline(its_kind: String, plane: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var o: Dictionary = OUTLINES[its_kind]
	for w: Array in [[o.wing, o.wing_z], [o.tail, o.tail_z]]:
		var span: float = w[0][0]
		var root: float = w[0][1]
		var tip: float = w[0][2]
		var sweep: float = w[0][3]
		var edge := [Vector2(0, 0), Vector2(span / 2.0, -sweep), Vector2(span / 2.0, -sweep - tip), Vector2(0, -root), Vector2(-span / 2.0, -sweep - tip), Vector2(-span / 2.0, -sweep)]
		for t in [[0, 1, 2], [0, 2, 3], [0, 3, 4], [0, 4, 5]]:
			for k: int in t:
				st.add_vertex(Vector3(edge[k].x, 0, edge[k].y + w[1]) * o.scale)
	for i in 20:
		for p in [Vector2.ZERO, Vector2.from_angle(TAU * i / 20.0), Vector2.from_angle(TAU * (i + 1) / 20.0)]:
			st.add_vertex(Vector3(p.x * plane.radius * 0.98, 0, p.y * plane.length / 2.0))
	return st.commit()
