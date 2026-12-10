class_name Mart
extends RefCounted
## The Mini-Mart across the road (the web game's src/systems/mart.ts), without the drawing. A driver's car waits at
## the pump while they walk over, line up at the back (first come, first served), get served (by the player or the
## clerk standing at the till), and walk back carrying a bag, along the shopfront nearer the road, clear of the line.
## The scene draws `shoppers`.

## Shoppers cut across the forecourt this far past the pumps, clear of the island and the cars.
const PAST_PUMPS_X := 2.4
## And come up to the shop along this line, just in front of its till.
const SHOPFRONT_Z := -19.6
## Served, they go back along this line instead, a step nearer the road: in at the back of the line, out from the
## front, never back past the people waiting.
const WAY_BACK_Z := SHOPFRONT_Z + 0.75


## The Mini-Mart till.
class Counter:
	extends Station
	## The front shopper is at the till, waiting to be served; how far serving them has got (0..1).
	var serving := false
	var progress := 0.0

	func _init(spot: Vector2, size_m: Vector2) -> void:
		super("mart", "counter", spot, size_m, Data.station_def("counter").padding)

	func needs_work() -> bool:
		return serving

	func is_idle() -> bool:
		return not serving


## A driver out shopping: "going" to the line, "queued", or "returning" to the car with a bag.
class Shopper:
	var car: Car
	var at: Vector2
	var path: Array[Vector2] = []
	var state := "going"
	## Where to walk back to: the car's door.
	var door: Vector2
	## Which way they face, and whether they carry the bag (for the drawing).
	var heading := 0.0
	var holding := false
	## Drawn for the first time (the scene gives them a body), and the body to reuse.
	var serial := 0


var counter: Counter
var is_open := false
## People out and about, for the drawing and for cars to wait for.
var shoppers: Array[Shopper] = []
## Shoppers going to or waiting at the till, first in line first.
var _line: Array[Shopper] = []
var _layout: TownLayout
## (car: Car, at: Vector2) -> void: a shopper was served (the till takes the money).
var _on_served: Callable
var _made := 0


func _init(layout: TownLayout, on_served: Callable) -> void:
	_layout = layout
	_on_served = on_served
	var zone := layout.mart_zone
	counter = Counter.new(zone.get_center(), zone.size)
	counter.side = layout.staff_spots.get("clerk", layout.mart_counter)


## Snacks can be on a ticket: the shop is open. (The web game also waits for its shoppers' models to load.)
func selling() -> bool:
	return is_open


## The driver of a car that's just pulled up at a pump gets out and walks over.
func send_shopper(car: Car, pump: Station) -> void:
	var p := car.position
	# Out of the door on the road side of the car.
	var door := Vector2(p.x, pump.at.y + car.def.size[0] / 2.0 + 0.35)
	var spots := _layout.mart_queue
	var spot := spots[mini(_line.size(), spots.size() - 1)]
	var shopper := Shopper.new()
	shopper.car = car
	shopper.at = door
	shopper.door = door
	shopper.path = _route_between(door, spot)
	_made += 1
	shopper.serial = _made
	car.shopping = true
	shoppers.append(shopper)
	_line.append(shopper)


## The car gave up and left: its driver vanishes with it.
func cancel(car: Car) -> void:
	for s in shoppers:
		if s.car == car:
			_remove(s)
			break
	car.shopping = false


## Where the shoppers are walking (cars wait for people in front of them).
func positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for s in shoppers:
		out.append(s.at)
	return out


## One frame: walking, and serving the front of the line at `rate` (0 when nobody's at the till).
func update(dt: float, rate: float, boost: float) -> void:
	for shopper in shoppers.duplicate():
		_walk(dt, shopper)
	var front: Shopper = _line[0] if not _line.is_empty() else null
	var at_till := front != null and front.state == "queued" and front.path.is_empty()
	counter.serving = at_till
	if at_till and rate > 0.0:
		counter.progress = minf(1.0, counter.progress + dt * rate * boost / Data.station_def("counter").get("seconds", 1.0))
		if counter.progress >= 1.0:
			_serve(front)
	counter.show_progress(at_till, counter.progress, false)


func _serve(shopper: Shopper) -> void:
	counter.progress = 0.0
	_line.pop_front()
	shopper.state = "returning"
	shopper.holding = true
	shopper.path = _way_back(_layout.mart_queue[0], shopper.door)
	_on_served.call(shopper.car, _layout.mart_counter)
	_route_line()


## Everyone in line moves up a spot: the first to the till, the rest behind.
func _route_line() -> void:
	var spots := _layout.mart_queue
	for i in _line.size():
		var shopper := _line[i]
		var spot := spots[mini(i, spots.size() - 1)]
		# Still on the way: head for the new spot instead. Already in line: step up.
		if not shopper.path.is_empty():
			shopper.path[shopper.path.size() - 1] = spot
		elif shopper.at != spot:
			shopper.path = [spot]


## From the till back to the car: a step forward and to the side, along the shopfront nearer the road, round the end
## of the pumps.
func _way_back(till: Vector2, door: Vector2) -> Array[Vector2]:
	return [Vector2(till.x + 0.6, WAY_BACK_Z), Vector2(PAST_PUMPS_X + 0.6, WAY_BACK_Z), Vector2(PAST_PUMPS_X, door.y), door]


## Round the end of the pumps and along the shopfront (either way round).
func _route_between(from: Vector2, to: Vector2) -> Array[Vector2]:
	var outward := from.x < to.x
	var pumps_side := from if outward else to
	var corner: Array[Vector2] = [Vector2(PAST_PUMPS_X, pumps_side.y), Vector2(PAST_PUMPS_X + 1.2, SHOPFRONT_Z)]
	if not outward:
		corner.reverse()
	corner.append(to)
	return corner


func _walk(dt: float, shopper: Shopper) -> void:
	var budget: float = Data.tuning.snack.walkSpeed * dt
	var moving := not shopper.path.is_empty()
	while budget > 0.0 and not shopper.path.is_empty():
		var next := shopper.path[0]
		var d := next - shopper.at
		var dist := d.length()
		if dist > 1e-4:
			shopper.heading = atan2(d.x, d.y)
		if dist <= budget:
			shopper.at = next
			shopper.path.pop_front()
			budget -= dist
		else:
			shopper.at += d / dist * budget
			budget = 0.0
	if moving and shopper.path.is_empty():
		_arrive(shopper)


func _arrive(shopper: Shopper) -> void:
	if shopper.state != "returning":
		shopper.state = "queued"
		# Face the till.
		shopper.heading = PI
		return
	# Back at the car with the bag.
	shopper.car.served.append("snack")
	shopper.car.shopping = false
	_remove(shopper)


func _remove(shopper: Shopper) -> void:
	shoppers.erase(shopper)
	var i := _line.find(shopper)
	if i >= 0:
		_line.remove_at(i)
		if i == 0:
			counter.progress = 0.0
			counter.serving = false
		_route_line()
