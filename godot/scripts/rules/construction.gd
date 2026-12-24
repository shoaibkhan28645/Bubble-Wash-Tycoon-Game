class_name Construction
## Construction timers (the web game's src/systems/construction.ts): bigger buildings take real time to build after
## they're paid for, also while the player is away. A rewarded ad halves what's left (once per build); gems finish it
## at once. A build: {"endsAt": wall-clock ms, "halved": bool}, in state.building by pad id.


static func seconds_left(build: Dictionary, now: float) -> float:
	return maxf(0.0, (build.endsAt - now) / 1000.0)


## The rewarded ad: half of what's left, once per build. False if already used.
static func halve(build: Dictionary, now: float) -> bool:
	if build.halved:
		return false
	build.endsAt = now + seconds_left(build, now) * 1000.0 / 2.0
	build.halved = true
	return true


## Gems to finish now: one per started block of tuning seconds left, at least one.
static func finish_gems(seconds: float) -> int:
	return maxi(1, ceili(seconds / Data.tuning.construction.gemSeconds))


## The pad whose build finishes soonest, or "".
static func soonest(state: GameState) -> String:
	var best := ""
	for id: String in state.building:
		if best == "" or state.building[id].endsAt < state.building[best].endsAt:
			best = id
	return best
