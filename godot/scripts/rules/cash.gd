class_name CashSystem
extends RefCounted
## Physical cash piles: washes drop money on a pile (capped until a cashier is hired); walking over a pile vacuums it
## into the player's cash. The web game's src/systems/cash.ts; the scene draws each pile from `bills(id)`.

## The most bills drawn on a pile (a full stack at the cap).
const MAX_BILLS := 32

var _layout: TownLayout
var _tuning: Dictionary
var _state: GameState
var _fx: Fx
## Piles the hero has picked up (the Golden Mogul's lucky double counts them).
var _pickups := 0


func _init(layout: TownLayout, tuning: Dictionary, state: GameState, fx: Fx) -> void:
	_layout = layout
	_tuning = tuning
	_state = state
	_fx = fx


## Every pile there is (its id), for the scene to draw.
func pile_ids() -> Array:
	var ids: Array = _layout.piles.keys()
	for id in _state.piles:
		if not ids.has(id):
			ids.append(id)
	return ids


func pile_at(id: String) -> Vector2:
	return _layout.piles.get(id, Vector2.ZERO)


## Adds pay to a pile. Until the cashier is hired a pile caps (500) and anything over is lost; after that there's no cap.
func add(pile_id: String, amount: float) -> void:
	# A whole set worn (and placed) together: everything in its town pays more.
	amount = Geo.js_round(amount * Perks.boost_here(_state, "setPay"))
	var current: float = _state.piles.get(pile_id, 0.0)
	_state.piles[pile_id] = minf(pile_cap(), current + amount)


## Past the cap, cash keeps piling up once someone minds the money: the cashier, or a pad that keeps a till.
func _unlimited() -> bool:
	if _state.unlocked.has("cashier"):
		return true
	for pad in Data.pads:
		if pad.effects.get("till", false) and _state.unlocked.has(pad.id):
			return true
	return false


## What a pile holds at most: cash over it is lost (INF once someone minds the money).
func pile_cap() -> float:
	return INF if _unlimited() else float(_tuning.pileCap)


## The pile holding the most cash, for the cashier to walk to: {"id", "at", "cash"}, or {} if all are empty.
func fullest_pile() -> Dictionary:
	var best := ""
	for id in pile_ids():
		var amount: float = _state.piles.get(id, 0.0)
		if amount > 0.0 and (best.is_empty() or amount > _state.piles.get(best, 0.0)):
			best = id
	if best.is_empty():
		return {}
	return {"id": best, "at": pile_at(best), "cash": _state.piles[best]}


## Bills drawn on a pile: a full stack at the cap; past it (cashier hired) the stack just stays full.
func bills(id: String) -> int:
	var amount: float = _state.piles.get(id, 0.0)
	if amount <= 0.0:
		return 0
	return mini(MAX_BILLS, maxi(1, ceili(amount / _tuning.pileCap * MAX_BILLS)))


## Vacuums up any pile within reach of `collector` into the player's cash. True if anything was collected. The hero
## (`by_hero`) reaches further, and gets more for it, with some of the boutique's perks.
func update(collector: Vector2, by_hero := false) -> bool:
	var collected := false
	var reach: float = _tuning.collectRadius
	if by_hero:
		reach = maxf(reach + Perks.here(_state, "reach"), Perks.here(_state, "magnet"))
	for id in pile_ids():
		var amount: float = _state.piles.get(id, 0.0)
		if amount <= 0.0:
			continue
		var at := pile_at(id)
		if collector.distance_to(at) > reach:
			continue
		collected = true
		if by_hero:
			amount = Geo.js_round(amount * (1.0 + Perks.here(_state, "pickupValue")))
			# Every so many piles picked up, one is doubled (0.1: every 10th).
			var lucky := Perks.here(_state, "tenthDouble")
			_pickups += 1
			if lucky > 0.0 and _pickups % maxi(2, roundi(1.0 / lucky)) == 0:
				amount *= 2.0
				_fx.burst("confetti", Vector3(collector.x, 1.6, collector.y), 18, 3.0, 0.5)
		var shown := bills(id)
		_state.cash += amount
		_state.piles.erase(id)
		for i in mini(8, shown):
			_fx.fly(Vector3(at.x, 0.2 + i * 0.1, at.y), Vector3(collector.x, 1.2, collector.y), 0.25 + i * 0.03)
		_fx.sound("coins")
	return collected
