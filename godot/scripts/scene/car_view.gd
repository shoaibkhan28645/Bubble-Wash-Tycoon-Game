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
## Each car model by name: {"node": Node3D (a template), "radius": wheel radius}.
static var _models := {}
## The memory test's switch: no car's paint, mud, lights changed while it's on.
static var frozen := false

## One material per mesh (body and each wheel), each knowing where its mesh sits in the car; and what each setting
## was last set to (only changes are sent to the graphics chip).
var _materials: Array[ShaderMaterial] = []
var _params := {}
var _body: Node3D
## Each wheel's pivot (at its centre) and whether it's a front one.
var _wheels: Array[Node3D] = []
var _front: Array[bool] = []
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


func _set_all(param: StringName, value: Variant) -> void:
	if frozen or _params.has(param) and _params[param] == value:
		return
	_params[param] = value
	for m in _materials:
		m.set_shader_parameter(param, value)


## The model for this kind of car, in its `paint`-th paint colour.
func set_type(def: Dictionary, paint: int) -> void:
	if def.model != _model:
		_model = def.model
		if _body != null:
			_body.queue_free()
		var made := _make(def.model)
		_body = made.node
		_wheel_radius = made.radius * def.scale
		_wheels.clear()
		_front.clear()
		for pivot: Node3D in _body.get_children():
			if pivot.has_meta("wheel"):
				_wheels.append(pivot)
				_front.append(pivot.get_meta("front"))
		_materials.clear()
		_params.clear()
		for node in _body.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			var material := ShaderMaterial.new()
			material.shader = _shader
			material.set_shader_parameter("to_car", mesh.get_meta("to_car"))
			mesh.material_override = material
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_materials.append(material)
		add_child(_body)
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
	position = Vector3(car.position.x, 0, car.position.y)
	rotation.y = car.heading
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
	if _body != null:
		_body.rotation = Vector3(-_dip * 0.05 - _pitch, 0, _roll)
		_body.position.y = absf(sin(_time * 13.0)) * 0.012 if moving else 0.0
	for i in _wheels.size():
		_wheels[i].rotation = Vector3(_spin, _steer if _front[i] else 0.0, 0)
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
				_models[String(child.name)] = _hang_wheels(child as Node3D)
				wanted.erase(String(child.name))
		root.free()


## A copy of the car model by name, standing at the origin, nose towards +z, its wheels each under a pivot at their
## centre (so they can roll and steer): {"node", "radius"}.
static func _make(name: String) -> Dictionary:
	if not _models.has(name):
		_models[name] = _template(name)
	var t: Dictionary = _models[name]
	return {"node": (t.node as Node3D).duplicate(), "radius": t.radius}


static func _template(name: String) -> Dictionary:
	prepare([name])
	if _models.has(name):
		return _models[name]
	push_error("No car model called %s" % name)
	return {"node": Node3D.new(), "radius": 0.3}


## The model standing at the origin, nose towards +z, each wheel's meshes re-hung from a plain pivot at its centre
## (imported as a VehicleWheel3D there), so they can roll and steer: {"node", "radius"}.
static func _hang_wheels(base: Node3D) -> Dictionary:
	var car := Node3D.new()
	car.name = base.name
	var radius := 0.3
	for child: Node3D in base.get_children():
		# (Out of the model file's scene: it's freed once the models are taken out.)
		child.owner = null
		for part in child.get_children():
			part.owner = null
		if child is MeshInstance3D:
			# The body.
			base.remove_child(child)
			child.set_meta("to_car", Projection(child.transform))
			car.add_child(child)
			continue
		var pivot := Node3D.new()
		pivot.name = child.name
		pivot.transform = child.transform
		pivot.set_meta("wheel", true)
		pivot.set_meta("front", child.position.z > 0.0)
		radius = child.transform.basis.get_scale().y
		for part: Node3D in child.get_children():
			child.remove_child(part)
			part.set_meta("to_car", Projection(child.transform * part.transform))
			pivot.add_child(part)
		car.add_child(pivot)
	return {"node": car, "radius": radius}
