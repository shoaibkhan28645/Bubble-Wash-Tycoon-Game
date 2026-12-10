class_name WaitingDrivers
extends RefCounted
## Drivers waiting in a wash line stretch their legs (the web game's src/systems/waitingDrivers.ts): once the vending
## machine is built, they get out for a can, and hurry back to the car as its turn comes. The car doesn't drive in
## without them. Where they are is all the rules hold; the scene draws a person at each.

## Where a driver stands to use the vending machine: in front of it, facing it.
const MACHINE_FRONT := 0.95
## A driver gets out only if the walk is this short (metres), so they're back in time.
const MAX_WALK := 10.0
## Seconds at the machine, choosing and paying.
const BUYING_SECONDS := 1.3
## Called back, drivers jog (metres a second).
const HURRY_SPEED := 3.2
## Drivers go out only while the car in their bay has this much of its wash still to go.
const LEAVE_BEFORE := 0.4
## And are called back once the car in their bay is this far through, so they're back as it pulls out.
const RETURN_AT := 0.55

const TO_MACHINE := "toMachine"
const BUYING := "buying"
const BACK := "back"


## One driver out of their car: {"car", "at", "path", "stage", "timer", "door", "holding"}.
class Outing:
	var car: Car
	var at: Vector2
	var path: Array[Vector2] = []
	var stage := ""
	var timer := 0.0
	## The car door it walks back to (re-aimed if the car moves up the line meanwhile).
	var door: Vector2
	## Carrying the can back.
	var holding := false
	## Which way they face (radians about y, 0 = +z).
	var heading := 0.0


## The vending machine is open, so drivers can get out.
var ready := false
## Drivers who have got out so far (for tests and the autopilot's report).
var started := 0
var outings: Array[Outing] = []
var _layout: TownLayout
var _built: Callable
var _route: Callable
var _on_snack: Callable
var _rand: Callable
var _machine_at: Variant = null
var _machine_stand: Variant = null


## `built(id) -> bool`; `route(from, to) -> Array[Vector2]`, a walk round what's built and the cars; `on_snack(at)`, a
## can was bought at the machine.
func _init(layout: TownLayout, built: Callable, route: Callable, on_snack: Callable, rand: Callable = randf) -> void:
	_layout = layout
	_built = built
	_route = route
	_on_snack = on_snack
	_rand = rand
	var vending: Variant = layout.pads.get("vending")
	if vending != null:
		_machine_at = vending
		_machine_stand = vending + Vector2(0.0, MACHINE_FRONT)


## Where the drivers out of their cars are (cars stop for them).
func positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for o in outings:
		out.append(o.at)
	return out


func count() -> int:
	return outings.size()


func update(dt: float, lanes: Array[Station]) -> void:
	if ready:
		for lane in lanes:
			_let_out(lane)
	for outing in outings.duplicate():
		var lane: Station = null
		for l in lanes:
			if l.queue.has(outing.car):
				lane = l
				break
		# Its turn is coming (or it's had enough of waiting): back to the car.
		var due: bool = lane == null or (lane.queue[0] == outing.car and _free_soon(lane))
		if outing.car.recall or due:
			_call_back(outing)
		_step(dt, outing)


## A car in line whose driver can stretch their legs: stopped on the lot, with the bay ahead busy (a wash only just
## begun, or a clean car waiting there for the dryer to come free, which is often the longest wait).
func _let_out(lane: Station) -> void:
	var ahead := lane.customer
	var busy := ahead != null and (ahead.state == Car.ENTERING or ahead.state == Car.DONE or (ahead.state == Car.WAITING and ahead.progress < LEAVE_BEFORE))
	if not busy or lane is Tunnel or lane.queue.is_empty():
		return
	var car: Car = lane.queue[0]
	if car.stretched or car.away or car.vip or car.state != Car.QUEUED or not car.is_arrived() or not Geo.inside(car.position, _layout.lot):
		return
	car.stretched = true
	# Off to the machine for a can.
	if not _wants_can(car) or _rand.call() >= Data.tuning.waitingDrivers.chance:
		return
	var door := _door_of(car, _machine_stand)
	if (_machine_stand as Vector2).distance_to(door) > MAX_WALK:
		return
	car.away = true
	started += 1
	var outing := Outing.new()
	outing.car = car
	outing.at = door
	outing.door = door
	_go(outing, TO_MACHINE, _machine_stand)
	outings.append(outing)


## The vending machine is built and this driver hasn't had a can yet.
func _wants_can(car: Car) -> bool:
	return _machine_stand != null and _built.call("vending") and not car.snacked


func _go(outing: Outing, stage: String, to: Vector2) -> void:
	outing.stage = stage
	outing.path = _route.call(outing.at, to)


func _call_back(outing: Outing) -> void:
	if outing.stage == BACK or outing.stage == BUYING:
		return
	outing.door = _door_of(outing.car, outing.at)
	_go(outing, BACK, outing.door)


func _step(dt: float, outing: Outing) -> void:
	if outing.stage == BUYING:
		outing.timer -= dt
		if outing.timer > 0.0:
			return
		outing.car.snacked = true
		_on_snack.call(_machine_at)
		outing.holding = true
		# Back to the car with it.
		outing.door = _door_of(outing.car, outing.at)
		_go(outing, BACK, outing.door)
		return
	if outing.stage == BACK:
		# The car moved up the line meanwhile: walk to where its door is now.
		var door := _door_of(outing.car, outing.at)
		if door.distance_to(outing.door) > 0.5:
			outing.door = door
			outing.path = _route.call(outing.at, door)
	var moving := not outing.path.is_empty()
	var budget: float = (HURRY_SPEED if outing.stage == BACK else float(Data.tuning.snack.walkSpeed)) * dt
	while budget > 0.0 and not outing.path.is_empty():
		var next: Vector2 = outing.path[0]
		var d := next - outing.at
		var dist := d.length()
		if dist > 1e-4:
			outing.heading = atan2(d.x, d.y)
		if dist <= budget:
			outing.at = next
			outing.path.pop_front()
			budget -= dist
		else:
			outing.at += d / dist * budget
			budget = 0.0
	if moving and outing.path.is_empty():
		_arrive(outing)


func _arrive(outing: Outing) -> void:
	if outing.stage == TO_MACHINE:
		outing.stage = BUYING
		outing.timer = BUYING_SECONDS
		# Face the machine.
		outing.heading = PI
		return
	# Back at the car: in they get.
	_remove(outing)


## The car left (or this town is closing): its driver goes with it.
func cancel(car: Car) -> void:
	for outing in outings:
		if outing.car == car:
			_remove(outing)
			return


func _remove(outing: Outing) -> void:
	outings.erase(outing)
	outing.car.away = false
	outing.car.recall = false


## The bay ahead is free or nearly: the front car's driver should be on their way back.
static func _free_soon(lane: Station) -> bool:
	if lane.is_idle():
		return true
	var car := lane.customer
	return car != null and car.state == Car.WAITING and car.progress >= RETURN_AT


## The car door on the side nearest `toward` (cars in line face along z, so the doors are to the sides).
static func _door_of(car: Car, toward: Vector2) -> Vector2:
	var p := car.position
	var side := -1.0 if toward.x < p.x else 1.0
	return Vector2(p.x + side * (float(car.def.size[0]) / 2.0 + 0.35), p.y)
