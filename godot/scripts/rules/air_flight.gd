class_name AirFlight
extends RefCounted
## One plane's visit to the airport (the web game's src/systems/airport.ts Flight): in to land, down the runway, along
## the taxiway to its stand; turned round there against its departure clock; then backwards off the stand, out to the
## runway and away. Only where it is and what it's doing: the scene draws it, the airport's rules walk its passengers
## and pay.

enum { APPROACH, ROLLOUT, TAXI_IN, PARKED, PUSHBACK, TAXI_OUT, HOLD, LINEUP, TAKEOFF, CLIMB }
## What a step can bring.
enum { NOTHING, TOUCHDOWN, AT_STAND, PUSHED, AIRBORNE, GONE }

var id: int
## The gate (or stand) it's for, by key, and that stand (Airfield.spot_of).
var gate: String
var spot: Dictionary
var livery: int
## prop, jet, wide, private, freighter or queen; and what tuning.json says of it.
var kind: String
var seats: int
var phase := APPROACH
var x := 0.0
var y := 0.0
var z := 0.0
## Which way its nose points (radians, 0 = +z), how far its nose is up, and how far it's rolled into a turn.
var heading := PI / 2.0
var pitch := 0.0
var bank := 0.0
var speed := 0.0
## How hard its engines are running (0 stopped, 1 flat out).
var engines := 0.7
## Passengers aboard, on their way across the apron, and still in the lounge for it (the rules keep this up to date).
var boarded := 0
var walking := 0
var waiting := 0
## The gate's been opened: passengers go out to the plane as they're ready.
var boarding := false
## Fuel aboard (0..1), cases in the hold, trays of meals in the galley.
var fuel := 0.0
var cases := 0
var meals := 0
## What it needs before it can go (the rules set these from what's built).
var needs_fuel := false
var needs_cases := 0
var needs_meals := 0
## Seconds left on its departure clock (counted from when it parks), and what it started with.
var clock: float
var clock_max: float
var late := false
## Guided in by someone on its ramp pad.
var marshalled := false
## Cleared for take-off (it leaves as soon as the taxiway's free), and whether on the ring.
var cleared := false
var perfect := false
## How long it's been ready to go (the ramp pad's ring runs on this), and since it parked.
var ready_for := 0.0
var parked_for := 0.0
## Seconds it's waited on its stand since it was cleared (the longest-waiting goes first).
var cleared_for := 0.0
## The tower's card it came in on: {"kind", "fare", "cases", "clock"}, or {}.
var card := {}
## How far through its approach it is (0..1), and how far it's come along its way on the ground.
var approach := 0.0
var travelled := 0.0
var _route: AirRoute = null
var _hold_x := 0.0
var _map: Dictionary
var _rules: Dictionary


func _init(number: int, at_gate: String, stand: Dictionary, colours: int, map: Dictionary, rules: Dictionary, seconds: float) -> void:
	id = number
	gate = at_gate
	spot = stand
	livery = colours
	_map = map
	_rules = rules
	kind = plane_at(stand)
	seats = int(rules.planes[kind].seats)
	clock = seconds
	clock_max = seconds


## The plane a gate (or stand) takes: the propeller airliner unless it says.
static func plane_at(stand: Dictionary) -> String:
	return stand.get("plane", "prop")


## Where a plane (its middle) waits on the taxiway for the runway: short of the link, and far enough west that its
## tail's clear of the westmost stand's turn, wingtips and all, for whatever's turning in there (a long plane waits
## further west; out to the second runway, round the first's end, it may wait past the link).
static func hold_for(map: Dictionary, rules: Dictionary, plane: String, second: bool) -> float:
	var west: Dictionary = {}
	for group: Dictionary in [map.gates, map.stands]:
		for key: String in group:
			if west.is_empty() or group[key].x < west.x:
				west = group[key]
	var clear: float = west.x - rules.planes[plane_at(west)].span / 2.0 - rules.flight.wingClear - rules.planes[plane].length / 2.0
	var hold := minf(map.links.entry + 7.0, clear)
	return hold if second else maxf(map.links.entry + 2.0, hold)


## The link a plane bound for a stand at `stand_x` leaves the runway by: the usual one, or (for stands east of it) the
## one at the far end, or the east link, or the Sky Queen's own.
static func exit_for(map: Dictionary, stand_x: float) -> float:
	var links: Dictionary = map.links
	if links.has("queen") and links.has("east") and stand_x > links.east + 2.0:
		return links.queen
	if links.has("east") and stand_x > links.far - 2.0:
		return links.east
	return links.far if stand_x > links.exit - 2.0 else links.exit


## Everything it needs is done and everyone who's coming is aboard: it can be cleared.
func ready() -> bool:
	if phase != PARKED or cleared or not boarding or boarded == 0 or walking > 0:
		return false
	if (needs_fuel and fuel < 1.0) or cases < needs_cases or meals < needs_meals:
		return false
	return boarded >= seats or waiting == 0


