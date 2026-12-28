class_name FarmTraffic
extends RefCounted
## The farm's vehicles on the move (the web game's src/systems/farmTraffic.ts): the delivery van, the milk tanker, the
## feed truck and the pickup drive the way the town's cars do. Each follows its legs (forward, or backing up to turn
## round), pulling away gently, slowing for bends and easing to a stop; stops for anyone in front of it and keeps its
## distance behind another vehicle; at a crossing the one further from it gives way; and on a track only one vehicle
## wide (the farm's main track, in from the gate) vehicles take turns: nobody drives onto it while a vehicle going the
## other way, or turning round on it, is there. If two still end up waiting on each other for a long while, the first
## to come eases through, so the farm never locks up.
##
## A drive is given as legs: [{"path": Array of Vector2 (corners are rounded off), "reverse": backing up, "hold":
## seconds standing at the end, "through": drives on off the map at the end, without slowing down}].

## Driving forward on the farm's tracks and the road, and backing up (m/s).
const CRUISE := 7.0
const REVERSE := 2.1
## Pulling away, and braking (m/s²): gently, and hard for someone stepping out.
const ACCEL := 2.4
const BRAKE := 4.5
const HARD_BRAKE := 11.0
## How hard it takes a bend (sideways, m/s²): the tighter the bend, the slower. The radius of the bends it drives (m).
const CORNER := 2.4
const ROUND := 2.2
## Seconds stopped at the end of a leg before the next (into reverse and out again).
const GEAR := 0.6
## Room kept in front, to a vehicle or a person (m).
const GAP := 0.7
const PERSON := 0.3
const PERSON_SIDE := 0.15
## How much two vehicles may brush sides before one is in the other's way.
const SIDE_SLACK := 0.25
## How far apart the bodies checked along the way ahead are (m).
const STEP := 0.5
## How far ahead two vehicles look to see whether their ways cross.
const YIELD_LOOK := 7.0
## Vehicles going this nearly the same way follow each other rather than give way.
const SAME_WAY := 0.7
## Vehicles this nearly head on, this far apart side to side, are passing in the other lane.
const HEAD_ON := 0.9
const ONCOMING_SIDE := 1.2
## Slower than this (m/s) counts as held up.
const CREEP := 0.3
## Seconds two vehicles wait on each other before the first to come eases through.
const GRIDLOCK := 8.0
## A vehicle waiting to go onto a narrow keeps this far back from it, out of the way of one coming off it.
const NARROW_ROOM := 1.0


## A track one vehicle wide: vehicles going opposite ways along it take turns.
class Narrow:
	## With room round it to wait in.
	var rect: Rect2
	## It runs along z (else x).
	var along_z: bool
	## A junction: a vehicle turning onto it or off it (going across it) has it to itself, whichever way the others go.
	var across: bool


class Leg:
	var path: Array
	var marks: PackedFloat64Array
	var length: float
	var reverse: bool
	var hold: float
	## Its top speed, and the fastest it may be going at each point (round the bends, and stopping at the end).
	var top: float
	var fastest: PackedFloat64Array
	## For each narrow, the ways along it this leg goes while inside it (1 one way, 2 the other), and how far along the
	## leg it's last inside (-1 if never).
	var ways: PackedInt32Array
	var last_in: PackedFloat64Array

	## A point `s` along the leg, carrying on straight past either end.
	func point_at(s: float) -> Vector2:
		if s >= 0.0 and s <= length:
			return Vehicles.route_at(path, marks, s).at
		var a: Vector2 = path[1] if s < 0.0 else path[path.size() - 2]
		var b: Vector2 = path[0] if s < 0.0 else path[path.size() - 1]
		var over := -s if s < 0.0 else s - length
		var d := b - a
		var len := d.length()
		return b + d / (len if len > 0.0 else 1.0) * over

	## Which way it goes at a point along it (unit).
	func way_at(s: float) -> Vector2:
		var d := point_at(s + 0.5) - point_at(s)
		var len := d.length()
		return d / (len if len > 0.0 else 1.0)


## A body in the way: its middle, which way it points (unit), half its length and width; and how far on along the way
## ahead it is.
class Body:
	var at: Vector2
	var dir: Vector2
	var hl: float
	var hw: float
	var d := 0.0

	func _init(middle: Vector2, points: Vector2, half_length: float, half_width: float, along := 0.0) -> void:
		at = middle
		dir = points
		hl = half_length
		hw = half_width
		d = along


