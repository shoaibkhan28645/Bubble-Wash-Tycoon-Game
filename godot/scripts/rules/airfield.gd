class_name Airfield
extends RefCounted
## Every flight at the airport, and who may use the runway and the taxiway when (the web game's src/systems/airport.ts
## Airfield). One runway is shared by landings and take-offs, and one taxiway by planes coming and going: nothing moves
## onto either while it's taken.

var flights: Array[AirFlight] = []
## Fog: no new arrivals are sent for while it's down (planes already coming in still land).
var paused := false
## (gate: String) -> Dictionary: the terms of the next arrival (the tower's card: {"kind", "fare", "cases", "clock"} and
## maybe "livery"), or {}; asked as each is sent for.
var terms := Callable()
## Flights that have come so far (the first has a longer clock).
var arrivals := 0
## Departures take off from the second runway (round the first's west end), leaving the first to the landings:
## arrivals no longer wait for planes lining up or taking off, nor they for arrivals.
var runway2 := false
## (flight: AirFlight) -> void, each.
var on_touchdown := Callable()
var on_parked := Callable()
var on_pushback := Callable()
var on_airborne := Callable()
var on_gone := Callable()

var _map: Dictionary
var _rules: Dictionary
var _liveries: int
var _rand: Callable
## Gates open for planes, by key, in the order they opened: seconds until each empty one's next plane is sent for.
var _gap := {}
## Gates (stands) whose planes come only when called for (Mogul Air's own, the private jets'), and those called.
var _manual := {}
var _called := {}
var _stands := {}
var _next_id := 1
var _last_livery := -1


func _init(map: Dictionary, rules: Dictionary, liveries: int, rand: Callable = randf) -> void:
	_map = map
	_rules = rules
	_liveries = liveries
	_rand = rand


## A gate's spot, or a stand's (as a gate's: what a gate has that it hasn't is its marshal's spot, or its door's), or {}.
func spot_of(gate: String) -> Dictionary:
	if _map.gates.has(gate):
		return _map.gates[gate]
	if not _map.stands.has(gate):
		return {}
	if not _stands.has(gate):
		var stand: Dictionary = _map.stands[gate]
		var at: Dictionary = stand.marshal
		var door: Dictionary = stand.get("planeDoor", at)
		_stands[gate] = {"x": stand.x, "noseZ": stand.noseZ, "plane": stand.get("plane", "prop"), "marshal": at, "door": at, "podium": at, "truck": at, "fuelSpot": at, "stairsFoot": door, "planeDoor": door, "hold": at, "lounge": {"minX": at.x, "maxX": at.x, "minZ": at.z, "maxZ": at.z}}
	return _stands[gate]


## Calls for a plane to a manual stand: it's sent as soon as the runway's free (and the fog's lifted).
func call_plane(gate: String) -> void:
	if _manual.has(gate):
		_called[gate] = true


## Whether a plane's been called for a stand and not sent yet.
func calling(gate: String) -> bool:
	return _called.has(gate)


## Opens a gate (or a stand) for planes; a `manual` one's come only when called for.
func open_gate(gate: String, wait := 0.0, manual := false) -> void:
	if _gap.has(gate) or spot_of(gate).is_empty():
		return
	_gap[gate] = wait
	if manual:
		_manual[gate] = true


## The plane at (or on its way to) a gate, or null.
func at(gate: String) -> AirFlight:
	for f in flights:
		if f.gate == gate and f.here():
			return f
	return null


## The plane parked at a gate, or null.
func parked_at(gate: String) -> AirFlight:
	var flight := at(gate)
	return flight if flight != null and flight.phase == AirFlight.PARKED else null


## Sends for a plane for `gate` (nearly down already if `approach` is given).
func send(gate: String, approach := 0.0) -> AirFlight:
	var spot := spot_of(gate)
	if spot.is_empty() or at(gate) != null:
		return null
	var card: Dictionary = terms.call(gate) if terms.is_valid() and not _manual.has(gate) else {}
	var livery: int = card.livery if card.has("livery") else int(_rand.call() * _liveries)
	if not card.has("livery") and livery == _last_livery:
		livery = (livery + 1) % _liveries
	_last_livery = livery
	var clock: float = (_rules.flight.firstClock if arrivals == 0 else _rules.planes[AirFlight.plane_at(spot)].clock) * card.get("clock", 1.0)
	var flight := AirFlight.new(_next_id, gate, spot, livery, _map, _rules, clock)
	_next_id += 1
	flight.card = card
	flight.start_at(approach)
	arrivals += 1
	flights.append(flight)
	return flight