func full() -> bool:
	return boarded >= seats


## On its way in, or standing at its gate.
func here() -> bool:
	return phase <= PARKED


func exit_x() -> float:
	return exit_for(_map, spot.x)


## Where it touches down: as far short of its exit as at the usual one, so it's no longer on the runway.
func _touchdown() -> float:
	return exit_x() - (_map.links.exit - (_map.runway.minX + 14.0))


## Where it stops at its gate (its middle).
func stand_z() -> float:
	return spot.noseZ - _rules.planes[kind].length / 2.0


## The way in from the runway to the stand (everything on the taxiway heads west).
func _way_in() -> AirRoute:
	var out := exit_x()
	var taxi: float = _map.taxiway.z
	return AirRoute.new(AirRoute.rounded([[_touchdown(), _map.runway.z], [out, _map.runway.z], [out, taxi], [spot.x, taxi], [spot.x, stand_z()]], 5.0))


## Backwards off the stand, swinging its tail round to end on the taxiway facing the runway's start.
func _way_back() -> AirRoute:
	var taxi: float = _map.taxiway.z
	return AirRoute.new(AirRoute.rounded([[spot.x, stand_z()], [spot.x, taxi], [spot.x + 6.0, taxi]], 5.5))


func _way_out(second: bool) -> AirRoute:
	_hold_x = hold_for(_map, _rules, kind, second)
	return AirRoute.new([[spot.x + 6.0, _map.taxiway.z], [_hold_x, _map.taxiway.z]])


func _way_on() -> AirRoute:
	var taxi: float = _map.taxiway.z
	var entry: float = _map.links.entry
	return AirRoute.new(AirRoute.rounded([[_hold_x, taxi], [minf(entry, _hold_x - 1.0), taxi], [entry, _map.runway.z], [entry + 9.0, _map.runway.z]], 4.5))


## Out to the second runway instead: on west past the first's end, round it and north, onto the second facing east.
func _way_on_second() -> AirRoute:
	var taxi: float = _map.taxiway.z
	var around: float = _map.links.around
	var north: float = _map.runway2.z
	return AirRoute.new(AirRoute.rounded([[_hold_x, taxi], [around, taxi], [around, north], [around + 11.0, north]], 6.0))


## Puts it on its stand already, parked (the Sky Queen, rolled out where she was built).
func park_now() -> void:
	phase = PARKED
	approach = 1.0
	x = spot.x
	y = 0.0
	z = stand_z()
	heading = 0.0
	pitch = 0.0
	bank = 0.0
	speed = 0.0
	engines = 0.0


## Starts it part-way down its approach (the very first plane is nearly down as the hero arrives).
func start_at(share: float) -> void:
	approach = share
	_fly()


func _fly() -> void:
	var down := _touchdown()
	# (From no further out than a far-link arrival's, so one bound for the east link isn't hurried.)
	var from := maxf(_map.runway.minX - 96.0, down - 175.0)
	var u := approach
	x = from + (down - from) * u
	z = _map.runway.z
	# A steady glide, flattening out over the last stretch.
	y = 27.0 * pow(1.0 - u, 1.35)
	pitch = 0.05 + 0.1 * pow(u, 3.0)
	heading = PI / 2.0
	speed = _rules.flight.landSpeed * (1.45 - 0.45 * u)
	engines = 0.75 - 0.3 * u


## The shortest way round from one heading to another, `share` of it.
static func _turn_to(from: float, to: float, share: float) -> float:
	var d := fmod(to - from, TAU)
	if d > PI:
		d -= TAU
	if d < -PI:
		d += TAU
	return from + d * share


func _follow(dt: float, pace: float, reverse := false) -> bool:
	speed = pace
	travelled = minf(_route.total, travelled + pace * dt)
	var p := _route.at(travelled)
	x = p[0]
	z = p[1]
	heading = _turn_to(heading, p[2] + PI if reverse else p[2], 1.0 - exp(-dt * 7.0))
	return travelled >= _route.total


func _set_off(on: AirRoute, now: int) -> void:
	phase = now
	_route = on
	travelled = 0.0


