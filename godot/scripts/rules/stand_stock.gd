class_name StandStock
extends RefCounted
## The crates and cartons at each of a farm's stalls, kept in the town's supplies ("stand.veg", "stand.eggs"): the web
## game's src/systems/crops.ts StandStock. Carriers in reach hand theirs over one at a time, up to what it holds; every
## villager served fills a basket with one of each good the stall has.

## How far round a stall's serving zone a carrier can hand over crates: from the gap behind the counter, and from just
## in front of the counter or behind the back shelf too (where someone walking straight at it is stopped).
const DROP_REACH := 1.2

var _state: GameState
## () -> float: extra crates each stall holds, from what's built (the barn).
var _extra: Callable
## (carrier, stand id): a crate was just handed over (the tutorial listens).
var _on_drop: Callable


func _init(state: GameState, extra: Callable, on_drop: Callable = func(_c: Carrier, _id: String) -> void: pass) -> void:
	_state = state
	_extra = extra
	_on_drop = on_drop


func capacity() -> int:
	return int(Data.tuning.farm.standCapacity + _extra.call())


func stock(stand_id: String, good: String) -> int:
	return int(_state.supplies.get(stand_id + "." + good, 0))


func add(stand_id: String, good: String, n: int) -> void:
	_state.supplies[stand_id + "." + good] = stock(stand_id, good) + n


## Everything at a stall, whatever the good.
func total(stand_id: String) -> int:
	var sum := 0
	for good: String in Data.good_ids:
		sum += stock(stand_id, good)
	return sum


## Room for more.
func has_room(stand_id: String) -> bool:
	return total(stand_id) < capacity()


## Is a point close enough to a stall (its serving zone) to hand crates over?
static func in_reach(p: Vector2, zone: Rect2) -> bool:
	return Geo.inside(p, zone.grow(DROP_REACH))


## One frame: carriers by a stall with room hand over a crate each `handSeconds`. `stands`: [{"id", "zone"}].
func update(stands: Array, carriers: Array) -> void:
	for carrier: Carrier in carriers:
		if carrier.timer > 0.0 or carrier.stack.is_empty():
			continue
		for stand: Dictionary in stands:
			if not in_reach(carrier.position(), stand.zone) or not has_room(stand.id):
				continue
			var good: String = carrier.stack.back()
			carrier.remove(good)
			add(stand.id, good, 1)
			carrier.timer = Data.tuning.supplies.handSeconds
			_on_drop.call(carrier, stand.id)
			break


## A villager is served: they fill a basket with one of everything the stall has (a crate of each crop, a carton of
## eggs), so each good the farm adds is another sale. Empty if the stall is.
func take_basket(stand_id: String) -> Array[String]:
	var basket: Array[String] = []
	for good: String in Data.good_ids:
		if stock(stand_id, good) > 0:
			basket.append(good)
			add(stand_id, good, -1)
	return basket