## Puts a plane on a stand that's empty, parked there already (no flight in): the Sky Queen as she's rolled out.
func park(gate: String) -> AirFlight:
	var spot := spot_of(gate)
	if spot.is_empty() or flights.any(func(f: AirFlight) -> bool: return f.gate == gate):
		return null
	var flight := AirFlight.new(_next_id, gate, spot, 0, _map, _rules, _rules.planes[AirFlight.plane_at(spot)].clock)
	_next_id += 1
	flight.park_now()
	flights.append(flight)
	_called.erase(gate)
	on_parked.call(flight)
	return flight


func _length(f: AirFlight) -> float:
	return _rules.planes[f.kind].length


## The planes still out on the taxiway on their way to the runway (backing onto it, taxiing, holding, turning onto the
## runway).
func _departing(f: AirFlight) -> bool:
	if f.phase == AirFlight.PUSHBACK or f.phase == AirFlight.TAXI_OUT or f.phase == AirFlight.HOLD:
		return true
	return f.phase == AirFlight.LINEUP and f.z > _map.taxiway.z - _map.taxiway.half - _length(f) / 2.0


## Where a plane is along the taxiway (one backing off its stand counts from the end of its push).
static func _along(f: AirFlight) -> float:
	return f.spot.x + 6.0 if f.phase == AirFlight.PUSHBACK else f.x


## Whether a plane sent for `gate` now would find its way in clear: nothing backing out east of the stand (it'd be
## taxiing past as the arrival came), nothing taxiing out that'd still be across its link when it comes off the runway,
## and the queue for the runway (everything on its way out, each stopped behind the one ahead, the first at the hold)
## ending short of the stand's turn.
func way_in_clear(gate: String) -> bool:
	var spot := spot_of(gate)
	var plane: Dictionary = _rules.planes[AirFlight.plane_at(spot)]
	var length: float = plane.length
	var link := AirFlight.exit_for(_map, spot.x)
	var out: Array[AirFlight] = flights.filter(_departing)
	_by(out, func(f: AirFlight) -> float: return f.x)
	# (How soon it'd be down its link at the taxiway: down the approach, along the runway and up the link.)
	var eta: float = _rules.flight.approachSeconds + 4.0
	var stop := -INF
	var before := 0.0
	for f in out:
		var own := _length(f)
		if f.phase == AirFlight.PUSHBACK and f.spot.x + 6.0 + (own + length) / 2.0 + 4.0 > spot.x:
			return false
		stop = minf(f.x, AirFlight.hold_for(_map, _rules, f.kind, runway2)) if stop == -INF else stop + (before + own) / 2.0 + 3.0
		before = own
		# (Its tail clear of where the arrival turns in, wingtips and all.)
		if stop + own / 2.0 > spot.x - plane.span / 2.0 - _rules.flight.wingClear:
			return false
		# Taxiing out past where it'll come off the runway: it has to be clear of the link by the time the arrival's there
		# (and not stop across it, queued for the runway).
		var reach := (own + length) / 2.0 + 4.0
		var x := _along(f)
		if f.phase != AirFlight.HOLD and x + reach > link:
			if stop + reach > link or f.phase == AirFlight.PUSHBACK or (x + reach - link) / _rules.flight.taxiSpeed > eta - 3.0:
				return false
	return true


## Sorts by a number, keeping the order of equals (JavaScript's sort does; Godot's doesn't).
static func _by(list: Array[AirFlight], key: Callable) -> void:
	for i in range(1, list.size()):
		var f := list[i]
		var k: float = key.call(f)
		var j := i - 1
		while j >= 0 and key.call(list[j]) > k:
			list[j + 1] = list[j]
			j -= 1
		list[j + 1] = f


## Whether an open gate's waiting for a plane: nothing at it or on its way (a manual one only once it's been called for).
func _wants(gate: String) -> bool:
	return (not _manual.has(gate) or _called.has(gate)) and at(gate) == null


