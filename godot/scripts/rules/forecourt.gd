class_name Forecourt
extends RefCounted
## The fuel forecourt across the road (the web game's src/systems/forecourt.ts). Cars turn in at the entry, wait in
## one line for whichever pump frees up first, drive along that pump's lane to fill up, and leave by the exit back
## onto the road.

## The attendant stands this far off the island's end (by the cars' filler caps), between the two lanes.
const ISLAND_END := 2.25
## And this far towards the pump's own lane, well inside its zone (which ends a little past the island's middle).
const LANE_SIDE := 0.45

## Pumps in build order; each has its own lane, side by side.
var pumps: Array[Station] = []
## Cars waiting for a pump, first in line first.
var line: Array[Car] = []
var _layout: TownLayout
## The car driving out along the exit (both pumps' lanes share it, so one at a time), and which arrival it was.
var _leaving: Car = null
var _leaving_serial := -1


func _init(layout: TownLayout) -> void:
	_layout = layout


## Opens the pump a built pad provides, with the spot its worker stands on.
func add_pump(id: String) -> void:
	if not _layout.pads.has(id) or pumps.any(func(p: Station) -> bool: return p.id == id):
		return
	var at: Vector2 = _layout.pads[id]
	var pump := Station.new(id, "pump", at, _layout.sizes.pump, Data.station_def("pump").padding)
	# Off the island's end towards the way in (cars' backs), just on this pump's side of it.
	var island: Vector2 = _layout.build_at.get(id, at)
	var back := signf(_layout.forecourt.entryX - island.x)
	pump.side = Vector2(island.x + back * ISLAND_END, island.y + signf(at.y - island.y) * LANE_SIDE)
	# Each lane's fuel gauge over its own end of the car, so the two never overlap on screen.
	pump.move_ring(at.x + signf(at.y - island.y) * 1.1, 1.9, at.y)
	pumps.append(pump)


## Where a car waits for a pump, just in off the road.
func wait_spot() -> Vector2:
	return Vector2(_layout.forecourt.entryX, _layout.forecourt.waitZ)


## Room for another fuel car: a free pump, or a free spot in the line.
func has_room() -> bool:
	if pumps.is_empty():
		return false
	var free := pumps.filter(func(p: Station) -> bool: return p.customer == null).size()
	return line.size() < free + int(Data.station_def("pump").get("queueSpots", 0))


## Sends the first car in line to each free pump, down the entry and along that pump's lane.
func advance() -> void:
	for pump in pumps:
		if line.is_empty():
			return
		if pump.customer != null:
			continue
		var car: Car = line.pop_front()
		pump.customer = car
		car.station = pump
		car.state = Car.ENTERING
		car.progress = 0.0
		car.supplied = false
		car.then([Vector2(_layout.forecourt.entryX, pump.at.y)], pump.at)


## Takes a car out of the line (it ran out of patience).
func remove(car: Car) -> void:
	line.erase(car)


## A filled-up car leaves its pump: over the road into `wash_lane`'s line if it wants a wash too (with some patience
## back), otherwise away along the far side of the road. While every wash lane is full it stays at the pump, and after
## a few seconds gives the wash a miss. Returns "stay", "wash" or "away".
func depart(car: Car, pump: Station, wash_lane: Station) -> String:
	if car.wants("wash") and wash_lane == null:
		if car.timer < Data.tuning.cars.leaveDelay + Data.tuning.fuel.washWaitSeconds:
			return "stay"
		# (A new list: a car's needs may be a ticket's own, shared.)
		car.needs = car.needs.filter(func(n: String) -> bool: return n != "wash")
	if _exit_busy():
		return "stay"
	_leaving = car
	_leaving_serial = car.serial
	pump.customer = null
	car.station = null
	var road_z := _layout.road_z
	var road_lane := _layout.road_lane
	if wash_lane != null and car.wants("wash"):
		car.state = Car.ARRIVING
		car.patience = minf(car.patience_max, car.patience + car.patience_max * Data.tuning.fuel.patienceRefill)
		car.route(_across_to(pump, wash_lane.at.x), Arrivals.slot_of(wash_lane, wash_lane.queue.size(), _layout))
		wash_lane.queue.append(car)
		return "wash"
	car.state = Car.LEAVING
	var road := road_z - road_lane
	var way := _exit_route(pump, road, _layout.forecourt.leaveX)
	way.append(Vector2(_layout.forecourt.leaveX, road))
	car.follow(way)
	return "away"


## Another car is still on its way out along the exit, inside the forecourt.
func _exit_busy() -> bool:
	var out := _leaving
	# Gone (back in the pool, or out again as a new arrival), or back at a station.
	if out == null or out.serial != _leaving_serial or not out.visible or out.station != null:
		return false
	return out.position.y < _layout.road_z - _layout.road_lane * 2.0


## From a pump over the road into the lot at `lane_x`, cutting the corners. A lane just across from the exit is driven
## straight over to; one further along, by the near side of the road.
func _across_to(pump: Station, lane_x: float) -> Array:
	var corner := Arrivals.CORNER
	var near := _layout.road_z + _layout.road_lane
	var into := Vector2(lane_x, near + corner)
	var exit_x: float = _layout.forecourt.exitX
	if absf(lane_x - exit_x) < 2.0 * corner:
		return [Vector2(exit_x, pump.at.y), Vector2(exit_x, _layout.road_z - _layout.road_lane - corner), into]
	var turn := signf(lane_x - exit_x) * corner
	var way := _exit_route(pump, near, lane_x)
	way.append_array([Vector2(lane_x - turn, near), into])
	return way


## From a pump on along its lane and out across the pavement to the road (at `road_z`), cutting the corner towards
## `towards_x`.
func _exit_route(pump: Station, road_z: float, towards_x: float) -> Array:
	var exit_x: float = _layout.forecourt.exitX
	var turn := signf(towards_x - exit_x) * Arrivals.CORNER
	return [Vector2(exit_x, pump.at.y), Vector2(exit_x, road_z - Arrivals.CORNER), Vector2(exit_x + turn, road_z)]
