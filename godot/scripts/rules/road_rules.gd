class_name RoadRules
extends RefCounted
## Who waits for whom on the road and the lot: a car stops for a person in front of it, for a car in its way, and
## gives way to a car that came on earlier and is about to drive through where it's heading; cars locked up waiting
## on each other let the first to come ease through. The web game's src/systems/roadRules.ts.

## Room kept to the car in front, and to a person, in metres.
const CAR_GAP := 0.35
const PERSON_GAP := 0.5
## A person's size ahead of a car, and how close to its path (side on) they must be to hold it up.
const PERSON := 0.3
const PERSON_SIDE := 0.15
## Oncoming cars further off to the side than this are in the other lane.
const ONCOMING_SIDE := 1.2
## How much two cars may brush sides before one counts as in the other's way.
const SIDE_SLACK := 0.25
## How far along its route a car checks, in steps.
const LOOK := 1.0
const STEP := 0.25
## How far ahead of a car with right of way, and how far out to its side, another car keeps out of its path.
const YIELD_AHEAD := 3.5
const YIELD_SIDE := 1.2
## Cars going this nearly the same way follow each other rather than give way; this nearly head on, they're oncoming.
const SAME_WAY := 0.7
const HEAD_ON := 0.9
## Seconds cars stay locked up waiting on each other before the first to come eases through.
const GRIDLOCK := 4.0
## Seconds a car waits for someone on foot (not the hero) before it eases past them.
const PERSON_PATIENCE := 12.0
## The most cars in a ring of gridlock looked for.
const RING := 12
## How far ahead (beyond LOOK) a car looks to ease off in time, at most, and how hard it plans to brake (m/s^2).
const ROOM_LOOK := 9.0
const EASE := 10.0
## A car about to drive onto the road looks this far along its way; the traffic along the road, this far ahead.
const JOIN_LOOK := 5.0
const JOIN_AHEAD := 10.0
## How often along its way a car looks at which lane it'll be in (lanes are wider than this).
const JOIN_SAMPLE := 1.0

## () -> Array[Car]: every car out; () -> Array[Vector2]: where the people are; (Vector2) -> String: the road lane
## a point is in ("" for none); () -> Variant: where the hero is (always waited for), or null.
var _cars: Callable
var _people: Callable
var _lane_at: Callable
var _hero: Callable
## Which car each held-up car last waited on; a car easing through gridlock and the car it's getting past.
var _waiting_on := {}
var _passing := {}
## What each car was last held up by: "person", "car" or "way".
var _holds := {}
## Cars easing past someone on foot who wouldn't get out of the way.
var _easing := {}
## Each car's sweeps and heading while it stays where it is on the same route (every car checks every other).
var _memos := {}


func _init(cars: Callable, people: Callable, lane_at: Callable = func(_p: Vector2) -> String: return "", hero: Callable = func() -> Variant: return null) -> void:
	_cars = cars
	_people = people
	_lane_at = lane_at
	_hero = hero


## Someone on foot this car may ease past now: anyone but the hero, once it's waited long enough.
func _passable(car: Car, person: Vector2) -> bool:
	if not _easing.has(car) and car.held_for <= PERSON_PATIENCE:
		return false
	var hero: Variant = _hero.call()
	return hero == null or not (hero as Vector2).is_equal_approx(person)


