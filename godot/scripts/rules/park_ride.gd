class_name ParkRide
extends RefCounted
## A ride in the park: seats, a line, and a round of loading, running and unloading. Riders step on one by one, each
## walking round the platform to a free seat, and it goes round when every seat is taken (after a moment), or as soon as
## someone pulls its lever (the hero, or a ride operator who won't keep the first rider waiting long). A lever pulled just
## as the last seat fills is a "perfect launch". It wears a little with each ride, and breaks down in the end unless it's
## serviced first. The web game's Ride (src/systems/park.ts).

enum { LOADING, RUNNING, UNLOADING }

## Points on the way round a platform, this far apart (radians).
const ARC_STEP := 0.45

var id: String
## Its kind (rides.json): seats, seconds, price, wear, wish...
var def: Dictionary
var at: Vector2
## The ride's steps: the middle of its front (towards +z), unless the map says.
var steps: Vector2
## Where the lever is, where its line stands (front first), the way into the line and out from the steps.
var lever_at: Vector2
var queue: Array[Vector2] = []
var enter: Vector2
var exit: Array[Vector2] = []
## A station's deck (an empty rect: a round platform, by `def.plinth`).
var deck := Rect2()
## Visitors lined up, front first; and walking to its line, not in it yet.
var line: Array[ParkCrowd.Visitor] = []
var coming := 0
## Who has each seat (walking to it, or sitting in it; null: free); more seats with the extra seats upgrade.
var seats: Array[ParkCrowd.Visitor] = []
var phase := LOADING
## Seconds into the current phase.
var time := 0.0
## How far round it has turned (radians) and how fast it's turning now.
var angle := 0.0
var speed := 0.0
## Seconds this ride lasts (shorter with its speed upgrade).
var cycle: float
## Seconds it has been full while loading, and since its first rider sat down (-1: nobody yet).
var full_for := 0.0
var waited := -1.0
## The last launch ({"riders", "full", "perfect", "by": "hero"/"staff"/"auto", "serviced"}), and seconds since then.
var last := {}
var since_launch := INF
## Its upgrades: rides take this many times as long; each wears it this many times as much; its operator waits this many
## times as long before launching a part-full ride.
var time_scale := 1.0
var wear_scale := 1.0
var wait_scale := 1.0
## Worn this far (it breaks down at 1, when allowed), and broken down: no launching until it's fixed.
var wear := 0.0
var broken := false
## How far the repair (or a service) has got (0..1).
var fixing := 0.0
## Runs left that pay a little more, after it was serviced before it broke down.
var bonus_runs := 0
## (seat) -> Vector2: where each seat really is, if the model says (see RideMotion); invalid: on the circle `def` gives.
var seat_at := Callable()
## (seat) -> bool: whether it's where riders get on and off just now (the big wheel's gondola, down at the deck);
## invalid: any seat, any time.
var ready := Callable()
## Closed for now (an outdoor ride in a storm): riders wait, nobody launches it.
var paused := false
## The hero's time on the lever this time they stood on it, and whether that pulled it.
var _hero_on := 0.0
var _hero_pulled := false
## Seconds since the last rider stepped on, or off.
var _stagger := 0.0
var _rules: Dictionary = Data.tuning.park.rides


func _init(ride_id: String, ride_def: Dictionary, spot: Dictionary) -> void:
	id = ride_id
	def = ride_def
	at = Geo.point(spot.at)
	steps = Geo.point(spot.steps) if spot.has("steps") else at + Vector2(0.0, def.plinth - 0.2)
	lever_at = Geo.point(spot.lever)
	enter = Geo.point(spot.enter)
	for p: Dictionary in spot.queue:
		queue.append(Geo.point(p))
	for p: Dictionary in spot.exit:
		exit.append(Geo.point(p))
	if spot.has("deck"):
		deck = Geo.rect_of(spot.deck)
	seats.resize(int(def.seats))
	cycle = def.seconds


## More seats (the extra seats upgrade): never fewer than it has.
func set_seats(n: int) -> void:
	if n > seats.size():
		seats.resize(n)


## Riders sitting down (boarding ones not counted), and on their way to a seat.
func seated() -> int:
	return _count(ParkCrowd.SEATED)


func boarding() -> int:
	return _count(ParkCrowd.BOARDING)


func _count(step: int) -> int:
	var n := 0
	for v in seats:
		if v != null and v.step == step:
			n += 1
	return n


## Every seat taken, and everyone sitting.
func is_full() -> bool:
	return seated() == seats.size()


func has_room() -> bool:
	return line.size() + coming < queue.size()


## The angle round the ride (anticlockwise from +x, seen from above) of seat `i` right now.
func seat_angle(i: int) -> float:
	if not seat_at.is_valid():
		return def.seatStart + (i * TAU) / seats.size() + angle
	var p: Vector2 = seat_at.call(i)
	return atan2(at.y - p.y, p.x - at.x)


## A point on the ground round the ride, at `round_angle` (anticlockwise from +x, seen from above) and `radius`.
func around(round_angle: float, radius: float) -> Vector2:
	return Vector2(at.x + radius * cos(round_angle), at.y - radius * sin(round_angle))


## Where seat `i` is on the ground right now.
func seat_point(i: int) -> Vector2:
	return seat_at.call(i) if seat_at.is_valid() else around(seat_angle(i), def.seatRadius)


## The way from the front of the line to seat `i`: up the steps, then round the platform or straight there.
func board_path(i: int) -> Array[Vector2]:
	var path: Array[Vector2] = [steps]
	if def.board == "ring":
		path.append_array(arc(-PI / 2.0, seat_angle(i)))
	path.append(seat_point(i))
	return path


