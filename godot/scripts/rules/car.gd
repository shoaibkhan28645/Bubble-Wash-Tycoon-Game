class_name Car
extends RefCounted
## One car on the lot: a customer who drives, along waypoints the stations choose, as a driver would (pulling away
## gently, slowing for bends and to stop, easing off for what's ahead). The web game's src/systems/cars.ts. The
## scene draws it from `position`, `heading` and the `anim_*` fields set each frame.

## A car's progress through the lot: arriving -> queued -> entering -> waiting (needs service) -> done (service
## finished, waiting for the next station) -> entering ... -> leaving. Out of patience while waiting: angry.
const ARRIVING := "arriving"
const QUEUED := "queued"
const ENTERING := "entering"
const WAITING := "waiting"
const DONE := "done"
const LEAVING := "leaving"
const ANGRY := "angry"

const TURN_RATE := 10.0
## How far along its way a car looks for a turn to indicate.
const TURN_LOOK := 4.0
## Pulling away, and easing to a stop (m/s^2; the road rules plan stops at the same rate), and the hardest it brakes.
const ACCEL := 10.0
const BRAKE := 10.0
const HARD_BRAKE := 24.0
## How hard it takes a bend (sideways, m/s^2): the tighter the bend, the slower.
const CORNER := 9.0
## The radius it drives its corners at (less where the way is too short for it).
const ROUND := 2.0
## It rolls up to the end of its way this little faster than a standstill, so it gets there.
const ARRIVE := 0.04
## It steers for a point this far ahead along its way.
const STEER_LOOK := 0.8
## Held up by a car in its way while going no faster than this (m/s), it brakes the last bit rather than stop dead.
const SLIDE := 3.0

## Counts cars as they come on: an earlier car has right of way where two ways cross.
static var spawned := 0
## Who has to wait for whom on the road (none in tests).
static var rules: RoadRules = null

var def: Dictionary
## What it pays as (the golden VIP pays 5x the best regular car).
var pay_def: Dictionary
var state := ARRIVING
## Wash progress in the bay, 0..1, and how clean it looks (a car that only wants fuel arrives clean).
var clean := 0.0
var look_clean := 0.0
## Progress of the current station's job, 0..1.
var progress := 0.0
var timer := 0.0
## Seconds of patience left, and the starting amount.
var patience := 0.0
var patience_max := 1.0
## Stages this car has had so far (it pays for each), and the product of its stations' quality upgrades.
var stages: Array = []
var quality := 1.0
## True if the player worked on it by hand (not counted as automated income).
var manual := false
## Whether the current station's supply (soap, towel, wax) was used up for it.
var supplied := false
## The station it is in or heading into.
var station: Station = null
var vip := false
var special := false
var wants_detail := false
var detail_wait := 0.0
var snacked := false
## Which car this is in the order they came on (lower came first).
var serial := 0
## It was held up by something in its way last time it tried to drive, and for how long now.
var held := false
var held_for := 0.0
## Seconds spent waiting in line.
var waited := 0.0
## Its driver is away (at the Mini-Mart, or out of the car while it waits in line), wanted back, has stretched.
var shopping := false
var away := false
var recall := false
var stretched := false
## Its way ends off the map (driving away along the road): it doesn't slow down for the end.
var off_map := false
## What it came for (its ticket), in visiting order, and what it has had so far.
var needs: Array = ["wash"]
var served: Array = []
## Where it is, which way it faces (radians, 0 = +z) and how fast it's going (m/s).
var position := Vector2.ZERO
var heading := 0.0
var vel := 0.0
## Drawn (false once it's gone back to the pool), and its size (an angry car shrinks away).
var visible := false
var scale := 1.0
## Which of its kind's paints it wears this visit.
var paint := 0
## For the scene, each frame: moving, braking (brake lights), the turn ahead (1 left, -1 right), acceleration.
var anim_moving := false
var anim_braking := false
var anim_turn := 0
var anim_accel := 0.0
## For the road rules: whatever changes its way makes them work it out again.
var route_version := 0
## At 60 frames a second a car drives every other frame, both frames' time at once (half the cars one frame, the rest
## the next, by serial): as the rules stepping 30 times a second, as the tests play. It's most of the rules' work,
## which a phone does in several milliseconds a frame. In between, it's drawn `owed` seconds further on, going as it
## was. In frames longer than HALF_RATE_BELOW, it drives every frame.
const HALF_RATE_BELOW := 1.0 / 45.0
## The rules' frames so far (RoadsideRules.step counts them).
static var tick := 0
## Every car drives every frame, however short (the phone test's comparison).
static var every_frame := false
## Seconds since it last drove (in a frame it sat out), and how fast it was turning then (radians a second).
var owed := 0.0
var turning := 0.0
## The road rules are asked whether it must wait, and how far it can go, every ASK_EVERY seconds (every other time it
## drives, at 60 frames a second; the cars take turns); in between it goes by the last answers, the room less the way
## it has come since. Frames longer than ASK_ALWAYS (a slow phone) ask every time.
const ASK_EVERY := 0.04
const ASK_ALWAYS := 1.0 / 30.0
## Seconds since it last asked.
var _since_ask := 0.0
## The route it was last asked about (a new route is asked about at once), what held it, its room then and whether
## that's still good, and how far it has come since.
var _asked_route := -1
var _hold := ""
var _room := INF
var _room_good := false
var _came := 0.0