func blocked(car: Car) -> bool:
	_holds.erase(car)
	var dir: Variant = _heading(car)
	if dir == null:
		return false
	var p := car.position
	var width: float = car.def.size[0]
	var length: float = car.def.size[2]
	# Nobody steps out in front of a car: people always get to cross (but see PERSON_PATIENCE).
	var easing := false
	for person: Vector2 in _people.call():
		var rel := _relative(p, dir, person)
		if rel.x > 0.0 and rel.x < length / 2 + PERSON + PERSON_GAP and rel.y < width / 2 + PERSON_SIDE:
			if _passable(car, person):
				easing = true
				continue
			_easing.erase(car)
			_holds[car] = "person"
			return true
	if easing:
		_easing[car] = true
	else:
		_easing.erase(car)
	_waiting_on.erase(car)
	var passing: Car = _passing.get(car)
	_passing.erase(car)
	# Its way ahead, worked out once a car is near enough to be in it.
	var ahead: Array = []
	# About to pull into a lane of the road: it waits for a gap in the traffic along that lane, rather than pull out
	# in front of a car and stop across its way. (The lanes it's pulling into are worked out only once there's a car
	# about that could be coming along one.)
	var entry: Array = []
	var joining := {}
	var joins_known := false
	var is_held := false
	# (Cars further apart than this can't touch within the stretches checked: their tests are skipped.)
	var reach := length + width
	for other: Car in _cars.call():
		if other == car or not other.visible or other.state == Car.ANGRY or _same_tunnel(car, other):
			continue
		var gap := _box_gap(p, other.position)
		var size: float = reach + other.def.size[2] + other.def.size[0]
		# Anything in its path holds it up, moving or standing. Cars stuck in a ring each waiting on the next
		# (gridlock) for a few seconds: the one that came first eases through, all the way past.
		var close := gap <= size + LOOK + CAR_GAP
		if close and ahead.is_empty():
			ahead = _sweep(car, LOOK)
		if close and _hit_index(car, ahead, other) >= 0:
			if other == passing or (car.held_for > GRIDLOCK and _ring_back(other, car)):
				_passing[car] = other
				continue
			_waiting_on[car] = other
			_holds[car] = "car"
			return true
		var near := other.position.distance_to(p) < JOIN_AHEAD + JOIN_LOOK + length
		if near and not other.held and not joins_known:
			joins_known = true
			joining = _joining(car, dir, length)
		var lane: String = _lane_at.call(other.position) if not joining.is_empty() and near and not other.held else ""
		if lane != "" and joining.has(lane) and _heading(other) != null:
			if entry.is_empty():
				entry = _sweep(car, JOIN_LOOK)
			if _crosses(_sweep(other, JOIN_AHEAD), entry):
				_waiting_on[car] = other
				is_held = true
				continue
		# Give way to a car that came on earlier and is about to drive through where this one is heading, unless this
		# car is already in its path (then it carries on and clears it), or that car is held up itself.
		if gap > size + YIELD_AHEAD + CAR_GAP + YIELD_SIDE:
			continue
		var way: Variant = _heading(other)
		var body := Vector2(sin(car.heading), cos(car.heading))
		if way == null or other.held or other.serial >= car.serial or way.dot(dir) > SAME_WAY or way.dot(body) > SAME_WAY:
			continue
		if _hit_index(other, _sweep(other, YIELD_AHEAD, YIELD_SIDE), car) >= 0 and _hit_index(other, _sweep(other, LOOK), car) < 0 and _towards(car, dir, other, way):
			_waiting_on[car] = other
			is_held = true
	if is_held:
		_holds[car] = "way"
	return is_held


## The lanes of the road a car's nose will be in over its next JOIN_LOOK of route (looked at every JOIN_SAMPLE), other
## than the one it's in now: the lanes it's pulling into.
func _joining(car: Car, dir: Vector2, length: float) -> Dictionary:
	var here: String = _lane_at.call(_tip(car.position, dir, length / 2))
	var out := {}
	var nose := length / 2 + CAR_GAP
	var s := STEP
	while true:
		var at: Variant = car.aim(s + nose)
		if at == null:
			break
		var lane: String = _lane_at.call(at)
		if lane != "" and lane != here:
			out[lane] = true
		if s >= JOIN_LOOK:
			break
		s = minf(JOIN_LOOK, s + JOIN_SAMPLE)
	return out


## What held a car up last time: "person", "car", "way", or "" (nothing).
func hold_of(car: Car) -> String:
	return _holds.get(car, "")


