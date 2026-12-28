class_name ParkVehicle
extends RefCounted
## A vehicle that calls at the park now and then (the web game's src/render/parkProps.ts DeliveryTruck): the delivery
## truck drives in from the road to the shed, stops there while its load goes in, backs out onto the road and drives
## away; the tour bus and the school bus pull up at the stop and drive on. One run at a time; out of sight between runs.

## Its speed on the road and in the yard (metres a second), and how long it stops.
const ROAD_SPEED := 7.0
const YARD_SPEED := 3.0
const STOP_SECONDS := 2.6

## The model it's drawn with.
var model: String
var busy := false
var at: Vector2
## Which way it faces (0: towards +z).
var heading := 0.0
## How far it has rolled, all told (metres, backwards counting down): its wheels turn with it.
var rolled := 0.0
var _in: Array[Vector2] = []
var _out: Array[Vector2] = []
## Backs out of the stop (the truck in its yard); otherwise it drives on (the buses).
var _back_out: bool
## At the stop: the load goes in, or the passengers get off.
var _on_arrive: Callable
## The run: [{"to", "reverse", "slow", "stop"}] still to drive.
var _legs: Array[Dictionary] = []
var _stop_left := 0.0
var _stopped := false


func _init(name: String, way_in: Array, way_out: Array, on_arrive: Callable, back_out := false) -> void:
	model = name
	_in.assign(way_in.map(func(p: Dictionary) -> Vector2: return Geo.point(p)))
	_out.assign(way_out.map(func(p: Dictionary) -> Vector2: return Geo.point(p)))
	_on_arrive = on_arrive
	_back_out = back_out
	at = _in[0]


## Off on a run (if not on one already).
func send() -> void:
	if busy:
		return
	at = _in[0]
	_legs.clear()
	for i in range(1, _in.size()):
		_legs.append({"to": _in[i], "reverse": false, "slow": i >= _in.size() - 2, "stop": i == _in.size() - 1})
	for i in _out.size():
		var backing := _back_out and i == 0
		_legs.append({"to": _out[i], "reverse": backing, "slow": backing, "stop": false})
	_stopped = false
	busy = true


func update(dt: float) -> void:
	if not busy:
		return
	if _stop_left > 0.0:
		_stop_left -= dt
		return
	if _legs.is_empty():
		busy = false
		return
	var leg := _legs[0]
	var way: Vector2 = leg.to - at
	var d := way.length()
	var step := minf(d, (YARD_SPEED if leg.slow else ROAD_SPEED) * dt)
	if d > 1e-3:
		at += way / d * step
		# Facing the way it goes (or away from it, backing up), turning smoothly.
		heading += Geo.turn(heading, Geo.heading(-way if leg.reverse else way)) * minf(1.0, dt * 5.0)
		rolled += -step if leg.reverse else step
	if d - step >= 1e-3:
		return
	_legs.pop_front()
	# At the stop: a pause while the load goes in (or the passengers get off).
	if leg.stop and not _stopped:
		_stopped = true
		_stop_left = STOP_SECONDS
		_on_arrive.call()
