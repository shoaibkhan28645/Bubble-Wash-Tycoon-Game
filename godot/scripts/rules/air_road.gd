class_name AirRoad
extends RefCounted
## The road in front of Skyport's terminal (the web game's src/systems/road.ts): two lanes, the one by the kerb westbound
## and the far one eastbound. Everything on it keeps its distance from whatever's ahead of it in its lane (a taxi waits
## behind the shuttle at its stop), something turning round across both lanes holds up both, and a car pulled into the
## limousine's bay by the kerb is passed with a swing out.

## Where something is on the road: the westbound lane, the eastbound one, across both (turning round), or in the bay.
enum { WEST, EAST, BOTH, BAY }
## The gap kept to whatever's ahead.
const GAP := 1.5


## Something on the road.
class User:
	extends RefCounted
	## Along the road (its middle), and half its length (plus whatever it sweeps, turning round).
	var x: float
	var half: float
	var lane: int
	## How fast it's going (a vehicle waiting behind another doesn't hold up its turning round).
	var speed := 0.0

	func _init(at := 0.0, half_length := 0.0, in_lane := WEST, pace := 0.0) -> void:
		x = at
		half = half_length
		lane = in_lane
		speed = pace


## The furthest west a westbound vehicle may get: short of the back of whatever's ahead (west) of it in its lane.
static func west_limit(users: Array[User], me: User) -> float:
	var limit := -INF
	for u in users:
		if u != me and (u.lane == WEST or u.lane == BOTH) and u.x < me.x:
			limit = maxf(limit, u.x + u.half + me.half + GAP)
	return limit


## The furthest east an eastbound vehicle may get: short of the back of whatever's ahead (east) of it in its lane.
static func east_limit(users: Array[User], me: User) -> float:
	var limit := INF
	for u in users:
		if u != me and (u.lane == EAST or u.lane == BOTH) and u.x > me.x:
			limit = minf(limit, u.x - u.half - me.half - GAP)
	return limit


## How far (0..1) a westbound vehicle swings out towards the middle of the road to pass something in the bay.
static func swing_out(users: Array[User], me: User) -> float:
	var out := 0.0
	for u in users:
		if u != me and u.lane == BAY:
			out = maxf(out, minf(1.0, (u.half + me.half + 5.0 - absf(me.x - u.x)) / 3.0))
	return out


## Whether a vehicle may turn round across both lanes now: nothing alongside it in either lane, nothing coming its way at
## speed within `reach` (whatever's waiting behind it waits on), nothing else turning beside it.
static func may_turn(users: Array[User], me: User, reach := 14.0) -> bool:
	for u in users:
		if u == me or u.lane == BAY:
			continue
		var near := u.half + me.half
		if u.lane == BOTH:
			if absf(u.x - me.x) <= near + GAP + 2.0:
				return false
			continue
		# How far it is from coming alongside, heading this way (westbound from the east, eastbound from the west).
		var ahead := u.x - me.x if u.lane == WEST else me.x - u.x
		if ahead >= -near and (ahead <= near or (ahead <= near + reach and u.speed >= 3.0)):
			return false
	return true


## Eases a vehicle's speed towards `wanted` (it can always stop): its speed this step.
static func ease_to(speed: float, wanted: float, dt: float, accel := 9.0) -> float:
	return maxf(0.0, minf(wanted, speed + accel * dt))