## How much further a car going `speed` can drive before it would be held up by a car or a person ahead (INF:
## nothing in the stretch it looks at, which is longer the faster it goes).
func room(car: Car, speed: float) -> float:
	var dir: Variant = _heading(car)
	if dir == null:
		return INF
	var p := car.position
	var width: float = car.def.size[0]
	var length: float = car.def.size[2]
	var look := minf(ROOM_LOOK, ceilf((LOOK + (speed * speed) / (2.0 * EASE) + 0.5) * 2.0) / 2.0)
	var best := INF
	var stop := length / 2 + PERSON + PERSON_GAP
	for person: Vector2 in _people.call():
		if _easing.has(car) and _passable(car, person):
			continue
		var rel := _relative(p, dir, person)
		# (A hair over, so it always comes on far enough for blocked() to hold it.)
		if rel.x > 0.0 and rel.y < width / 2 + PERSON_SIDE and rel.x - stop < look:
			best = minf(best, maxf(0.0, rel.x - stop) + 0.02)
	# Its way ahead, worked out once a car is near enough to be in it.
	var ahead: Array = []
	var passing: Car = _passing.get(car)
	var reach := look + length
	for other: Car in _cars.call():
		if other == car or other == passing or not other.visible or other.state == Car.ANGRY or _same_tunnel(car, other):
			continue
		var o := other.position
		var span: float = reach + other.def.size[2]
		if absf(o.x - p.x) > span or absf(o.y - p.y) > span:
			continue
		if ahead.is_empty():
			ahead = _sweep(car, look)
		var i := _hit_index(car, ahead, other)
		if i < 0:
			continue
		# A car going the same way will itself go on a bit before it could stop: following it, there's that much more.
		var theirs := other.vel
		var same := (theirs * theirs) / (2.0 * EASE) if theirs > 0.3 and Vector2(sin(other.heading), cos(other.heading)).dot(dir) > SAME_WAY else 0.0
		best = minf(best, maxf(0.0, (i + 1) * STEP - LOOK) + same)
	return best


## Following who waits on whom from `other` comes back round to `car`, every car on the way held up and come after it.
func _ring_back(other: Car, car: Car) -> bool:
	var at: Car = other
	for i in RING:
		if at == null:
			return false
		if at == car:
			return true
		if not at.held or at.serial < car.serial:
			return false
		at = _waiting_on.get(at)
	return false


## A car's memo: kept while it stays where it is, facing the same way, on the same route.
func _memo(car: Car) -> Dictionary:
	var memo: Dictionary = _memos.get(car, {})
	if memo.is_empty() or memo.at != car.position or memo.facing != car.heading or memo.route != car.route_version or memo.left != car.path_points().size() or not is_same(memo.def, car.def):
		memo = {"at": car.position, "facing": car.heading, "route": car.route_version, "left": car.path_points().size(), "def": car.def, "sweeps": {}}
		_memos[car] = memo
	return memo


## Which way a car is driving (towards where its route takes it next), or null if it's standing still.
func _heading(car: Car) -> Variant:
	var memo := _memo(car)
	if memo.has("heading"):
		return memo.heading
	var found: Variant = null
	var next: Variant = car.aim(STEP)
	if next != null:
		var d: Vector2 = next - car.position
		if d.length() >= 1e-4:
			found = d.normalized()
	memo.heading = found
	return found


## Where a car's body will be as it drives on along its route, step by step up to `distance` (and `wide` wider),
## with room kept in front. The body runs from its tail on the route behind to its nose on the route ahead, so
## round a corner it cuts across it as a real car does. Each body: {"at", "dir", "hl", "hw"}.
func _sweep(car: Car, distance: float, wide := 0.0) -> Array:
	var memo := _memo(car)
	var key := distance * 100.0 + wide
	if memo.sweeps.has(key):
		return memo.sweeps[key]
	# The bodies step by step are the same however far it looks: worked out once a frame, as far as asked so far.
	var base: Dictionary = memo.get("base", {})
	if base.is_empty():
		base = {"bodies": [], "steps": [], "d": STEP, "from": car.position, "ended": false}
		memo.base = base
	var width: float = car.def.size[0]
	var hl: float = car.def.size[2] / 2.0
	var back := Vector2(-sin(car.heading), -cos(car.heading))
	while not base.ended and base.d <= distance + 1e-6:
		var d: float = base.d
		var at: Variant = car.aim(d)
		# The end of its route: it stops there, so nothing further on is in its way.
		if at == null or (at as Vector2).distance_to(base.from) < 1e-4:
			base.ended = true
			break
		base.from = at
		var nose := _along(car, back, d + hl + CAR_GAP)
		var tail := _along(car, back, d - hl)
		var span := nose - tail
		var length := span.length()
		if length < 1e-4:
			base.ended = true
			break
		base.bodies.append({"at": (nose + tail) / 2.0, "dir": span / length, "hl": length / 2.0, "hw": width / 2.0 - SIDE_SLACK})
		base.steps.append(d)
		base.d = d + STEP
	var bodies := []
	for i in base.bodies.size():
		if base.steps[i] > distance + 1e-6:
			break
		var b: Dictionary = base.bodies[i]
		bodies.append(b if wide == 0.0 else {"at": b.at, "dir": b.dir, "hl": b.hl, "hw": b.hw + wide})
	memo.sweeps[key] = bodies
	return bodies


