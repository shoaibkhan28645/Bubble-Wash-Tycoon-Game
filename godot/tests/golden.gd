extends RefCounted
## The rules' translations against the web game's own answers (tests/golden/golden.json, written by
## `npm run godot:golden` from the TypeScript rules): every case must come out the same.

const FILE := "res://tests/golden/golden.json"
## Checks whose answers are places on the ground: Godot keeps a Vector2 in single precision (about 7 digits), the web
## game in double, so they agree to a hundred-thousandth of a metre rather than exactly. Money and times are doubles
## in both and must match to the last digit.
const ON_THE_GROUND := ["smooth_route_marked", "guide_target", "help_target"]

var failures: Array[String] = []
var checked := 0


func run() -> void:
	var text := FileAccess.get_file_as_string(FILE)
	if text.is_empty():
		failures.append("No golden answers: run `npm run godot:golden` in the web game")
		return
	var golden: Dictionary = JSON.parse_string(text)
	for name in golden:
		var check := Callable(self, "_" + name)
		if not check.is_valid():
			failures.append("No check for %s" % name)
			continue
		for c in golden[name]:
			checked += 1
			var got: Variant = check.call(c.args)
			if not _same(got, c.expect, 1e-5 if ON_THE_GROUND.has(name) else 1e-9):
				failures.append("%s%s: got %s, want %s" % [name, JSON.stringify(c.args), JSON.stringify(got), JSON.stringify(c.expect)])


## Numbers within `tolerance` (relative, or absolute below 1), everything else exactly.
func _same(a: Variant, b: Variant, tolerance: float) -> bool:
	if (a is float or a is int) and (b is float or b is int):
		return absf(float(a) - float(b)) <= tolerance * maxf(1.0, absf(float(b)))
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _same(a[i], b[i], tolerance):
				return false
		return true
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for k in b:
			if not a.has(k) or not _same(a[k], b[k], tolerance):
				return false
		return true
	return typeof(a) == typeof(b) and a == b


func _stages(ids: Array) -> Array:
	return ids.map(func(id: String) -> Dictionary: return Data.stage_by_id(id))


func _ticket_pay(a: Array) -> Variant:
	return Economy.ticket_pay(Data.car_by_id(a[0]), _stages(a[1]), a[2], a[3], a[4])


func _wash_seconds(a: Array) -> Variant:
	return Economy.wash_seconds(a[0], _stages(a[1]), Data.tuning.wash)


func _pad_drain(a: Array) -> Variant:
	return Economy.pad_drain(a[0], a[1], a[2], a[3], Data.tuning.pads)


func _built_stages(a: Array) -> Variant:
	return Economy.built_stages(a[0], a[1]).map(func(s: Dictionary) -> String: return s.id)


func _format_cash(a: Array) -> Variant:
	return Economy.format_cash(a[0])


func _level_factor(a: Array) -> Variant:
	return Economy.level_factor(Data.upgrades.kinds[a[0]], a[1])


func _level_step(a: Array) -> Variant:
	return Economy.level_step(Data.upgrades.kinds[a[0]], a[1])


func _upgrade_cost(a: Array) -> Variant:
	return Economy.upgrade_cost(Data.upgrades.kinds[a[0]], a[1], a[2], a[3])


func _queue_spots(a: Array) -> Variant:
	return Economy.queue_spots(a[0], Data.upgrades.kinds.queue, a[1])


func _tip_for(a: Array) -> Variant:
	return Economy.tip_for(a[0], a[1], Data.tuning.customers)


func _next_stars(a: Array) -> Variant:
	return Economy.next_stars(a[0], a[1], Data.tuning.stars)


func _spawn_seconds(a: Array) -> Variant:
	return Economy.spawn_seconds(Data.tuning.cars.spawnSeconds, a[0], Data.tuning.stars.arrivalPerStar, a[1])


