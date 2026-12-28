class_name RideView
extends Node3D
## One of the park's rides as drawn (the web game's RideView, src/render/models/park.ts): the carousel's platform turns and
## its horses bob, the teacups spin, the swing chairs fly out, the bumper cars drive about and bump, the swan boats
## paddle round the lake, the logs and the coaster's cars go round their track, the big wheel's gondolas hang level;
## its lever swings when it's pulled; and it says where each rider sits. The rules (ParkRide, RideMotion) run the
## ride; what only shows is worked out here.

## A ride's signs: words, board, how high and how far in front of its middle, width and height.
const SIGNS := {
	"haunted": ["HAUNTED HOUSE", "#5c4b7d", 4.1, 3.16, 2.7, 0.5],
	"bumper": ["BUMPER CARS", "#ff5fa8", 4.25, -3.25, 4.0, 0.7],
	"flume": ["LOG FLUME", "#3f8f4f", 3.5, -0.31, 2.3, 0.32],
	"coaster": ["STARLIGHT COMET", "#2f80d1", 4.4, -0.3, 3.1, 0.42],
}
## The lever swings forward this far (radians) when pulled, and springs back.
const LEVER_SWING := 1.0
## A bumper car's room to drive in (half the arena, less the car), how close two cars come before they bump, and how
## quickly one changes its mind about where to go (radians a second, at most).
const ARENA := Vector2(3.65, 2.55)
const BUMP_DISTANCE := 1.2
const WANDER := 2.2
const BUMP_REST := 0.35
## How far the swing chairs fly out at full speed (radians from hanging straight down).
const SWING_OUT := 0.95
## A lane's mouth is this far out past its outer berth (metres); how far apart the boats set off (seconds, at most, and
## as a share of the ride), and the share of a trip spent speeding up and slowing down; a boat turns from its mooring to
## its way over this far (metres) leaving, and back over this far arriving.
const BOAT_LANE := 1.0
const BOAT_GAP := 2.2
const BOAT_GAP_SHARE := 0.11
const BOAT_EASE := 0.1
const BOAT_TURN_OUT := 1.0
const BOAT_TURN_IN := 1.4
## The wheel's rim of bulbs: how far out from the hub, how far forward of it, and how many.
const WHEEL_RIM := 5.68
const WHEEL_RIM_FRONT := 0.62
const RIM_LIGHTS := 48
## The lift chain clanks this often.
const CLANK_SECONDS := 0.45
## A part that's not there (the extra seats' cars, until they're bought).
const NOT_THERE := 0.0001


## One bumper car: where it parks, and where it is now.
class BumperCar:
	var joint: int
	var home: Vector2
	var at: Vector2
	var yaw := 0.0
	var turn := 0.0


var ride: ParkRide
var _rules: ParkRules
var _motion: RideMotion
var _model: JointedModel
var _lever := JointedModel.new("pk_lever", "real")
var _clock := randf() * 10.0
## The joints of each kind of moving part, by number (["horse"] -> joints of horse0, horse1...), and each one's place at
## rest.
var _parts := {}
var _rest: PackedVector3Array
var _spin := -1
var _wheel := -1
var _door := -1
var _door_open := 0.0
var _ghost := -1
## The joint each seat is on, and which way its rider faces, in the joint's own terms.
var _seat_joint := PackedInt32Array()
var _seat_facing := PackedFloat32Array()
## Parts that carry only extra seats, and the first of those seats: hidden until the ride has that many.
var _extras := {}
var _cars: Array[BumperCar] = []
var _bump_rest := 0.0
## The boats' trips this ride: [{"boat", "path", "along", "start"}], [] while they're moored.
var _trips: Array[Dictionary] = []
## How far round its track the train (or the logs) is, and where the splash and the drop are: [{"splash", "s"}].
var _lap := 0.0
var _marks: Array[Dictionary] = []
var _clank_in := 0.0
## The big wheel: how fast it was turning, and the gondolas swinging.
var _wheel_turn := 0.0
var _wheel_speed := 0.0
var _swing := 0.0
var _swing_speed := 0.0
## What it was last drawn as, for the rides that stand still between goes.
var _posed := Vector3.INF
var _arm := 0.0
var _seats_shown := 0


