class_name Career
extends RefCounted
## The hero's career (the web game's src/systems/career.ts): net worth (cash in hand plus everything put into the
## businesses, in every town) and the ranks it earns. A rank never goes back: it follows the best net worth reached.

## The lifetime count (state.counts) that keeps the best net worth reached.
const BEST_NET_WORTH := "bestNetWorth"


## What a town is worth: its pads (built, being built, part-paid), every upgrade level bought and the cash in its piles.
## `town`: the town's saved fields (unlocked, building, padPaid, levels, piles).
static func town_value(town_id: String, pads: Array, town: Dictionary) -> float:
	var value := 0.0
	for pile in town.piles.values():
		value += pile
	for pad in pads:
		if town.unlocked.has(pad.id) or town.building.has(pad.id):
			value += pad.cost
	for paid in town.padPaid.values():
		value += paid
	for key: String in town.levels:
		var kind := key.get_slice(".", 1)
		if not Data.upgrades.kinds.has(kind):
			continue
		for level in int(town.levels[key]):
			value += UpgradeSystem.cost_of(key, level, town_id)
	return value


## Cash plus every town's value (a town whose data can't be found counts as nothing).
static func net_worth(state: GameState) -> float:
	var worth := state.cash + town_value(state.current_town, Data.pads, state.town_fields())
	for id in state.towns:
		var pads := Data.town_pads(id)
		if not pads.is_empty():
			worth += town_value(id, pads, state.towns[id])
	return floorf(worth)


## The best net worth ever reached (what the rank follows).
static func best_net_worth(state: GameState) -> float:
	return state.counts.get(BEST_NET_WORTH, 0.0)


## Records a new net worth; true if it's a new best.
static func record_net_worth(state: GameState, worth: float) -> bool:
	var best := minf(9007199254740991.0, floorf(worth))
	if best <= best_net_worth(state):
		return false
	state.counts[BEST_NET_WORTH] = best
	return true


## The rank a net worth earns (the last one whose threshold it reaches).
static func rank_for(worth: float) -> Dictionary:
	var rank: Dictionary = Data.ranks[0]
	for r in Data.ranks:
		if worth >= r.netWorth:
			rank = r
	return rank


static func current_rank(state: GameState) -> Dictionary:
	return rank_for(best_net_worth(state))


## The next rank up and how far along the way to it (0..1): {"rank", "progress"}, or {} at the top.
static func next_rank(state: GameState) -> Dictionary:
	var now := current_rank(state)
	var i: int = Data.ranks.find(now) + 1
	if i >= Data.ranks.size():
		return {}
	var next: Dictionary = Data.ranks[i]
	return {"rank": next, "progress": clampf((best_net_worth(state) - now.netWorth) / (next.netWorth - now.netWorth), 0.0, 1.0)}


## The flag that records a rank-up was celebrated.
static func rank_flag(rank: Dictionary) -> String:
	return "rank:" + rank.id


## Ranks reached but not yet celebrated, lowest first (each gets its own celebration card).
static func uncelebrated_ranks(state: GameState) -> Array:
	var best := best_net_worth(state)
	return Data.ranks.filter(func(r: Dictionary) -> bool: return r.netWorth > 0 and best >= r.netWorth and not state.flags.has(rank_flag(r)))


## A perk added up over every rank reached (walk speed, contract slots...).
static func rank_perk(state: GameState, name: String) -> float:
	var best := best_net_worth(state)
	var sum := 0.0
	for r in Data.ranks:
		if best >= r.netWorth:
			sum += r.perks.get(name, 0.0)
	return sum
