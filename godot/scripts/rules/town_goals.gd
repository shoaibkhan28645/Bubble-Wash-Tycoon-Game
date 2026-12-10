class_name TownGoals
extends RefCounted
## Town goals (the web game's src/systems/townGoals.ts): the main progress bar. Each is a building opened, a lifetime
## count or a star rating; once reached it stays reached, and earns a franchise star on the spot (the gems wait to be
## claimed). Every goal reached puts the land for the next town up for sale.


## The goals of the town being played.
static func goals() -> Array:
	return Data.goals.goals


## How far along a goal is: {"value", "target"}. Built goals are 0 or 1, and done once it's paid for (a long build,
## the landmark's, goes up while the player saves for the land, not with nothing left to buy).
static func goal_progress(state: GameState, goal: Dictionary) -> Dictionary:
	if goal.has("built"):
		return {"value": 1 if state.unlocked.has(goal.built) or state.building.has(goal.built) else 0, "target": 1}
	if goal.has("count"):
		var target: float = goal.get("goal", 1)
		return {"value": minf(target, state.counts.get(goal.count, 0)), "target": target}
	var stars: float = goal.get("stars", 5)
	return {"value": minf(stars, state.stars), "target": stars}


static func _reached(state: GameState, goal: Dictionary) -> bool:
	var p := goal_progress(state, goal)
	# Stars are a rating that can round to just under the top.
	return p.value >= p.target - 1e-6


## Marks newly reached goals as done (for good), each earning its franchise star. Returns their ids.
static func check_goals(state: GameState) -> Array:
	var done: Array = state.goals.done
	var fresh := goals().filter(func(g: Dictionary) -> bool: return not done.has(g.id) and _reached(state, g)).map(func(g: Dictionary) -> String: return g.id)
	done.append_array(fresh)
	state.franchise_stars += fresh.size() * int(Data.goals.franchiseStars)
	return fresh


## Takes a reached goal's gems (its star came when it was reached). Returns the gems (0 if not ready).
static func claim_goal(state: GameState, id: String) -> int:
	var goal := {}
	for g in goals():
		if g.id == id:
			goal = g
	if goal.is_empty() or not state.goals.done.has(id) or state.goals.claimed.has(id):
		return 0
	state.goals.claimed.append(id)
	state.gems += int(goal.gems)
	return int(goal.gems)


## Every goal reached: the road to the next town opens.
static func all_done(state: GameState) -> bool:
	return goals().all(func(g: Dictionary) -> bool: return state.goals.done.has(g.id))


## For the goals bar: {"done", "total", "ready" (reached, not claimed), "next": the first still to do, or {}}.
static func summary(state: GameState) -> Dictionary:
	var done: Array = state.goals.done
	var claimed: Array = state.goals.claimed
	var next := {}
	for g in goals():
		if not done.has(g.id):
			next = g
			break
	return {
		"done": goals().filter(func(g: Dictionary) -> bool: return done.has(g.id)).size(),
		"total": goals().size(),
		"ready": goals().filter(func(g: Dictionary) -> bool: return done.has(g.id) and not claimed.has(g.id)).size(),
		"next": next,
	}
