class_name BuildingView
extends Node3D
## What a Roadside pad builds, drawn (the web game's src/systems/buildings.ts and src/render/models): the Blender model,
## its painted signs, and what moves on it: the dryer's fan, the wax station's pads, the tunnel's brushes, the duck
## bobbing in its fountain.

const PATH := "res://models/buildings/%s.glb"
const FILES := ["wash-bay", "fuel-canopy", "fuel-pump", "mini-mart", "dryer", "wax", "detailing", "tunnel", "landmark"]
## Glass this see-through, by building (as on the web).
const GLASS := {"fuel-canopy": 0.22, "fuel-pump": 0.22, "detailing": 0.2, "tunnel": 0.35}
const PINK := Color("#ff6fb0")
## The forecourt: a lane's width, its colours, how far each pump stands along the island.
const LANE := 2.7
const CONCRETE := "#d9d2c4"
const ASPHALT := "#646b77"
const PUMP_X := 0.45
## The fountain's bubbles: how many, the water's height and radius, how high they rise before they pop.
const BUBBLES := 9
const WATER_Y := 0.46
const WATER_RADIUS := 1.9
const RISE := 2.6

static var _scenes := {}
static var _glass := {}
static var _props: Node3D

## Parts that turn: [{"node", "axis" (0 x, 1 y), "idle", "busy" (radians a second), "angle"}].
var _spinners: Array[Dictionary] = []
var _duck: Node3D
var _duck_y := 0.0
var _bubbles: MultiMeshInstance3D
## Each bubble: [angle, distance from the middle, age (0..1), speed].
var _rising: Array[PackedFloat32Array] = []
var _time := 0.0


## The building for a pad, standing at the origin, or null for pads that build nothing (staff).
static func make(id: String, layout: TownLayout) -> BuildingView:
	var b := BuildingView.new()
	if id.begins_with("bay"):
		b._model("wash-bay")
		b._sign("BAY %s" % id.substr(3), 2.1, 0.56, Color("#5bbcff"), Vector3(0, 3.55, -2.23), true)
		return b
	match id:
		"register":
			b._prop("prop_register")
		"soap":
			b._prop("prop_shelf")
		"truck":
			b._prop("prop_truck")
		"board":
			b._prop("prop_board")
		"vending":
			b._prop("prop_vending")
			b._sign("SNACKS", 1.0, 0.22, Color("#ff8a3c"), Vector3(0, 1.98, 0.47))
		"sign":
			b._prop("prop_sign")
			# The name on both faces: the road's and the lot's.
			b._sign("BUBBLE\nWASH", 1.8, 1.3, PINK, Vector3(0, 4.2, 0.14))
			b._sign("BUBBLE\nWASH", 1.8, 1.3, PINK, Vector3(0, 4.2, -0.14)).rotation.y = PI
		"pump1":
			b._mesh(_paving(layout, id))
			b._model("fuel-canopy")
			b._sign("FUEL", 1.9, 0.58, Color("#ff5c6c"), Vector3(0, 4.97, -2.94))
			b._pump(lane_side(layout, id))
		"pump2":
			b._pump(lane_side(layout, id))
		"mart":
			b._mesh(Kit.mesh([{"flat": Rect2(-2.9, -1.8, 5.8, 7.5), "color": CONCRETE, "at": Vector3(0, 0.016, 0)}]))
			b._model("mini-mart")
			b._sign("MINI MART", 3.2, 0.44, Color("#ff5fa8"), Vector3(0, 2.52, 2.03))
		"dryer":
			var dryer := b._model("dryer")
			b._spin(dryer, "dryer_fan", 1, 2.0, 14.0)
			b._sign("DRYER", 1.9, 0.34, Color("#2f80d1"), Vector3(0, 2.79, 0.44))
		"wax":
			# Pads either side turn opposite ways, buffing towards the car: still when there's none.
			var wax := b._model("wax")
			for i in 4:
				b._spin(wax, "wax_pad_%d" % i, 0, 0.0, 12.0, true)
			b._sign("WAX", 1.25, 0.3, Color("#e0a020"), Vector3(0, 2.62, 0.31))
		"garage":
			b._model("detailing")
			b._sign("DETAILING", 2.25, 0.36, Color("#9a7cf0"), Vector3(0, 2.92, 2.33))
		"tunnel":
			# Brushes either side turn opposite ways, scrubbing towards the middle.
			var tunnel := b._model("tunnel")
			for i in 4:
				b._spin(tunnel, "brush_side_%d" % i, 1, 1.5, 9.0, true)
			b._spin(tunnel, "brush_roller", 0, 1.5, 9.0)
			b._sign("CAR WASH", 3.4, 0.8, Color("#5bbcff"), Vector3(0, 5.55, -3.97))
		"landmark":
			b._duck = b._model("landmark").find_child("landmark_duck", true, false) as Node3D
			b._duck_y = b._duck.position.y
			b._add_bubbles()
		_:
			b.free()
			return null
	return b