## Along the route by `s` (behind the car, back the way it faces).
func _along(car: Car, back: Vector2, s: float) -> Vector2:
	if s >= 0.0:
		var at: Variant = car.aim(s)
		return at if at != null else car.position
	return car.position + back * -s


## Which of `car`'s bodies along its way first runs into `other`, or -1. Two cars already overlapping come apart: the
## one in front drives out, the one behind waits; a car overlapping one that stands still drives out of it.
func _hit_index(car: Car, ahead: Array, other: Car) -> int:
	if ahead.is_empty():
		return -1
	var first: Dictionary = ahead[0]
	var f := Vector2(sin(other.heading), cos(other.heading))
	var them := {"at": other.position, "dir": f, "hl": other.def.size[2] / 2.0, "hw": other.def.size[0] / 2.0}
	var width: float = car.def.size[0]
	var length: float = car.def.size[2]
	# Coming the other way in the other lane: they just pass (wide trucks reach over the line).
	var r := car.position - other.position
	if f.dot(first.dir) < -HEAD_ON and absf(r.x * f.y - r.y * f.x) > ONCOMING_SIDE:
		return -1
	if _overlap({"at": car.position, "dir": first.dir, "hl": length / 2.0, "hw": width / 2.0 - SIDE_SLACK}, them):
		# A standing car can't move off: this one drives out of it.
		if _heading(other) == null:
			return -1
		var away: float = (first.dir as Vector2).dot(r)
		return 0 if away < -0.1 or (absf(away) <= 0.1 and car.serial > other.serial) else -1
	# Never held up by a car behind it (round a tight turn its tail may seem to swing into one).
	var facing := Vector2(sin(car.heading), cos(car.heading))
	if facing.dot(r) > length / 2.0:
		return -1
	var them_reach: float = them.hl + them.hw
	for i in ahead.size():
		var body: Dictionary = ahead[i]
		# Further apart than both bodies' reach: no overlap (the exact test is skipped).
		if (body.at as Vector2).distance_to(them.at) > body.hl + body.hw + them_reach:
			continue
		if _overlap(body, them):
			return i
	return -1


static func _tip(at: Vector2, dir: Vector2, hl: float) -> Vector2:
	return at + dir * hl


static func _crosses(a: Array, b: Array) -> bool:
	if a.is_empty() or b.is_empty():
		return false
	# The box round all of `b`'s bodies, and the furthest any of them reaches: a body of `a` further off than that
	# can't touch any of them (their tests are skipped; the answer is the same).
	var low := Vector2.INF
	var high := -Vector2.INF
	var b_reach := 0.0
	for y: Dictionary in b:
		low = low.min(y.at)
		high = high.max(y.at)
		b_reach = maxf(b_reach, y.hl + y.hw)
	for x: Dictionary in a:
		var x_reach: float = x.hl + x.hw
		var at: Vector2 = x.at
		var gap := x_reach + b_reach
		if at.x < low.x - gap or at.x > high.x + gap or at.y < low.y - gap or at.y > high.y + gap:
			continue
		for y: Dictionary in b:
			# Further apart than both bodies' reach: no overlap (the exact test is skipped).
			if (x.at as Vector2).distance_to(y.at) > x_reach + y.hl + y.hw:
				continue
			if _overlap(x, y):
				return true
	return false


