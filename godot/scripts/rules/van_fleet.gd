class_name VanFleet
extends RefCounted
## The farm's road vehicles' trips (the web game's src/render/models/vans.ts, without the drawing). A delivery van (or
## the milk tanker) parks in the yard facing its way out while it loads; when it sets off it drives out along its
## track and off along the village road, out of sight for most of the trip; and comes back from the other end of the
## road, in through the farm gate and down to where it parks, facing out again, in time to be home as the trip ends.
## The feed truck visits: in from town to the feed store, where it stops to unload, turns round, and away. The scene
## draws each vehicle from its `driver`.

enum { HOME, OUT, AWAY, BACK, VISITING }

## Each vehicle's length (its model's, art/blender/farm.py) and its body's width (its mirrors reach further, but people
## may pass under those), in metres.
const SIZES := {"fm_van": Vector2(4.16, 1.85), "fm_tanker": Vector2(5.73, 1.95), "fm_pickup": Vector2(3.85, 1.8), "fm_feedtruck": Vector2(5.03, 2.0)}


class Vehicle:
	var id: String
	var model: String
	var driver: FarmTraffic.Driver
	## A round trip (out, and home another way), or a visit (once in the middle of each trip).
	var round: bool
	## A round's way out and way home, or a visit's legs (in `out`).
	var out: Array
	var back: Array
	## Where it parks and which way it faces there (a round).
	var home: Vector2
	var facing: float
	## How long the way out, and the way home (or the visit), take with nothing in the way (seconds).
	var out_seconds: float
	var seconds: float
	var state: int
	## How far through its trip it was last frame (-1: not on one), the trips it has been sent on, and the last it drove
	## (or visited for).
	var last := -1.0
	var trips := 0
	var drove := 0


var vehicles: Array[Vehicle] = []
var _traffic: FarmTraffic


func _init(traffic: FarmTraffic) -> void:
	_traffic = traffic


func _has(id: String) -> bool:
	return vehicles.any(func(v: Vehicle) -> bool: return v.id == id)


## A van that parks at `out[0]` facing along `out`, drives `out` off the map, and comes home along `back` (Vector2s).
func add_round(id: String, model: String, out: Array, back: Array) -> void:
	if _has(id) or out.size() < 2 or back.size() < 2:
		return
	var van := _vehicle(id, model)
	van.round = true
	van.out = [{"path": out, "through": true}]
	van.back = [{"path": back}]
	van.home = out[0]
	van.facing = Geo.heading(out[1] - out[0])
	van.out_seconds = _traffic.seconds(van.out)
	van.seconds = _traffic.seconds(van.back, FarmTraffic.CRUISE)
	van.state = HOME
	_traffic.park(van.driver, van.home, van.facing)


## A vehicle that visits once a trip: drives its legs, from off the map and off it again.
func add_visit(id: String, model: String, legs: Array) -> void:
	if _has(id) or legs.is_empty():
		return
	var van := _vehicle(id, model)
	van.out = legs
	van.home = legs[0].path[0]
	van.seconds = _traffic.seconds(legs, FarmTraffic.CRUISE)
	van.state = AWAY
	_traffic.hide(van.driver)


func _vehicle(id: String, model: String) -> Vehicle:
	var van := Vehicle.new()
	van.id = id
	van.model = model
	van.driver = _traffic.add(id, SIZES[model].x, SIZES[model].y)
	vehicles.append(van)
	return van


## One frame: each vehicle drives on. `progress(id)` is 0..1 through its trip, or -1 when it isn't on one; `trip(id)` is
## how long a trip takes (seconds).
func update(dt: float, progress: Callable, trip: Callable) -> void:
	for van in vehicles:
		var p: float = progress.call(van.id)
		var length := maxf(1.0, trip.call(van.id))
		# A new trip: just set off (or started again from the beginning).
		if p >= 0.0 and (van.last < 0.0 or p < van.last - 1e-6):
			van.trips += 1
		van.last = p
		if van.round:
			_round(van, dt, p, length)
		else:
			_visit(van, dt, p, length)


## Home, out, away, and home again in time for the trip's end.
func _round(van: Vehicle, dt: float, p: float, trip: float) -> void:
	match van.state:
		HOME:
			# Not on a trip, or home from this one already (one sent while it was still on its way home, it drives now).
			if p < 0.0 or van.drove == van.trips:
				return
			van.drove = van.trips
			# Setting off (or, coming back to a game mid-trip, already away).
			if p * trip < van.out_seconds:
				_traffic.plan(van.driver, van.out)
				van.state = OUT
			else:
				_traffic.hide(van.driver)
				van.state = AWAY
		OUT:
			if _traffic.drive(van.driver, dt):
				_traffic.hide(van.driver)
				van.state = AWAY
		AWAY:
			if p < 0.0 or p * trip >= trip - van.seconds - 1.0:
				_traffic.plan(van.driver, van.back, FarmTraffic.CRUISE)
				van.state = BACK
		BACK:
			if _traffic.drive(van.driver, dt):
				_traffic.park(van.driver, van.home, van.facing)
				van.state = HOME


## Away, then once a trip, in the middle of it, the visit.
func _visit(van: Vehicle, dt: float, p: float, trip: float) -> void:
	if van.state == VISITING:
		if _traffic.drive(van.driver, dt):
			_traffic.hide(van.driver)
			van.state = AWAY
	elif p >= 0.0 and van.drove != van.trips and p * trip >= maxf(0.0, trip / 2.0 - van.seconds / 2.0):
		_traffic.plan(van.driver, van.out, FarmTraffic.CRUISE)
		van.state = VISITING
		van.drove = van.trips