## The way ahead, its corners rounded off, and for each point how many of the way in's waypoints it's round by then.
var _path: Array[Vector2] = []
var _done: Array[int] = []
## Waypoints on the way to its lane (the turn off the road), until passed; how many have been since the way was set.
var _approach: Array[Vector2] = []
var _shifted := 0


func is_arrived() -> bool:
	return _path.is_empty()


## Footprint for blocking people while parked: long along whichever way it faces.
func footprint() -> Rect2:
	var along := absf(sin(heading)) > sqrt(0.5)
	var hw: float = def.size[2 if along else 0] / 2.0
	var hl: float = def.size[0 if along else 2] / 2.0
	return Geo.rect(position.x - hw, position.x + hw, position.y - hl, position.y + hl)


## The next point it's driving to, if it's on the move (else null).
func next_point() -> Variant:
	return _path[0] if not _path.is_empty() else null


## Where it will be after driving `distance` more along its route (null: it's not going anywhere).
func aim(distance: float) -> Variant:
	var at := position
	var left := distance
	for point in _path:
		var step := at.distance_to(point)
		if step >= left:
			return at + (point - at) * (left / step) if step > 0.0 else at
		left -= step
		at = point
	return at if not _path.is_empty() else null


## Wants this but hasn't had it yet.
func wants(need: String) -> bool:
	return needs.has(need) and not served.has(need)


func spawn(car_def: Dictionary, at: Vector2, approach: Array, goal: Vector2, payer: Dictionary = {}, wanted: Array = ["wash"]) -> void:
	def = car_def
	spawned += 1
	serial = spawned
	pay_def = payer if not payer.is_empty() else car_def
	vip = car_def.get("vip", false)
	special = car_def.get("special", false)
	wants_detail = false
	detail_wait = 0.0
	snacked = false
	waited = 0.0
	state = ARRIVING
	clean = 0.0
	progress = 0.0
	timer = 0.0
	stages = []
	quality = 1.0
	manual = false
	supplied = false
	station = null
	needs = wanted.duplicate()
	served = []
	shopping = false
	away = false
	recall = false
	stretched = false
	off_map = false
	scale = 1.0
	paint = randi() % maxi(1, car_def.get("paints", []).size())
	# Cars that only want fuel arrive clean: no mud means no wash wanted.
	look_clean = 0.0 if wanted.has("wash") else 1.0
	position = at
	_asked_route = -1
	_room_good = false
	# (Spread out, so the cars don't all ask in the same frame.)
	_since_ask = 0.034 if (serial >> 1) & 1 == 1 else 0.0
	owed = 0.0
	visible = true
	var first: Vector2 = approach[0] if not approach.is_empty() else goal
	heading = Geo.heading(first - at)
	# It comes on from along the road already driving.
	vel = Data.tuning.cars.speed
	route(approach, goal)


## Drive these waypoints, then to a spot in a line (which can still move up with drive_to).
func route(approach: Array, goal: Vector2) -> void:
	_approach.assign(approach)
	var points: Array = _approach.duplicate()
	points.append(goal)
	_set_path(points)


## Carry on along the way in still to drive, then through these waypoints to a new goal.
func then(points: Array, goal: Vector2) -> void:
	_approach.append_array(points)
	var all: Array = _approach.duplicate()
	all.append(goal)
	_set_path(all)


## New destination down the lane, keeping the way in if not yet driven.
func drive_to(goal: Vector2) -> void:
	# Already on its way there (a line shuffling up re-sends everyone): it carries on as it is.
	if not _path.is_empty() and _path[_path.size() - 1] == goal:
		return
	var points: Array = _approach.duplicate()
	points.append(goal)
	_set_path(points)


## Drive a fixed route (leaving the lot).
func follow(points: Array) -> void:
	_approach.clear()
	_set_path(points)


## The way from where it is through these points, its corners rounded off as a driver takes them.
func _set_path(points: Array) -> void:
	var from: Array = [position]
	from.append_array(points)
	var way := Vehicles.smooth_route_marked(from, ROUND)
	# A point `ends` says it's round the route's point e by: that many waypoints of the way in are behind it.
	var already := _count(way.ends[0] if way.ends.size() > 0 else 0)
	_path.assign(way.points.slice(1))
	_done.clear()
	for e in way.ends.slice(1):
		_done.append(_count(e))
	_shifted = 0
	while _shifted < already:
		_approach.pop_front()
		_shifted += 1
	route_version += 1


func _count(e: int) -> int:
	return maxi(0, mini(_approach.size(), e))


