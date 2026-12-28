class_name ParkNight
extends Node3D
## Starlight Fun Park after dark (the web game's src/render/parkNight.ts): a warm pool of light under every lamp and a halo
## round its bulb, strings of coloured bulbs looped from lamp to lamp along the paths, a wash of colour round each ride
## (brighter, and pulsing, while it runs), a ring of chasing marquee lights round each ride's platform (racing while it
## runs), and searchlights sweeping the sky by the gate and the wheel. None of it is a real light (a phone draws a lit
## scene again for every light): it's all added on top, in a handful of draw calls, and shown only as the evening comes on
## (the bulbs on the strings show by day too, unlit).

## A lamp's bulb (its middle), how far its pool of light reaches, and the pool's and the halo's colour.
const LAMP_BULB := 3.5
const LAMP_POOL := 3.8
const LAMP_COLOUR := Color("#ffb04a")
const HALO_COLOUR := Color("#ffd9a0")
## Strings of bulbs hang from just under the lamps' bulbs, between lamps this far apart (metres), sagging this much a metre.
const STRING_TOP := 3.25
const STRING_SPAN := Vector2(4, 10)
const STRING_SAG := 0.11
## A bulb on a string every this far, this big, in these colours; it hangs this far below the wire.
const STRING_STEP := 0.55
const STRING_BULB := 0.075
const BULB_HANGS := 0.06
const STRING_COLOURS: Array[Color] = [Color("#ff4fa3"), Color("#ffd23a"), Color("#47d7ff"), Color("#7dff5a"), Color("#c07bff"), Color("#ff8a2a")]
const WIRE := Color("#8a8296")
## A string goes between two lamps beside the same path: this near it.
const BESIDE := 1.6
## The halos (metres across): a lamp's, a string bulb's, a marquee light's. (The web game's sizes, 2.6, 0.75 and 0.85, are
## its points': times the tangent of half its camera's angle.)
const LAMP_HALO := 0.82
const BULB_HALO := 0.236
const MARQUEE_HALO := 0.268
## The pools of light lie just over every layer of the ground.
const POOL_HEIGHT := 0.1
const WASH_HEIGHT := 0.11
## Below this much evening, none of it shows.
const DARK_ENOUGH := 0.02
## How many marquee lights in each run of one colour, how far apart they are, and how fast they chase round (lights a
## second), idle and running.
const MARQUEE_RUN := 3
const MARQUEE_STEP := 0.6
const MARQUEE_CHASE := Vector2(2.5, 9)
const MARQUEE_TINTS := ["#ffe066", "#ffffff"]
const RIM_TINTS := ["#ffe066", "#c07bff", "#5bdcff", "#ff5fa8"]
## A searchlight's beam: how long, how wide at its far end, and how fast it sweeps.
const BEAM_LENGTH := 36.0
const BEAM_WIDTH := 1.7
const BEAM_SWEEP := 0.45
## Each ride's wash of colour.
const RIDE_GLOW := {
	"carousel": "#ff4fa3", "teacups": "#3fd0ff", "bumper": "#b06bff", "swings": "#ffc93a", "boats": "#3ff0e0",
	"haunted": "#6dff4a", "flume": "#4fb0ff", "coaster": "#ff4f7a", "wheel": "#c07bff",
}
enum { POOL, WASH, LAMP, BULB, MARQUEE }
## Rides the shader has room for.
const MOST_RIDES := 12

var _glow := MultiMeshInstance3D.new()
var _material := ShaderMaterial.new()
var _rides: Array[RideView] = []
var _wash := PackedFloat32Array()
var _chase := PackedFloat32Array()
## Everything glowing: [Transform3D, colour, custom data]; and the big wheel's rim, which goes round with it.
var _lights: Array[Array] = []
var _rim: MultiMeshInstance3D = null
var _wheel: RideView = null
## The searchlights: [node, phase].
var _beams: Array[Array] = []
var _dirty := true
var _clock := 0.0