func _init(of: ParkRide, rules: ParkRules) -> void:
	ride = of
	_rules = rules
	_motion = rules.motions[ride.id]
	var kind: String = ride.def.model
	_model = JointedModel.new(kind, "real")
	add_child(_model)
	position = Vector3(ride.at.x, 0, ride.at.y)
	_rest = _model.at.duplicate()
	for part: String in ["horse", "cup", "chair", "car", "boat", "bat", "gondola", "log"]:
		var found := PackedInt32Array()
		while _model.joint("%s%d" % [part, found.size()]) >= 0:
			found.append(_model.joint("%s%d" % [part, found.size()]))
		_parts[part] = found
	_spin = _model.joint("spin")
	_wheel = _model.joint("wheel")
	_door = _model.joint("door")
	_ghost = _model.joint("ghost")
	_find_seats(kind)
	if ride.def.model == "pk_bumper":
		for j: int in _parts.car:
			var car := BumperCar.new()
			car.joint = j
			car.home = Vector2(_rest[j].x, _rest[j].z)
			car.at = car.home
			_cars.append(car)
	# What it reaches as it moves: the parts drive, swing and sail further than where they rest.
	var reach := _model.box.grow(1.0)
	if not _parts.chair.is_empty():
		reach = _model.box.grow(3.5)
	elif not _parts.boat.is_empty():
		var lake: Dictionary = _rules.layout.raw.lake
		reach = reach.merge(AABB(Vector3(lake.x - lake.rx - ride.at.x, 0, lake.z - lake.rz - ride.at.y), Vector3(lake.rx * 2, 2.5, lake.rz * 2)))
	if _motion.track != null:
		reach = reach.merge(_lay_track())
	_model.custom_aabb = reach
	_put_lever()
	if SIGNS.has(ride.id):
		var s: Array = SIGNS[ride.id]
		var board := Plate.make(s[0], s[4], s[5], Color(s[1]), false, true)
		board.position = Vector3(0, s[2], s[3])
		add_child(board)
		sign_board = board
	update(0.0, true)


## Its sign, to light up after dark (null: it has none).
var sign_board: Node3D = null


func _find_seats(kind: String) -> void:
	var base := int(ride.def.seats)
	for i in _motion.seats.size():
		var seat := _motion.seats[i]
		var j := _model.joint((seat.holder as String).trim_prefix(kind + "_")) if seat.holder != kind else 0
		_seat_joint.append(maxi(0, j))
		_seat_facing.append(_facing(seat))
		if i >= base and j > 0 and not _seat_joint.slice(0, base).has(j):
			_extras[j] = mini(_extras.get(j, i), i)


## Which way a rider faces in a seat, in its holder's own terms: a horse's nose, a cup's middle, a car's front.
func _facing(seat: Dictionary) -> float:
	# A log or a coaster car: the way it goes. The big wheel's gondola: out, towards the camera.
	if _motion.track != null:
		return PI / 2.0
	if _wheel >= 0:
		return 0.0
	if not _parts.horse.is_empty():
		var p: Vector3 = seat.from + seat.at
		var a := atan2(-p.z, p.x)
		return atan2(-sin(a), -cos(a))
	if not _parts.cup.is_empty():
		return atan2(-seat.at.x, -seat.at.z)
	# A swing chair faces the way it flies round: across its line out from the middle.
	if not _parts.chair.is_empty():
		return atan2(seat.from.z, -seat.from.x)
	return 0.0


## The track itself (worked out by the web game, data/park.json), its splash pool, and where along it things happen.
## Returns how far it reaches, from the ride's middle.
func _lay_track() -> AABB:
	var track := _motion.track
	var made: Dictionary = Data.park().tracks[ride.id].mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var at := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	for i in range(0, made.position.size(), 3):
		at.append(Vector3(made.position[i], made.position[i + 1], made.position[i + 2]))
		normals.append(Vector3(made.normal[i], made.normal[i + 1], made.normal[i + 2]))
		colours.append(Color(made.color[i], made.color[i + 1], made.color[i + 2]).linear_to_srgb())
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	# (Godot's front faces are wound the other way round from three.js's.)
	var index := PackedInt32Array()
	for i in range(0, made.index.size(), 3):
		index.append_array([int(made.index[i]), int(made.index[i + 2]), int(made.index[i + 1])])
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = Kit.evening
	node.position = -position
	add_child(node)
	var pool := _model.joint("pool")
	if pool >= 0 and not track.pool.is_empty():
		_model.at[pool] = Vector3(track.pool.x - ride.at.x, _rest[pool].y, track.pool.z - ride.at.y)
		_marks.append({"splash": true, "s": track.nearest(Vector2(track.pool.x, track.pool.z))})
	if track.style == "coaster" and not track.lifts.is_empty():
		_marks.append({"splash": false, "s": track.marks[int(track.lifts[0][1])]})
	var reach := mesh.get_aabb()
	reach.position -= position
	return reach.grow(1.5)


