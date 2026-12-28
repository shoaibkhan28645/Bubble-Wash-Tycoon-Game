class_name Empire
## The hero's journey across the towns (the web game's src/systems/journey.ts): which he owns, which he can open next,
## and which are still to come; and the trip from one to another (src/core/empire.ts, core/boot.ts).

## The towns this version of the game has.
const TOWNS := ["roadside", "willowbrook", "starlight", "skyport"]


## The rules of the town being played, on its own map (a save from a newer version, in a town this one doesn't have,
## goes back to the first town and keeps the other's progress).
static func open_town(state: GameState, rand: Callable = randf) -> TownRules:
	if not TOWNS.has(state.current_town):
		switch_town(state, TOWNS[0])
	Data.use_town(state.current_town)
	match state.current_town:
		"willowbrook":
			return FarmRules.new(state, rand)
		"starlight":
			return ParkRules.new(state, rand)
		"skyport":
			return AirportRules.new(state, rand)
	return RoadsideRules.new(state, false, rand)


## Makes `id` the town being played: the current town's progress goes into state.towns, and the new town's comes out of
## it (a fresh town the first time). What's the empire's (cash, gems, flags, contracts...) stays put.
static func switch_town(state: GameState, id: String) -> void:
	if id == state.current_town:
		return
	state.towns[state.current_town] = state.town_fields()
	var next: Dictionary = state.towns.get(id, GameState.new_town())
	state.towns.erase(id)
	state.set_town_fields(next)
	state.current_town = id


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