class Driver:
	var id: String
	var length: float
	var width: float
	## The order vehicles came in: the first to come goes first.
	var serial: int
	var visible := false
	var position := Vector2.ZERO
	## Which way its body points, and how fast it's going, along the way it goes (m/s).
	var facing := 0.0
	var speed := 0.0
	## Seconds it has been held up.
	var held := 0.0
	## Its lamps: braking, backing up, and the side it's about to turn (1 left, -1 right).
	var braking := false
	var reversing := false
	var signal_side := 0.0
	## Parked where it lives: its spot is solid anyway (people walk round it), so it's left out of the footprints.
	var home := false
	## What it last waited on (to spot two vehicles waiting on each other).
	var waiting_on: Driver = null
	## The vehicle it's been held up by, going nowhere, and for how long: the gridlock clock (inching forward doesn't
	## reset it; only driving on does, or another vehicle in the way).
	var stuck_on: Driver = null
	var stuck_for := 0.0
	## Two that waited on each other too long: this one eases on through past that one (while that one waits for it).
	var passing: Driver = null
	## The narrow it's waiting to go onto (-1: none), and the ways it'll go along it.
	var waiting_for := -1
	var wait_ways := 0
	var legs: Array[Leg] = []
	var leg := 0
	var along := 0.0
	## Seconds left standing at the end of a leg.
	var wait := 0.0
	## The narrows it may drive onto, and the ways it goes along each.
	var claims := {}
	## Its way ahead, worked out once a frame.
	var _ahead: Array[Body] = []
	var _ahead_frame := -1

	## On its way (or standing at the end of a leg, about to go on).
	func driving() -> bool:
		return leg < legs.size()

	## Which way its body points (unit).
	func dir() -> Vector2:
		return Vector2(sin(facing), cos(facing))

	func body() -> Body:
		return Body.new(position, dir(), length / 2.0, width / 2.0)

	## The ground it covers (its corners, turned with it).
	func footprint() -> Rect2:
		var d := dir().abs()
		var half := Vector2(d.x * length + d.y * width, d.y * length + d.x * width) / 2.0
		return Rect2(position - half, half * 2.0)

	## Which way it's going now (unit).
	func way() -> Vector2:
		return legs[leg].way_at(along) if driving() else dir()


var drivers: Array[Driver] = []
var _narrows: Array[Narrow] = []
var _frame := 0
## () -> Array of Vector2: where the people are: the hero, the staff, villagers.
var _people: Callable
## Where they are this frame.
var _crowd: Array = []


## `narrows`: the map's (layout.json).
func _init(people: Callable, narrows: Array = []) -> void:
	_people = people
	for n: Dictionary in narrows:
		var narrow := Narrow.new()
		narrow.rect = Geo.rect_of(n).grow(NARROW_ROOM)
		narrow.along_z = n.axis == "z"
		narrow.across = n.get("across", false)
		_narrows.append(narrow)


## Legs as a map gives them, their points read.
static func legs_of(list: Array) -> Array:
	return list.map(func(l: Dictionary) -> Dictionary:
		var out := l.duplicate()
		out.path = l.path.map(func(p: Dictionary) -> Vector2: return Geo.point(p))
		return out)


func add(id: String, length: float, width: float) -> Driver:
	var driver := Driver.new()
	driver.id = id
	driver.length = length
	driver.width = width
	driver.serial = drivers.size() + 1
	drivers.append(driver)
	return driver


func _legs(plans: Array) -> Array[Leg]:
	var out: Array[Leg] = []
	for l: Dictionary in plans:
		if l.path.size() >= 2:
			out.append(_leg(l))
	return out


static func _rest(driver: Driver) -> void:
	driver.leg = 0
	driver.waiting_for = -1
	driver.stuck_on = null
	driver.passing = null
	driver.stuck_for = 0.0