## The open gate (or called stand) that's waited longest for a plane, if it's waited a good while and its way in's
## blocked ("" if none).
func starving() -> String:
	var worst := ""
	for gate: String in _gap:
		if _wants(gate) and _gap[gate] < -_rules.flight.starveSeconds and (worst == "" or _gap[gate] < _gap[worst]):
			worst = gate
	return worst if worst != "" and not way_in_clear(worst) else ""


## Whether a cleared plane may back off its stand now: no arrival in its way, at most two others already out on their way
## (backing off their stands or taxiing), and every one of them west of its stretch of the taxiway (heading away; one
## further east would come through it); and no gate kept waiting too long for a plane whose way in the queue for the
## runway blocks.
func _may_push(plane: AirFlight) -> bool:
	# (A gate that's waited too long for a plane gets the taxiway cleared for it first.)
	if not paused and starving() != "":
		return false
	var out := 0
	for f in flights:
		if f == plane:
			continue
		if _in_the_way(f, plane):
			return false
		if not _departing(f):
			continue
		# (Another backing off its stand is fine if it's well west: it'll be gone ahead of this one. One still far to the
		# east is too: it can't get here before this one's out on the taxiway, and then it waits behind it.)
		var where := _along(f)
		var room := (_length(f) + _length(plane)) / 2.0 + 2.0
		var ahead: float = _rules.flight.clearAhead
		var far: float = plane.spot.x + 6.0 + room + (ahead if f.phase == AirFlight.TAXI_OUT else ahead / 2.0 if f.phase == AirFlight.PUSHBACK else 0.0)
		out += 1
		if out > 2 or (where > plane.spot.x - room and where < far):
			return false
	return true


## Where a plane taxiing out has to stop: short of the tail of whatever's ahead of it (west) on the taxiway.
func _stop_at(plane: AirFlight) -> float:
	var taxiway: Dictionary = _map.taxiway
	var stop := -INF
	for f in flights:
		if f == plane or f.y > 1.0:
			continue
		var other := _length(f)
		# (One backing off its stand ahead counts from the start, at the end of its push: it's on its way out.)
		var x := _along(f)
		if x >= plane.x:
			continue
		# Still over the taxiway (an arrival not yet turned off it, a departure not yet onto the runway).
		if f.phase != AirFlight.PUSHBACK and absf(f.z - taxiway.z) > taxiway.half + other / 2.0:
			continue
		stop = maxf(stop, x + (_length(plane) + other) / 2.0 + 3.0)
	return stop


## Whether an arrival is in the way of `plane` backing off its stand. Everything on the taxiway heads west, so an
## arrival's only in the way if it'll still pass along the stretch the plane backs onto (taxiing west from its link to its
## own stand), it's yet to come off the runway by a link on the plane's way out, or it's turning in at a stand on that way
## with its tail still out on the taxiway. (Arrivals bound elsewhere, a stand east of it or one west of it once they're
## past, let it go.)
func _in_the_way(arrival: AirFlight, plane: AirFlight) -> bool:
	if arrival == plane or arrival.phase > AirFlight.TAXI_IN:
		return false
	var f: Dictionary = _rules.flight
	var length := _length(arrival)
	var room := (length + _length(plane)) / 2.0 + 2.0
	var west: float = plane.spot.x - room
	var east: float = plane.spot.x + 6.0 + room
	var north: float = arrival.z - _map.taxiway.z
	if arrival.phase == AirFlight.TAXI_IN and north > 2.0:
		# Turning in: in the way while it's turning in beside the plane, or its tail's still out on the plane's way.
		return (arrival.spot.x > west and arrival.spot.x < east) or (arrival.spot.x < east and north < length / 2.0 + _map.taxiway.half + 2.0)
	var link := arrival.exit_x()
	var from := arrival.x if arrival.phase == AirFlight.TAXI_IN else link
	if minf(from, arrival.spot.x) < east and maxf(from, arrival.spot.x) > west:
		return true
	# Still to come off the runway: in the way if it'll join the taxiway somewhere along the plane's way out, unless it'll
	# be up its link and away west before the plane's even backed off its stand (then the plane just follows it along).
	if arrival.phase == AirFlight.TAXI_IN or link >= east or link <= _map.links.entry:
		return false
	var eta: float = (1.0 - arrival.approach) * f.approachSeconds + 4.5 if arrival.phase == AirFlight.APPROACH else maxf(0.0, link - arrival.x) / 10.0 + 1.5
	return eta + 3.0 > 6.0 + maxf(0.0, plane.spot.x + 6.0 - link) / f.taxiSpeed


