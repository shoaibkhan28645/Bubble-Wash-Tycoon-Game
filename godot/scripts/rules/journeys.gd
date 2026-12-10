class_name Journeys
extends RefCounted
## Cars getting from one place to the next: into a free bay from the line, on to the next finishing station when
## it's their turn, out to pay and leave (or from the pumps on to a wash lane), and storming off when their patience
## runs out. The web game's src/systems/journeys.ts.

## A car this much nearer the front of a line than the one ahead of it in the list takes its place.
const OVERTAKE := 2.0

var _traffic: Traffic
var _layout: TownLayout
var _till: Till
var _departures: Departures


func _init(traffic: Traffic, layout: TownLayout, till: Till, departures: Departures) -> void:
	_traffic = traffic
	_layout = layout
	_till = till
	_departures = departures


## Every car done at a bay, the tunnel or a finishing station, waiting to move on: [{"car", "from"}].
func _done_cars() -> Array:
	var done := []
	for s: Station in _traffic.bays + _traffic.finishing:
		if s.customer != null and s.customer.state == Car.DONE:
			done.append({"car": s.customer, "from": s})
	var tunnel := _traffic.tunnel
	if tunnel != null and not tunnel.inside.is_empty() and tunnel.inside[0].state == Car.DONE:
		done.append({"car": tunnel.inside[0], "from": tunnel})
	return done


## Of the cars done and waiting for `next`, the one that has waited longest.
func _first_in_line(next: Station) -> Car:
	var first: Car = null
	for d in _done_cars():
		var car: Car = d.car
		if Lanes.next_stop(_traffic.finishing, d.from, car.wants_detail) == next and _way_clear(d.from, next) and (first == null or car.timer > first.timer):
			first = car
	return first


## Held for a car that has waited longer to drive past it (so a station further on isn't taken turn after turn).
func _held_for(station: Station, car: Car) -> bool:
	var stations := _traffic.finishing
	for d in _done_cars():
		var other: Car = d.car
		if other == car or other.timer <= car.timer:
			continue
		var target := Lanes.next_stop(stations, d.from, other.wants_detail)
		var at := stations.find(station)
		if target != null and at > stations.find(d.from) and at < stations.find(target):
			return true
	return false


## The finishing lane runs through every station: a car skipping one can only set off once nobody is in the stations
## on its way.
func _way_clear(from: Station, next: Station) -> bool:
	var stations := _traffic.finishing
	for i in range(stations.find(from) + 1, stations.find(next)):
		if stations[i].customer != null:
			return false
	return true


## After a short pause, go to the next free station, or pay and leave.
func move_on(dt: float, from: Station, car: Car) -> void:
	car.timer += dt
	if car.timer < Data.tuning.cars.leaveDelay:
		return
	if from.def.flow == "forecourt":
		_leave_pump(dt, from, car)
		return
	var lane := _layout.finish_x
	# From a bay or the tunnel: down to the lane across the lot, then along it to the finishing lane.
	var to_lane: Array = []
	if from.def.flow == "lane" or from.def.flow == "conveyor":
		to_lane = [Vector2(from.at.x, _layout.collect_z), Vector2(lane, _layout.collect_z)]
	var next := Lanes.next_stop(_traffic.finishing, from, car.wants_detail)
	# A car that asked for detailing gives it a miss if the garage stays busy (a golden VIP waits: it came for it).
	if next != null and next.kind == "garage" and not car.vip and not car.special and (next.customer != null or _first_in_line(next) != car):
		car.detail_wait += dt
		if car.detail_wait > Data.tuning.cars.detailPatience:
			car.wants_detail = false
			next = Lanes.next_stop(_traffic.finishing, from, false)
	if next != null:
		# Wait here until the next station is free and it's this car's turn.
		if next.customer != null or not _way_clear(from, next) or _first_in_line(next) != car or _held_for(next, car):
			return
		_leave(from, car)
		next.customer = car
		car.station = next
		car.state = Car.ENTERING
		car.progress = 0.0
		car.supplied = false
		var way := to_lane.duplicate()
		way.append(next.at)
		car.follow(way)
		return
	_leave(from, car)
	_till.checkout(car, from)
	car.state = Car.LEAVING
	var exit_z := _layout.exit_z if from.kind == "garage" else _layout.early_exit_z
	var way := to_lane.duplicate()
	way.append(Vector2(lane, exit_z))
	way.append_array(_away_route(exit_z))
	car.follow(way)
	_departures.drive_off(car)