## The lever, beside the ride, facing it.
func _put_lever() -> void:
	var at := ParkRules.lever_box(ride)
	_lever.position = Vector3(at.x, 0, at.y) - position
	_lever.rotation.y = Geo.heading(ride.at - ride.lever_at) + PI
	add_child(_lever)


# --- A frame ------------------------------------------------------------------------------------------------------


## One frame. `seen`: some of it's on the screen (or else only what's heard goes on).
func update(dt: float, seen: bool) -> void:
	_clock += dt
	if _motion.track != null:
		_run_track(dt)
	if not _cars.is_empty():
		_drive(dt)
	if _wheel >= 0 and dt > 0.0:
		_swing_gondolas(dt)
	if not _parts.boat.is_empty():
		_plan_trips()
	if not seen:
		return
	_pull_lever()
	# (Those that stand still between goes aren't drawn anew.)
	var now := Vector3(ride.angle, ride.time if ride.phase == ParkRide.RUNNING else -1.0, ride.seats.size())
	var restless: bool = _wheel >= 0 or not _parts.boat.is_empty() or not _parts.bat.is_empty() or not _parts.log.is_empty()
	if not restless and now == _posed:
		return
	_posed = now
	_turn_round()
	_show_track()
	_sail()
	_haunt(dt)
	for j: int in _extras:
		if ride.seats.size() <= _extras[j]:
			_model.turn[j] = Basis.from_scale(Vector3.ONE * NOT_THERE)
		elif not _parts.car.has(j):
			_model.turn[j] = Basis.IDENTITY
	_model.pose()


## The rides on a platform: horses, cups, swing chairs; and the bumper cars.
func _turn_round() -> void:
	if _spin >= 0:
		_model.turn[_spin] = Basis(Vector3.UP, ride.angle)
	# The horses bob up and down while it turns (each out of step with the next), settling level as it stops.
	var going: float = ride.speed / ride.def.topSpeed
	var horses: PackedInt32Array = _parts.horse
	for i in horses.size():
		var j := horses[i]
		_model.at[j] = _rest[j] + Vector3(0, ride.def.bob * going * sin(ride.angle * 4.0 + i * 1.7), 0)
	# Each teacup spins the other way, faster than the platter.
	for j: int in _parts.cup:
		_model.turn[j] = Basis(Vector3.UP, ride.angle * RideMotion.CUP_SPIN)
	# The swing chairs tilt about the line round the canopy, so they fly outwards as it picks up speed (and sway a little).
	var chairs: PackedInt32Array = _parts.chair
	for i in chairs.size():
		var j := chairs[i]
		var out := Vector3(_rest[j].x, 0, _rest[j].z).normalized()
		_model.turn[j] = Basis(Vector3(-out.z, 0, out.x), SWING_OUT * going * going + 0.04 * going * sin(_clock * 2.3 + i))
	for car in _cars:
		_model.at[car.joint] = Vector3(car.at.x, _rest[car.joint].y, car.at.y)
		_model.turn[car.joint] = Basis(Vector3.UP, car.yaw)
	if _wheel >= 0:
		var turn := _motion.wheel_turn
		_model.turn[_wheel] = Basis(Vector3.BACK, turn)
		var gondolas: PackedInt32Array = _parts.gondola
		for i in gondolas.size():
			_model.turn[gondolas[i]] = Basis(Vector3.BACK, -turn + _swing + 0.025 * sin(_clock * 1.3 + i * 0.9))