## Sends a vehicle along these legs, from the start of the first (already going `speed`, coming on from off the map).
## `claim`: it takes its turn on every narrow on its way now (it has just checked they're clear), so nobody else
## drives onto one before it gets there.
func plan(driver: Driver, legs: Array, speed := 0.0, claim := false) -> void:
	driver.legs = _legs(legs)
	_rest(driver)
	driver.along = 0.0
	driver.wait = 0.0
	driver.speed = speed
	driver.held = 0.0
	driver.visible = true
	driver.home = false
	_place(driver)
	if claim:
		for i in _narrows.size():
			var ways := _ways_left(driver, i)
			if ways != 0:
				driver.claims[i] = ways
	# Already on a narrow: it's its to drive off.
	for i in _narrows.size():
		if not driver.claims.has(i) and _touches(driver.body(), _narrows[i].rect):
			var ways := _ways_left(driver, i)
			driver.claims[i] = ways if ways != 0 else 3


## Stands a vehicle where it parks, facing `facing`.
func park(driver: Driver, at: Vector2, facing: float, home := true) -> void:
	hide(driver)
	driver.visible = true
	driver.home = home
	driver.position = at
	driver.facing = facing
	driver.signal_side = 0.0


## Off the map.
func hide(driver: Driver) -> void:
	driver.legs = []
	_rest(driver)
	driver.speed = 0.0
	driver.visible = false
	driver.claims.clear()
	driver.braking = false
	driver.reversing = false


## Every vehicle on the move or stopped on its way: nobody walks through one.
func footprints() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for d in drivers:
		if d.visible and not d.home:
			out.append(d.footprint())
	return out


## Whether the way's clear to set off on these legs: no narrow on them is taken by a vehicle going the other way (or
## turning round on it), and nobody's waiting to go onto one the other way. A vehicle that can wait where it is (the
## pickup, being loaded) waits there rather than set off and stand at the end of the narrow.
func clear(driver: Driver, legs: Array) -> bool:
	var built := _legs(legs)
	for i in _narrows.size():
		var ways := 0
		for l in built:
			ways |= l.ways[i]
		if ways == 0:
			continue
		for o in drivers:
			if o == driver or not o.visible:
				continue
			# Taken the other way, or someone's already waiting to go onto it the other way (they were first).
			if (o.claims.has(i) and (o.claims[i] | ways) == 3) or (o.waiting_for == i and (o.wait_ways | ways) == 3):
				return false
	return true


## Starts a new frame (call once a frame, before driving).
func tick() -> void:
	_frame += 1
	_crowd = _people.call()


## How long the legs take with nothing in the way (seconds), from `speed`.
func seconds(legs: Array, speed := 0.0) -> float:
	var probe := Driver.new()
	probe.legs = _legs(legs)
	probe.speed = speed
	var dt := 1.0 / 20.0
	var t := 0.0
	while probe.driving() and t < 600.0:
		t += dt
		if probe.wait > 0.0:
			probe.wait -= dt
			if probe.wait <= 0.0:
				_next_leg(probe)
			continue
		var leg := probe.legs[probe.leg]
		var top := _fastest_at(probe, leg)
		probe.speed = minf(top, probe.speed + ACCEL * dt) if probe.speed < top else maxf(top, probe.speed - HARD_BRAKE * dt)
		probe.along += maxf(probe.speed, 0.05) * dt
		if probe.along >= leg.length:
			_end_leg(probe, leg)
	return t


## One frame of driving for one vehicle; true once it has driven all its legs.
func drive(driver: Driver, dt: float) -> bool:
	if not driver.driving():
		return true
	if driver.wait > 0.0:
		driver.speed = 0.0
		driver.braking = true
		driver.wait -= dt
		if driver.wait > 0.0:
			return false
		_next_leg(driver)
		if not driver.driving():
			return true
		_place(driver)
	var leg := driver.legs[driver.leg]
	_release(driver)
	driver.waiting_on = null
	driver.waiting_for = -1
	var free := _room(driver, leg)
	var top := minf(_fastest_at(driver, leg), sqrt(2.0 * BRAKE * maxf(0.0, free)))
	var before := driver.speed
	driver.speed = minf(top, before + ACCEL * dt) if before < top else maxf(top, before - HARD_BRAKE * dt)
	driver.braking = driver.speed < before - 0.02 or (driver.speed < 0.05 and driver.held > 0.0)
	driver.reversing = leg.reverse
	var step := minf(driver.speed * dt, maxf(0.0, free))
	if step < driver.speed * dt:
		driver.speed = step / maxf(dt, 1e-4)
	# Held up: stopped, or barely creeping, for something in the way (not just pulling away).
	driver.held = driver.held + dt if free < 1.0 and step < CREEP * dt else 0.0
	# The gridlock clock: held up by the same vehicle (or inching along between), going nowhere.
	if driver.waiting_on != null:
		if driver.waiting_on != driver.stuck_on:
			driver.stuck_on = driver.waiting_on
			driver.stuck_for = 0.0
		if step < CREEP * dt:
			driver.stuck_for += dt
	elif step >= CREEP * dt and driver.passing == null:
		driver.stuck_on = null
		driver.stuck_for = 0.0
	driver.along += step
	if driver.along >= leg.length - 1e-3:
		driver.along = leg.length
		driver.speed = 0.0
		_place(driver)
		_end_leg(driver, leg)
		return not driver.driving()
	_place(driver)
	driver.signal_side = 0.0 if leg.reverse else _turn_ahead(leg, driver.along)
	return false


