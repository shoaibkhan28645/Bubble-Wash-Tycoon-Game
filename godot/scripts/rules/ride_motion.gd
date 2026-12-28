class_name RideMotion
extends RefCounted
## Where a ride's seats are: the part of the web game's RideView (src/render/models/park.ts) its rules follow. Riders
## walk to the seat as the ride stands (the platter stopped where it stopped, the swan boats back at one another's
## berths), and the big wheel brings each gondola down to the deck in turn. Where the models' parts are comes from
## data/park.json. The scene's own RideView poses the model from this, and does the rest (what only shows).

## The big wheel: how fast it brings the next gondola down to the deck (radians a second, at most), how many times round a
## ride goes, the share of a ride spent speeding up (and slowing down), and how near the bottom is down at the deck.
const WHEEL_SHIFT := 1.4
const WHEEL_TURNS := 2
const WHEEL_EASE := 0.15
const WHEEL_AT_DECK := 0.02
## Each teacup spins the other way, this many times as fast as the platter.
const CUP_SPIN := -2.4

var ride: ParkRide
## Each seat of the model: {"at": Vector3 in its holder, "holder": name, "from": Vector3 (the holder in the ride)}.
var seats: Array[Dictionary] = []
## The parts by name: {"at": Vector3, "in": parent}.
var parts: Dictionary = {}
## Which berth each boat is moored at now: they swap about, coming back.
var berth_of: Array[int] = []
## The boats' homes in the model (a berth each).
var berths: Array[Vector3] = []
## The big wheel's turn (radians, anticlockwise seen from the front), and each gondola's angle round it.
var wheel_turn := 0.0
var gondolas: Array[float] = []
## A track ride's track, and its cars or logs: how far along it from the station's middle each is when parked.
var track: ParkTrack = null
var offsets: Array[float] = []
var _per := 1
var _wheel_from := 0.0
var _phase := ParkRide.LOADING
## The order the boats set off in (berths, outermost first, a lane in turn), and the berth each comes back to.
var _out: Array[int] = []
var _back: Array[int] = []
var _sailed := false


func _init(of: ParkRide) -> void:
	ride = of
	var kind: String = ride.def.model
	var found: Dictionary = Data.park().models.get(ride.id, {})
	for name: String in found:
		parts[name] = {"at": Vector3(found[name].at[0], found[name].at[1], found[name].at[2]), "in": found[name].in}
	while parts.has("%s_seat%d" % [kind, seats.size()]):
		var seat: Dictionary = parts["%s_seat%d" % [kind, seats.size()]]
		var from := Vector3.ZERO
		var name: String = seat.in
		while name != "" and name != kind:
			from += parts[name].at
			name = parts[name].in
		seats.append({"at": seat.at, "holder": seat.in, "from": from})
	for i in 99:
		if not parts.has("%s_boat%d" % [kind, i]):
			break
		berths.append(parts["%s_boat%d" % [kind, i]].at)
		berth_of.append(i)
	if not berths.is_empty():
		_plan_berths()
	for i in 99:
		if not parts.has("%s_gondola%d" % [kind, i]):
			break
		var at: Vector3 = parts["%s_gondola%d" % [kind, i]].at
		gondolas.append(atan2(at.y, at.x))
	if not gondolas.is_empty():
		_per = maxi(1, roundi(float(seats.size()) / gondolas.size()))
	if ride.def.has("track"):
		track = ParkTrack.new(ride.id)
		for part: String in ["car", "log"]:
			for i in 99:
				if not parts.has("%s_%s%d" % [kind, part, i]):
					break
				offsets.append(parts["%s_%s%d" % [kind, part, i]].at.x)
	# The ride's logic follows the seats where the model has them (cups spin, boats swap berths); a dark ride's are inside
	# its door; the big wheel's riders get on and off at the deck, into whichever gondola is down there.
	if ride.def.get("inside", false):
		ride.seat_at = func(_i: int) -> Vector2: return ride.steps
	elif not gondolas.is_empty():
		ride.seat_at = func(_i: int) -> Vector2: return ride.at
		ride.ready = at_deck
	elif seats.size() >= int(ride.def.seats):
		ride.seat_at = seat_point


## Whether seat `i`'s gondola is down at the deck.
func at_deck(i: int) -> bool:
	var g := floori(float(i) / _per)
	return g < gondolas.size() and absf(turn_by(wheel_turn, down(gondolas[g]))) < WHEEL_AT_DECK