## Reads the models not used yet in the background, so a building pops in without a pause (they're kept once read).
static func read_ahead() -> void:
	for file in FILES:
		if not _scenes.has(file):
			ResourceLoader.load_threaded_request(PATH % file)


## Lets the models read go (the hero left for another town).
static func forget() -> void:
	_scenes.clear()
	if _props != null:
		_props.free()
		_props = null


## Which side of the island (-1 towards the far side, +1 towards the road) a pump's lane runs.
static func lane_side(layout: TownLayout, pump: String) -> int:
	var island: Variant = layout.build_at.get(pump)
	var at: Variant = layout.pads.get(pump)
	return -1 if island != null and at != null and at.y < island.y else 1


## One frame. `busy`: a car's being worked on here (the fan blasts, the pads buff, the brushes spin fast).
func update(dt: float, busy: bool) -> void:
	for s in _spinners:
		var rate: float = s.busy if busy else s.idle
		if rate == 0.0:
			continue
		s.angle = fmod(s.angle + rate * dt, TAU)
		var turn := Vector3.ZERO
		turn[s.axis] = s.angle
		(s.node as Node3D).rotation = turn
	if _duck != null:
		_time += dt
		_duck.position.y = _duck_y + sin(_time * 1.6) * 0.06
		_duck.rotation.z = sin(_time * 1.1) * 0.04
		_rise(dt)


## A Blender model, in the shared toy paint, its glass see-through.
func _model(file: String) -> Node3D:
	if not _scenes.has(file):
		var path := PATH % file
		var asked := ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
		_scenes[file] = ResourceLoader.load_threaded_get(path) if asked else load(path)
	var node := (_scenes[file] as PackedScene).instantiate() as Node3D
	_paint(node, file)
	add_child(node)
	return node


static func _paint(node: Node, file: String) -> void:
	for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if m.name.ends_with("_glass"):
			m.material_override = _glass_paint(GLASS.get(file, 0.3))
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			m.material_override = Kit.toy


static func _glass_paint(share: float) -> StandardMaterial3D:
	if not _glass.has(share):
		var m := Kit.toy.duplicate() as StandardMaterial3D
		m.albedo_color = Color(1, 1, 1, share)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_glass[share] = m
	return _glass[share]


## One of the small props (they share a file), standing on its own base.
func _prop(prop_name: String) -> void:
	if _props == null:
		_props = (load(PATH % "props") as PackedScene).instantiate()
		_paint(_props, "props")
	var copy := _props.find_child(prop_name, false, false).duplicate() as Node3D
	copy.position = Vector3.ZERO
	add_child(copy)


func _mesh(mesh: Mesh) -> void:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = Kit.toy
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)


func _sign(text: String, width: float, height: float, colour: Color, at: Vector3, bubble := false) -> Node3D:
	var plate := Plate.make(text, width, height, colour, bubble)
	plate.position = at
	add_child(plate)
	return plate