## Fuelled: drive on along the pump lane and up the exit to the road; then on to a wash lane like any arriving car,
## or away (paying at the pump). If every wash lane stays full for a few seconds, it gives the wash a miss and just
## pays for its fuel, so the pumps keep flowing.
func _leave_pump(dt: float, from: Station, car: Car) -> void:
	# Waiting for the driver to come back from the shop.
	if car.shopping:
		drain_patience(car, dt)
		return
	var lane: Station = _traffic.arrivals.wash_lane_for(car.def, car.vip) if car.wants("wash") else null
	if _traffic.forecourt.depart(car, from, lane) != "away":
		return
	_till.checkout(car, from)
	_departures.drive_off(car)


## Out of the lot onto the side street, up it (keeping right) and away along the main road, cutting the corner.
func _away_route(exit_z: float) -> Array:
	var x := _layout.side_street_x + _layout.side_lane
	var z := _layout.road_z + _layout.road_lane
	var c := Arrivals.CORNER
	return [Vector2(x - c, exit_z), Vector2(x, exit_z - c), Vector2(x, z + c), Vector2(x + c, z), Vector2(_layout.leave_x, z)]


func _leave(from: Station, car: Car) -> void:
	if from is Tunnel:
		(from as Tunnel).inside.erase(car)
	elif from.customer == car:
		from.customer = null


func drain_patience(car: Car, dt: float) -> void:
	car.patience -= dt
	if car.patience > 0.0:
		return
	# Its driver is out of the car: they hurry back first, then off it storms.
	if car.away:
		car.recall = true
		return
	# Out of patience: pay for what it got (fuel), honk, storm off in a puff of dust.
	_till.pay_served(car)
	_traffic.forecourt.remove(car)
	if car.shopping:
		_traffic.mart.cancel(car)
	for lane: Station in _traffic.lanes():
		var i := lane.queue.find(car)
		if i < 0:
			continue
		lane.queue.remove_at(i)
		for j in lane.queue.size():
			lane.queue[j].drive_to(Arrivals.slot_of(lane, j, _layout))
	if car.station != null:
		_leave(car.station, car)
	car.station = null
	_till.rate("angry")
	_departures.storm_off(car)


## Keeps a line in the order its cars really are (only the car at the front can drive in).
func _reorder(lane: Station) -> void:
	var front := Arrivals.slot_of(lane, 0, _layout)
	var moved := false
	for i in lane.queue.size() - 1:
		var a: Car = lane.queue[i]
		var b: Car = lane.queue[i + 1]
		if b.position.distance_to(front) + OVERTAKE < a.position.distance_to(front):
			lane.queue[i] = b
			lane.queue[i + 1] = a
			moved = true
	if moved:
		for i in lane.queue.size():
			lane.queue[i].drive_to(Arrivals.slot_of(lane, i, _layout))


## Front car moves into an empty bay or onto the tunnel conveyor; the rest shuffle forward.
func advance_queue(lane: Station) -> void:
	_reorder(lane)
	# The front car drives in only once it's off the road: until then it keeps its place in line.
	if not lane.is_idle() or lane.queue.is_empty():
		return
	var head: Car = lane.queue[0]
	if head.state != Car.QUEUED and not Geo.inside(head.position, _layout.lot):
		return
	# Its driver is out stretching their legs (on their way back now): it waits for them.
	if head.away:
		return
	var next: Car = lane.queue.pop_front()
	next.state = Car.ENTERING
	next.station = lane
	if lane is Tunnel:
		next.drive_to((lane as Tunnel).entry)
		(lane as Tunnel).inside.append(next)
	else:
		next.drive_to(lane.at)
		lane.customer = next
	for i in lane.queue.size():
		lane.queue[i].drive_to(Arrivals.slot_of(lane, i, _layout))