## Reached the next point of its way (and maybe passed one of the way in's waypoints).
func _reach() -> void:
	_path.pop_front()
	var done: int = _done.pop_front() if not _done.is_empty() else 0
	while _shifted < done and not _approach.is_empty():
		_approach.pop_front()
		_shifted += 1


## One frame of driving, as a driver would: pulling away gently, slowing for a bend ahead and to stop at the end of
## its way, easing off in good time for a car or a person it will have to stop for (the road rules say how much room
## it has, and when it must wait), and steering smoothly round.
func update(dt: float, speed: float) -> void:
	if owed == 0.0 and dt < HALF_RATE_BELOW and (tick + serial) & 1 == 1 and not every_frame:
		owed = dt
		return
	dt += owed
	owed = 0.0
	turning = 0.0
	var next: Variant = next_point()
	_since_ask += dt
	var ask := next == null or rules == null or route_version != _asked_route or dt > ASK_ALWAYS or _since_ask >= ASK_EVERY
	# Something in the way: wait for it to clear. Giving way, or coming up slowly behind a car, it brakes to a stop
	# (there's room to); for a person in front, it stops at once.
	if ask:
		_since_ask = 0.0
		_asked_route = route_version
		held = next != null and rules != null and rules.blocked(self)
		_hold = (rules.hold_of(self) if rules != null else "car") if held else ""
	held_for = held_for + dt if held else 0.0
	var hold := _hold if held else ""
	var braking := vel > 0.0 and (hold == "way" or (hold == "car" and vel <= SLIDE))
	if (held and not braking) or next == null:
		vel = 0.0
		_room_good = false
		_animate(dt, false, held, _turn_ahead() if held else 0, 0.0)
		return
	if ask or not _room_good:
		_room = rules.room(self, vel) if rules != null else INF
		_room_good = true
		_came = 0.0
	var room := maxf(0.0, _room - _came)
	var top := 0.0 if braking else minf(minf(speed, _fastest_ahead(speed)), sqrt(2.0 * BRAKE * room))
	var before := vel
	vel = minf(top, before + ACCEL * dt) if before < top else maxf(top, before - HARD_BRAKE * dt)
	# Never further than the room ahead (braking the last bit up to a car, it's within it already).
	var budget := vel * dt if hold == "car" else minf(vel * dt, room)
	var moved := budget > 1e-6
	_came += budget
	while budget > 1e-6 and not _path.is_empty():
		var target: Vector2 = _path[0]
		var dist := position.distance_to(target)
		if dist <= budget:
			position = target
			budget -= dist
			_reach()
		else:
			position += (target - position) / dist * budget
			budget = 0.0
	if moved:
		# Steering for a point just ahead along the way: round a bend it turns as it goes.
		var ahead: Vector2 = aim(STEER_LOOK) if aim(STEER_LOOK) != null else next
		var d := ahead - position
		if d.length() > 0.05:
			var turn := Geo.turn(heading, Geo.heading(d)) * minf(1.0, dt * TURN_RATE)
			heading += turn
			turning = turn / dt
	var accel := (vel - before) / maxf(dt, 1e-3)
	_animate(dt, vel > 0.2, braking or accel < -1.5, _turn_ahead(), accel)


func _animate(_dt: float, moving: bool, braking: bool, turn: int, accel: float) -> void:
	anim_moving = moving
	anim_braking = braking
	anim_turn = turn
	anim_accel = accel


## The fastest it may be going now to take the bends ahead at a safe speed, and to stop at the end of its way.
func _fastest_ahead(speed: float) -> float:
	var best := speed
	var s := 0.0
	var prev := position
	var reach := (speed * speed) / (2.0 * BRAKE) + 1.0
	for i in _path.size():
		var point: Vector2 = _path[i]
		var seg := prev.distance_to(point)
		s += seg
		if s > reach:
			break
		if i + 1 >= _path.size():
			if not off_map:
				best = minf(best, sqrt(2.0 * BRAKE * (s + ARRIVE)))
			break
		var after: Vector2 = _path[i + 1]
		var out := point.distance_to(after)
		if seg > 0.05 and out > 1e-4:
			var a := point - prev
			var b := after - point
			var turn := absf(atan2(a.x * b.y - a.y * b.x, a.x * b.x + a.y * b.y))
			if turn > 0.02:
				var corner := sqrt((CORNER * (seg + out)) / 2.0 / turn)
				best = minf(best, sqrt(corner * corner + 2.0 * BRAKE * s))
		prev = point
	return best


## Which way the way ahead turns, for the indicators: 1 left, -1 right, 0 straight on.
func _turn_ahead() -> int:
	var far: Variant = aim(TURN_LOOK)
	if far == null or position.distance_to(far) < 0.5:
		return 0
	var diff := Geo.turn(heading, Geo.heading(far - position))
	return 0 if absf(diff) < 0.35 else int(signf(diff))


## The route it's on now, for the road rules' memo (a new route is a new version).
func path_points() -> Array[Vector2]:
	return _path
