class_name AirVehicles
extends RefCounted
## What drives on the road in front of Skyport's terminal (the web game's src/core/skyportGame.ts): the taxis that set
## passengers down at the kerb, the shuttle bus that brings a busload at a time, and the limousine a star's driven off
## in. Each keeps its distance from the rest (AirRoad). The scene draws them from here.

enum { AWAY, IN, STOP, WAIT, TURN, OUT }

## Where they come onto the road and leave it, and how fast a taxi goes along its far stretch.
const FROM := 124.0
const TO := -126.0
const FAR_SPEED := 24.0
## Half their lengths, and how far a westbound one swings out past something in the bay.
const TAXI_HALF := 1.6
const BUS_HALF := 4.2
const LIMO_HALF := 3.3
const SWING := 1.0
const WESTWARD := -PI / 2.0
## Taxis to each stopping place: the next pulls in as the one before pulls out, another on its way.
const TAXIS := 3


class Vehicle:
	extends RefCounted
	var state := AWAY
	var x := FROM
	var z := 0.0
	var heading := WESTWARD
	## Metres a second along the road last step.
	var speed := 0.0
	## Where along the road it stops, who's still to get off, seconds till the next thing it does.
	var kerb := 0.0
	var riders := 0
	var timer := 0.0
	## How far it's swung out (0..1), how far round its turn it is (radians).
	var swing := 0.0
	var turn := 0.0
	var _was := FROM

	func here() -> bool:
		return state != AWAY


var taxis: Array[Vehicle] = []
## The shuttle bus and the limousine, once they're bought (null before).
var bus: Vehicle = null
var limo: Vehicle = null
## The road's two lanes (westbound by the kerb, eastbound beyond), and the limousine's and the bus's bays at the kerb.
var lane_z: float
var far_z: float
var bay_z: float
var bus_bay_z: float
var _spawn_in := 2.0
var _rules: Dictionary = Data.tuning.airport
var _air: AirportRules


func _init(air: AirportRules) -> void:
	_air = air
	lane_z = air.layout.road_z - 1.7
	far_z = lane_z + 3.4
	bay_z = lane_z - 1.2
	bus_bay_z = lane_z - 1.3
	for i in TAXIS:
		for kerb: Dictionary in air.layout.raw.kerb:
			var taxi := Vehicle.new()
			taxi.kerb = kerb.x
			taxi.z = lane_z
			taxis.append(taxi)


func add_bus() -> void:
	bus = Vehicle.new()
	bus.kerb = _air.layout.raw.shuttle.kerb.x
	bus.z = lane_z
	bus.timer = 4.0


func add_limo() -> void:
	limo = Vehicle.new()
	limo.kerb = _air.layout.raw.vip.kerb.x
	limo.z = lane_z


## The limousine's sent for.
func call_limo() -> void:
	if limo == null or limo.here():
		return
	limo.state = IN
	limo.x = FROM
	limo.z = lane_z
	limo.heading = WESTWARD


## Everything on the road now but `me`.
func users(me: Vehicle) -> Array[AirRoad.User]:
	var out: Array[AirRoad.User] = []
	for t in taxis:
		if t != me and t.here():
			out.append(AirRoad.User.new(t.x, TAXI_HALF, AirRoad.WEST, 0.0 if t.state == STOP else t.speed))
	if bus != null and bus != me and bus.here():
		var lane := _lane(bus)
		out.append(AirRoad.User.new(bus.x, BUS_HALF + (2.0 if lane == AirRoad.BOTH else 0.0), lane, bus.speed))
	if limo != null and limo != me and limo.here():
		var lane := _lane(limo)
		out.append(AirRoad.User.new(limo.x, LIMO_HALF + (2.3 if lane == AirRoad.BOTH else 0.0), lane, limo.speed))
	return out


static func _lane(v: Vehicle) -> int:
	match v.state:
		STOP, WAIT:
			return AirRoad.BAY
		TURN:
			return AirRoad.BOTH
		OUT:
			return AirRoad.EAST
	return AirRoad.WEST


static func _smooth(k: float) -> float:
	return k * k * (3.0 - 2.0 * k)


func _patience() -> float:
	return _air.patience_bonus()