func _job_seconds(a: Array) -> Variant:
	return Economy.job_seconds(a[0], a[1], a[2], a[3], a[4], a[5])


func _combo_multiplier(a: Array) -> Variant:
	return Tickets.combo_multiplier(int(a[0]))


func _roll_ticket(a: Array) -> Variant:
	var serve: Array = a[0]
	return Tickets.roll_ticket(func(need: String) -> bool: return serve.has(need), func() -> float: return a[1])


func _smooth_route_marked(a: Array) -> Variant:
	var route: Array = a[0].map(func(p: Array) -> Vector2: return Vector2(p[0], p[1]))
	var r := Vehicles.smooth_route_marked(route, a[1])
	return {"points": r.points.map(func(p: Vector2) -> Array: return [p.x, p.y]), "ends": r.ends}


func _guide(a: Array, help: bool) -> Variant:
	var s: Dictionary = a[0]
	var state := GameState.new()
	state.flags = s.flags
	state.cash = s.cash
	state.unlocked = s.unlocked
	var v: Dictionary = a[1]
	var pt := func(key: String) -> Variant: return Geo.point(v[key]) if v.get(key) != null else null
	var view := {
		"first_car": pt.call("firstCar"),
		"pile": pt.call("pile"),
		"pile_cash": v.get("pileCash", 0.0),
		"pile_cap": INF if str(v.get("pileCap")) == "inf" else v.get("pileCap", 500.0),
		"pad": {} if v.get("pad") == null else {"at": Geo.point(v.pad.at), "owed": v.pad.owed},
		"next_car": pt.call("nextCar"),
		"waiting": {} if v.get("waiting") == null else {"at": Geo.point(v.waiting.at), "kind": v.waiting.kind},
		"shelf": pt.call("shelf"),
		"low_station": pt.call("lowStation"),
		"carrying": v.get("carrying", false),
		"low_on_soap": v.get("lowOnSoap", false),
		"fuel_car": pt.call("fuelCar"),
		"upgrade": pt.call("upgrade"),
	}
	var step := Guide.help_target(state, view) if help else Guide.guide_target(state, view)
	return null if step.is_empty() else {"at": [step.at.x, step.at.y], "text": step.text}


func _guide_target(a: Array) -> Variant:
	return _guide(a, false)


func _help_target(a: Array) -> Variant:
	return _guide(a, true)


func _save_parse(a: Array) -> Variant:
	var read := SaveFormat.parse(a[0])
	return {"status": read.status, "save": JSON.parse_string(SaveFormat.serialize(read.state))}


func _offline_earnings(a: Array) -> Variant:
	return Offline.earnings(a[0], a[1], a[2], Data.tuning.offline, a[3], int(a[4]))


func _income_tracker(a: Array) -> Variant:
	var tracker := Offline.IncomeTracker.new(Data.tuning.offline.incomeWindowSeconds, a[0])
	var reads := []
	for step: Array in a[1]:
		if step.size() == 2:
			tracker.add(step[0], step[1])
		else:
			reads.append(tracker.per_minute(step[0]))
	return reads


## A game state with these towns: {currentTown, town: {unlocked, levels, autoRate}, towns: {id: the same}}.
func _empire(a: Dictionary) -> GameState:
	var state := GameState.new()
	state.current_town = a.currentTown
	var fields := GameState.new_town()
	fields.merge(a.town, true)
	state.set_town_fields(fields)
	for id: String in a.towns:
		var town := GameState.new_town()
		town.merge(a.towns[id], true)
		state.towns[id] = town
	return state


func _empire_earnings(a: Array) -> Variant:
	return Offline.empire_earnings(_empire(a[0]), a[1], a[2])


func _background_income(a: Array) -> Variant:
	return Offline.background_income(_empire(a[0]))


func _upgrade_cost_of(a: Array) -> Variant:
	return UpgradeSystem.cost_of(a[0], int(a[1]), a[2])
