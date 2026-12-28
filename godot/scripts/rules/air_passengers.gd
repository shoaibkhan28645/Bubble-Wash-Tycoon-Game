class_name AirPassengers
extends RefCounted
## An airport's passengers (the web game's src/systems/passengers.ts): set down by taxi, they line up at the check-in
## desk, are checked in (by the hero behind the desk, later the check-in agent) and given a gate, wait in its lounge, and
## once its gate's open walk out across the apron and up the stairs into the plane (or along the jet bridge into a jet).
## Someone who waits too long in line gives up and goes home. Once the terminal has them, some stop at the café on the
## way, everyone for the wing's gate goes through the security lane, and some of those shop at duty-free. Where each one
## is and what they're doing: the scene draws them, the airport's rules pay.

enum { QUEUE, TO_COUNTER, COUNTER, TO_LOUNGE, LOUNGE, BOARDING, LEAVING }
## How far in front of a seat someone stands to sit down or get up (metres).
const SEAT_STEP := 0.62
## The terminal's counters a passenger may stop at on the way to the gate; those that screen them always take them (the
## wing's lane, and the pier's once it's open).
const COUNTERS := ["cafe", "security", "pierSecurity", "dutyfree"]
const LANES := ["security", "pierSecurity"]
## How long someone stands at a shop with nobody serving before giving up on it (seconds).
const SHOP_PATIENCE := 18.0
## People standing in a lounge with no seats yet: this many across.
const STANDING_ACROSS := 6
## A step of someone's way that doesn't say how high it is.
const SAME_HEIGHT := -100.0


class Passenger:
	extends RefCounted
	var state := QUEUE
	var at: Vector2
	## How high they are (up the stairs to the plane's door), and which way they face.
	var up := 0.0
	var heading := 0.0
	var seated := false
	## Metres a second really covered this frame (the scene picks the walk from it).
	var ground_speed := 0.0
	## Where they're walking, next first: (x, height or SAME_HEIGHT, z).
	var path: Array[Vector3] = []
	var patience: float
	var patience_max: float
	## Their gate, once checked in ("" before), and their place in its lounge.
	var gate := ""
	var spot := -1
	## The flight they're walking out to.
	var flight: AirFlight = null
	## Where they'll stop on the way to their gate, next first; the counter they're at, or walking to ("" for none).
	var plan: Array[String] = []
	var counter := ""
	## Seconds stood at a shop with nobody serving.
	var shop_wait := 0.0
	## Checked in by the hero (not the agent).
	var manual := false
	## Done with: boarded, or gone home.
	var gone := false

	func _init(where: Vector2, waits: float) -> void:
		at = where
		patience = waits
		patience_max = waits

	func moving() -> bool:
		return not path.is_empty()

	## Walks on along their way; true the moment they get to its end.
	func walk(dt: float, speed: float) -> bool:
		var left := speed * dt
		ground_speed = speed if not path.is_empty() else 0.0
		while left > 0.0 and not path.is_empty():
			var next := path[0]
			var d := Vector2(next.x, next.z) - at
			var far := d.length()
			if far > 0.01:
				heading = Geo.heading(d)
			if far <= left:
				at = Vector2(next.x, next.z)
				if next.y != SAME_HEIGHT:
					up = next.y
				left -= far
				path.pop_front()
				if path.is_empty():
					return true
			else:
				var k := left / far
				at += d * k
				if next.y != SAME_HEIGHT:
					up += (next.y - up) * k
				left = 0.0
		return false


## A counter's line: its spots (the window first), who's in it, and how far the one at the window has got.
class Counter:
	extends RefCounted
	var spots: Array[Vector2] = []
	var line: Array[Passenger] = []
	var progress := 0.0