func _init(layout: TownLayout) -> void:
	_wash.resize(MOST_RIDES)
	_chase.resize(MOST_RIDES)
	_material.shader = load("res://shaders/glow.gdshader")
	_material.render_priority = 1
	_glow.multimesh = _squares()
	_glow.material_override = _material
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (All over the park: there's always some of it on the screen.)
	_glow.custom_aabb = AABB(Vector3(-60, 0, -40), Vector3(140, 20, 90))
	_glow.visible = false
	add_child(_glow)
	var lamps: Array[Vector2] = []
	for lamp: Dictionary in layout.raw.lamps:
		lamps.append(Geo.point(lamp))
	for at in lamps:
		_light(Vector3(at.x, POOL_HEIGHT, at.y), LAMP_POOL * 2.0, LAMP_COLOUR, POOL)
		_light(Vector3(at.x, LAMP_BULB, at.y), LAMP_HALO, HALO_COLOUR, LAMP)
	var paths: Array[Rect2] = []
	for p: Dictionary in layout.raw.paths + [layout.raw.plaza]:
		paths.append(Geo.rect_of(p).grow(BESIDE))
	_hang_strings(lamps, paths)
	for x: float in [layout.raw.gate.minX - 0.6, layout.raw.gate.maxX + 0.6]:
		_searchlight(Vector2(x, layout.raw.hedgeZ - 0.8))


static func _squares() -> MultiMesh:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = PadView.plane()
	return many


func _light(at: Vector3, across: float, colour: Color, kind: int, ride := 0, along := 0) -> void:
	_lights.append([Transform3D(Basis.from_scale(Vector3(across, across, across)), at), colour, Color(kind, ride, along, 0)])
	_dirty = true


## The strings of coloured bulbs, by day and night.
func _hang_strings(lamps: Array[Vector2], paths: Array[Rect2]) -> void:
	var wire := PackedVector3Array()
	var bulbs := PackedVector3Array()
	for i in lamps.size():
		for j in range(i + 1, lamps.size()):
			var a := lamps[i]
			var b := lamps[j]
			var span := a.distance_to(b)
			if span < STRING_SPAN.x or span > STRING_SPAN.y or not paths.any(func(r: Rect2) -> bool: return Geo.inside(a, r) and Geo.inside(b, r)):
				continue
			var n := maxi(2, roundi(span / STRING_STEP))
			var last := Vector3.ZERO
			for k in n + 1:
				var t := float(k) / n
				var on := a.lerp(b, t)
				var p := Vector3(on.x, STRING_TOP - STRING_SAG * span * 4.0 * t * (1.0 - t), on.y)
				if k > 0:
					wire.append(last)
					wire.append(p)
				last = p
				if k > 0 and k < n:
					bulbs.append(p - Vector3(0, BULB_HANGS, 0))
	if wire.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = wire
	var lines := ArrayMesh.new()
	lines.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	var wires := MeshInstance3D.new()
	wires.mesh = lines
	var grey := StandardMaterial3D.new()
	grey.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	grey.albedo_color = WIRE
	wires.material_override = grey
	wires.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wires)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = Kit.mesh([{"ball": [STRING_BULB, 5], "color": "#ffffff"}])
	many.instance_count = bulbs.size()
	for i in bulbs.size():
		var colour := STRING_COLOURS[i % STRING_COLOURS.size()]
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, bulbs[i]))
		many.set_instance_color(i, colour)
		_light(bulbs[i], BULB_HALO, colour, BULB)
	var hung := MultiMeshInstance3D.new()
	hung.multimesh = many
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/string_bulb.gdshader")
	hung.material_override = paint
	hung.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hung)


## A ride's wash of colour on the ground round it, and its marquee lights.
func add_ride(view: RideView) -> void:
	var ride := view.ride
	var number := _rides.size()
	if number >= MOST_RIDES:
		return
	_rides.append(view)
	var colour := Color(RIDE_GLOW.get(ride.id, "#ffffff"))
	var middle := ride.at
	var radius: float = ride.def.plinth + 3.0
	if ride.deck.size != Vector2.ZERO:
		middle = ride.deck.get_center()
		radius = maxf(ride.deck.size.x, ride.deck.size.y) / 2.0 + 2.6
	_light(Vector3(middle.x, WASH_HEIGHT, middle.y), maxf(5.0, radius) * 2.0, colour, WASH, number)
	var tints: Array[Color] = [colour]
	for t: String in MARQUEE_TINTS:
		tints.append(Color(t))
	var round_ := _marquee_round(ride)
	for i in round_.size():
		@warning_ignore("integer_division")
		_light(round_[i], MARQUEE_HALO, tints[(i / MARQUEE_RUN) % tints.size()], MARQUEE, number, i)
	# The wheel: its rim's bulbs chase round as it turns, and it lights up the sky too, from beside its back feet.
	if view.hub() != null:
		_wheel = view
		_light_rim(number)
		for dx: float in [-4.4, 4.4]:
			_searchlight(ride.at + Vector2(dx, -1.9))