static func _end_leg(driver: Driver, leg: Leg) -> void:
	driver.wait = leg.hold + (GEAR if driver.leg < driver.legs.size() - 1 else 0.0)
	if driver.wait <= 0.0:
		_next_leg(driver)


static func _next_leg(driver: Driver) -> void:
	driver.leg += 1
	driver.along = 0.0
	driver.wait = 0.0


## How far it can go before it must stop: for people, vehicles, a narrow it must wait to go onto, a crossing it gives
## way at.
func _room(driver: Driver, leg: Leg) -> float:
	var free := INF
	var hl := driver.length / 2.0
	var hw := driver.width / 2.0
	var look := hl + GAP + (driver.speed * driver.speed) / (2.0 * BRAKE) + 2.0
	var ahead := _sweep(driver, maxf(look, YIELD_LOOK))
	var way := leg.way_at(driver.along)
	# People: anyone in front, on its way.
	var reach := look + hl + 2.0
	for person: Vector2 in _crowd:
		var r := person - driver.position
		if r.dot(way) < hl * 0.6 or r.length() > reach + hl:
			continue
		for body in ahead:
			if body.d > look or body.d - STEP >= free:
				break
			var b := person - body.at
			if absf(b.dot(body.dir)) <= body.hl + PERSON and absf(b.cross(body.dir)) <= hw + PERSON_SIDE:
				free = minf(free, body.d - STEP)
				break
	# Easing through past one that waited on it: until that one's gone, or is on its way (not waiting on it).
	var past := driver.passing
	if past != null and (not past.visible or (past.waiting_on != driver and past.speed > CREEP)):
		driver.passing = null
	for other in drivers:
		if other == driver or not other.visible or other == driver.passing:
			continue
		var their_dir := other.dir()
		var their_hl := other.length / 2.0
		var their_hw := other.width / 2.0
		var r := driver.position - other.position
		# Coming the other way in the other lane: they just pass.
		var going := -1.0 if other.driving() and other.legs[other.leg].reverse else 1.0
		if their_dir.dot(way) * going < -HEAD_ON and absf(r.cross(their_dir)) > ONCOMING_SIDE:
			continue
		# Long held up by each other: the one with the right of way (on the narrow, or else the first to come) eases
		# through.
		var first := driver.claims.size() > other.claims.size() or (driver.claims.size() == other.claims.size() and driver.serial < other.serial)
		if driver.stuck_on == other and driver.stuck_for > GRIDLOCK and other.waiting_on == driver and first:
			driver.passing = other
			continue
		if _overlap(driver.position, way, hl, hw - SIDE_SLACK, other.position, their_dir, their_hl, their_hw):
			# Already overlapping: the one in front drives out of it, the one behind waits.
			if way.dot(r) < -0.1:
				free = 0.0
				driver.waiting_on = other
			continue
		# Never held up by a vehicle behind it.
		if way.dot(r) > hl:
			continue
		for body in ahead:
			if body.d > look or body.d - STEP >= free:
				break
			if _overlap(body.at, body.dir, body.hl, hw - SIDE_SLACK, other.position, their_dir, their_hl, their_hw):
				free = minf(free, body.d - STEP)
				driver.waiting_on = other
				break
	# A narrow: onto it only when nobody's on it going the other way (or turning round on it).
	for i in _narrows.size():
		if driver.claims.has(i):
			continue
		var at := -1.0
		for body in ahead:
			if body.d > look:
				break
			if _touches(body, _narrows[i].rect, body.hl - GAP / 2.0):
				at = body.d
				break
		if at < 0.0:
			continue
		var ways := _ways_left(driver, i)
		if ways == 0:
			ways = 3
		var busy: Driver = null
		for o in drivers:
			if o != driver and o.visible and o.claims.has(i) and (o.claims[i] | ways) == 3:
				busy = o
				break
		if busy == null:
			# First come, first served: one that has waited longer to go the other way goes first.
			for o in drivers:
				if o != driver and o.visible and o.waiting_for == i and o.held > driver.held + 0.5 and (o.wait_ways | ways) == 3:
					busy = o
					break
		if busy != null:
			free = minf(free, at - STEP)
			driver.waiting_on = busy
			driver.waiting_for = i
			driver.wait_ways = ways
		else:
			driver.claims[i] = ways
	# A crossing: the one further from it gives way (unless it's already in the other's way), and never to a vehicle
	# that's held up itself (that one may be waiting for this one).
	for other in drivers:
		if other == driver or not other.visible or not other.driving() or other.wait > 0.0 or other.held > 0.3 or other == driver.passing:
			continue
		if other.position.distance_to(driver.position) > 4.0 * YIELD_LOOK + look:
			continue
		var theirs := _sweep(other, YIELD_LOOK)
		if theirs.is_empty() or other.way().dot(way) > SAME_WAY:
			continue
		var mine_at := INF
		var theirs_at := INF
		for a in ahead:
			for b in theirs:
				if b.d > YIELD_LOOK or not _overlap(a.at, a.dir, a.hl, hw - SIDE_SLACK, b.at, b.dir, b.hl, other.width / 2.0 - SIDE_SLACK):
					continue
				mine_at = minf(mine_at, a.d)
				theirs_at = minf(theirs_at, b.d)
		if mine_at == INF or mine_at <= STEP:
			continue
		if theirs_at < mine_at or (theirs_at == mine_at and other.serial < driver.serial):
			free = minf(free, mine_at - 2.0 * STEP)
			driver.waiting_on = other
	return free