var all: Array[Passenger] = []
## The line at the desk, front first, and how far the passenger at the window is through checking in (0..1).
var line: Array[Passenger] = []
var progress := 0.0
## The lounges' seats, once they're bought (gate -> their spots): people sit; before that ({}) they stand.
var seats := {}
var counters := {}
## Which shops are open.
var open := {"cafe": false, "dutyfree": false}
## The gates whose passengers go through security first (the wing's gate, once it's built).
var screened: Array[String] = []
## The pier's own security lane is open (its gates' passengers queue there).
var pier_lane := false
## The gates that are built, in order.
var gates: Array[String] = []
## (gate) -> float: how much quicker a gate boards (its speed upgrade).
var gate_speed := func(_gate: String) -> float: return 1.0
## (from: Vector2, to: Vector2) -> Array[Vector2]: the way round what's solid (its waypoints, not `from`).
var way := func(_from: Vector2, to: Vector2) -> Array[Vector2]: return [to]
## (passenger) checked in: their ticket's paid for; (passenger, counter, by the hero) served; (passenger) gave up;
## (passenger, flight) aboard.
var on_checked_in := Callable()
var on_served := Callable()
var on_gave_up := Callable()
var on_boarded := Callable()
var _map: Dictionary
var _rules: Dictionary
var _airfield: Airfield
var _rand: Callable
var _queue: Array[Vector2] = []
var _desk_exit: Vector2
var _board_in := {}


func _init(map: Dictionary, rules: Dictionary, airfield: Airfield, rand: Callable = randf) -> void:
	_map = map
	_rules = rules
	_airfield = airfield
	_rand = rand
	_queue.assign(map.desk.queue.map(Geo.point))
	_desk_exit = Geo.point(map.desk.leave[0])
	for id: String in COUNTERS:
		var counter := Counter.new()
		var spot: Dictionary = map.get(id, {})
		if spot.has("arch"):
			counter.spots.append(Geo.point(spot.arch))
		counter.spots.append_array(spot.get("queue", []).map(Geo.point))
		counters[id] = counter


## Every lounge's seats, in the order they're taken (airport.json).
static func seat_spots() -> Dictionary:
	var out := {}
	for gate: String in Data.airport().seats:
		out[gate] = Data.airport().seats[gate].map(func(p: Array) -> Vector2: return Vector2(p[0], p[1]))
	return out


## How many seats a gate's plane has.
func seats_at(gate: String) -> int:
	return int(_rules.planes[AirFlight.plane_at(_map.gates.get(gate, {}))].seats)


static func _steps(points: Array) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p: Vector2 in points:
		out.append(Vector3(p.x, SAME_HEIGHT, p.y))
	return out


## A walk in stages: straight through `lead`, then the way round what's solid to `to`.
func _walk_to(p: Passenger, to: Vector2, lead: Array[Vector2] = []) -> void:
	p.path = _steps(lead)
	p.path.append_array(_steps(way.call(lead.back() if not lead.is_empty() else p.at, to)))


func line_has_room() -> bool:
	return line.size() < _queue.size()


## Seats still unsold for a gate's next departure.
func room(gate: String) -> int:
	var flight := _airfield.at(gate)
	# (A plane that's cleared is as good as gone: its passengers aren't in the next one's way.)
	var taken := flight.boarded if flight != null and not flight.cleared else 0
	for p in all:
		if p.gate == gate:
			taken += 1
	return seats_at(gate) - taken


## Whether anyone can be checked in at all (a gate with a seat left).
func room_anywhere() -> bool:
	for gate in gates:
		if room(gate) > 0:
			return true
	return false


## How many are waiting (or on their way to wait, at a shop or through security) for a gate.
func waiting_for(gate: String) -> int:
	var n := 0
	for p in all:
		if p.gate == gate and p.state >= TO_COUNTER and p.state <= LOUNGE:
			n += 1
	return n


func _patience(bonus: float) -> float:
	return _rules.passengers.patience * (1.0 + bonus)


## Someone new at `where` (a taxi's door), heading for the end of the line. False if the line's full.
func spawn(where: Vector2, patience_bonus: float, in_line := false) -> bool:
	if not line_has_room():
		return false
	var p := Passenger.new(where, _patience(patience_bonus))
	all.append(p)
	line.append(p)
	var spot := _queue[line.size() - 1]
	if in_line:
		p.at = spot
	else:
		_walk_to(p, spot)
	return true


## Whether someone checked in already (at the shuttle station) can come in now: a seat left somewhere, and room on
## security's line.
func can_arrive() -> bool:
	return room_anywhere() and (_lane_room("security") or _lane_room("pierSecurity"))


