class_name Livestock
extends RefCounted
## The farm's animals (the web game's src/systems/animals.ts): hens lay eggs into nest boxes and cows fill the dairy's
## milk tank, on the clock, also while the game is closed. Whoever stands at the pen's work spot packs them onto their
## back (eggs six to a carton, milk a bottle at a time). Once the feed store is built, corn tipped into it feeds every
## animal: fed animals make goods faster, eating feed as they go. Unfed, they just work at their normal pace.

## The feed store's stock, in the town's supplies.
const FEED := "feed"


class Pen:
	var id: String
	## "hens" or "cows".
	var animal: String
	## Where the animals are, the egg table or the dairy, where to stand to pack, and the trough.
	var run: Rect2
	var table: Vector2
	var zone: Rect2
	var trough: Vector2


var pens: Array[Pen] = []
## Who is packing right now: Carrier -> {"pen": Pen, "progress": 0..1}.
var packing := {}
var _feeders: Array[Dictionary] = []
var _state: GameState
var _layout: TownLayout
## (pen id) -> float: how many animals a pen has (more with its upgrade).
var _animals: Callable
## (carrier, pen): a carton or bottle was packed; (carrier): a crate of corn went into the feed store.
var _on_packed: Callable
var _on_fed: Callable


func _init(state: GameState, layout: TownLayout, animals: Callable, on_packed: Callable = func(_c: Carrier, _p: Pen) -> void: pass, on_fed: Callable = func(_c: Carrier) -> void: pass) -> void:
	_state = state
	_layout = layout
	_animals = animals
	_on_packed = on_packed
	_on_fed = on_fed


## How a kind of animal works (tuning.json `animals`): {count, every, cap, perPack, packSeconds, fedSpeed, feedEach, good}.
static func def(animal: String) -> Dictionary:
	return Data.tuning.animals[animal]


## Opens a built pen: its animals start work now.
func add_pen(pad_id: String, now: float) -> void:
	var spot: Dictionary = _layout.raw.get("pens", {}).get(pad_id, {})
	if spot.is_empty() or pen(pad_id) != null:
		return
	var p := Pen.new()
	p.id = pad_id
	p.animal = spot.animal
	p.run = Geo.rect_of(spot.run)
	p.table = Geo.point(spot.table)
	p.zone = Geo.rect_of(spot.zone)
	p.trough = Geo.point(spot.trough)
	pens.append(p)
	if not _state.plots.has(pad_id + ".laid"):
		_state.plots[pad_id + ".laid"] = now


## Opens a built feed store.
func add_feeder(pad_id: String) -> void:
	var spot: Dictionary = _layout.raw.get("feeders", {}).get(pad_id, {})
	if spot.is_empty() or _feeders.any(func(f: Dictionary) -> bool: return f.id == pad_id):
		return
	_feeders.append({"id": pad_id, "zone": Geo.rect_of(spot.zone)})


func pen(id: String) -> Pen:
	for p in pens:
		if p.id == id:
			return p
	return null


## The first pen of a kind (the hen house, the cow barn), or null.
func first(animal: String) -> Pen:
	for p in pens:
		if p.animal == animal:
			return p
	return null


func has_feeder() -> bool:
	return not _feeders.is_empty()


## Units waiting in a pen: eggs in the nest boxes, bottles' worth of milk in the tank.
func made(p: Pen) -> float:
	return _state.supplies.get(p.id + "." + def(p.animal).good, 0.0)


## Cartons or bottles ready to pack at a pen.
func packs(p: Pen) -> int:
	return floori(made(p) / def(p.animal).perPack)


## Feed in the store (every animal eats from it).
func feed() -> float:
	return _state.supplies.get(FEED, 0.0)


## The animals are fed: there's a feed store and something in it.
func fed() -> bool:
	return has_feeder() and feed() >= 1.0


## Counts what every pen's animals have made up to `now` (wall-clock ms): while there's feed they work `fedSpeed` times
## as fast, each unit eating `feedEach`. A full pen stops. Time away counts up to `awayHours`; a clock set back starts
## counting afresh.
func work(now: float) -> void:
	for p in pens:
		var d := def(p.animal)
		var key := p.id + ".laid"
		var good_key: String = p.id + "." + d.good
		var since: float = _state.plots.get(key, now)
		var left := minf(now - since, Data.tuning.feed.awayHours * 3600000.0)
		if left <= 0.0 or made(p) >= d.cap:
			_state.plots[key] = now
			continue
		var counted := now - left
		# The Cowboy Hat: more eggs and milk.
		var perk := Perks.boost_here(_state, "livestock")
		var milk := Perks.boost_here(_state, "milk") if p.animal == "cows" else 1.0
		var ms: float = (d.every * 1000.0) / _animals.call(p.id)
		while made(p) < d.cap:
			var is_fed: bool = has_feeder() and feed() >= d.feedEach
			var per_unit: float = ms / (d.fedSpeed if is_fed else 1.0) / perk / milk
			if per_unit > left:
				break
			left -= per_unit
			counted += per_unit
			_state.supplies[good_key] = made(p) + 1.0
			if is_fed:
				_state.supplies[FEED] = feed() - d.feedEach
		# Part-made units carry over; a full pen wastes no time.
		_state.plots[key] = now if made(p) >= d.cap else Geo.js_round(counted)


## One frame: the animals work; whoever stands at a pen's work spot with room on their back packs a carton or bottle
## every `packSeconds`; whoever brings corn to the feed store tips it in, a crate at a time, while there's room.
func update(dt: float, now: float, carriers: Array) -> void:
	work(now)
	for carrier: Carrier in carriers:
		var at := carrier.position()
		var here: Pen = null
		if not carrier.full():
			for p in pens:
				if Geo.inside(at, p.zone) and packs(p) > 0:
					here = p
					break
		if here == null:
			packing.erase(carrier)
		else:
			var d := def(here.animal)
			var current: Dictionary = packing.get(carrier, {})
			var progress: float = (current.progress if current.get("pen") == here else 0.0) + (dt * carrier.hand_speed.call()) / d.packSeconds
			if progress < 1.0:
				packing[carrier] = {"pen": here, "progress": progress}
			else:
				packing.erase(carrier)
				_state.supplies[here.id + "." + d.good] = made(here) - d.perPack
				carrier.push(d.good)
				_on_packed.call(carrier, here)
		if carrier.timer > 0.0 or carrier.count("corn") == 0 or not wants_feed():
			continue
		if not _feeders.any(func(f: Dictionary) -> bool: return Geo.inside(at, f.zone)):
			continue
		carrier.remove("corn")
		_state.supplies[FEED] = feed() + Data.tuning.feed.perCrate
		carrier.timer = Data.tuning.supplies.handSeconds
		_on_fed.call(carrier)


## Room in the feed store for another crate of corn.
func wants_feed() -> bool:
	return has_feeder() and feed() + Data.tuning.feed.perCrate <= Data.tuning.feed.cap


## Running low: a farmhand should bring corn.
func hungry() -> bool:
	return has_feeder() and feed() < Data.tuning.feed.cap * 0.4


## Where corn is tipped in (the first feed store's spot), or null.
func feed_at() -> Variant:
	return (_feeders[0].zone as Rect2).get_center() if has_feeder() else null