## Lets go of the narrows it has left behind for good.
func _release(driver: Driver) -> void:
	for i: int in driver.claims.keys():
		if _touches(driver.body(), _narrows[i].rect):
			continue
		var still := driver.legs[driver.leg].last_in[i] >= driver.along
		for l in range(driver.leg + 1, driver.legs.size()):
			still = still or driver.legs[l].last_in[i] >= 0.0
		if not still:
			driver.claims.erase(i)


## The ways along a narrow it'll go, from here to the end of its legs.
func _ways_left(driver: Driver, narrow: int) -> int:
	var ways := 0
	for l in range(driver.leg, driver.legs.size()):
		ways |= driver.legs[l].ways[narrow]
	return ways


## Its body at points along the way ahead (`d` on from where it is), up to `distance` or a little further, on this leg.
func _sweep(driver: Driver, distance: float) -> Array[Body]:
	if driver._ahead_frame == _frame and not driver._ahead.is_empty() and driver._ahead.back().d >= distance - STEP:
		return driver._ahead
	var bodies: Array[Body] = []
	if driver.driving() and driver.wait <= 0.0:
		var leg := driver.legs[driver.leg]
		var hl := driver.length / 2.0
		var d := STEP
		while d <= distance + 1e-6:
			var s := minf(leg.length, driver.along + d)
			var nose := leg.point_at(s + hl + GAP)
			var tail := leg.point_at(s - hl)
			var span := nose - tail
			var len := span.length()
			if len < 1e-4:
				break
			bodies.append(Body.new((nose + tail) / 2.0, span / len, len / 2.0, driver.width / 2.0, d))
			if s >= leg.length:
				break
			d += STEP
	driver._ahead_frame = _frame
	driver._ahead = bodies
	return bodies


## The fastest it may go where it is: its top speed, round the bend, stopping at the end.
static func _fastest_at(driver: Driver, leg: Leg) -> float:
	var i := 1
	while i < leg.marks.size() - 1 and leg.marks[i] < driver.along:
		i += 1
	var next := leg.fastest[i]
	return minf(leg.top, sqrt(next * next + 2.0 * BRAKE * maxf(0.0, leg.marks[i] - driver.along)))