## Someone who checked in at the shuttle station: they skip the desk's line and go straight on through security (and the
## shops) to their gate, their ticket sold. False if they can't come in yet.
func arrive(where: Vector2, patience_bonus: float) -> bool:
	if not can_arrive():
		return false
	var gate := _pick_gate()
	if gate == "" or (screened.has(gate) and not _lane_room(_lane_for(gate))):
		return false
	var p := Passenger.new(where, _patience(patience_bonus))
	all.append(p)
	_book(p, gate)
	_onward(p)
	on_checked_in.call(p)
	return true


## Gives someone a gate, a place in its lounge and their stops on the way.
func _book(p: Passenger, gate: String) -> void:
	# (The lowest place nobody has: theirs isn't taken yet.)
	var taken := {}
	for other in all:
		if other.gate == gate:
			taken[other.spot] = true
	p.gate = gate
	p.spot = 0
	while taken.has(p.spot):
		p.spot += 1
	p.plan = _plan_for(gate)


## The gate a new passenger gets: one with a plane boarding first (to fill it), then the emptiest lounge.
func _pick_gate() -> String:
	var best := ""
	var best_score := -INF
	for gate in gates:
		var left := room(gate)
		if left <= 0:
			continue
		var flight := _airfield.parked_at(gate)
		var score := float(left - seats_at(gate))
		if flight != null:
			score += (0.0 if flight.cleared else 100.0) + (100.0 if flight.boarding else 0.0)
		if score > best_score:
			best_score = score
			best = gate
	return best


## Someone's place in a gate's lounge: a seat, or (no seats yet) a standing place in a grid, front row first.
func _spot_at(gate: String, i: int) -> Vector2:
	if not seats.is_empty():
		return seats[gate][i % seats[gate].size()]
	var lounge: Dictionary = _map.gates[gate].lounge
	return Vector2(lounge.minX + 0.9 + ((i % STANDING_ACROSS) * (lounge.maxX - lounge.minX - 1.8)) / (STANDING_ACROSS - 1), lounge.minZ + 0.9 + (i / STANDING_ACROSS) * 1.25)


## Seats have just gone in: everyone waiting finds one.
func reseat() -> void:
	for p in all:
		if p.state == LOUNGE and p.gate != "":
			_to_lounge(p)


## The security lane a gate's passengers go through: the pier's for its gates once it's open, else the wing's.
func _lane_for(gate: String) -> String:
	return "pierSecurity" if pier_lane and _map.get("pierSecurity", {}).get("gates", []).has(gate) else "security"


func _lane_room(id: String) -> bool:
	var lane: Counter = counters[id]
	return lane.spots.is_empty() or lane.line.size() < lane.spots.size()


## Where someone just checked in for `gate` stops on the way: maybe the café, security (the wing's gate), maybe duty-free
## (it's in the wing, beyond its lane).
func _plan_for(gate: String) -> Array[String]:
	var plan: Array[String] = []
	if open.cafe and _rand.call() < _rules.shops.cafe.share:
		plan.append("cafe")
	if screened.has(gate):
		var lane := _lane_for(gate)
		plan.append(lane)
		if lane == "security" and open.dutyfree and _rand.call() < _rules.shops.dutyfree.share:
			plan.append("dutyfree")
	return plan


func _boarding_at(gate: String) -> bool:
	var flight := _airfield.parked_at(gate)
	return flight != null and flight.boarding


## On to the next stop: the next counter on their way that has room (security always takes them; a shop whose line's full
## is skipped, as is any shop once their gate's boarding), else their lounge.
func _onward(p: Passenger, lead: Array[Vector2] = []) -> void:
	p.counter = ""
	p.shop_wait = 0.0
	while not p.plan.is_empty():
		var id: String = p.plan.pop_front()
		var counter: Counter = counters[id]
		if not LANES.has(id) and (counter.line.size() >= counter.spots.size() or _boarding_at(p.gate)):
			continue
		if counter.spots.is_empty():
			continue
		p.counter = id
		p.state = TO_COUNTER
		counter.line.append(p)
		_walk_to(p, counter.spots[mini(counter.line.size(), counter.spots.size()) - 1], lead)
		return
	_to_lounge(p, lead)


## Off a counter's line (served, or given up on it), and the line shuffles up.
func _leave_counter(p: Passenger) -> void:
	if p.counter == "":
		return
	var counter: Counter = counters[p.counter]
	var i := counter.line.find(p)
	if i >= 0:
		counter.line.remove_at(i)
	if i == 0:
		counter.progress = 0.0


