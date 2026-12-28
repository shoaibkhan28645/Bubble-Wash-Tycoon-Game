class_name FarmVehicle
extends JointedModel
## One of the farm's vehicles as drawn (the web game's src/render/farmMotion.ts): its wheels turn as far as it drives and
## the front ones steer into the bend; the body leans out of it, squats as it pulls away and dips its nose as it stops;
## its brake lights, reversing lights and indicators light up; and its exhaust puffs. The rules drive it
## (FarmTraffic.Driver).

## Each vehicle's tail lamps (art/blender/farm.py, tail_lamps): how far back, the body's width there, how high.
const TAIL_LAMPS := {"fm_van": [1.98, 1.8, 0.9], "fm_tanker": [2.92, 1.6, 0.72], "fm_pickup": [1.83, 1.7, 1.1], "fm_feedtruck": [2.48, 1.95, 0.9]}
const BRAKE := Color("#ff2a1a")
const AMBER := Color("#ffb21f")
const REVERSE := Color("#fffbe8")
const LAMP := Vector2(0.2, 0.15)
const REVERSE_LAMP := Vector2(0.12, 0.1)
## A jump further than this in one frame is a vehicle put somewhere, not driven there.
const TELEPORT := 4.0
## Seconds between puffs of exhaust.
const PUFF_EVERY := 0.16
## The paints a brand's colour goes over: the van's green cab and bands (the carrot's leaf is a brighter green), and the
## tanker's dairy blue (its windows' pale blue is far lighter).
const LIVERY := {"fm_van": "#3f7a5a", "fm_tanker": "#3a7fb0"}

static var _painted := {}

## A puff of exhaust comes out here: `puff(at)`.
var on_puff: Callable = func(_at: Vector3) -> void: pass
var driver: FarmTraffic.Driver
var _model: String
## Each wheel: [joint, radius, steers?, how far it has turned].
var _wheels: Array[Array] = []
## Follows the body's lean, with the lamps on it: brake (left, right), and the two reversing ones.
var _riding := Node3D.new()
var _lamps: Array[MeshInstance3D] = []
var _bright := PackedFloat32Array([0.0, 0.0, 0.0])
var _time := 0.0
var _last := Vector2.INF
var _yaw := 0.0
var _yaw_rate := 0.0
var _speed := 0.0
var _accel := 0.0
var _steer := 0.0
var _dip := 0.0
var _dip_speed := 0.0
var _roll := 0.0
var _moving := false
var _puff_in := 0.0


func _init(model: String, its_driver: FarmTraffic.Driver) -> void:
	super(model, "box")
	_model = model
	driver = its_driver
	visible = false
	for id: String in ids:
		if id.begins_with("wheel_"):
			_wheels.append([ids[id], maxf(0.1, heights[ids[id]] / 2.0), id.begins_with("wheel_f"), 0.0])
	add_child(_riding)
	var tail: Array = TAIL_LAMPS[model]
	# Left is +x (the model faces +z).
	var x: float = tail[1] / 2.0 - 0.15
	for lamp: Array in [[x, LAMP, BRAKE], [-x, LAMP, BRAKE], [x - 0.19, REVERSE_LAMP, REVERSE], [0.19 - x, REVERSE_LAMP, REVERSE]]:
		var quad := QuadMesh.new()
		quad.size = lamp[1]
		var glow := MeshInstance3D.new()
		glow.mesh = quad
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.albedo_color = Color(lamp[2], 0.0)
		m.render_priority = 2
		glow.material_override = m
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glow.position = Vector3(lamp[0], tail[2], -tail[0] - 0.045)
		glow.rotation.y = PI
		glow.visible = false
		_riding.add_child(glow)
		_lamps.append(glow)


## The body's paint: the brand's vehicle colour, or "" for the farm's own.
func paint(colour: String) -> void:
	if not LIVERY.has(_model):
		return
	var key := _model + colour
	if not _painted.has(key):
		var own: ArrayMesh = _model_of(_model).mesh
		_painted[key] = own if colour == "" else Repaint.painted(own, _van_family if _model == "fm_van" else _tanker_family, [LIVERY[_model]], [colour])
	mesh = _painted[key]


static func let_go() -> void:
	_painted.clear()


static func _van_family(r: float, g: float, b: float) -> int:
	return 0 if r < 90.0 and g > r + 25.0 and g > b + 12.0 and g < 150.0 else -1


