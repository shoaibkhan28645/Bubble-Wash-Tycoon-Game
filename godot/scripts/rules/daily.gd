class_name Daily
extends RefCounted
## Daily things (the web game's src/systems/daily.ts): a 7-day login calendar, three missions a day and the Car of
## the Day. Everything resets at local midnight; missing days never takes anything away. Pure functions over the game
## state. Mission kinds: wash, handWash, earn, tips, upgrade, vip, monster, detail, snack, fuel, combo, jobs (and the
## other towns' own). Kinds of town: carWash, farm, park, airport.


## The player's local date as YYYY-MM-DD, at wall-clock `ms`.
static func local_date(ms: float) -> String:
	var bias: int = Time.get_time_zone_from_system().get("bias", 0)
	var d := Time.get_date_dict_from_unix_time(floori(ms / 1000.0) + bias * 60)
	return "%04d-%02d-%02d" % [d.year, d.month, d.day]


## Small stable hash (FNV-1a, 32 bits), so a date always picks the same missions and car.
static func hash_text(text: String) -> int:
	var h := 2166136261
	for i in text.length():
		h = ((h ^ text.unicode_at(i)) * 16777619) & 0xFFFFFFFF
	return h


## The day's special car: {"id", "name", "model", "scale", "size"}.
static func car_of_day(today: String) -> Dictionary:
	var cars: Array = Data.daily.carOfDay.cars
	return cars[hash_text("car:" + today) % cars.size()]


## `n` numbers from the web game's seeded generator (an LCG), in order.
static func _seeded(seed: int, n: int) -> Array[float]:
	var out: Array[float] = []
	for i in n:
		seed = (seed * 1664525 + 1013904223) & 0xFFFFFFFF
		out.append(seed / 4294967296.0)
	return out


static func mission_def(id: String) -> Dictionary:
	for m: Dictionary in Data.daily.missions:
		if m.id == id:
			return m
	return {}


## Whether a mission can be done in this kind of town, with this built: its town (or towns), what it needs, and for
## rush jobs, a job that can come.
static func _can_do(m: Dictionary, unlocked: Array, town: String) -> bool:
	if not ((m.towns as Array).has(town) if m.has("towns") else m.get("town", "carWash") == town):
		return false
	if m.has("requires") and not unlocked.has(m.requires):
		return false
	return m.id != "jobs" or Data.jobs.jobs.any(func(j: Dictionary) -> bool: return j.get("town", "") == town and (j.needs as Array).all(func(p: String) -> bool: return unlocked.has(p)))


## Today's missions: picked from the date, from those this town can do, sized to its progress. {"missions", "goals"}.
static func pick_missions(date: String, unlocked: Array, town := "carWash") -> Dictionary:
	var pool: Array = Data.daily.missions.filter(func(m: Dictionary) -> bool: return _can_do(m, unlocked, town))
	var keys := _seeded(hash_text(date if town == "carWash" else "%s:%s" % [town, date]), pool.size())
	var order := range(pool.size())
	order.sort_custom(func(a: int, b: int) -> bool: return keys[a] < keys[b])
	var picked: Array = order.slice(0, int(Data.daily.missionsPerDay)).map(func(i: int) -> Dictionary: return pool[i])
	var built := maxi(0, unlocked.size() - 1)
	return {
		"missions": picked.map(func(m: Dictionary) -> String: return m.id),
		"goals": picked.map(func(m: Dictionary) -> float: return Contracts.round_nice(m.goal * pow(m.growth, built))),
	}


## On a new local day, deals fresh missions for the kind of town being played. Each kind of town has its own set a
## day: travelling away keeps this one's (progress and all) to come back to. True if the missions changed.
static func roll_day(state: GameState, today: String, town := "carWash") -> bool:
	var d := state.daily
	var current: String = d.get("town", "carWash")
	if d.date == today and current == town:
		return false
	if current != town and d.date != "":
		var stash: Dictionary = d.get("stash", {})
		stash[current] = {"date": d.date, "missions": d.missions, "goals": d.goals, "progress": d.progress, "claimed": d.claimed}
		d.stash = stash
	var kept: Variant = d.get("stash", {}).get(town)
	var set: Dictionary
	if kept != null and kept.date == today:
		set = kept
	else:
		var picked := pick_missions(today, state.unlocked, town)
		set = {"date": today, "missions": picked.missions, "goals": picked.goals, "progress": picked.missions.map(func(_m: String) -> float: return 0.0), "claimed": picked.missions.map(func(_m: String) -> bool: return false)}
	for key in set:
		d[key] = set[key]
	d.town = town
	return true


## Counts something towards today's missions. Returns the ids of missions this just completed.
static func add_progress(state: GameState, kind: String, amount := 1.0) -> Array[String]:
	var done: Array[String] = []
	var d := state.daily
	for i in d.missions.size():
		if d.missions[i] != kind or d.claimed[i]:
			continue
		var goal: float = d.goals[i] if i < d.goals.size() else 0.0
		var before: float = d.progress[i] if i < d.progress.size() else 0.0
		d.progress[i] = minf(goal, before + amount)
		if before < goal and d.progress[i] >= goal:
			done.append(kind)
	return done


static func mission_ready(state: GameState, i: int) -> bool:
	var d := state.daily
	return i < d.missions.size() and not d.claimed[i] and float(d.progress[i]) >= float(d.goals[i])


## Takes a finished mission's gems. Returns the gems given (0 if not ready).
static func claim_mission(state: GameState, i: int) -> int:
	if not mission_ready(state, i):
		return 0
	var gems := int(mission_def(state.daily.missions[i]).get("gems", 0))
	state.daily.claimed[i] = true
	state.gems += gems
	return gems


## Calendar: one claim per local day.
static func calendar_ready(state: GameState, today: String) -> bool:
	return state.daily.loginDate != today


## Days until the calendar's 7th-day gift for a player who comes every day: 0 when it's today's to open.
static func days_to_gift(state: GameState, today: String) -> int:
	var left: int = Data.daily.calendar.size() - 1 - int(state.daily.loginDay)
	return left if calendar_ready(state, today) else left + 1


## Claims today's calendar reward and moves to the next day (day 7 wraps to day 1). Returns the gems given.
static func claim_calendar(state: GameState, today: String) -> int:
	if not calendar_ready(state, today):
		return 0
	var calendar: Array = Data.daily.calendar
	var reward: Dictionary = calendar[int(state.daily.loginDay) % calendar.size()]
	state.gems += int(reward.gems)
	state.daily.loginDay = (int(state.daily.loginDay) + 1) % calendar.size()
	state.daily.loginDate = today
	return int(reward.gems)


## Anything waiting to be claimed (for the badges on the side buttons): {"calendar": bool, "missions": int}.
static func claimable(state: GameState, today: String) -> Dictionary:
	var ready := 0
	for i in state.daily.missions.size():
		if mission_ready(state, i):
			ready += 1
	return {"calendar": calendar_ready(state, today), "missions": ready}