## The shuttle: from the east along the road into its bay at the stop, a busload off, a turn round across the road, back
## east.
func update_bus(dt: float, boost: float) -> void:
	if bus == null:
		return
	var s := bus
	# (How fast it went last step, for whatever's turning round ahead of it.)
	s.speed = absf(s.x - s._was) / dt if dt > 0.0 else 0.0
	s._was = s.x
	match s.state:
		AWAY:
			s.timer -= dt * boost
			if s.timer <= 0.0 and _air.passengers.all.size() + _rules.shuttle.riders <= _air.max_passengers():
				s.state = IN
				s.x = FROM
				s.z = lane_z
				s.swing = 0.0
				s.riders = int(_rules.shuttle.riders)
				s.heading = WESTWARD
		IN:
			# In along the near lane (behind whatever's ahead, swinging out past the limousine), then into the bay.
			var me := AirRoad.User.new(s.x, BUS_HALF, AirRoad.WEST)
			var others := users(s)
			var left := s.x - maxf(s.kerb, AirRoad.west_limit(others, me))
			if left > 0.02:
				s.x -= minf(left, dt * maxf(2.2, minf(13.0, left * 1.4)))
			s.swing += (AirRoad.swing_out(others, me) - s.swing) * (1.0 - exp(-dt * 3.0))
			var into := clampf(1.0 - (s.x - s.kerb) / 11.0, 0.0, 1.0)
			s.z = lane_z + SWING * s.swing * (1.0 - into) + (bus_bay_z - lane_z) * _smooth(into)
			s.heading = WESTWARD - sin(PI * into) * 0.1
			if s.x - s.kerb < 0.05:
				s.state = STOP
				s.timer = 0.9
				s.heading = WESTWARD
				_air.fx.sound("honk", _air.hearing(Vector2(s.kerb, lane_z)) * 0.5)
				_air.fx.floater("🚌 " + Words.t("shuttleIn"), Vector3(s.kerb, 3.6, bus_bay_z), "star")
		STOP:
			s.timer -= dt
			if s.timer > 0.0:
				return
			# (They checked in at the station: straight on to security, as there's room in its line.)
			if s.riders > 0 and _air.passengers.arrive(Vector2(s.kerb - 1.6 + (s.riders % 4) * 0.8, bus_bay_z - 1.5), _patience()):
				s.riders -= 1
				s.timer = 0.6
			elif (s.riders == 0 or s.timer < -25.0) and AirRoad.may_turn(users(s), AirRoad.User.new(s.x, BUS_HALF + 2.0, AirRoad.BAY)):
				# (Everyone off, or no seat left for a good while: the rest ride round again. It turns round when nothing's
				# coming past.)
				s.riders = 0
				s.state = TURN
				s.turn = 0.0
		TURN:
			_turn_round(s, dt * 1.0, bus_bay_z)
		OUT:
			var room := AirRoad.east_limit(users(s), AirRoad.User.new(s.x, BUS_HALF, AirRoad.EAST)) - s.x
			if room > 0.0:
				s.x += minf(room, dt * minf(14.0, 3.0 + (s.x - s.kerb) * 2.0))
			s.z = far_z
			s.heading = -WESTWARD
			if s.x > FROM:
				s.state = AWAY
				s.timer = _rules.shuttle.every


## A U-turn out of the bay across the road onto the far lane, heading back east.
func _turn_round(v: Vehicle, by: float, from_z: float) -> void:
	var r := (far_z - from_z) / 2.0
	v.turn = minf(PI, v.turn + by)
	v.x = v.kerb - r * sin(v.turn)
	v.z = from_z + r * (1.0 - cos(v.turn))
	v.heading = WESTWARD + v.turn
	if v.turn >= PI:
		v.state = OUT