## How long a cleared plane has waited to go (a stand's waits its yield longer before it's at the head of the queue).
func _waited(f: AirFlight) -> float:
	return f.cleared_for - (0.0 if _map.gates.has(f.gate) else float(_rules.flight.standYield))


func _any(phases: Array) -> bool:
	for f in flights:
		if phases.has(f.phase):
			return true
	return false


## The first may be landed on now: one at a time down the approach, never while a plane's on the runway or waiting to
## take it. (With the second runway taking the departures, the next may start down the approach as soon as the one before
## is well into its rollout: it'll be off the runway before the next touches down.)
func _may_land() -> bool:
	if not runway2:
		return not _any([AirFlight.APPROACH, AirFlight.ROLLOUT, AirFlight.HOLD, AirFlight.LINEUP, AirFlight.TAKEOFF])
	for f in flights:
		if f.phase == AirFlight.APPROACH or (f.phase == AirFlight.ROLLOUT and f.travelled <= _rules.runway2.rolloutGap):
			return false
	return true


func update(dt: float) -> void:
	# New arrivals, only to a stand whose way in is clear (everything on its way out is west of it, taxiing away, or will
	# be past its link in time). The gates first (their passengers are waiting), whichever's waited longest; a stand's
	# plane (called for, or a freighter) when no gate's is ready.
	var pick := ""
	var longest := -INF
	for gate: String in _gap:
		if paused or not _wants(gate):
			continue
		var left: float = _gap[gate] - dt
		_gap[gate] = left
		var waited := -left + (1e6 if _map.gates.has(gate) else 0.0)
		if left <= 0.0 and waited > longest and way_in_clear(gate):
			pick = gate
			longest = waited
	if pick != "" and _may_land():
		send(pick)
		_called.erase(pick)
		_gap[pick] = _rules.flight.gapSeconds
	# Whichever cleared plane can go first goes, the longest-waiting first; but one that's waited a good while goes before
	# anyone else (nobody's kept on a stand while planes elsewhere come and go).
	var cleared: Array[AirFlight] = flights.filter(func(f: AirFlight) -> bool: return f.phase == AirFlight.PARKED and f.cleared)
	_by(cleared, func(f: AirFlight) -> float: return -_waited(f))
	if not cleared.is_empty() and _waited(cleared[0]) > _rules.flight.priorityWait:
		cleared.resize(1)
	var first: AirFlight = null
	for f in cleared:
		if _may_push(f):
			first = f
			break
	for flight: AirFlight in flights.duplicate():
		var line_up := false
		var stop := -INF
		if flight.phase == AirFlight.TAXI_OUT:
			stop = _stop_at(flight)
		elif flight.phase == AirFlight.HOLD:
			# (Round to the second runway, one at a time; else onto the first once nothing's landing or taking off.)
			line_up = not _any([AirFlight.LINEUP] if runway2 else [AirFlight.APPROACH, AirFlight.ROLLOUT, AirFlight.LINEUP, AirFlight.TAKEOFF])
		match flight.update(dt, flight == first, line_up, stop, runway2):
			AirFlight.TOUCHDOWN:
				on_touchdown.call(flight)
			AirFlight.AT_STAND:
				on_parked.call(flight)
			AirFlight.PUSHED:
				_gap[flight.gate] = _rules.flight.gapSeconds
				on_pushback.call(flight)
			AirFlight.AIRBORNE:
				on_airborne.call(flight)
			AirFlight.GONE:
				flights.erase(flight)
				on_gone.call(flight)


## Where the hero (or the ramp dispatcher) stands to open a gate for boarding: beside its podium on the door's side, clear
## of the podium, the wall and the lounge's first row of seats.
static func podium_front(spot: Dictionary) -> Vector2:
	return Vector2(spot.podium.x - 1.2, spot.podium.z + 0.05)
