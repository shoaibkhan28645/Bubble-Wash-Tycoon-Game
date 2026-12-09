class_name CarView
extends Node3D
## A car on the lot, drawn from the rules' Car: one of the Blender car models (models/cars/*.glb) in one of its real
## paint colours, muddy until washed, its wheels rolling and steering, its body leaning into corners and dipping as
## it stops, brake lights and indicators lit. The web game's CarModel (src/render/models/actors.ts).

const CAR_FILES := ["cars-small", "cars-family", "cars-large", "cars-big", "cars-monster", "special-ambulance", "special-firetruck", "special-icecream", "special-police", "special-taxi"]
const MUD := {"dusty": "#a4825c", "muddy": "#7a5a3a", "swamp": "#5a6636"}
## Mud threshold on a dirty car (lower = more mud).
const DIRT_START := {"dusty": 0.56, "muddy": 0.48, "swamp": 0.36}
const DEFAULT_PAINTS := ["#c9ced6"]

static var _shader: Shader = load("res://shaders/car.gdshader")
## Where to send a puff of exhaust (at, back): a car pulling away from a stop.
static var exhaust: Callable
## Each car model by name: {"mesh": ArrayMesh (body and wheels in one, in the car's own space), "wheels":
## PackedVector3Array (each wheel's centre), "radius": wheel radius}.
static var _models := {}
static var _noise: ImageTexture3D

## The car's one material, and what each setting was last set to (only changes are sent to the graphics chip).
var _material := ShaderMaterial.new()
var _params := {}
## Leans and dips (the whole car, wheels too); the car's mesh under it.
var _body := Node3D.new()
var _mesh := MeshInstance3D.new()
var _model := ""
var _wheel_radius := 0.3
var _spin := 0.0
var _steer := 0.0
var _last := Vector3.INF
var _last_yaw := 0.0
var _yaw_rate := 0.0
var _roll := 0.0
var _dip := 0.0
var _dip_speed := 0.0
var _pitch := 0.0
var _time := 0.0
var _was_moving := true
var _since_stop := 9.0
var _brake := 0.0
## The exhaust pipe, under the back on the right (in the car's own space).
var _pipe := Vector3.ZERO


func _init() -> void:
	add_child(BlobShadow.make(1.0, 1.0, true))
	_material.shader = _shader
	_material.set_shader_parameter("noise_tex", noise())
	_mesh.material_override = _material
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(_mesh)
	add_child(_body)


func _set_all(param: StringName, value: Variant) -> void:
	if _params.has(param) and _params[param] == value:
		return
	_params[param] = value
	_material.set_shader_parameter(param, value)


## The model for this kind of car, in its `paint`-th paint colour.
func set_type(def: Dictionary, paint: int) -> void:
	if def.model != _model:
		_model = def.model
		var made := _made(def.model)
		_mesh.mesh = made.mesh
		_wheel_radius = made.radius * def.scale
		_set_all("wheel_at", made.wheels)
	_body.scale = Vector3.ONE * def.scale
	_pipe = Vector3(-(def.size[0] / 2.0 - 0.45), 0.24, -def.size[2] / 2.0 - 0.08)
	var paints: Array = def.get("paints", DEFAULT_PAINTS)
	_set_all("paint", Color(paints[paint % paints.size()]))
	_set_all("top", def.size[1])
	var shadow := get_child(0) as MeshInstance3D
	shadow.scale = Vector3(def.size[0] * 1.35, 1, def.size[2] * 1.2)
	_last = Vector3.INF
	_was_moving = true
	_brake = 0.0


## 0 = fully muddy, 1 = sparkling clean.
func set_clean(dirt: String, clean: float) -> void:
	_set_all("mud_color", Color(MUD.get(dirt, MUD.dusty)))
	var start: float = DIRT_START.get(dirt, DIRT_START.dusty)
	_set_all("clean", 9.0 if clean >= 1.0 else start + clean * (1.2 - start))
	# Suds build up quickly, then the last fifth of the wash rinses them off.
	_set_all("foam", 0.0 if clean <= 0.0 or clean >= 1.0 else minf(1.0, clean * 4.0) * minf(1.0, (1.0 - clean) * 5.0))


## Draws the car where the rules have it, and plays a frame of its life.
func show_car(car: Car, dt: float) -> void:
	visible = car.visible
	# Where it is now: on from where it last drove, if it sat this frame out (see Car.owed).
	var at := car.position + Vector2(sin(car.heading), cos(car.heading)) * (car.vel * car.owed)
	position = Vector3(at.x, 0, at.y)
	rotation.y = car.heading + car.turning * car.owed
	scale = Vector3.ONE * car.scale
	set_clean(car.def.dirt, car.look_clean)
	_animate(dt, car.anim_moving, car.anim_braking, car.anim_turn, car.anim_accel)