## The limousine: in along the near lane, into its bay at the kerb, waits for the star, then turns round across the road
## (once nothing's coming) and away east.
func update_limo(dt: float, star_here: bool) -> void:
	if limo == null or not limo.here():
		return
	var l := limo
	var was := l.x
	match l.state:
		IN:
			var left := l.x - maxf(l.kerb, AirRoad.west_limit(users(l), AirRoad.User.new(l.x, LIMO_HALF, AirRoad.WEST)))
			if left > 0.02:
				l.x -= minf(left, dt * maxf(2.5, minf(15.0, left * 1.6)))
			var into := clampf(1.0 - (l.x - l.kerb) / 9.0, 0.0, 1.0)
			l.z = lane_z + (bay_z - lane_z) * _smooth(into)
			l.heading = WESTWARD - sin(PI * into) * 0.12
			if l.x - l.kerb < 0.05:
				l.state = WAIT
		WAIT:
			l.heading = WESTWARD
			if not star_here and AirRoad.may_turn(users(l), AirRoad.User.new(l.x, LIMO_HALF + 2.0, AirRoad.BAY)):
				l.state = TURN
				l.turn = 0.0
		TURN:
			_turn_round(l, dt * 1.05, bay_z)
		OUT:
			l.heading = -WESTWARD
			var room := AirRoad.east_limit(users(l), AirRoad.User.new(l.x, LIMO_HALF, AirRoad.EAST)) - l.x
			if room > 0.0:
				l.x += minf(room, dt * minf(15.0, 3.0 + (l.x - l.kerb) * 2.0))
			l.z = far_z
			if l.x > FROM:
				l.state = AWAY
	l.speed = absf(l.x - was) / dt if dt > 0.0 else 0.0


## A taxi that's away, for a kerb nobody's at (nor just pulling out of), or null.
func _free_taxi() -> Vehicle:
	for t in taxis:
		if not t.here() and not taxis.any(func(y: Vehicle) -> bool: return y.kerb == t.kerb and (y.state == IN or y.state == STOP or (y.state == OUT and y.x > y.kerb - 7.0))):
			return t
	return null


## The taxis, bringing passengers `rate` times as often as an airport with nothing built.
func update_taxis(dt: float, rate: float, rand: Callable) -> void:
	_spawn_in -= dt * rate
	if _spawn_in <= 0.0:
		var coming := 0
		for t in taxis:
			coming += t.riders if t.here() else 0
		var people := _air.passengers
		if people.all.size() + coming < _air.max_passengers() and people.line.size() + coming < _air.layout.raw.desk.queue.size():
			var taxi := _free_taxi()
			if taxi != null:
				var group: Array = _rules.passengers.group
				taxi.riders = int(Geo.js_round(group[0] + rand.call() * (group[1] - group[0])))
				taxi.state = IN
				taxi.x = FROM
				taxi.speed = FAR_SPEED
				taxi.swing = 0.0
				_spawn_in = _rules.passengers.spawnSeconds * taxi.riders
	for t in taxis:
		if t.here():
			_drive_taxi(t, dt, rand)


func _drive_taxi(t: Vehicle, dt: float, rand: Callable) -> void:
	# (Each keeps its distance from whatever's ahead in the near lane, and swings out past the limousine.)
	var out := 0.0
	if t.state == STOP:
		t.timer -= dt
		if t.timer <= 0.0:
			if t.riders > 0 and _air.passengers.spawn(Vector2(t.kerb + (0.7 if t.riders % 2 else -0.7), lane_z - 1.5), _patience()):
				t.riders -= 1
				t.timer = 0.45
			else:
				t.riders = 0
				t.state = OUT
	else:
		var me := AirRoad.User.new(t.x, TAXI_HALF, AirRoad.WEST)
		var others := users(t)
		var limit := AirRoad.west_limit(others, me)
		if t.state == IN:
			var left := t.x - maxf(t.kerb, limit)
			# (Quicker along the far stretch of road, so it's at its kerb as soon as it was when the road was shorter.)
			var cap := minf(FAR_SPEED, maxf(16.0, left * 0.3))
			t.speed = AirRoad.ease_to(t.speed, maxf(2.5, minf(cap, left * 1.7)) if left > 0.02 else 0.0, dt, 20.0)
			t.x -= minf(maxf(0.0, left), t.speed * dt)
			if t.x - t.kerb < 0.05:
				t.state = STOP
				t.timer = 0.3
				if _air.hearing(Vector2(t.kerb, lane_z)) > 0.7 and rand.call() < 0.25:
					_air.fx.sound("honk", 0.4)
		else:
			var room := t.x - limit
			t.speed = AirRoad.ease_to(t.speed, minf(minf(16.0, 3.0 + (t.kerb - t.x) * 2.0), maxf(0.0, room - 0.2) * 2.0), dt, 12.0)
			t.x -= minf(maxf(0.0, room), t.speed * dt)
			if t.x < TO:
				t.state = AWAY
		if t.state != STOP:
			out = AirRoad.swing_out(others, me)
	t.swing += (out - t.swing) * (1.0 - exp(-dt * 3.0))
	t.z = lane_z + SWING * t.swing