## The pump for the lane on one side of the island, facing its lane (it's modelled facing the road).
func _pump(side: int) -> void:
	var pump := _model("fuel-pump")
	pump.position.x = side * PUMP_X
	if side < 0:
		pump.rotation.y = PI


## A part that turns about its own x (0) or y (1), the other way on the left if `mirrored`.
func _spin(model: Node3D, part: String, axis: int, idle: float, busy: float, mirrored := false) -> void:
	var node := model.find_child(part, true, false) as Node3D
	var way := -1.0 if mirrored and node.position.x <= 0.0 else 1.0
	_spinners.append({"node": node, "axis": axis, "idle": idle * way, "busy": busy * way, "angle": 0.0})


## The forecourt's ground, centred on the island: concrete round the edge, asphalt over the lanes and the two driveways
## out to the road (with a dropped kerb), and a white parking box at each pump.
static func _paving(layout: TownLayout, first_pump: String) -> ArrayMesh:
	var island: Vector2 = layout.build_at[first_pump]
	var x0: float = layout.forecourt.exitX - island.x
	var x1: float = layout.forecourt.entryX - island.x
	var lanes: Array[float] = []
	for pad in Data.pads:
		if pad.effects.get("pump", false) and layout.pads.has(pad.id):
			lanes.append(layout.pads[pad.id].y - island.y)
	var half := LANE / 2.0
	var far: float = lanes.min() - half
	var near: float = lanes.max() + half
	# The road's kerb, from the island.
	var kerb := layout.road_z - Data.STREET_HALF - 0.05 - island.y
	var parts := [
		_flat(x0 - 1.6, x1 + 1.6, far - 1.6, kerb - 1.15, CONCRETE, 0.016),
		_flat(x0 - half, x1 + half, far, near, ASPHALT, 0.02),
	]
	for x in [x0, x1]:
		parts.append(_flat(x - half, x + half, near - 0.01, kerb, ASPHALT, 0.03))
		parts.append({"box": Vector3(LANE, 0.02, 0.32), "color": ASPHALT, "at": Vector3(x, 0.165, kerb)})
	for z in lanes:
		for edge in [-1, 1]:
			var line: float = z + edge * (half - 0.2)
			parts.append(_flat(-2.1, 2.1, line - 0.05, line + 0.05, "#ffffff", 0.025))
			parts.append(_flat(edge * 2.1 - 0.05, edge * 2.1 + 0.05, z - half + 0.15, z + half - 0.15, "#ffffff", 0.025))
	return Kit.mesh(parts)


static func _flat(x0: float, x1: float, z0: float, z1: float, colour: String, y: float) -> Dictionary:
	return {"flat": Rect2(x0, z0, x1 - x0, z1 - z0), "color": colour, "at": Vector3(0, y, 0)}


func _add_bubbles() -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(Color("#e8f8ff"), 0.7)
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Kit.mesh([{"ball": [0.13, 8], "color": "#ffffff"}])
	mm.instance_count = BUBBLES
	_bubbles = MultiMeshInstance3D.new()
	_bubbles.multimesh = mm
	_bubbles.material_override = paint
	_bubbles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bubbles)
	for i in BUBBLES:
		_rising.append(_fresh_bubble(i / float(BUBBLES)))


static func _fresh_bubble(age: float) -> PackedFloat32Array:
	return PackedFloat32Array([randf() * TAU, randf_range(1.1, WATER_RADIUS), age, randf_range(0.28, 0.48)])


func _rise(dt: float) -> void:
	for i in BUBBLES:
		var b := _rising[i]
		b[2] += dt * b[3]
		if b[2] >= 1.0:
			b = _fresh_bubble(0.0)
		_rising[i] = b
		var age := b[2]
		var wobble := sin((age + b[0]) * 9.0) * 0.08
		# They grow as they rise, then pop.
		var size := (1.0 - age) * 10.0 * (0.6 + age) if age > 0.9 else 0.6 + age
		var at := Vector3(cos(b[0]) * b[1] + wobble, WATER_Y + age * RISE, sin(b[0]) * b[1])
		_bubbles.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * maxf(0.001, size)), at))
