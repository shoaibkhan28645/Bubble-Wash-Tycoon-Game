class_name Pedestrians
extends RefCounted
## People out for a stroll (no business at the car wash): they walk the town's pavements and garden paths along routes
## from the layout, never the forecourt or across a road; sometimes stop to look in a shop window or at a house, and
## leave at the far end (or turn back at a dead end). From one dead end a gap in the hedge leads to the benches on the
## lot, and some go and sit there a while. The web game's src/systems/pedestrians.ts.

## Kept waiting by a car this long, someone out walking squeezes past.
const CAR_WAIT_SECONDS := 3.0
## How far in front of a bench's middle line people sit, and stand up to; and each seat's place along it (it seats two).
const SEAT_FORWARD := 0.02
const FRONT := 0.95
const SEATS := [-0.5, 0.5]


## A place on a bench: where they sit, where they stand up to, and which way they face (radians, 0 = +z).
class Seat:
	var at: Vector2
	var front: Vector2
	var facing := 0.0


## A point of a route: maybe something to look at from there (the way to face), the turn at a dead end, or a seat.
class Spot:
	var at: Vector2
	var look := 0.0
	var looks := false
	var turn := false
	var sit: Seat = null

	func _init(where: Vector2) -> void:
		at = where


## A bench people out walking may go and sit on: from a walkway's dead end, along `via`, to one of its seats.
class Visit:
	var from: Vector2
	var via: Array[Vector2] = []
	var seats: Array[Seat] = []


class Stroller:
	var at: Vector2
	var heading := 0.0
	var holding := false
	var path: Array[Spot] = []
	## Where along the way they'll stop for a look (index of the next point when it happens), and for how long.
	var pause_after := -1
	var pause_left := 0.0
	var speed := 1.0
	var passed := 0
	## Seconds kept waiting by a car in the way.
	var held := 0.0
	## The seat they're on their way to, or sitting on, and for how much longer.
	var seat: Seat = null
	var sit_left := 0.0


var strollers: Array[Stroller] = []
## The routes people walk, each from one end to the other (either way), or to a turn and back.
var _routes: Array = []
var _visits: Array[Visit] = []
var _rand: Callable
var _spawn_timer := 0.0
## The street starts out busy: the first people are already part way along.
var _started := false
## Seats someone is on, or on their way to.
var _taken := {}


## `routes`: the layout's walkways as written ([[{"x", "z", "look", "turn"}]]).
func _init(routes: Array, visits: Array[Visit] = [], rand: Callable = randf) -> void:
	for route: Array in routes:
		var spots: Array[Spot] = []
		for p: Dictionary in route:
			var spot := Spot.new(Geo.point(p))
			spot.looks = p.has("look")
			spot.look = p.get("look", 0.0)
			spot.turn = p.get("turn", false)
			spots.append(spot)
		_routes.append(spots)
	_visits = visits
	_rand = rand


## The benches people can walk in to, each facing the way its town piece is turned.
static func visits_of(layout: TownLayout) -> Array[Visit]:
	var out: Array[Visit] = []
	for v: Dictionary in layout.raw.get("benchVisits", []):
		var visit := Visit.new()
		var bench := Geo.point(v.bench)
		visit.from = Geo.point(v.from)
		for p in v.via:
			visit.via.append(Geo.point(p))
		var rot := 0.0
		for piece: Dictionary in layout.raw.get("town", []):
			if piece.model == "prop_bench" and Geo.point(piece).distance_to(bench) < 0.1:
				rot = piece.get("rot", 0.0)
				break
		visit.seats = bench_seats(bench, rot)
		out.append(visit)
	return out


## A bench seats two, side by side along it, facing out from its front (a bench at `rot` 0 faces +z).
static func bench_seats(bench: Vector2, rot := 0.0) -> Array[Seat]:
	var along := Vector2(cos(rot), -sin(rot))
	var out := Vector2(sin(rot), cos(rot))
	var seats: Array[Seat] = []
	for k: float in SEATS:
		var seat := Seat.new()
		seat.at = bench + along * k + out * SEAT_FORWARD
		seat.front = bench + along * k + out * FRONT
		seat.facing = rot
		seats.append(seat)
	return seats


## How many people are sitting on a bench right now.
func sitting() -> int:
	return strollers.reduce(func(n: int, s: Stroller) -> int: return n + (1 if s.sit_left > 0.0 else 0), 0)


## Where everyone is (cars stop for people on the road).
func positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for s in strollers:
		out.append(s.at)
	return out


## `cars`: every car's footprint; people wait for a car in their way.
func update(dt: float, cars: Array[Rect2] = []) -> void:
	var t: Dictionary = Data.tuning.streetLife
	if not _started and not _routes.is_empty():
		_started = true
		for i in int(t.people) - 1:
			_spawn(true)
	_spawn_timer -= dt
	if _spawn_timer <= 0.0 and strollers.size() < t.people and not _routes.is_empty():
		_spawn()
		_spawn_timer = Economy.between(t.peopleEvery, _rand)
	for s: Stroller in strollers.duplicate():
		_walk(dt, s, cars)