static func _tanker_family(r: float, g: float, b: float) -> int:
	return 0 if r < 110.0 and b > g + 25.0 and b > r + 60.0 and b < 215.0 else -1


## Where what's on the body (a load) is now.
func body() -> Transform3D:
	return transform * _riding.transform


func update(dt: float) -> void:
	visible = driver.visible
	if not visible:
		_last = Vector2.INF
		return
	_time += dt
	position = Vector3(driver.position.x, 0, driver.position.y)
	rotation.y = driver.facing
	if _last == Vector2.INF or driver.position.distance_to(_last) > TELEPORT:
		_last = driver.position
		_speed = 0.0
		_yaw = driver.facing
		_yaw_rate = 0.0
		_moving = false
		_light(dt)
		pose()
		return
	var step := minf(dt, 0.05)
	var every := maxf(dt, 1e-3)
	var moved := (driver.position - _last).dot(Vector2(sin(driver.facing), cos(driver.facing)))
	_last = driver.position
	var before := _speed
	_speed += (moved / every - _speed) * minf(1.0, dt * 6.0)
	_accel += ((_speed - before) / every - _accel) * minf(1.0, dt * 5.0)
	var turned := angle_difference(_yaw, driver.facing)
	_yaw = driver.facing
	_yaw_rate += (turned / every - _yaw_rate) * minf(1.0, step * 8.0)
	# Into the bend (the other way round backing up).
	var steer := clampf(_yaw_rate * 0.35 * (-1.0 if _speed < -0.05 else 1.0), -0.5, 0.5)
	_steer += (steer - _steer) * minf(1.0, step * 10.0)
	var moving := absf(_speed) > 0.15
	# Squat pulling away, dive stopping, then spring back; and a little nose-up while it speeds up.
	if _moving and not moving:
		_dip_speed = -2.4
	if not _moving and moving:
		_dip_speed = 1.6
	_dip_speed += (-70.0 * _dip - 8.0 * _dip_speed) * step
	_dip += _dip_speed * step
	_roll += (clampf(_yaw_rate * _speed * 0.012, -0.06, 0.06) - _roll) * minf(1.0, step * 6.0)
	if spots.has("smoke"):
		_puff_in -= dt
		if moving and (not _moving or _puff_in <= 0.0):
			_puff_in = PUFF_EVERY * (1.6 if absf(_speed) > 3.0 else 1.0)
			on_puff.call(transform * (spots.smoke as Vector3))
	_moving = moving
	_light(step)
	# Parked and settled: nothing moves, so nothing's sent to the graphics chip.
	if absf(_speed) < 1e-3 and absf(_dip) < 1e-3 and absf(_dip_speed) < 1e-2 and absf(_roll) < 1e-4 and absf(_steer) < 1e-3:
		return
	for wheel in _wheels:
		wheel[3] = fmod(wheel[3] + moved / wheel[1], TAU)
		# Steering turns it about the upright, then it rolls about its axle.
		turn[wheel[0]] = Basis.from_euler(Vector3(wheel[3], _steer if wheel[2] else 0.0, 0))
	turn[0] = Basis.from_euler(Vector3(-clampf(_dip * 0.05 + _accel * 0.004, -0.04, 0.04), 0, _roll))
	at[0] = Vector3(0, absf(sin(_time * 13.0)) * 0.01 if moving else 0.0, 0)
	_riding.transform = Transform3D(turn[0], at[0])
	pose()


## Brake lights as it stops and while it waits; amber flashing on the side it's turning; white backing up.
func _light(step: float) -> void:
	var on := driver.driving()
	var blink := sin(_time * 9.4) > 0.0
	for i in 2:
		var flashing := on and not driver.braking and driver.signal_side == (1.0 if i == 0 else -1.0)
		var to := 0.95 if on and driver.braking else 0.9 if flashing and blink else 0.0
		_bright[i] += (to - _bright[i]) * minf(1.0, step * (40.0 if flashing else 12.0))
		_glow(_lamps[i], AMBER if flashing else BRAKE, _bright[i])
	_bright[2] += ((0.95 if on and driver.reversing else 0.0) - _bright[2]) * minf(1.0, step * 12.0)
	_glow(_lamps[2], REVERSE, _bright[2])
	_glow(_lamps[3], REVERSE, _bright[2])


static func _glow(lamp: MeshInstance3D, colour: Color, bright: float) -> void:
	lamp.visible = bright > 0.02
	if lamp.visible:
		(lamp.material_override as StandardMaterial3D).albedo_color = Color(colour, bright)
