class_name BarnStore
extends RefCounted
## The barn as a store (the web game's src/systems/barn.ts): crates unloaded at its doors (from the pickup, the baker,
## or anyone's back) are kept in the barn, and the barn hands them on by itself: a crate to the stand whenever it has
## room, and to any van in the yard waiting for that good.

const KEY := "barnstore."

## (good) -> int: crates of a good kept back, not passed on (the mill's corn and apples).
var keep: Callable = func(_good: String) -> int: return 0
var _state: GameState
## Where crates are unloaded (in front of the barn doors).
var door: Rect2
## () -> float: how many crates the barn holds.
var _capacity: Callable
var _restock := 0.0
var _vans := 0.0


func _init(state: GameState, barn_door: Rect2, capacity: Callable) -> void:
	_state = state
	door = barn_door
	_capacity = capacity


func count(good: String) -> int:
	return int(_state.supplies.get(KEY + good, 0))


func total() -> int:
	var sum := 0
	for good: String in Data.good_ids:
		sum += count(good)
	return sum


func has_room() -> bool:
	return total() < _capacity.call()


## One frame: carriers at the doors unload a crate each `handSeconds`; then the barn passes a crate on to the stand
## `stand_id` ("" for none) every `restockSeconds` if it has room, and loads the vans waiting for what it holds.
func update(dt: float, carriers: Array, stand_id: String, stock: StandStock, vans: Array, deliveries: Deliveries) -> void:
	for carrier: Carrier in carriers:
		if carrier.timer > 0.0 or carrier.stack.is_empty() or not Geo.inside(carrier.position(), door) or not has_room():
			continue
		var good: String = carrier.stack.back()
		carrier.remove(good)
		_add(good, 1)
		carrier.timer = Data.tuning.supplies.handSeconds
	var every: float = Data.tuning.barn.restockSeconds
	_restock += dt
	if stand_id != "" and _restock >= every:
		_restock = 0.0
		# The good the stand has least of, among what the barn holds.
		var best := ""
		var least := 0
		for good: String in Data.good_ids:
			if count(good) > keep.call(good) and (best == "" or stock.stock(stand_id, good) < least):
				best = good
				least = stock.stock(stand_id, good)
		if best != "" and stock.has_room(stand_id):
			_add(best, -1)
			stock.add(stand_id, best, 1)
	_vans += dt
	if _vans >= every / 2.0:
		_vans = 0.0
		for van: String in vans:
			var wants := deliveries.wants(van)
			if wants.is_empty() or count(wants.good) <= keep.call(wants.good):
				continue
			_add(wants.good, -1)
			deliveries.fill(van)


## Takes a crate out (the bakery's mill). False if there's none.
func take(good: String) -> bool:
	if count(good) <= 0:
		return false
	_add(good, -1)
	return true


## Puts crates straight into the barn (the pickup), as many as fit. Returns how many went in.
func store(good: String, n: int) -> int:
	var fits := maxi(0, mini(n, int(_capacity.call()) - total()))
	_add(good, fits)
	return fits


func _add(good: String, n: int) -> void:
	_state.supplies[KEY + good] = count(good) + n