## The gondolas swing as the wheel speeds up or slows down (a damped spring).
func _swing_gondolas(dt: float) -> void:
	var speed := (_motion.wheel_turn - _wheel_turn) / dt
	_wheel_turn = _motion.wheel_turn
	var pull := (speed - _wheel_speed) / dt
	_wheel_speed = speed
	_swing_speed += (-18.0 * _swing - 2.2 * _swing_speed - 0.35 * pull) * dt
	_swing = clampf(_swing + _swing_speed * dt, -0.35, 0.35)


## Bumper cars: while the ride runs, each car with a rider wanders about the arena, turning off the rails and bouncing off
## the other cars; as it winds down they all drive back to their bays.
func _drive(dt: float) -> void:
	_bump_rest -= dt
	var running := ride.phase == ParkRide.RUNNING
	var home_time: bool = not running or ride.time > ride.cycle - Data.tuning.park.rides.spinDown
	for i in _cars.size():
		var car := _cars[i]
		var rider: ParkCrowd.Visitor = ride.seats[i] if i < ride.seats.size() else null
		if home_time or rider == null or rider.step != ParkCrowd.SEATED:
			# Back to the bay, facing out.
			var k := minf(1.0, dt * 2.5) if running else 1.0
			car.at = car.at.lerp(car.home, k)
			car.yaw += angle_difference(car.yaw, 0.0) * k
			continue
		car.turn = clampf(car.turn + (randf() - 0.5) * 6.0 * dt, -WANDER, WANDER)
		car.yaw += car.turn * dt
		car.at += Vector2(sin(car.yaw), cos(car.yaw)) * ride.speed * dt
		if absf(car.at.x) > ARENA.x or absf(car.at.y) > ARENA.y:
			car.at = car.at.clamp(-ARENA, ARENA)
			car.yaw = atan2(-car.at.x, -car.at.y) + (randf() - 0.5) * 1.2
			_bump(car.at)
	if home_time:
		return
	for a in _cars.size():
		for b in range(a + 1, _cars.size()):
			var p := _cars[a]
			var q := _cars[b]
			var apart := q.at - p.at
			var d := apart.length()
			if d >= BUMP_DISTANCE or d == 0.0:
				continue
			var push := apart / d * (BUMP_DISTANCE - d) / 2.0
			p.at -= push
			q.at += push
			p.yaw = atan2(-apart.x, -apart.y) + (randf() - 0.5)
			q.yaw = atan2(apart.x, apart.y) + (randf() - 0.5)
			_bump((p.at + q.at) / 2.0)


func _bump(at: Vector2) -> void:
	if _bump_rest > 0.0:
		return
	_bump_rest = BUMP_REST
	_rules.fx.burst("sparkle", position + Vector3(at.x, 0.7, at.y), 6, 2.5, 0.5)
	_rules.fx.sound("pop", _rules.hearing(ride.at))


## A track ride: while it runs, its train (or its logs) goes once round the track, at the track's own pace squeezed into
## the ride's time. The lift's chain clanks as it's hauled up, each log splashes down into the pool, and the coaster's
## riders scream over the top.
func _run_track(dt: float) -> void:
	var track := _motion.track
	var before := _lap
	var running := ride.phase == ParkRide.RUNNING
	_lap = track.distance_at(ride.time / ride.cycle * track.lap_seconds) if running else 0.0
	_clank_in -= dt
	var offsets := _motion.offsets
	var front := offsets.size() - 1
	for i in offsets.size():
		if offsets[i] > offsets[front]:
			front = i
	if running and _clank_in <= 0.0 and track.on_lift(fposmod(offsets[front] + _lap, track.length)):
		_clank_in = CLANK_SECONDS
		_rules.fx.sound("clank", _rules.hearing(Geo.flat(track.frame(offsets[front] + _lap).origin)))
	if _lap <= before:
		return
	for mark in _marks:
		for i in (range(offsets.size()) if mark.splash else [front]):
			var due := fposmod(mark.s - offsets[i], track.length)
			if before < due and due <= _lap:
				_passed(mark.splash, track.frame(offsets[i] + _lap).origin)


