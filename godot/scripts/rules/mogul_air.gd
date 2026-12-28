class_name MogulAir
extends RefCounted
## Mogul Air at home (the web game's src/core/skyportGame.ts, Parts C and D): the player's own planes on their stands,
## sent off to the city picked at the office's board (or, left alone a while, one of their own choosing), home with the
## takings; and the hangar a worn one comes home to, to be serviced by the hero or the mechanic. Where they fly and what
## they bring is Airline's.

## Each plane's own stand.
const STANDS := ["mogul", "mogul2"]
const BOARD_REACH := 1.0
const SERVICE_REACH := 1.1

var airline: Airline
## Planes in the fleet; the hangar's built.
var fleet := 1
var hangar := false
## Seconds each plane's stood at home since it landed.
var home_for: Array[float] = [0.0, 0.0]
## The plane in (or on its way to) the hangar (-1: none), how far its service has got (1: done), and whether someone's at
## it now.
var in_hangar := -1
var progress := 0.0
var working := false
## The hangar's doors are open: a plane's coming in or going.
var doors_open := false
## Someone's at the office's board (the scene opens the routes when `routes_asked`, and clears it).
var on_board := false
var board: Vector2
var service_spot: Vector2
## Every city's been paid home from since this last changed: the office's board and shelf want looking at again.
var changes := 0
var _air: AirportRules
var _rules: Dictionary = Data.tuning.airport
var _clank_in := 0.0


func _init(air: AirportRules, rand: Callable) -> void:
	_air = air
	airline = Airline.new(_rules.airline, air.state.supplies, _rules.hangar, rand)
	board = Geo.point(air.layout.raw.mogul.board)
	service_spot = Geo.point(air.layout.raw.hangar.service)


## The number that says plane `k`'s out on a trip (its takings are paid once it's home).
static func _trip(k: int) -> String:
	return "air.trip.2" if k > 0 else "air.trip"


## The office opens: the first plane comes in to its stand (away on a trip, it's back when that's done).
func open() -> void:
	_air.airfield.open_gate(STANDS[0], 0.0, true)
	if airline.away_of(0) <= 0.0:
		_come_home(0)


## The second plane.
func grow() -> void:
	fleet = 2
	_air.airfield.open_gate(STANDS[1], 0.0, true)
	if airline.away_of(1) <= 0.0:
		_come_home(1)


func open_hangar() -> void:
	hangar = true
	airline.wears = true
	_air.airfield.open_gate("hangar", 0.0, true)


## Which of the planes a stand's plane is (-1: not one of them).
func plane_of(gate: String) -> int:
	return in_hangar if gate == "hangar" else STANDS.find(gate)


## Plane `k` while it's home: on its own stand, or in the hangar.
func home_flight(k: int) -> AirFlight:
	var f := _air.airfield.parked_at(STANDS[k])
	return f if f != null else _air.airfield.parked_at("hangar") if in_hangar == k else null


## Whether plane `k`'s home and can be sent off (serviced first, if it's in the hangar).
func can_send(k: int) -> bool:
	var plane := home_flight(k)
	return plane != null and not plane.cleared and not (plane.gate == "hangar" and progress < 1.0)


## The first of the planes that's home and can be sent off, or -1.
func ready_plane() -> int:
	for k in fleet:
		if can_send(k):
			return k
	return -1


## The plane in the hangar while it wants servicing, or null.
func in_service() -> AirFlight:
	var plane := _air.airfield.parked_at("hangar") if hangar and in_hangar >= 0 and progress < 1.0 else null
	return plane if plane != null and not plane.cleared else null


## Plane `k`'s on its way home: to the hangar if it's worn and the hangar's free, else to its own stand.
func _come_home(k: int) -> void:
	if hangar and airline.worn(k) and in_hangar < 0 and _air.airfield.at("hangar") == null and not _air.airfield.calling("hangar"):
		in_hangar = k
		progress = 0.0
		_air.airfield.call_plane("hangar")
	else:
		_air.airfield.call_plane(STANDS[k])


## What a trip's takings, and its time, are multiplied by.
func pay() -> float:
	return _air.factor("price", "mogul.price") * _air.pay_bonus()


func time() -> float:
	return _air.factor("speed", "mogul.speed")


static func city_name(id: String) -> String:
	return Words.t("city_" + id)


## Sends plane `k` (the first that's home, unless said) to a city.
func fly(id: String, k := -2) -> void:
	var which := maxi(0, ready_plane() if k == -2 else k)
	var city := airline.choose(id, which)
	if city.is_empty():
		return
	var plane := home_flight(which)
	if plane != null and can_send(which):
		plane.cleared = true
		_air.fx.floater("%s %s" % [city.icon, Words.t("mogulOff", {"city": city_name(id)})], Vector3(plane.x, 5.0, plane.z + 1.5), "star")
		_air.fx.sound("chime")
	changes += 1
	_air.save_asked = true


## A plane of its own is on its stand (or in the hangar): home from a trip, if it was on one.
func parked(flight: AirFlight, k: int) -> void:
	home_for[k] = 0.0
	if not airline.route_of(k).is_empty() and airline.away_of(k) <= 0.0 and _air.state.supplies.get(_trip(k), 0.0) > 0.0:
		_air.state.supplies[_trip(k)] = 0.0
		_homecoming(k, flight)


## A plane of its own has left the airport: away for the route's time.
func gone(flight: AirFlight, k: int) -> void:
	if k >= 0 and not airline.route_of(k).is_empty():
		airline.depart(1.0 / time(), k)
		_air.state.supplies[_trip(k)] = 1.0
		changes += 1
	if flight.gate == "hangar":
		in_hangar = -1
		progress = 0.0