## Someone sets off from one end of a route (or, `midway`, is already somewhere along it).
func _spawn(midway := false) -> void:
	var t: Dictionary = Data.tuning.streetLife
	# Some set out for a bench with a free seat; the rest go wherever.
	var route: Array = []
	var to_bench := false
	if _rand.call() < t.sitChance:
		for r: Array in _routes:
			if _visit_from(r.back()) != null:
				route = r
				to_bench = true
				break
	if route.is_empty():
		route = _routes[floori(_rand.call() * _routes.size())]
	var path: Array[Spot] = []
	path.assign(route)
	var back := route.duplicate()
	back.reverse()
	if (route.back() as Spot).turn:
		path.append_array(back.slice(1))
	elif not _rand.call() < 0.5:
		path.assign(back)
	var start: Vector2 = (path.pop_front() as Spot).at
	if midway and not path.is_empty():
		var skip := floori(_rand.call() * path.size())
		var from := path[skip - 1].at if skip > 0 else start
		start = from + (path[skip].at - from) * _rand.call()
		path = path.slice(skip)
	var s := Stroller.new()
	s.at = start
	if to_bench:
		s.seat = _plan_sit(path)
	s.path = path
	s.holding = _rand.call() < t.bagChance
	# Maybe a stop on the way, at one of the points worth a look (not the far end).
	var stops: Array[int] = []
	for i in path.size() - 1:
		if path[i].looks:
			stops.append(i + 1)
	if not stops.is_empty() and _rand.call() < t.pauseChance:
		s.pause_after = stops[floori(_rand.call() * stops.size())]
	s.pause_left = Economy.between(t.pauseSeconds, _rand)
	s.speed = Economy.between(t.walkSpeed, _rand)
	strollers.append(s)


## The bench visit that starts from this dead end and has a free seat, if any.
func _visit_from(end: Spot) -> Visit:
	if end.turn:
		for v in _visits:
			if v.from.distance_to(end.at) < 0.5 and _free_seat(v) != null:
				return v
	return null


func _free_seat(visit: Visit) -> Seat:
	for seat in visit.seats:
		if not _taken.has(seat):
			return seat
	return null


## Someone who set out for a bench carries on from the dead end, through the gap in the hedge, to a free seat; sits a
## while; then comes back the same way: the visit goes into their path at the dead end. Returns the seat (null: they
## are already past it).
func _plan_sit(path: Array[Spot]) -> Seat:
	var at := -1
	for i in path.size():
		if path[i].turn:
			at = i
			break
	if at < 0:
		return null
	var end := path[at]
	var visit := _visit_from(end)
	if visit == null:
		return null
	var seat := _free_seat(visit)
	_taken[seat] = true
	var way: Array[Vector2] = visit.via.duplicate()
	way.append(seat.front)
	way.append(seat.at)
	way.append(seat.front)
	var home := visit.via.duplicate()
	home.reverse()
	way.append_array(home)
	way.append(end.at)
	for i in way.size():
		var spot := Spot.new(way[i])
		if i == visit.via.size() + 1:
			spot.sit = seat
		path.insert(at + 1 + i, spot)
	return seat


func _walk(dt: float, s: Stroller, cars: Array[Rect2]) -> void:
	# Sitting on a bench a while; then up, and on their way back.
	if s.sit_left > 0.0:
		s.sit_left -= dt
		if s.sit_left <= 0.0:
			_taken.erase(s.seat)
			s.seat = null
		return
	# Stopped to look in a window (facing it, across the pavement).
	if s.passed == s.pause_after and s.pause_left > 0.0:
		s.pause_left -= dt
		return
	if not s.path.is_empty() and s.held < CAR_WAIT_SECONDS and RoadRules.car_ahead(s.at, s.path[0].at, cars):
		s.held += dt
		return
	s.held = 0.0
	var budget := s.speed * dt
	while budget > 0.0 and not s.path.is_empty():
		var next := s.path[0]
		var d := next.at - s.at
		var dist := d.length()
		if dist > 1e-4:
			s.heading = Geo.heading(d)
		if dist > budget:
			s.at += d / dist * budget
			break
		s.at = next.at
		s.path.pop_front()
		s.passed += 1
		budget -= dist
		if next.sit != null:
			# Sat down on the bench, facing out from it.
			s.heading = next.sit.facing
			s.sit_left = Economy.between(Data.tuning.streetLife.sitSeconds, _rand)
			break
		if s.passed == s.pause_after:
			# Turn to what's worth a look: a shop window, the car wash.
			if next.looks:
				s.heading = next.look
			break
	if s.path.is_empty():
		if s.seat != null:
			_taken.erase(s.seat)
		strollers.erase(s)