## Which way the leg bends a little way ahead: 1 left, -1 right, 0 straight on.
static func _turn_ahead(leg: Leg, along: float) -> float:
	var turn := Geo.turn(Vehicles.route_at(leg.path, leg.marks, along + 1.0).heading, Vehicles.route_at(leg.path, leg.marks, along + 8.0).heading)
	return 0.0 if absf(turn) < 0.6 else signf(turn)


## Puts the vehicle where it is along its leg, its body lined up from its back wheels to its front.
static func _place(driver: Driver) -> void:
	if not driver.driving():
		return
	var leg := driver.legs[driver.leg]
	var k := driver.length * 0.3
	driver.position = leg.point_at(driver.along)
	driver.facing = Geo.heading(leg.point_at(driver.along + k) - leg.point_at(driver.along - k)) + (PI if leg.reverse else 0.0)


func _leg(plan_of: Dictionary) -> Leg:
	var leg := Leg.new()
	leg.path = Vehicles.smooth_route(plan_of.path, ROUND)
	leg.marks = Vehicles.route_marks(leg.path)
	var n := leg.path.size()
	leg.length = leg.marks[n - 1]
	leg.reverse = plan_of.get("reverse", false)
	leg.hold = plan_of.get("hold", 0.0)
	leg.top = REVERSE if leg.reverse else CRUISE
	# Round a bend no faster than it can take it; then, working back from the end, slow in time for each.
	leg.fastest.resize(n)
	leg.fastest.fill(leg.top)
	for i in range(1, n - 1):
		var u: Vector2 = leg.path[i] - leg.path[i - 1]
		var v: Vector2 = leg.path[i + 1] - leg.path[i]
		var turn := absf(atan2(u.cross(v), u.dot(v)))
		if turn >= 1e-3:
			leg.fastest[i] = minf(leg.top, sqrt((CORNER * (leg.marks[i + 1] - leg.marks[i - 1]) / 2.0) / turn))
	leg.fastest[n - 1] = leg.top if plan_of.get("through", false) else 0.0
	for i in range(n - 2, -1, -1):
		leg.fastest[i] = minf(leg.fastest[i], sqrt(leg.fastest[i + 1] ** 2 + 2.0 * BRAKE * (leg.marks[i + 1] - leg.marks[i])))
	for narrow in _narrows:
		var ways := 0
		var last := -1.0
		for i in n:
			if not Geo.inside(leg.path[i], narrow.rect):
				continue
			last = leg.marks[i]
			if i == n - 1:
				continue
			var d: Vector2 = leg.path[i + 1] - leg.path[i]
			var span := maxf(1e-6, leg.marks[i + 1] - leg.marks[i])
			var h := d.y if narrow.along_z else d.x
			if absf(h) > 0.05 * span:
				ways |= 1 if h > 0.0 else 2
			# Turning across a junction: it's this vehicle's alone.
			if narrow.across and absf(d.x if narrow.along_z else d.y) > 0.3 * span:
				ways = 3
		leg.ways.append(ways)
		leg.last_in.append(last)
	return leg


## A body (its half length `hl`, if not its own) over a rect (a narrow).
static func _touches(body: Body, r: Rect2, hl := -1.0) -> bool:
	return _overlap(body.at, body.dir, hl if hl >= 0.0 else body.hl, body.hw, r.get_center(), Vector2(0, 1), r.size.y / 2.0, r.size.x / 2.0)


## Two bodies overlap (separating axes).
static func _overlap(a: Vector2, a_dir: Vector2, a_hl: float, a_hw: float, b: Vector2, b_dir: Vector2, b_hl: float, b_hw: float) -> bool:
	var d := b - a
	if d.length() > a_hl + a_hw + b_hl + b_hw:
		return false
	# How much of one body's length and width shows along the other's axes.
	var c := absf(a_dir.dot(b_dir))
	var s := absf(a_dir.cross(b_dir))
	return absf(d.dot(a_dir)) <= a_hl + b_hl * c + b_hw * s \
		and absf(d.cross(a_dir)) <= a_hw + b_hl * s + b_hw * c \
		and absf(d.dot(b_dir)) <= b_hl + a_hl * c + a_hw * s \
		and absf(d.cross(b_dir)) <= b_hw + a_hl * s + a_hw * c