## One step. `push` and `line_up`: whether it may back off its stand or take the runway now (looked at only when it's
## waiting to); taxiing out, it stops short of `stop_at` (the tail of whatever's ahead of it, queued for the runway);
## `second`: departures use the second runway. Returns what just happened.
func update(dt: float, push := false, line_up := false, stop_at := -INF, second := false) -> int:
	var f: Dictionary = _rules.flight
	match phase:
		APPROACH:
			approach = minf(1.0, approach + dt / f.approachSeconds)
			_fly()
			if approach < 1.0:
				return NOTHING
			_set_off(_way_in(), ROLLOUT)
			y = 0.0
			return TOUCHDOWN
		ROLLOUT, TAXI_IN:
			# Brakes on down the runway, a steady taxi, and a gentle stop on the stand.
			var braking := maxf(0.0, 1.0 - travelled / 34.0)
			var left := _route.total - travelled
			var pace := maxf(1.1, minf(f.taxiSpeed + (f.landSpeed - f.taxiSpeed) * braking, f.taxiSpeed * minf(1.0, 0.18 + left / 7.0)))
			pitch *= exp(-dt * 4.0)
			engines += (0.3 - engines) * (1.0 - exp(-dt * 1.5))
			var done := _follow(dt, pace)
			if phase == ROLLOUT and z > _map.runway.z + _map.runway.half + 2.0:
				phase = TAXI_IN
			if not done:
				return NOTHING
			phase = PARKED
			heading = 0.0
			speed = 0.0
			return AT_STAND
		PARKED:
			parked_for += dt
			engines *= exp(-dt * 1.4)
			if engines < 0.01:
				engines = 0.0
			if not cleared:
				clock = maxf(0.0, clock - dt)
				late = late or clock == 0.0
				ready_for = ready_for + dt if ready() else 0.0
				return NOTHING
			# Cleared: engines start, and it's off as soon as nothing's in its way (once what was at its doors, a jet's
			# bridge and catering truck, the freighter's loader, has had a moment to pull back).
			cleared_for += dt
			engines = minf(0.35, engines + dt * 0.25 + 0.05)
			if not push or cleared_for < _rules.planes[kind].pushDelay:
				return NOTHING
			_set_off(_way_back(), PUSHBACK)
			return PUSHED
		PUSHBACK:
			engines += (0.35 - engines) * (1.0 - exp(-dt * 2.0))
			var left := _route.total - travelled
			if _follow(dt, f.pushSpeed * minf(1.0, minf(0.25 + left / 3.0, 0.3 + travelled / 2.0)), true):
				_set_off(_way_out(second), TAXI_OUT)
		TAXI_OUT:
			engines += (0.4 - engines) * (1.0 - exp(-dt * 2.0))
			var left := _route.total - travelled
			# Queued for the runway: it eases up behind whatever's ahead and waits there.
			var room := x - stop_at
			if _follow(dt, f.taxiSpeed * maxf(0.0, minf(1.0, minf(0.2 + left / 6.0, minf(0.25 + travelled / 4.0, (room - 0.3) / 5.0))))):
				phase = HOLD
		HOLD:
			speed = 0.0
			if line_up:
				_set_off(_way_on_second() if second else _way_on(), LINEUP)
		LINEUP:
			engines += (0.5 - engines) * (1.0 - exp(-dt * 2.0))
			if _follow(dt, f.taxiSpeed * minf(1.0, 0.3 + travelled / 4.0)):
				phase = TAKEOFF
				heading = PI / 2.0
		TAKEOFF:
			engines = minf(1.0, engines + dt * 1.2)
			speed += f.takeoffAccel * dt
			x += speed * dt
			if speed >= f.rotateSpeed:
				phase = CLIMB
				return AIRBORNE
		CLIMB:
			engines = 1.0
			speed += f.takeoffAccel * 0.5 * dt
			pitch += (0.3 - pitch) * (1.0 - exp(-dt * 2.2))
			y += speed * sin(pitch) * dt
			# Once it's well up it banks away from the airport.
			var turning := clampf((y - 9.0) / 10.0, 0.0, 1.0)
			bank += (0.38 * turning - bank) * (1.0 - exp(-dt * 1.5))
			heading += bank * 0.5 * dt
			x += sin(heading) * speed * cos(pitch) * dt
			z += cos(heading) * speed * cos(pitch) * dt
			if y > 62.0 or x > _map.runway.maxX + 70.0:
				return GONE
	return NOTHING


## The ramp pad's ring: how wide it is `seconds` after the plane was ready, and whether it's on the pad's edge.
static func ring_at(seconds: float, rules: Dictionary) -> Dictionary:
	var share := fmod(seconds, rules.period) / float(rules.period)
	# On target for the last moments of each closing (and a blink after, for a thumb that's a touch late).
	return {"radius": rules.outer + (rules.inner - rules.outer) * share, "on_target": (1.0 - share) * rules.period <= rules.window * 2.0 or share * rules.period <= 0.07}


## What a departing flight pays: every seat's fare, more when it's full, on time and on a streak, and with its meals
## aboard.
static func pay(flight: AirFlight, fare: float, streak: int, rules: Dictionary) -> float:
	var f: Dictionary = rules.flight
	var bonus := 0.0
	if flight.full():
		bonus += f.fullBonus
	if not flight.late:
		bonus += f.onTimeBonus + minf(streak, f.streakMax) * f.streakStep
	if flight.marshalled:
		bonus += rules.marshal.bonus
	if flight.needs_meals > 0 and flight.meals >= flight.needs_meals:
		bonus += rules.meals.bonus
	return Geo.js_round(flight.boarded * fare * (1.0 + bonus))