## Two cars' bodies overlap (separating axes).
static func _overlap(a: Dictionary, b: Dictionary) -> bool:
	var d: Vector2 = b.at - a.at
	var ad: Vector2 = a.dir
	var bd: Vector2 = b.dir
	var ahl: float = a.hl
	var ahw: float = a.hw
	var bhl: float = b.hl
	var bhw: float = b.hw
	return _apart(d, ad, ad, bd, ahl, ahw, bhl, bhw) == false \
		and _apart(d, Vector2(-ad.y, ad.x), ad, bd, ahl, ahw, bhl, bhw) == false \
		and _apart(d, bd, ad, bd, ahl, ahw, bhl, bhw) == false \
		and _apart(d, Vector2(-bd.y, bd.x), ad, bd, ahl, ahw, bhl, bhw) == false


## The two bodies' shadows on `axis` don't meet.
static func _apart(d: Vector2, axis: Vector2, ad: Vector2, bd: Vector2, ahl: float, ahw: float, bhl: float, bhw: float) -> bool:
	var reach_a := ahl * absf(ad.dot(axis)) + ahw * absf(ad.x * axis.y - ad.y * axis.x)
	var reach_b := bhl * absf(bd.dot(axis)) + bhw * absf(bd.x * axis.y - bd.y * axis.x)
	return absf(d.dot(axis)) > reach_a + reach_b


## The larger of the two distances across and along between two points (a box test, never more than the real one).
static func _box_gap(a: Vector2, b: Vector2) -> float:
	return maxf(absf(a.x - b.x), absf(a.y - b.y))


## `car` is heading into `other`'s path (not already driving away from it).
static func _towards(car: Car, dir: Vector2, other: Car, way: Vector2) -> bool:
	var r := car.position - other.position
	var offset := r.x * way.y - r.y * way.x
	var drift := dir.x * way.y - dir.y * way.x
	return offset * drift < 0.0 or absf(offset) < car.def.size[0] / 2.0


## How far ahead along `dir` a point is from `p` (x), and how far off to the side (y).
static func _relative(p: Vector2, dir: Vector2, q: Vector2) -> Vector2:
	var r := q - p
	return Vector2(r.dot(dir), absf(r.x * dir.y - r.y * dir.x))


## On the tunnel's conveyor together: the tunnel spaces them itself.
static func _same_tunnel(a: Car, b: Car) -> bool:
	return a.station != null and a.station == b.station and a.station.kind == "tunnel"


## Forgets a car that has gone back to the pool.
func forget(car: Car) -> void:
	_memos.erase(car)
	_holds.erase(car)
	_waiting_on.erase(car)
	_passing.erase(car)
	_easing.erase(car)


## How far ahead a walker checks for a car, and the room kept from it.
const WALKER_LOOK := 0.45
const CAR_ROOM := 0.15


## A car just in front of someone walking from `at` towards `next` (not one they're already standing in).
static func car_ahead(at: Vector2, next: Vector2, cars: Array[Rect2]) -> bool:
	return car_in(at, next, cars) >= 0


## Which car (its footprint's place in `cars`) is just in front of someone walking from `at` towards `next`, or -1.
static func car_in(at: Vector2, next: Vector2, cars: Array[Rect2]) -> int:
	if cars.is_empty():
		return -1
	var d := next - at
	var length := d.length()
	if length < 1e-4:
		return -1
	var probe := at + d / length * minf(WALKER_LOOK, length)
	for i in cars.size():
		var grown := cars[i].grow(CAR_ROOM)
		if Geo.inside(probe, grown) and not Geo.inside(at, grown):
			return i
	return -1


## The way round a car (its footprint, `room` clear of it) from `at` to `to`: by its nearest corner, or two, whichever
## way is shorter. Empty if the straight way doesn't go through it.
static func around_car(at: Vector2, to: Vector2, car: Rect2, room := 0.55) -> Array[Vector2]:
	var best: Array[Vector2] = []
	var r := car.grow(room)
	var inner := car.grow(room * 0.8)
	if not Geo.crosses(at, to, inner):
		return best
	var corners: Array[Vector2] = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var shortest := INF
	for i in 4:
		var a := corners[i]
		var b := corners[(i + 1) % 4]
		for way: Array in [[a], [a, b], [b, a]]:
			var length := 0.0
			var from := at
			var clear := true
			for p: Vector2 in way + [to]:
				clear = clear and not Geo.crosses(from, p, inner)
				length += from.distance_to(p)
				from = p
			if clear and length < shortest:
				shortest = length
				best.assign(way)
	return best