## Where a ride's marquee lights go: round a station's deck, a round platform, or the ride's footprint (the bumper cars'
## arena, the haunted house).
static func _marquee_round(ride: ParkRide) -> PackedVector3Array:
	var points := PackedVector3Array()
	var ring: bool = ride.def.board == "ring"
	var deck := ride.deck
	var y := 0.25
	if deck.size != Vector2.ZERO or ring:
		y = ride.def.deck + 0.12
	if deck.size == Vector2.ZERO and not ring:
		var boxes: Array = Data.park().solids.get(ride.id, [])
		if boxes.is_empty():
			return points
		var b: Array = boxes[0]
		deck = Rect2(ride.at + Vector2(b[2] if b.size() > 2 else 0.0, b[3] if b.size() > 3 else 0.0), Vector2.ZERO).grow_individual(b[0] + 0.15, b[1] + 0.15, b[0] + 0.15, b[1] + 0.15)
	if deck.size != Vector2.ZERO:
		var corners := [Vector2(deck.position.x, deck.end.y), deck.end, Vector2(deck.end.x, deck.position.y), deck.position]
		for c in 4:
			var a: Vector2 = corners[c]
			var b: Vector2 = corners[(c + 1) % 4]
			var n := maxi(1, roundi(a.distance_to(b) / MARQUEE_STEP))
			for k in n:
				var p := a.lerp(b, float(k) / n)
				points.append(Vector3(p.x, y, p.y))
		return points
	var r: float = ride.def.plinth + 0.05
	var n := roundi(TAU * r / MARQUEE_STEP)
	for k in n:
		var a := TAU * k / n
		points.append(Vector3(ride.at.x + r * cos(a), y, ride.at.y - r * sin(a)))
	return points


func _light_rim(number: int) -> void:
	_rim = MultiMeshInstance3D.new()
	_rim.multimesh = _squares()
	_rim.multimesh.instance_count = RideView.RIM_LIGHTS
	for k in RideView.RIM_LIGHTS:
		var a := TAU * k / RideView.RIM_LIGHTS
		_rim.multimesh.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * MARQUEE_HALO), Vector3(RideView.WHEEL_RIM * cos(a), RideView.WHEEL_RIM * sin(a), RideView.WHEEL_RIM_FRONT)))
		@warning_ignore("integer_division")
		_rim.multimesh.set_instance_color(k, Color(RIM_TINTS[(k / MARQUEE_RUN) % RIM_TINTS.size()]))
		_rim.multimesh.set_instance_custom_data(k, Color(MARQUEE, number, k, 0))
	_rim.material_override = _material
	_rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rim)


## A searchlight on the ground at `at`, sweeping the sky.
func _searchlight(at: Vector2) -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = BEAM_WIDTH
	cone.bottom_radius = 0.16
	cone.height = BEAM_LENGTH
	cone.radial_segments = 14
	cone.rings = 6
	cone.cap_top = false
	cone.cap_bottom = false
	# (Its foot at the lamp: the beam turns about it.)
	var shape := SurfaceTool.new()
	shape.append_from(cone, 0, Transform3D(Basis.IDENTITY, Vector3(0, BEAM_LENGTH / 2.0, 0)))
	var beam := MeshInstance3D.new()
	beam.mesh = shape.commit()
	var light := ShaderMaterial.new()
	light.shader = load("res://shaders/beam.gdshader")
	light.set_shader_parameter("reach", BEAM_LENGTH)
	beam.material_override = light
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.position = Vector3(at.x, 0.3, at.y)
	beam.visible = false
	add_child(beam)
	_beams.append([beam, _beams.size() * 2.3])


func _fill() -> void:
	_dirty = false
	var many := _glow.multimesh
	many.instance_count = _lights.size()
	for i in _lights.size():
		many.set_instance_transform(i, _lights[i][0])
		many.set_instance_color(i, _lights[i][1])
		many.set_instance_custom_data(i, _lights[i][2])


## One frame: `evening` is how dark it is (0 by day, 1 at night).
## Shows every light, to be drawn once behind the loading screen; `update` puts them out again.
func warm() -> void:
	_glow.visible = true
	if _rim != null:
		_rim.visible = true
	for beam in _beams:
		(beam[0] as Node3D).visible = true


func update(dt: float, evening: float) -> void:
	_clock += dt
	var on := evening > DARK_ENOUGH
	_glow.visible = on
	if _rim != null:
		_rim.visible = on
	for beam in _beams:
		(beam[0] as Node3D).visible = on
	if not on:
		return
	if _dirty:
		_fill()
	for i in _rides.size():
		var running := _rides[i].ride.phase == ParkRide.RUNNING
		_wash[i] = 1.25 * (0.8 + 0.2 * sin(_clock * 5.0 + i * 1.7) if running else 0.6)
		_chase[i] = fmod(_chase[i] + dt * (MARQUEE_CHASE.y if running else MARQUEE_CHASE.x), MARQUEE_RUN * 2.0)
	_material.set_shader_parameter("wash", _wash)
	_material.set_shader_parameter("chase", _chase)
	_material.set_shader_parameter("twinkle", 0.75 + 0.25 * sin(_clock * 2.6))
	if _wheel != null:
		_rim.transform = _wheel.hub()
	for beam in _beams:
		var t: float = _clock * BEAM_SWEEP + beam[1]
		(beam[0] as Node3D).basis = Basis.from_euler(Vector3(-0.42 + 0.16 * sin(t * 0.7), 0, 0.55 * sin(t)), EULER_ORDER_XYZ)
