class_name Perks
## The boutique's perks (the web game's src/systems/perks.ts): what the hero wears, the decorations up, whole sets and
## the rank reached make things faster or pay more. Each kind adds up over everything working, capped; the perks that
## raise pay share one cap in a town.

## The most a kind adds up to, whatever is worn (and ranks reached, for walking).
const CAPS := {"walk": 0.25, "handWork": 0.25, "carry": 3.0, "reach": 2.0, "arrivals": 0.15, "patience": 0.25, "magnet": 6.0, "litter": 4.0}
## Perks counted in whole items: a level adds one more.
const COUNTED := ["carry", "staffCarry"]
## The perks that raise pay, each with the most of a town's income it can touch; together they lift a town's income by
## at most PAY_CAP (worn past it, each gives its share of the cap).
const PAY_SHARE := {
	"pickupValue": 1.0, "tenthDouble": 1.0, "setPay": 1.0, "tips": 0.2, "staffTips": 0.2, "tipsAll": 0.2, "vipPay": 0.25,
	"monster": 0.2, "rushPay": 0.3, "contracts": 0.2, "rideTickets": 0.6, "perfectLaunch": 0.2, "onTime": 0.25,
	"takeoff": 0.2, "martSpend": 0.2, "carOfDay": 0.1, "buyerOfDay": 0.15, "perfectDay": 0.15, "shopSpend": 0.25,
	"onTimePay": 0.8,
}
const PAY_CAP := 0.25

## The last table worked out, and what it was worked out for (perks are read many times a frame).
static var _cached_key := ""
static var _cached := {}
static var _seen_state := 0
static var _seen_at := -1.0
static var _seen_town := ""
## Goes up whenever something's bought, put on, taken off, put up or put away: what shows it looks again.
static var changes := 0


## A perk at an item's level: each level past the first adds half of it again (+10%, +15%, +20%), or one more item.
static func leveled(perk: Dictionary, level: int) -> Dictionary:
	if level <= 1:
		return perk
	var out := perk.duplicate()
	out.value = perk.value + (level - 1) if COUNTED.has(perk.kind) else perk.value * (1.0 + 0.5 * (level - 1))
	return out


## Every perk working: [{"id", "name", "perk", "set"}], from the items worn or up and the whole sets.
static func sources(state: GameState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in Wardrobe.active_items(state):
		if item.has("perk"):
			out.append({"id": item.id, "name": item.name, "perk": leveled(item.perk, Wardrobe.item_level(state, item.id)), "set": false})
	for s in Wardrobe.active_sets(state):
		out.append({"id": s.id, "name": s.name, "perk": s.bonus, "set": true})
	return out


static func works_in(perk: Dictionary, town: String) -> bool:
	return not perk.has("town") or perk.town == town


## A kind's total from every source (and ranks, for walking), before any cap.
static func _raw(from: Array[Dictionary], rank_walk: float, kind: String, town: String) -> float:
	var sum := rank_walk if kind == "walk" else 0.0
	for s in from:
		if s.perk.kind == kind and works_in(s.perk, town):
			sum += s.perk.value
	return sum


## How much the pay perks would lift a town's income together, each on its share of it (before the cap).
static func pay_lift(from: Array[Dictionary], town: String) -> float:
	var total := 0.0
	for kind: String in PAY_SHARE:
		total += _raw(from, 0.0, kind, town) * PAY_SHARE[kind]
	return total


## Every kind's capped total in a town.
static func _table(from: Array[Dictionary], rank_walk: float, town: String) -> Dictionary:
	var table := {}
	var kinds := {"walk": true}
	for s in from:
		kinds[s.perk.kind] = true
	var lift := pay_lift(from, town)
	for kind: String in kinds:
		var sum := _raw(from, rank_walk, kind, town)
		if sum <= 0.0:
			continue
		if PAY_SHARE.has(kind):
			table[kind] = sum * PAY_CAP / lift if lift > PAY_CAP else sum
		else:
			table[kind] = minf(CAPS.get(kind, INF), sum)
	return table


## A perk's total for a town, from everything worn and up (and ranks), capped. 0: none.
static func value(state: GameState, kind: String, town: String) -> float:
	# What's worn is looked at once a frame of play at most (the rules ask many times a frame); changed() makes the
	# next call look again.
	if state.get_instance_id() != _seen_state or state.play_seconds != _seen_at or town != _seen_town:
		_seen_state = state.get_instance_id()
		_seen_at = state.play_seconds
		_seen_town = town
		var w: Dictionary = state.wardrobe
		var on: Dictionary = w.equipped
		var rank_walk := Career.rank_perk(state, "walk")
		var key := "%s|%s|%s|%s|%s|%d|%s|%s|%s" % [town, on.get("outfit", ""), on.get("hat", ""), on.get("trail", ""), on.get("brand", ""), w.owned.size(), ",".join(w.hidden), str(w.levels), rank_walk]
		if key != _cached_key:
			_cached_key = key
			_cached = _table(sources(state), rank_walk, town)
	return _cached.get(kind, 0.0)


## Something worn (or the rank) changed: the next lookup works the perks out again.
static func changed() -> void:
	_seen_state = 0
	changes += 1


## The hero's pay perks here together pass the cap (the shop says so).
static func pay_capped(state: GameState, town: String) -> bool:
	return pay_lift(sources(state), town) > PAY_CAP


## A perk's total in the town being played (0: none).
static func here(state: GameState, kind: String) -> float:
	return value(state, kind, state.current_town)


## A multiplier from a perk in the town being played: 1 + its total.
static func boost_here(state: GameState, kind: String) -> float:
	return 1.0 + here(state, kind)