## Where seat `i` is on the ground, as the ride stands.
func seat_point(i: int) -> Vector2:
	if i >= seats.size():
		return ride.at
	var seat := seats[i]
	var p: Vector3 = seat.from + seat.at
	if track != null:
		p = track.frame(offsets[_number(seat.holder)]) * seat.at
		return Vector2(p.x, p.z)
	if not berths.is_empty():
		p = berths[berth_of[_number(seat.holder)]] + seat.at
	elif seat.holder.contains("_cup"):
		p = (seat.from + seat.at.rotated(Vector3.UP, ride.angle * CUP_SPIN)).rotated(Vector3.UP, ride.angle)
	elif ride.def.board == "ring":
		p = p.rotated(Vector3.UP, ride.angle)
	return ride.at + Vector2(p.x, p.z)


## The number at the end of a part's name ("pk_boats_boat2": 2).
static func _number(name: String) -> int:
	return int(name.right(name.length() - name.rstrip("0123456789").length()))


func update(dt: float) -> void:
	if not gondolas.is_empty() and dt > 0.0:
		_turn_wheel(dt)
	if berths.is_empty():
		return
	if ride.phase == ParkRide.RUNNING:
		_sailed = true
	elif _sailed:
		# Back in: each boat stays where it moored.
		_sailed = false
		var after := berth_of.duplicate()
		for k in _out.size():
			after[berth_of.find(_out[k])] = _back[k]
		berth_of = after


## The big wheel: while it loads (or unloads) it brings each gondola in turn down to the deck and stops there for its
## riders; a ride takes it round twice, easing up to speed and back down.
func _turn_wheel(dt: float) -> void:
	if ride.phase == ParkRide.RUNNING:
		if _phase != ParkRide.RUNNING:
			_wheel_from = wheel_turn
		wheel_turn = _wheel_from - WHEEL_TURNS * TAU * eased(minf(1.0, ride.time / ride.cycle), WHEEL_EASE)
	else:
		# The gondola wanted at the deck: the next one with a seat to fill, or the next with riders to let off.
		var seat := -1
		for i in ride.seats.size():
			var v: ParkCrowd.Visitor = ride.seats[i]
			if (v == null or v.step == ParkCrowd.BOARDING) if ride.phase == ParkRide.LOADING else (v != null and v.step == ParkCrowd.SEATED):
				seat = i
				break
		var g := floori(float(seat) / _per)
		if seat >= 0 and g < gondolas.size():
			var left := turn_by(wheel_turn, down(gondolas[g]))
			wheel_turn += signf(left) * minf(absf(left), minf(WHEEL_SHIFT, absf(left) * 4.0 + 0.05) * dt)
	_phase = ride.phase


## The boats' order: the outer ones go first, a lane each in turn, then the inner ones; the first back in a lane takes its
## inner berth, so nobody passes through a boat still moored.
func _plan_berths() -> void:
	var lanes := [1.0, -1.0].map(func(side: float) -> Array:
		var lane := range(berths.size()).filter(func(b: int) -> bool: return signf(berths[b].z) == side)
		lane.sort_custom(func(a: int, b: int) -> bool: return berths[a].x > berths[b].x)
		return lane)
	for k in maxi(lanes[0].size(), lanes[1].size()):
		for lane: Array in lanes:
			if k < lane.size():
				_out.append(lane[k])
				_back.append(lane[lane.size() - 1 - k])


## The boats' trips for a ride: [{"boat", "berth" (it sets off from), "to" (it comes back to), "order"}].
func trips() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for k in _out.size():
		out.append({"boat": berth_of.find(_out[k]), "berth": _out[k], "to": _back[k], "order": k})
	return out


## How far through a ride (0..1) at `t` (0..1) that speeds up steadily over the first `ease` of it, and slows down over
## the last.
static func eased(t: float, ease_share: float) -> float:
	var total := 1.0 - ease_share
	if t < ease_share:
		return (t * t) / (2.0 * ease_share) / total
	if t <= 1.0 - ease_share:
		return (t - ease_share / 2.0) / total
	return (total - ((1.0 - t) * (1.0 - t)) / (2.0 * ease_share)) / total


## The big wheel's turn (radians) that brings the gondola at `angle` down to the bottom.
static func down(angle: float) -> float:
	return -PI / 2.0 - angle


## The shorter way round from turn `from` to turn `to` (radians, -PI..PI).
static func turn_by(from: float, to: float) -> float:
	var d := fmod(to - from, TAU)
	return d - TAU if d > PI else d + TAU if d < -PI else d