func _to_lounge(p: Passenger, lead: Array[Vector2] = []) -> void:
	var spot := _spot_at(p.gate, p.spot)
	p.state = TO_LOUNGE
	# Off a seat first, if they were sitting.
	if p.seated:
		lead = [p.at + Vector2(0.0, SEAT_STEP)]
	p.seated = false
	if seats.is_empty():
		_walk_to(p, spot, lead)
	else:
		# In front of the seat, then back into it.
		_walk_to(p, spot + Vector2(0.0, SEAT_STEP), lead)
		p.path.append(Vector3(spot.x, SAME_HEIGHT, spot.y))


## A line shuffles up: everyone in it heads for their own spot.
static func _shuffle(people: Array[Passenger], spots: Array[Vector2]) -> void:
	for i in people.size():
		var p := people[i]
		var spot := spots[mini(i, spots.size() - 1)]
		if p.path.is_empty():
			if p.at.distance_to(spot) > 0.05:
				p.path.append(Vector3(spot.x, SAME_HEIGHT, spot.y))
			continue
		var last: Vector3 = p.path.back()
		if last.x != spot.x or last.z != spot.y:
			p.path[-1] = Vector3(spot.x, SAME_HEIGHT, spot.y)


## One step. `service`: how hard the desk is worked and by whom ({"rate": 0 with nobody behind it, "by_player"}); `speed`:
## how much faster everything goes (the boost); `shop_service(id)`: the same as `service` for each shop.
func update(dt: float, service: Dictionary, speed := 1.0, shop_service := func(_id: String) -> Dictionary: return {"rate": 0.0, "by_player": false}) -> void:
	_shuffle(line, _queue)
	# Check-in: the one at the window, if there's a seat to sell.
	var front: Passenger = line[0] if not line.is_empty() else null
	var can_sell := room_anywhere()
	if front != null and not front.moving() and service.rate > 0.0 and can_sell:
		progress += (dt * service.rate * speed) / _rules.checkinSeconds
		if progress >= 1.0:
			progress = 0.0
			line.pop_front()
			front.manual = service.by_player
			_book(front, _pick_gate())
			_onward(front, [_desk_exit])
			on_checked_in.call(front)
	elif front == null or front.moving():
		progress = 0.0
	for id: String in COUNTERS:
		_serve(dt, id, speed, shop_service)
	for gate in gates:
		_board(dt, gate, speed)
	for p: Passenger in all.duplicate():
		_live(p, dt, speed, service.rate, can_sell)
	for gate in gates:
		var flight := _airfield.at(gate)
		if flight != null:
			flight.waiting = waiting_for(gate)


## A counter: its line shuffles up; the one at the window is served (security by itself, a shop by whoever's behind its
## counter); a shop's line gives up on it if nobody comes, or their gate opens.
func _serve(dt: float, id: String, speed: float, shop_service: Callable) -> void:
	var counter: Counter = counters[id]
	var lane := LANES.has(id)
	if counter.line.is_empty() and lane:
		counter.progress = 0.0
		return
	_shuffle(counter.line, counter.spots)
	var front: Passenger = counter.line[0] if not counter.line.is_empty() else null
	var help: Dictionary = {"rate": 1.0, "by_player": false} if lane else shop_service.call(id)
	if front != null and not front.moving() and front.state == COUNTER and help.rate > 0.0:
		counter.progress += (dt * help.rate * speed) / (_rules.security.seconds if lane else _rules.shops[id].seconds)
		if counter.progress >= 1.0:
			counter.progress = 0.0
			_leave_counter(front)
			on_served.call(front, id, help.by_player)
			# (Through the arch and out the far side.)
			var out: Array[Vector2] = []
			if lane:
				out.append(Geo.point(_map[id].exit))
			_onward(front, out)
	elif front == null or front.moving():
		counter.progress = 0.0
	if lane:
		return
	for p: Passenger in counter.line.duplicate():
		if p.state != COUNTER or p.moving():
			continue
		p.shop_wait += 0.0 if help.rate > 0.0 else dt
		if p.shop_wait > SHOP_PATIENCE or _boarding_at(p.gate):
			_leave_counter(p)
			_onward(p)


