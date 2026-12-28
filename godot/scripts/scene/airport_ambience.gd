class_name AirportAmbience
extends Node3D
## What moves over the airfield by itself (the web game's Ambience, src/render/airfield.ts): the approach lights running in
## to the runway, the shadows of clouds drifting over the grass and the apron, a few birds crossing now and then, and the
## shadow of a jet passing high overhead.

const ROWS := 7
const FLARE := Color("#fff6c8")
const SHADE := Color8(20, 50, 70)
const CLOUDS := [[46.0, 30.0, -70.0, -30.0], [34.0, 24.0, 10.0, 6.0], [52.0, 34.0, 90.0, -14.0], [30.0, 22.0, -20.0, 44.0]]
const DRIFT := Vector2(1.5, 0.35)
const BIRDS := 6
const JET_ACROSS := 44.0
const JET_SPEED := 46.0

## Called as a jet goes over (its rumble).
var on_overhead := Callable()
var _runway: Dictionary
var _lights := MultiMeshInstance3D.new()
var _lit := -1
var _clouds: Array[MeshInstance3D] = []
var _birds := MultiMeshInstance3D.new()
var _flock_at := Vector2.ZERO
var _flock_going := Vector2.ZERO
var _flock_left := 0.0
var _flock_wait := 9.0
var _jet := MeshInstance3D.new()
var _jet_going := Vector2.ZERO
var _jet_left := 0.0
var _jet_wait := 24.0
var _time := 0.0


func _init(runway: Dictionary) -> void:
	_runway = runway
	var ball := SphereMesh.new()
	ball.radius = 0.26
	ball.height = 0.52
	ball.radial_segments = 8
	ball.rings = 4
	_lights.multimesh = _many(ball, ROWS * 3)
	_lights.material_override = _flat(FLARE)
	_lights.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lights)
	var paint := _soft(_blob(), 0.13)
	for c: Array in CLOUDS:
		var cloud := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(c[0], c[1])
		cloud.mesh = plane
		cloud.material_override = paint
		cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cloud.position = Vector3(c[2], 0.08, c[3])
		add_child(cloud)
		_clouds.append(cloud)
	var wings := SurfaceTool.new()
	wings.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Vector3 in [Vector3(0, 0, 0.16), Vector3(0, 0, -0.16), Vector3(-0.62, 0.12, 0), Vector3(0, 0, 0.16), Vector3(0.62, 0.12, 0), Vector3(0, 0, -0.16)]:
		wings.add_vertex(p)
	_birds.multimesh = _many(wings.commit(), BIRDS)
	_birds.material_override = _flat(Color("#2b3a4a"))
	_birds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_birds.custom_aabb = AABB(Vector3(-80, 0, -50), Vector3(160, 12, 80))
	_birds.visible = false
	add_child(_birds)
	_jet.mesh = _jet_shape()
	var shade := _flat(Color(SHADE, 0.2))
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_jet.material_override = shade
	_jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_jet.visible = false
	add_child(_jet)


static func _many(of: Mesh, count: int) -> MultiMesh:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = of
	many.instance_count = count
	return many


static func _flat(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = colour
	return m


static func _soft(picture: Texture2D, strength: float) -> StandardMaterial3D:
	var m := _flat(Color(SHADE, strength))
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = picture
	return m


## A soft-edged round of shade.
static func _blob() -> GradientTexture2D:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.0625, 0.58, 1.0])
	fade.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0.7), Color(1, 1, 1, 0)])
	var picture := GradientTexture2D.new()
	picture.gradient = fade
	picture.fill = GradientTexture2D.FILL_RADIAL
	picture.fill_from = Vector2(0.5, 0.5)
	picture.fill_to = Vector2(1.0, 0.5)
	picture.width = 128
	picture.height = 128
	return picture


