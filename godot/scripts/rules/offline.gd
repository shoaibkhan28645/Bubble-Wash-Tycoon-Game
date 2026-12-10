class_name Offline
extends RefCounted
## Offline earnings (the web game's src/systems/offline.ts and the sums in src/core/empire.ts): only staffed or
## automatic stations earn while the player is away, at 50% of their rate (100% with the manager), for at most
## 20 minutes of it (the manager's "offline time" upgrade: 40, 60, 80). A break is a boost, not a way past a map.

## The pad that hires a town's manager (offline earnings at full rate); every town names it this way.
const MANAGER := "manager"


## Cash earned while away: {"seconds", "cash"}. Time away is clamped between zero and the cap, so winding the device
## clock back gives nothing and forward gives at most the cap.
static func earnings(income_per_minute: float, saved_at: float, now: float, rules: Dictionary, has_manager: bool, cap_level: int) -> Dictionary:
	if saved_at <= 0.0 or not income_per_minute > 0.0:
		return {"seconds": 0.0, "cash": 0.0}
	var caps: Array = rules.capMinutes
	var cap_seconds: float = caps[mini(cap_level, caps.size() - 1)] * 60.0
	var away := minf(cap_seconds, maxf(0.0, (now - saved_at) / 1000.0))
	if not away >= rules.minAwaySeconds:
		return {"seconds": 0.0, "cash": 0.0}
	var efficiency: float = rules.managerRate if has_manager else rules.rate
	return {"seconds": away, "cash": floorf(income_per_minute * away * efficiency / 60.0)}


## A town's steady takings a minute: its staff's measured rate, held to the most that town can make (tuning
## `offline.maxRate`, well above a fully upgraded town).
static func steady_rate(id: String, town: Dictionary) -> float:
	var max_rate: Dictionary = Data.tuning.offline.maxRate
	return minf(town.autoRate, max_rate[id]) if max_rate.has(id) else town.autoRate


## Cash every town earned while the game was closed (`since` and `now` in wall-clock ms), each with its own manager
## and offline-hours cap: {"seconds" (the longest any town counted), "cash"}.
static func empire_earnings(state: GameState, since: float, now: float) -> Dictionary:
	var seconds := 0.0
	var cash := 0.0
	var all := {state.current_town: state.town_fields()}
	all.merge(state.towns)
	for id: String in all:
		var town: Dictionary = all[id]
		var cap_level := int(town.levels.get(MANAGER + ".offlineHours", 0))
		var earned := earnings(steady_rate(id, town), since, now, Data.tuning.offline, town.unlocked.has(MANAGER), cap_level)
		seconds = maxf(seconds, earned.seconds)
		cash += earned.cash
	# The Gold Standard brand theme: the crew earns more while the hero is away.
	return {"seconds": seconds, "cash": floorf(cash * Perks.boost_here(state, "offline"))}


## Adds every town's offline earnings since `since` (wall-clock ms) straight away, so closing the game before tapping
## Collect loses nothing: {"seconds", "cash"}.
static func collect(state: GameState, since: float, now: float) -> Dictionary:
	var earned := empire_earnings(state, since, now)
	state.cash += earned.cash
	return earned


## Share of a town's measured income it earns while the hero is elsewhere: 50%, or 100% with its manager.
static func away_rate(town: Dictionary) -> float:
	return Data.tuning.offline.managerRate if town.unlocked.has(MANAGER) else Data.tuning.offline.rate


## Cash per second from the towns the hero isn't in (their staff keep working).
static func background_income(state: GameState) -> float:
	var per_minute := 0.0
	for id: String in state.towns:
		per_minute += steady_rate(id, state.towns[id]) * away_rate(state.towns[id])
	return per_minute / 60.0


## "1 h 20 min", "45 min", "2 min".
static func format_away(seconds: float) -> String:
	var minutes := maxi(1, floori(seconds / 60.0))
	var hours := minutes / 60
	var rest := minutes % 60
	if hours == 0:
		return "%d min" % minutes
	return "%d h" % hours if rest == 0 else "%d h %d min" % [hours, rest]


## Rolling average of the income earned by automated stations only (cars nobody had to work on by hand), per minute
## of play.
class IncomeTracker:
	var _window: float
	## Last saved rate, used until enough play time has passed to measure.
	var _fallback: float
	## When each payment came (game-clock seconds) and how much, oldest first; `_first` is the oldest still counted.
	var _at := PackedFloat64Array()
	var _amount := PackedFloat64Array()
	var _first := 0

	func _init(window_seconds: float, fallback_per_minute := 0.0) -> void:
		_window = window_seconds
		_fallback = fallback_per_minute

	func add(at: float, amount: float) -> void:
		_at.append(at)
		_amount.append(amount)

	## Income per minute over the window ending at `now` (game-clock seconds).
	func per_minute(now: float) -> float:
		while _first < _at.size() and _at[_first] < now - _window:
			_first += 1
		if _first > 64:
			_at = _at.slice(_first)
			_amount = _amount.slice(_first)
			_first = 0
		if now < _window:
			# Not enough play yet this session: blend the saved rate with what we've seen.
			var seen := _sum() * 60.0 / now if now > 0.0 else 0.0
			var weight := now / _window
			return _fallback * (1.0 - weight) + seen * weight
		return _sum() * 60.0 / _window

	func _sum() -> float:
		var total := 0.0
		for i in range(_first, _amount.size()):
			total += _amount[i]
		return total