func _passed(splash: bool, at: Vector3) -> void:
	var fx := _rules.fx
	if splash:
		fx.burst("water", Vector3(at.x, 0.7, at.z), 40, 5.5, 1.2)
		fx.burst("bubble", Vector3(at.x, 0.6, at.z), 10, 2.0, 1.4)
		fx.floater("💦", Vector3(at.x, 2.4, at.z), "star")
		fx.sound("splash", _rules.hearing(Geo.flat(at)))
	else:
		fx.floater("😱 " + Words.t("coasterDrop"), at + Vector3(0, 2.2, 0), "star")
		fx.sound("whoosh", _rules.hearing(Geo.flat(at)))
		fx.burst("sparkle", at + Vector3(0, 1, 0), 10, 3.0, 1.0)


func _show_track() -> void:
	var track := _motion.track
	if track == null:
		return
	var floating: bool = not _parts.log.is_empty()
	var vehicles: PackedInt32Array = _parts.log if floating else _parts.car
	for i in vehicles.size():
		var on := track.frame(_motion.offsets[i] + _lap)
		# A log floats: it bobs and rocks a little on the water (still on the lift's belt, and down the drop).
		if floating:
			var level := maxf(0.0, 1.0 - absf(on.basis.x.y) * 4.0)
			on.origin.y += 0.035 * level * sin(_clock * 2.1 + i * 1.7)
			on.basis = on.basis * Basis(Vector3.RIGHT, 0.05 * level * sin(_clock * 1.6 + i * 2.3))
		_model.at[vehicles[i]] = on.origin - position
		_model.turn[vehicles[i]] = on.basis


## Swan boats: each boat's way for this ride, out along its lane (the jetty's south side or its north), once round the
## lake, and in along the same lane. They keep their order round the lake, a gap apart, and every one is back by the end.
func _plan_trips() -> void:
	if ride.phase != ParkRide.RUNNING:
		_trips.clear()
		return
	if not _trips.is_empty():
		return
	var berths := _motion.berths
	# A lane's mouth: out past its outer berth.
	var mouth := func(home: Vector3) -> Vector2:
		var out := home.x
		for berth in berths:
			if signf(berth.z) == signf(home.z):
				out = maxf(out, berth.x)
		return ride.at + Vector2(out + BOAT_LANE, home.z)
	var loop: Array[Vector2] = []
	for p: Array in Data.park().boatLoop:
		loop.append(Vector2(p[0], p[1]))
	for trip in _motion.trips():
		var home := berths[trip.berth]
		var back := berths[trip.to]
		var m: Vector2 = mouth.call(home)
		var from := 0
		for i in loop.size():
			if loop[i].distance_to(m) < loop[from].distance_to(m):
				from = i
		var path := PackedVector2Array([ride.at + Vector2(home.x, home.z), m])
		for k in loop.size() + 1:
			path.append(loop[(from + k) % loop.size()])
		path.append(m)
		path.append(ride.at + Vector2(back.x, back.z))
		var along := PackedFloat32Array([0.0])
		for k in range(1, path.size()):
			along.append(along[k - 1] + path[k].distance_to(path[k - 1]))
		_trips.append({"boat": trip.boat, "path": path, "along": along, "start": trip.order * _boat_gap()})


## Seconds between one boat setting off and the next.
func _boat_gap() -> float:
	return minf(BOAT_GAP, ride.cycle * BOAT_GAP_SHARE)


func _sail() -> void:
	var boats: PackedInt32Array = _parts.boat
	for i in boats.size():
		var home := _motion.berths[_motion.berth_of[i]]
		var at := Vector2(home.x, home.z)
		# Moored, a swan faces the way it was built (+z); under way, the way it's going.
		var heading := 0.0
		for trip in _trips:
			if trip.boat != i:
				continue
			var total: float = trip.along[-1]
			var window := ride.cycle - (boats.size() - 1) * _boat_gap() - 0.3
			var s := total * RideMotion.eased(clampf((ride.time - trip.start) / maxf(0.5, window), 0.0, 1.0), BOAT_EASE)
			var p := _along(trip.path, trip.along, s)
			at = p - ride.at
			if s < total - 0.05:
				var way := _along(trip.path, trip.along, minf(total, s + 0.3)) - p
				# Turning out of the mooring, and back into it at the end.
				var turn := minf(1.0, minf(s / BOAT_TURN_OUT, (total - s) / BOAT_TURN_IN))
				heading = RideMotion.turn_by(0.0, atan2(way.x, way.y)) * _smooth(maxf(0.0, turn))
		var j := boats[i]
		_model.at[j] = Vector3(at.x, _rest[j].y + 0.04 * sin(_clock * 2.4 + i * 1.3), at.y)
		_model.turn[j] = Basis.from_euler(Vector3(0, heading, 0.04 * sin(_clock * 1.9 + i)), EULER_ORDER_XYZ)


