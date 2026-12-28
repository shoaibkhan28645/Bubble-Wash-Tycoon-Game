class_name Airline
extends RefCounted
## Mogul Air (the web game's src/systems/airline.ts): the player's own planes, in their colours. From its stand each
## flies a route the player picks on the office's board (or, left alone a while, one of its own choosing); it's away for
## the route's time and comes home with the takings, and now and then a souvenir from the city for the office's shelf.
## Cities come in three tiers, further and better paid: a tier opens once enough of the one before have been flown to,
## and every full tier of souvenirs puts a little on every fare at the airport. Once there's a hangar, every trip wears a
## plane (further cities more); a worn plane brings home less, until it's serviced, after which its next few trips bring
## home more. Kept in the town's numbers (state.supplies): air.open.<city>, air.souv.<city>, air.route (the last city +
## 1), air.away (seconds left on the trip; 0 at home), air.wear, air.fresh; the second plane's end in ".2".

## Whether trips wear the planes (once there's a hangar to service them in).
var wears := false
var cities: Array
var _rules: Dictionary
var _hangar: Dictionary
var _store: Dictionary
var _rand: Callable


func _init(rules: Dictionary, store: Dictionary, hangar: Dictionary, rand: Callable = randf) -> void:
	_rules = rules
	cities = rules.cities
	_store = store
	_hangar = hangar
	_rand = rand


## A number's key for plane `k` (the first plane's are the plain ones).
static func _key(name: String, k: int) -> String:
	return "%s.%d" % [name, k + 1] if k > 0 else name


func opened(id: String) -> bool:
	return _store.get("air.open." + id, 0.0) > 0.0


func has_souvenir(id: String) -> bool:
	return _store.get("air.souv." + id, 0.0) > 0.0


func opened_count() -> int:
	return cities.filter(func(c: Dictionary) -> bool: return opened(c.id)).size()


func souvenir_count() -> int:
	return cities.filter(func(c: Dictionary) -> bool: return has_souvenir(c.id)).size()


func tier_of(tier: int) -> Array:
	return cities.filter(func(c: Dictionary) -> bool: return int(c.tier) == tier)


## Whether a tier's cities can be flown to: the first always; the next once enough of the one before have been.
func unlocked(tier: int) -> bool:
	return tier <= 1 or tier_of(tier - 1).filter(func(c: Dictionary) -> bool: return opened(c.id)).size() >= _rules.unlock


## How many tiers' souvenirs are all on the shelf, and what they put on every fare.
func full_sets() -> int:
	var n := 0
	for tier in range(1, int(cities[-1].tier) + 1):
		if tier_of(tier).all(func(c: Dictionary) -> bool: return has_souvenir(c.id)):
			n += 1
	return n


func fare_bonus() -> float:
	return full_sets() * _rules.setBonus


## Plane `k`'s last route, or {} before its first.
func route_of(k: int) -> Dictionary:
	var i := int(_store.get(_key("air.route", k), 0.0)) - 1
	return cities[i] if i >= 0 and i < cities.size() else {}


## Seconds left on plane `k`'s trip (0: at home); how worn it is (0 new, 1 and more: badly), whether it wants servicing;
## and trips left on its fresh service.
func away_of(k: int) -> float:
	return _store.get(_key("air.away", k), 0.0)


func wear_of(k: int) -> float:
	return _store.get(_key("air.wear", k), 0.0)


func worn(k: int) -> bool:
	return wear_of(k) >= _hangar.serviceAt


func fresh_of(k: int) -> float:
	return _store.get(_key("air.fresh", k), 0.0)


## Plane `k` serviced in the hangar: good as new, and its next few trips bring home more.
func service(k: int) -> void:
	_store[_key("air.wear", k)] = 0.0
	_store[_key("air.fresh", k)] = float(_hangar.freshTrips)


## Where plane `k` flies when it's left alone at home: somewhere it's never been (of the tiers that are open), else
## somewhere it's not brought a souvenir home from yet, else the best-paying city it can fly to (for the time it takes);
## never where the other plane's off to, if there's anywhere else.
func next(k: int) -> Dictionary:
	var other := route_of(0 if k > 0 else 1)
	var can := cities.filter(func(c: Dictionary) -> bool: return unlocked(int(c.tier)))
	for wanted: Array in [can.filter(func(c: Dictionary) -> bool: return not opened(c.id)), can.filter(func(c: Dictionary) -> bool: return not has_souvenir(c.id))]:
		for city: Dictionary in wanted:
			if city.id != other.get("id", ""):
				return city
		if not wanted.is_empty():
			return wanted[0]
	var best: Dictionary = can[0]
	for city: Dictionary in can:
		if city.takings / city.seconds > best.takings / best.seconds:
			best = city
	return best


## Sets plane `k` off for a city (if its tier's open; {} if not): the trip's clock starts once the plane's gone.
func choose(id: String, k := 0) -> Dictionary:
	for i in cities.size():
		if cities[i].id == id and unlocked(int(cities[i].tier)):
			_store[_key("air.route", k)] = i + 1.0
			return cities[i]
	return {}


## Plane `k` off on its chosen route (it's left the airport): away for `speed`-shortened time.
func depart(speed := 1.0, k := 0) -> void:
	var city := route_of(k)
	if not city.is_empty():
		_store[_key("air.away", k)] = city.seconds / speed


## One step of plane `k`'s trip: true the moment it's over (the plane's on its way back).
func update(dt: float, k := 0) -> bool:
	var left := away_of(k)
	if left <= 0.0:
		return false
	_store[_key("air.away", k)] = maxf(0.0, left - dt)
	return left <= dt


## Plane `k` home from its route: {"city", "takings" (`pay` times the city's, less if it was worn, more on a fresh
## service), "souvenir": it brought the city's, "first": the first time from there, "worn": it wants the hangar now}, or
## {} if it had none.
func homecoming(pay := 1.0, k := 0) -> Dictionary:
	var city := route_of(k)
	if city.is_empty():
		return {}
	var first := not opened(city.id)
	_store["air.open." + city.id] = 1.0
	var souvenir: bool = not has_souvenir(city.id) and _rand.call() < (_rules.firstSouvenir if first else _rules.souvenirChance)
	if souvenir:
		_store["air.souv." + city.id] = 1.0
	var factor := 1.0
	if wears:
		if worn(k):
			factor *= 1.0 - _hangar.wornPenalty
		var fresh := fresh_of(k)
		if fresh > 0.0:
			factor *= 1.0 + _hangar.freshBonus
			_store[_key("air.fresh", k)] = fresh - 1.0
		_store[_key("air.wear", k)] = wear_of(k) + _hangar.wear[int(city.tier) - 1]
	return {"city": city, "takings": Geo.js_round(city.takings * pay * factor), "souvenir": souvenir, "first": first, "worn": worn(k)}
