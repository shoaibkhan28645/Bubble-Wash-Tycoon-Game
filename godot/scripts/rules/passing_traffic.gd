class_name PassingTraffic
extends RefCounted
## Traffic passing along Main Street, both ways (not customers): cars come on at one end and go off at the other. Like
## every car they wait for whatever is in front of them (RoadRules): another car, a customer pulling out of the side
## street, someone on the zebra crossing. The web game's src/systems/passing.ts.

## A car only comes on where its lane is clear this far in, and this wide.
const CLEAR := 8.0
const LANE_HALF := 1.1

## The cars passing through now.
var passers: Array[Car] = []
var _pool: CarPool
var _layout: TownLayout
var _rand: Callable
## Seconds until the next car each way: 1 driving east (+x), -1 west.
var _timers := {1: 2.0, -1: 0.5}


func _init(pool: CarPool, layout: TownLayout, rand: Callable = randf) -> void:
	_pool = pool
	_layout = layout
	_rand = rand


## `people`: where everyone out walking is (they might be on the road, as the other cars might).
func update(dt: float, people: Array[Vector2] = []) -> void:
	var t: Dictionary = Data.tuning.streetLife
	for dir: int in _timers:
		_timers[dir] -= dt
		if _timers[dir] > 0.0 or passers.size() >= t.cars:
			continue
		# (The road has a lane each way.)
		var z := _layout.road_z + _layout.road_lane * dir
		var from := Vector2(-dir * t.roadEnd, z)
		# Only onto an empty stretch of road.
		if _taken(from, people):
			continue
		_spawn(from, Vector2(dir * t.roadEnd, z))
		_timers[dir] = Economy.between(t.carsEvery, _rand)
	for car: Car in passers.duplicate():
		car.update(dt, Data.tuning.cars.speed)
		if car.is_arrived():
			passers.erase(car)
			_pool.release(car)


func _taken(from: Vector2, people: Array[Vector2]) -> bool:
	for car in _pool.active:
		if _near(car.position, from):
			return true
	return people.any(func(p: Vector2) -> bool: return _near(p, from))


static func _near(at: Vector2, from: Vector2) -> bool:
	return absf(at.y - from.y) < LANE_HALF and absf(at.x - from.x) < CLEAR


func _spawn(from: Vector2, to: Vector2) -> void:
	var types := Data.cars.filter(func(c: Dictionary) -> bool: return not c.get("vip", false) and c.id != "monster")
	var def: Dictionary = types[floori(_rand.call() * types.size())]
	var car := _pool.acquire()
	# Clean (no wash wanted), just passing through.
	car.spawn(def, from, [], to, def, [])
	car.state = Car.LEAVING
	car.off_map = true
	passers.append(car)