## The wheels roll as far as the car went and the front ones steer into the turn; the body leans out in a corner,
## squats as it pulls away and dips its nose when it stops; the brake lights glow as it slows and waits, and the
## indicators blink on the side it's about to turn.
func _animate(dt: float, moving: bool, held: bool, turn: int, accel: float) -> void:
	_time += dt
	var step := minf(dt, 0.05)
	var yaw := rotation.y
	var speed := 0.0
	if _last != Vector3.INF and dt > 0.0:
		var d := position - _last
		var along := d.x * sin(yaw) + d.z * cos(yaw)
		# A jump (a car just placed) doesn't roll the wheels.
		if absf(along) < 1.5:
			_spin = fmod(_spin + along / _wheel_radius, TAU)
			speed = along / dt
		var turned := Geo.turn(_last_yaw, yaw)
		_yaw_rate += (turned / dt - _yaw_rate) * minf(1.0, step * 8.0)
	_last = position
	_last_yaw = yaw
	var steer := clampf(_yaw_rate * 0.3, -0.5, 0.5)
	_steer += (steer - _steer) * minf(1.0, step * 10.0)
	var lean := clampf(_yaw_rate * speed * 0.012, -0.07, 0.07)
	_roll += (lean - _roll) * minf(1.0, step * 6.0)
	if _was_moving and not moving:
		_dip_speed = -2.4
	if not _was_moving and moving:
		_dip_speed = 1.6
		# A puff of exhaust as it pulls away (not when it has only just appeared).
		if _last != Vector3.INF and exhaust.is_valid() and visible:
			exhaust.call(global_transform * _pipe, Vector3(-sin(yaw), 0, -cos(yaw)))
	_was_moving = moving
	_dip_speed += (-70.0 * _dip - 8.0 * _dip_speed) * step
	_dip += _dip_speed * step
	_pitch += (clampf(accel * 0.004, -0.03, 0.03) - _pitch) * minf(1.0, step * 6.0)
	_body.rotation = Vector3(-_dip * 0.05 - _pitch, 0, _roll)
	_body.position.y = absf(sin(_time * 13.0)) * 0.012 if moving else 0.0
	_set_all("spin", _spin)
	_set_all("steer", _steer)
	# Brake lights: on as it stops and while it waits; off once it's parked or moving again.
	_since_stop = 0.0 if moving else _since_stop + dt
	var braking := held or (not moving and _since_stop < 0.9)
	var lit := 1.0 if braking else 0.0
	_brake += (lit - _brake) * minf(1.0, step * 12.0)
	if absf(lit - _brake) < 0.01:
		_brake = lit
	_set_all("brake", _brake)
	var blink := 1.0 if sin(_time * 9.4) > 0.0 else 0.0
	_set_all("blink_left", blink if turn > 0 else 0.0)
	_set_all("blink_right", blink if turn < 0 else 0.0)


## Makes every car model the town's cars use, ahead of play: each model file is read once (making one in the middle
## of play would stall a frame).
static func prepare(names: Array) -> void:
	var wanted := {}
	for n in names:
		if not _models.has(n):
			wanted[n] = true
	for file in CAR_FILES:
		if wanted.is_empty():
			return
		var scene := load("res://models/cars/%s.glb" % file) as PackedScene
		if scene == null:
			continue
		var root := scene.instantiate()
		for child in root.get_children():
			if wanted.has(String(child.name)):
				_models[String(child.name)] = _merge(child as Node3D)
				wanted.erase(String(child.name))
		root.free()


## The car model by name (see `_models`).
static func _made(name: String) -> Dictionary:
	if not _models.has(name):
		prepare([name])
	if not _models.has(name):
		push_error("No car model called %s" % name)
		_models[name] = {"mesh": ArrayMesh.new(), "wheels": PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]), "radius": 0.3}
	return _models[name]


## The model (imported with a mesh for the body and a VehicleWheel3D at each wheel's centre, holding its mesh) as one
## mesh in the car's own space, nose towards +z: the wheels' vertices carry their wheel's number in their colour's
## alpha (0.1 for the first, 0.2, 0.3, 0.4; the body's stay 1), so the shader can roll and steer them.
static func _merge(base: Node3D) -> Dictionary:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var wheels := PackedVector3Array()
	var radius := 0.3
	for child: Node3D in base.get_children():
		var parts: Array = [child] if child is MeshInstance3D else child.get_children()
		var wheel := -1
		if not child is MeshInstance3D:
			wheel = wheels.size()
			wheels.append(child.position)
			radius = child.transform.basis.get_scale().y
		for part in parts:
			if not part is MeshInstance3D:
				continue
			var to_car: Transform3D = child.transform if part == child else child.transform * (part as Node3D).transform
			var turn := Transform3D(to_car.basis.orthonormalized(), Vector3.ZERO)
			var mesh := (part as MeshInstance3D).mesh
			for s in mesh.get_surface_count():
				var arrays := mesh.surface_get_arrays(s)
				var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var c: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
				if c.size() != v.size():
					c.resize(v.size())
					c.fill(Color.WHITE)
				if wheel >= 0:
					var alpha := 0.1 * (wheel + 1)
					for i in c.size():
						c[i].a = alpha
				var first := verts.size()
				verts.append_array(to_car * v)
				normals.append_array(turn * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array))
				colors.append_array(c)
				var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
				for i in idx.size():
					idx[i] += first
				indices.append_array(idx)
	while wheels.size() < 4:
		wheels.append(Vector3(0, -100, 0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var merged := ArrayMesh.new()
	merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return {"mesh": merged, "wheels": wheels, "radius": radius}


## Random values (0..1) on a 64-cube lattice, for the car shader's noise: the same every run (hashes of their place).
static func noise() -> ImageTexture3D:
	if _noise != null:
		return _noise
	const SIZE := 64
	var bytes := PackedByteArray()
	var hashing := HashingContext.new()
	var block := 0
	while bytes.size() < SIZE * SIZE * SIZE:
		hashing.start(HashingContext.HASH_SHA256)
		hashing.update(("mud %d" % block).to_utf8_buffer())
		bytes.append_array(hashing.finish())
		block += 1
	var slices: Array[Image] = []
	for z in SIZE:
		slices.append(Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_R8, bytes.slice(z * SIZE * SIZE, (z + 1) * SIZE * SIZE)))
	_noise = ImageTexture3D.new()
	_noise.create(Image.FORMAT_R8, SIZE, SIZE, SIZE, false, slices)
	return _noise