## The way from seat `i` back to the steps (and then off by the way out).
func off_path(i: int) -> Array[Vector2]:
	if def.board == "ring":
		return arc(seat_angle(i), -PI / 2.0)
	return [steps]


## One frame of a broken-down ride being fixed by someone standing at its lever (the hero, or the mechanic). True once
## it's fixed.
func repair(dt: float, fixer: bool) -> bool:
	if not broken or not fixer:
		return false
	fixing = minf(1.0, fixing + dt / _rules.repairSeconds)
	if fixing < 1.0:
		return false
	broken = false
	fixing = 0.0
	wear = 0.0
	return true


## One frame of servicing a worn ride before it breaks: someone at its lever while it's empty and waiting. Nobody boards
## meanwhile. Done, it's as good as new and pays a little more for its next few runs. True once it's done.
func service(dt: float, fixer: bool) -> bool:
	var due: bool = not broken and wear >= _rules.serviceAt and phase == LOADING and seats.all(func(s: ParkCrowd.Visitor) -> bool: return s == null)
	if not due or not fixer:
		if not broken:
			fixing = 0.0
		return false
	fixing = minf(1.0, fixing + dt / _rules.repairSeconds)
	if fixing < 1.0:
		return false
	fixing = 0.0
	wear = 0.0
	bonus_runs = int(_rules.serviceRuns)
	return true


## Being serviced right now.
func servicing() -> bool:
	return not broken and fixing > 0.0


## Up on the platform, or not (or partway up a station's stairs).
func height_at(p: Vector2) -> float:
	if deck.has_area():
		var out := p.distance_to(p.clamp(deck.position, deck.end))
		var ramp: float = def.get("ramp", 0.0)
		if out <= 0.0:
			return def.deck
		return def.deck * (1.0 - out / ramp) if ramp > 0.0 and out < ramp else 0.0
	return def.deck if p.distance_to(at) < def.plinth - 0.1 else 0.0


## Round the platform, from the steps' side to a seat (or back), the shorter way.
func arc(from: float, to: float) -> Array[Vector2]:
	var d := fposmod(to - from + PI, TAU) - PI
	var n := maxi(1, ceili(absf(d) / ARC_STEP))
	var points: Array[Vector2] = []
	for k in n + 1:
		points.append(around(from + (d * k) / n, def.boardRadius))
	return points


## One frame of the lever: `hero` says the hero is standing on it, `staff` that the operator is; `wait_full` that the
## hero's out for a perfect launch here (stepping on then doesn't send a part-full ride off). {"by", "perfect"}, who
## launched it, if anyone did; {} if not.
func lever(dt: float, hero: bool, staff: bool, wait_full := false) -> Dictionary:
	if hero:
		_hero_on += dt
	else:
		_hero_on = 0.0
		_hero_pulled = false
	if phase != LOADING or broken or paused:
		return {}
	var sitting := seated()
	if sitting > 0:
		waited = 0.0 if waited < 0.0 else waited + dt
	var held: bool = hero and _hero_on >= _rules.leverSeconds
	if sitting == seats.size():
		full_for += dt
		# Standing on the lever as the last rider sits down launches it on the spot: a perfect launch.
		if held:
			return {"by": "hero", "perfect": full_for <= _rules.perfectWindow}
		if staff:
			return {"by": "staff", "perfect": false}
		return {"by": "auto", "perfect": false} if full_for >= _rules.launchDelay else {}
	full_for = 0.0
	if sitting == 0:
		return {}
	# Stepping onto the lever pulls it once (stand on it and it waits for a full load).
	if held and not _hero_pulled and not wait_full:
		_hero_pulled = true
		return {"by": "hero", "perfect": false}
	if staff and waited >= _rules.operatorWait * wait_scale:
		return {"by": "staff", "perfect": false}
	return {}


## Off it goes: everyone on their way to a seat sits down at once.
func launch(by: String, perfect: bool) -> Dictionary:
	for i in seats.size():
		var v := seats[i]
		if v == null or v.step != ParkCrowd.BOARDING:
			continue
		v.step = ParkCrowd.SEATED
		v.path.clear()
		v.at = seat_point(i)
		v.y = def.deck
	var riders := seated()
	var serviced := bonus_runs > 0
	if serviced:
		bonus_runs -= 1
	last = {"riders": riders, "full": riders == seats.size(), "perfect": perfect, "by": by, "serviced": serviced}
	since_launch = 0.0
	phase = RUNNING
	time = 0.0
	full_for = 0.0
	waited = -1.0
	_hero_pulled = true
	cycle = def.seconds * time_scale
	wear += def.wear * wear_scale
	return last


## Turns while running: up to speed, round, and slowing to a stop.
func turn(dt: float) -> void:
	since_launch += dt
	if phase != RUNNING:
		speed = 0.0
		return
	time += dt
	var top: float = def.topSpeed
	var left := cycle - time
	if time < _rules.spinUp:
		speed = top * _smooth(minf(1.0, time / _rules.spinUp))
	elif left < _rules.spinDown:
		speed = top * _smooth(maxf(0.0, left / _rules.spinDown))
	else:
		speed = top
	angle += speed * dt
	if time >= cycle:
		phase = UNLOADING
		time = 0.0
		speed = 0.0
		_stagger = _rules.unloadStagger


static func _smooth(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


## Ready for the next rider to step on, or off.
func next_step(dt: float, gap: float) -> bool:
	_stagger += dt
	if _stagger < gap:
		return false
	_stagger = 0.0
	return true