## Boarding: a gate that's open sends its lounge out to the plane, one after another.
func _board(dt: float, gate: String, speed: float) -> void:
	_board_in[gate] = _board_in.get(gate, 0.0) - dt * speed * gate_speed.call(gate)
	var flight := _airfield.parked_at(gate)
	if flight == null or not flight.boarding or flight.cleared or _board_in[gate] > 0.0 or flight.boarded + flight.walking >= flight.seats:
		return
	var next: Passenger = null
	for p in all:
		if p.gate == gate and p.state == LOUNGE and (next == null or p.spot < next.spot):
			next = p
	if next == null:
		return
	_board_in[gate] = _rules.flight.boardStagger
	next.state = BOARDING
	next.flight = flight
	flight.walking += 1
	next.seated = false
	var spot: Dictionary = _map.gates[gate]
	var kind := AirFlight.plane_at(spot)
	var sill: float = _rules.planes[kind].sill
	var door := Geo.point(spot.door)
	var plane_door := Geo.point(spot.planeDoor)
	# Out of their seat and to the gate's door.
	var off: Array[Vector2] = []
	if not seats.is_empty():
		off.append(next.at + Vector2(0.0, SEAT_STEP))
	_walk_to(next, door + Vector2(0.0, 0.9), off)
	if spot.has("bridge"):
		# Up into the jet bridge's rotunda and along it into the jet.
		next.path.append(Vector3(door.x, 0.0, door.y - 0.2))
		next.path.append(Vector3(spot.bridge.x, sill, spot.bridge.z))
		next.path.append(Vector3(plane_door.x + 0.5, sill, plane_door.y))
	else:
		# Round to the foot of the stairs, up them to the plane's own door height (a wide-body's stair truck climbs three
		# times as high as a prop's air stairs, to its landing 1.2 m from the door), then in.
		var out := door - Vector2(0.0, 0.9)
		var foot := Geo.point(spot.stairsFoot)
		next.path.append(Vector3(out.x, SAME_HEIGHT, out.y))
		next.path.append_array(_steps(way.call(out, foot + Vector2(0.45, 0.0))))
		next.path.append(Vector3(foot.x + 0.1, 0.0, foot.y))
		if kind == "wide":
			next.path.append(Vector3(plane_door.x + 1.25, sill, plane_door.y))
		next.path.append(Vector3(plane_door.x + 0.5, sill, plane_door.y))
	next.path.append(Vector3(plane_door.x - 0.4, sill, plane_door.y))


## One passenger's step: walking, waiting, getting there.
func _live(p: Passenger, dt: float, speed: float, desk_rate: float, can_sell: bool) -> void:
	var arrived := p.walk(dt, _rules.passengers.walkSpeed * (1.15 if p.state == BOARDING else 1.0) * speed)
	if p.state == QUEUE and not p.moving():
		# Waiting in line wears their patience while nobody's behind the desk (hardly at all while the line's moving, and
		# not while every seat's sold: that's not the desk's fault).
		p.heading = PI
		p.patience -= dt * (0.0 if not can_sell else 0.2 if desk_rate > 0.0 else 1.0)
		if p.patience <= 0.0:
			line.erase(p)
			p.state = LEAVING
			_walk_to(p, Vector2(_map.entrance.x + 3.0, _map.roadZ - 3.6))
			on_gave_up.call(p)
	elif not arrived:
		return
	elif p.state == TO_COUNTER:
		p.state = COUNTER
		# Facing the counter: the line runs away from its window.
		var spots: Array[Vector2] = counters[p.counter].spots
		p.heading = Geo.heading(spots[0] - spots[1]) if spots.size() > 1 else PI
	elif p.state == TO_LOUNGE:
		p.state = LOUNGE
		p.seated = not seats.is_empty()
		p.heading = 0.0 if p.seated else PI
	elif p.state == BOARDING:
		p.flight.walking = maxi(0, p.flight.walking - 1)
		p.flight.boarded += 1
		_remove(p)
		on_boarded.call(p, p.flight)
	elif p.state == LEAVING:
		_remove(p)


func _remove(p: Passenger) -> void:
	_leave_counter(p)
	p.gone = true
	all.erase(p)