## The haunted house: bats circle its towers (faster while it runs), the door swings open for riders, a ghost pops up.
func _haunt(dt: float) -> void:
	var running := ride.phase == ParkRide.RUNNING
	var bats: PackedInt32Array = _parts.bat
	for i in bats.size():
		var t := _clock * (2.6 if running else 1.3) + i * 2.1
		var j := bats[i]
		_model.at[j] = _rest[j] + Vector3(cos(t) * 1.3, sin(t * 2.0) * 0.25, sin(t) * 0.9)
		_model.turn[j] = Basis(Vector3.UP, -t)
		for side: Array in [["l", 1.0], ["r", -1.0]]:
			_model.turn[_model.joint("bat%d%s" % [i, side[0]])] = Basis(Vector3.BACK, side[1] * sin(_clock * 18.0 + i) * 0.9)
	if _door >= 0:
		var busy := ride.seats.any(func(v: ParkCrowd.Visitor) -> bool: return v != null and (v.step == ParkCrowd.BOARDING or v.step == ParkCrowd.OFF_RIDE) and v.at.distance_to(ride.steps) < 2.2)
		_door_open += ((1.0 if busy else 0.0) - _door_open) * minf(1.0, dt * 6.0)
		_model.turn[_door] = Basis(Vector3.UP, -1.5 * _door_open)
	if _ghost >= 0:
		var rise := sin(PI * minf(1.0, ride.time / ride.cycle)) if running else 0.0
		_model.at[_ghost] = _rest[_ghost] + Vector3(0, -1.8 + 1.8 * _smooth(minf(1.0, rise * 1.6)) + 0.12 * sin(_clock * 3.0), 0)


func _pull_lever() -> void:
	var t := ride.since_launch
	var swing := t / 0.15 if t < 0.15 else maxf(0.0, 1.0 - (t - 0.15) / 0.7)
	if swing == _arm:
		return
	_arm = swing
	_lever.turn[_lever.joint("arm")] = Basis(Vector3.RIGHT, LEVER_SWING * swing)
	_lever.pose()


# --- The riders ---------------------------------------------------------------------------------------------------


## Riders are out of sight in a dark ride: in at the door, till they come out.
func hides_riders() -> bool:
	return ride.def.get("inside", false)


## Holding on (the bumper cars' wheels, the coaster's bar, a horse's pole, the cup's wheel) or sitting back, hands in
## their lap (in a log, a gondola): one behind another in a log, arms out ahead read as riders lying down.
func holds_on() -> bool:
	return _wheel < 0 and _parts.log.is_empty()


## Where seat `i` is now, in the world, turned the way its rider faces; `INF` as its place if the model hasn't got it.
func seat(i: int) -> Transform3D:
	if i >= _seat_joint.size():
		return Transform3D(Basis.IDENTITY, Vector3.INF)
	var held := _model.where(_seat_joint[i])
	return Transform3D(held.basis * Basis(Vector3.UP, _seat_facing[i]), position + held * (_motion.seats[i].at as Vector3))


## How far it reaches as it moves, in the world.
func reach() -> AABB:
	return Transform3D(Basis.IDENTITY, position) * _model.custom_aabb


## The big wheel's turning part, for its rim's lights: where its hub is and how far it's turned (null: not a wheel).
func hub() -> Variant:
	return Transform3D(Basis(Vector3.BACK, _motion.wheel_turn), position + _rest[_wheel]) if _wheel >= 0 else null


# --- Helpers ------------------------------------------------------------------------------------------------------


static func _smooth(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


## The point `s` metres along a path (whose points are `along` metres along it).
static func _along(path: PackedVector2Array, along: PackedFloat32Array, s: float) -> Vector2:
	var j := clampi(along.bsearch(s), 1, path.size() - 1)
	return path[j - 1].lerp(path[j], clampf((s - along[j - 1]) / maxf(1e-6, along[j] - along[j - 1]), 0.0, 1.0))
