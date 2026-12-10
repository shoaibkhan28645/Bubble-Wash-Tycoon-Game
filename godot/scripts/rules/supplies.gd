class_name Supplies
extends RefCounted
## Soap, towels and wax (the web game's src/systems/supplies.ts, without the drawing). Deliveries restock the shelf;
## carriers pick up what the stations need and drop it off; each car uses one unit, and a station that runs out
## stops. Stock is in state.supplies: "shelf.soap" (items on the shelf), "bay1.soap" (uses left at the station).

const SHELF := "soap"
const TYPES := ["soap", "towel", "wax"]

var _state: GameState
var _layout: TownLayout
## () -> Array[Station]
var _stations: Callable
var _fx: Fx
## (carrier: Carrier) -> void: called whenever a carrier drops supplies at a station (the tutorial listens).
var _on_drop: Callable
var _restock_timer := 0.0


func _init(state: GameState, layout: TownLayout, stations: Callable, fx: Fx, on_drop: Callable = func(_c: Carrier) -> void: pass) -> void:
	_state = state
	_layout = layout
	_stations = stations
	_fx = fx
	_on_drop = on_drop


## Station stock is counted in uses (cars); each item carried in adds several.
static func max_uses() -> float:
	return Data.tuning.stations.supplyCapacity * Data.tuning.stations.usesPerItem


## Called by traffic when a car needs this station's supply.
func take(station: Station) -> bool:
	if station.supply.is_empty():
		return true
	var key := station.id + "." + station.supply
	var stock: float = _state.supplies.get(key, 0.0)
	if stock <= 0.0:
		return false
	_state.supplies[key] = stock - 1.0
	return true


func update(dt: float, carriers: Array) -> void:
	var has_shelf := _state.unlocked.has(SHELF)
	for station: Station in _stations.call():
		_assign_supply(station, has_shelf)
	if not has_shelf:
		return
	_restock(dt)
	for carrier: Carrier in carriers:
		if carrier.timer > 0.0:
			continue
		if _drop_off(carrier) or _pick_up(carrier):
			carrier.timer = Data.tuning.supplies.handSeconds


## Types the shelf stocks: soap, plus towels and wax once their stations exist.
func types() -> Array[String]:
	var used := {}
	for station: Station in _stations.call():
		if not station.supply.is_empty():
			used[station.supply] = true
	var out: Array[String] = []
	for t: String in TYPES:
		if used.has(t):
			out.append(t)
	return out


## How many more items of a type the stations could take, minus what's already being carried.
func need(type: String, carriers: Array = []) -> int:
	var room := 0
	for station: Station in _stations.call():
		if station.supply != type:
			continue
		var uses: float = _state.supplies.get(station.id + "." + type, 0.0)
		room += floori((max_uses() - uses) / Data.tuning.stations.usesPerItem)
	for c: Carrier in carriers:
		room -= c.count(type)
	return room


## Items' worth of stock in the emptiest station that uses this type.
func lowest_stock(type: String) -> float:
	var low := INF
	for station: Station in _stations.call():
		if station.supply == type:
			low = minf(low, _state.supplies.get(station.id + "." + type, 0.0) / Data.tuning.stations.usesPerItem)
	return low


## A station has run dry (offer the instant-delivery reward).
func any_empty() -> bool:
	for s: Station in _stations.call():
		if not s.supply.is_empty() and _state.supplies.get(s.id + "." + s.supply, 0.0) <= 0.0:
			return true
	return false


## Some station could take more (the instant delivery would fill something).
func any_short() -> bool:
	for s: Station in _stations.call():
		if not s.supply.is_empty() and _state.supplies.get(s.id + "." + s.supply, 0.0) < max_uses():
			return true
	return false


## Rewarded ad: every station filled to the top at once.
func fill_all() -> void:
	for s: Station in _stations.call():
		if not s.supply.is_empty():
			_state.supplies[s.id + "." + s.supply] = max_uses()


## One of its items back on the shelf (put back, or put down by the hero), as far as there's room.
func put_back(type: String) -> void:
	var key := "shelf." + type
	_state.supplies[key] = minf(shelf_capacity(), _state.supplies.get(key, shelf_capacity()) + 1.0)


func shelf_capacity() -> float:
	return Data.tuning.supplies.shelfCapacity + Economy.level_step(Data.upgrades.kinds.storage, _state.level(SHELF + ".storage"))


## Items of a type on the shelf (a full shelf until it's first used).
func on_shelf(type: String) -> float:
	return _state.supplies.get("shelf." + type, shelf_capacity())


## Once the shelf exists, each station uses its supply from stations.json: soap in the bays, towels at the dryer,
## wax...
func _assign_supply(station: Station, has_shelf: bool) -> void:
	var wanted: String = ""
	if has_shelf and station.def.get("supply") != null:
		wanted = station.def.supply
	if wanted == station.supply:
		return
	station.supply = wanted
	# A station starts full the first time it needs a supply.
	var key := station.id + "." + wanted
	if not wanted.is_empty() and not _state.supplies.has(key):
		_state.supplies[key] = max_uses()


func _restock(dt: float) -> void:
	_restock_timer += dt
	if _restock_timer < Data.tuning.supplies.restockSeconds:
		return
	_restock_timer = 0.0
	var cap := shelf_capacity()
	for type in types():
		var key := "shelf." + type
		_state.supplies[key] = minf(cap, _state.supplies.get(key, cap) + 1.0)


func _pick_up(carrier: Carrier) -> bool:
	if not _layout.pads.has(SHELF):
		return false
	var at: Vector2 = _layout.pads[SHELF]
	if carrier.position().distance_to(at) > Data.tuning.supplies.reach:
		return false
	# First put back anything no station can take, so it never clogs the carrier's hands.
	var seen := {}
	for type in carrier.stack:
		if seen.has(type):
			continue
		seen[type] = true
		if need(type, [carrier]) >= 0:
			continue
		carrier.remove(type)
		put_back(type)
		_fx.sound("drop")
		return true
	if carrier.full():
		return false
	# Most urgent first: the type whose emptiest station is lowest (an empty one blocks cars).
	var best := ""
	var best_low := INF
	for type in types():
		if need(type, [carrier]) <= 0 or on_shelf(type) <= 0.0:
			continue
		var low := lowest_stock(type) + carrier.count(type)
		if low < best_low:
			best = type
			best_low = low
	if best.is_empty():
		return false
	_state.supplies["shelf." + best] = on_shelf(best) - 1.0
	carrier.push(best)
	_fx.sound("pick")
	return true


func _drop_off(carrier: Carrier) -> bool:
	for station: Station in _stations.call():
		var type := station.supply
		if type.is_empty() or carrier.count(type) == 0 or not Geo.inside(carrier.position(), station.zone):
			continue
		var key := station.id + "." + type
		var stock: float = _state.supplies.get(key, 0.0)
		if stock + Data.tuning.stations.usesPerItem > max_uses():
			continue
		carrier.remove(type)
		_state.supplies[key] = stock + Data.tuning.stations.usesPerItem
		_fx.sound("drop")
		_on_drop.call(carrier)
		return true
	return false