## A jet from below (nose to +z): its fuselage, its swept wings and its tailplane.
static func _jet_shape() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var add := func(points: Array) -> void:
		for i in range(1, points.size() - 1):
			for p: Vector2 in [points[0], points[i], points[i + 1]]:
				# (Drawn on a sheet 256 across, its nose at the top.)
				st.add_vertex(Vector3(128.0 - p.x, 0, 128.0 - p.y) * JET_ACROSS / 256.0)
	var body: Array = []
	for i in 20:
		body.append(Vector2(128.0 + 13.0 * cos(TAU * i / 20.0), 128.0 + 112.0 * sin(TAU * i / 20.0)))
	add.call(body)
	for side: float in [-1.0, 1.0]:
		add.call([Vector2(128, 96), Vector2(128 + side * 110, 168), Vector2(128 + side * 110, 184), Vector2(128, 152)])
		add.call([Vector2(128, 204), Vector2(128 + side * 42, 236), Vector2(128 + side * 42, 244), Vector2(128, 232)])
	return st.commit()


func update(dt: float) -> void:
	_time += dt
	_chase()
	_fly(dt)
	_overhead(dt)
	for cloud in _clouds:
		cloud.position += Vector3(DRIFT.x, 0, DRIFT.y) * dt
		if cloud.position.x > 130.0:
			cloud.position.x = -130.0
			cloud.position.z = -50.0 + fmod(cloud.position.z + 97.0, 110.0)


## Each row of three flares up in turn, towards the runway.
func _chase() -> void:
	var lit := floori(fmod(_time * 9.0, ROWS + 5))
	if lit == _lit:
		return
	_lit = lit
	for row in ROWS:
		for k in 3:
			var at := Vector3(_runway.minX - 3.0 - (ROWS - 1 - row) * 2.6, 0.26, _runway.z + (k - 1) * 1.5)
			_lights.multimesh.set_instance_transform(row * 3 + k, Transform3D(Basis.from_scale(Vector3.ONE * (2.1 if row == lit else 0.9)), at))


## Now and then a few birds cross the field, low, in a loose V.
func _fly(dt: float) -> void:
	if _flock_left <= 0.0:
		_flock_wait -= dt
		if _flock_wait > 0.0:
			return
		_flock_wait = 16.0 + randf() * 22.0
		var from := -1.0 if randf() < 0.5 else 1.0
		_flock_at = Vector2(from * 62.0, -30.0 + randf() * 40.0)
		var speed := 7.0 + randf() * 2.0
		_flock_going = (Vector2(-from * 62.0, -10.0 + randf() * 30.0) - _flock_at).normalized() * speed
		_flock_left = 124.0 / speed
		_birds.visible = true
	_flock_left -= dt
	_flock_at += _flock_going * dt
	var turn := Geo.heading(_flock_going)
	for i in BIRDS:
		# Behind and out to one side of the leader, each bobbing and beating out of step.
		var row := ceilf(i / 2.0)
		var back := row * 1.5
		var out := (1.0 if i % 2 else -1.0) * row * 1.2
		var at := Vector3(_flock_at.x - sin(turn) * back + cos(turn) * out, 6.5 + sin(_time * 1.7 + i) * 0.35, _flock_at.y - cos(turn) * back - sin(turn) * out)
		_birds.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(Vector3(1, 1.0 + sin(_time * 13.0 + i * 1.9) * 3.2, 1)), at))
	if _flock_left <= 0.0:
		_birds.visible = false


## A jet high overhead: its shadow slides across the airfield.
func _overhead(dt: float) -> void:
	if _jet_left > 0.0:
		_jet_left -= dt
		_jet.position += Vector3(_jet_going.x, 0, _jet_going.y) * dt
		_jet.visible = _jet_left > 0.0
		return
	_jet_wait -= dt
	if _jet_wait > 0.0:
		return
	_jet_wait = 38.0 + randf() * 30.0
	var aim := (randf() - 0.5) * 1.2 + (PI / 2.0 if randf() < 0.5 else -PI / 2.0)
	_jet_going = Vector2(sin(aim), cos(aim)) * JET_SPEED
	_jet.position = Vector3(-10.0 - sin(aim) * 110.0, 0.09, -8.0 - cos(aim) * 110.0)
	_jet.rotation.y = aim
	_jet_left = 220.0 / JET_SPEED
	_jet.visible = true
	if on_overhead.is_valid():
		on_overhead.call()
