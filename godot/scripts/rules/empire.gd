class_name Empire
## The hero's journey across the towns (the web game's src/systems/journey.ts): which he owns, which he can open next,
## and which are still to come.

## The towns this version of the game has.
const TOWNS := ["roadside"]


## Where a town stands: "here"; "owned" (he has businesses there); "open" (he bought its land and can go); "soon" (he
## bought its land, but this version doesn't have the town yet); "locked" (its land isn't bought yet).
static func stop_status(stop: Dictionary, state: GameState, exists: bool, bought: bool) -> String:
	if stop.id == state.current_town:
		return "here"
	if state.towns.has(stop.id):
		return "owned"
	if not bought:
		return "locked"
	return "open" if exists else "soon"


## Whether the land for a town is bought here (the last pad of the town before it).
static func land_bought(state: GameState, id: String) -> bool:
	return Data.pads.any(func(p: Dictionary) -> bool: return p.get("effects", {}).get("travel", "") == id and state.unlocked.has(p.id))


## The town before this one on the journey (where its land is bought), or {}.
static func previous_stop(stop: Dictionary) -> Dictionary:
	for s: Dictionary in Data.journey:
		if s.chapter == stop.chapter - 1:
			return s
	return {}


## Every stop for the map: [{"stop", "status", "rate" (what its crew earns a minute)}].
static func stops(state: GameState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for stop: Dictionary in Data.journey:
		var status := stop_status(stop, state, TOWNS.has(stop.id), land_bought(state, stop.id))
		var town: Dictionary = state.town_fields() if status == "here" else state.towns.get(stop.id, {})
		out.append({"stop": stop, "status": status, "rate": 0.0 if town.is_empty() else Offline.steady_rate(stop.id, town)})
	return out