## Plane `k` home from a trip: the takings on the pile by the office, the city opened, maybe a souvenir for the shelf.
func _homecoming(k: int, flight: AirFlight) -> void:
	var fresh := airline.wears and airline.fresh_of(k) > 0.0
	var back := airline.homecoming(pay(), k)
	if back.is_empty():
		return
	var fx := _air.fx
	var at := _air.pile_at("mogul")
	_air.cash.add("mogul", back.takings)
	fx.floater("+%s ✈️" % Economy.format_cash(back.takings), Vector3(at.x, 1.2, at.y), "cash")
	var top := Vector3(flight.x, 5.2, flight.z + 1.5)
	fx.floater("%s %s" % [back.city.icon, Words.t("newCity" if back.first else "mogulHome", {"city": city_name(back.city.id)})], top, "star")
	# (Fresh from the hangar it brings home more; worn, it wants servicing.)
	if fresh:
		fx.floater("✨ " + Words.t("hangarFresh", {"n": int(Geo.js_round(_rules.hangar.freshBonus * 100.0))}), top + Vector3(0.0, 1.8, 0.0), "tip")
	elif back.worn and flight.gate != "hangar":
		fx.floater("🔧 " + Words.t("hangarWorn"), top + Vector3(0.0, 1.8, 0.0), "star")
	if back.souvenir:
		fx.floater("🎁 " + Words.t("souvenirNew", {"name": Words.t("souv_" + back.city.id)}), top + Vector3(0.0, 1.0, 0.0), "tip")
		fx.burst("sparkle", Vector3(at.x, 1.4, at.y), 18, 3.5, 1.0)
		fx.sound("reward")
	_air.state.counts["destinations"] = airline.opened_count()
	_air.state.counts["souvenirs"] = airline.souvenir_count()
	_air.count_mission("routes")
	_air.paid(back.takings, true)
	changes += 1
	_air.save_asked = true


## One step of the planes at home and away, and the office's board.
func update(dt: float) -> void:
	for k in fleet:
		if airline.update(dt * _air.boost, k):
			_come_home(k)
		if not can_send(k):
			continue
		home_for[k] += dt
		# Left alone a while, it's off again by itself.
		if home_for[k] > _rules.airline.waitSeconds:
			fly(airline.next(k).id, k)
	var on := _air.near(_air.hero.position, board, BOARD_REACH)
	if on and not on_board:
		_air.routes_asked = true
	on_board = on


## The hangar: the plane in it serviced by whoever's quicker, the hero at the service pad or the mechanic.
func work_hangar(dt: float, rand: Callable) -> void:
	if not hangar:
		return
	var plane := in_service()
	working = false
	if plane != null:
		var by_hero := Perks.boost_here(_air.state, "handWork") if _air.near(_air.hero.position, service_spot, SERVICE_REACH) else 0.0
		var mechanic := _air.crew.member("engineer")
		var by_mechanic := _air.crew.work_rate("engineer", "engineer", _rules.hangar.mechanicRate) if mechanic != null and mechanic.job == AirCrew.WORKING else 0.0
		var rate: float = maxf(by_hero, by_mechanic) / (_rules.hangar.seconds * _air.factor("speed", "hangar.speed"))
		working = rate > 0.0
		if working:
			progress = minf(1.0, progress + dt * _air.boost * rate)
			# Sparks off the engine now and then, the clank of a spanner.
			_clank_in -= dt
			if _clank_in <= 0.0:
				_clank_in = 0.7 + rand.call() * 0.6
				_air.fx.sound("clank", _air.hearing(service_spot) * 0.6)
				_air.fx.burst("sparkle", Vector3(plane.x + 2.4, Data.airport().planes.prop.wingY - 0.4, plane.z + 1.6), 4, 2.0, 0.3)
			if progress >= 1.0:
				_serviced(plane)
	# Its doors open for a plane coming in or going, shut while it's being worked on.
	var moving := false
	for f in _air.airfield.flights:
		if f.gate == "hangar" and (f.phase == AirFlight.TAXI_IN or f.phase == AirFlight.PUSHBACK or (f.phase == AirFlight.PARKED and f.cleared)):
			moving = true
	if moving != doors_open:
		doors_open = moving
		var hall := Geo.rect_of(_air.layout.raw.hangar.hall)
		_air.fx.sound("open", _air.hearing(Vector2(hall.get_center().x, hall.position.y)))
		_air.fx.sound("clank", _air.hearing(service_spot) * 0.5)


func _serviced(plane: AirFlight) -> void:
	airline.service(in_hangar)
	_air.count("serviced")
	home_for[in_hangar] = 0.0
	_air.fx.floater("🔧 " + Words.t("hangarDone"), Vector3(plane.x, 5.2, plane.z + 1.5), "star")
	_air.fx.burst("sparkle", Vector3(plane.x, 2.4, plane.z), 26, 4.0, 1.2)
	_air.fx.sound("reward")
	_air.save_asked = true


## Where plane `k` is, for the routes' card: away, leaving, coming in, in for its service, or home to be sent off.
func status_of(k: int) -> String:
	var plane := home_flight(k)
	var route := airline.route_of(k)
	var away := airline.away_of(k)
	if away > 0.0 and not route.is_empty():
		return Words.t("routeAway", {"city": city_name(route.id), "time": Words.clock(away)})
	if plane != null and plane.cleared and not route.is_empty():
		return Words.t("routeLeaving", {"city": city_name(route.id)})
	if plane == null:
		return Words.t("routeComing")
	if not can_send(k):
		return "🔧 " + Words.t("hangarChip")
	return Words.t("routeHome", {"city": city_name(route.id)}) if not route.is_empty() else Words.t("routeFirst")
