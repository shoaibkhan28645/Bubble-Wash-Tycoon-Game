extends RefCounted
## The rules' translations against the web game's own answers (tests/golden/golden.json, written by
## `npm run godot:golden` from the TypeScript rules): every case must come out the same.

const FILE := "res://tests/golden/golden.json"
## Checks whose answers are places on the ground: Godot keeps a Vector2 in single precision (about 7 digits), the web
## game in double, so they agree to a hundred-thousandth of a metre rather than exactly. Money and times are doubles
## in both and must match to the last digit.
const ON_THE_GROUND := ["smooth_route_marked", "guide_target", "help_target", "job_board"]
## And these walk there in thousands of small steps, each rounded: to a millimetre or so.
const WALKED := ["strollers"]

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
			if not _same(got, c.expect, 1e-5 if ON_THE_GROUND.has(name) else 1e-3 if WALKED.has(name) else 1e-9):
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


func _strollers(a: Array) -> Variant:
	var randoms: Array = a[0]
	var drawn := [0]
	var rand := func() -> float:
		drawn[0] += 1
		return randoms[(drawn[0] - 1) % randoms.size()]
	var people := Pedestrians.new(Data.layout.raw.walkways, Pedestrians.visits_of(Data.layout), rand)
	var parked: Array[Rect2] = [Geo.rect_of(a[1])]
	var none: Array[Rect2] = []
	var seen := []
	for step in 4000:
		people.update(0.05, parked if step >= 400 and step < 1200 else none)
		if step % 40 == 0:
			var out := people.strollers.map(func(s: Pedestrians.Stroller) -> Array: return [s.at.x, s.at.y, s.holding, s.sit_left > 0.0])
			out.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0] or (p[0] == q[0] and p[1] < q[1]))
			seen.append(out)
	return seen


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


func _perk_values(a: Array) -> Variant:
	var w: Dictionary = a[0]
	var state := GameState.new()
	state.wardrobe.equipped = w.equipped
	state.wardrobe.owned = w.owned
	state.wardrobe.hidden = w.hidden
	state.wardrobe.levels = w.levels
	state.counts["bestNetWorth"] = w.best
	var out := {}
	for kind: String in a[1]:
		out[kind] = Perks.value(state, kind, "roadside")
	return out


func _rank_for(a: Array) -> Variant:
	var state := GameState.new()
	state.counts["bestNetWorth"] = a[0]
	return {"id": Career.rank_for(a[0]).id, "walk": Career.rank_perk(state, "walk"), "slots": Career.rank_perk(state, "contractSlots")}


func _next_rank(a: Array) -> Variant:
	var state := GameState.new()
	state.counts["bestNetWorth"] = a[0]
	var next := Career.next_rank(state)
	return null if next.is_empty() else [next.rank.id, next.progress]


func _pad_step(a: Array) -> Variant:
	return Stats.pad_step(a[0], a[1], a[2])


func _stop_status(a: Array) -> Variant:
	var state := GameState.new()
	state.current_town = a[0]
	for id in a[1]:
		state.towns[id] = {}
	var out := []
	for stop: Dictionary in Data.journey:
		out.append([Empire.stop_status(stop, state, a[2].has(stop.id), a[3].has(stop.id)), Empire.previous_stop(stop).get("id", "")])
	return out


func _item_for(a: Array) -> Variant:
	var state := GameState.new()
	state.current_town = a[0]
	state.wardrobe.owned.assign(a[2])
	state.wardrobe.equipped = a[3]
	state.gems = a[4]
	state.wardrobe.featured = {"date": "2026-12-09", "ids": [], "sale": a[5]}
	var found := Suggestions.item_for(state, a[1], "2026-12-09")
	return null if found.is_empty() else [found.item.id, found.offer]


func _interstitial_allowed(a: Array) -> Variant:
	return Ads.interstitial_allowed(a[0], -INF if a[1] == null else a[1], a[2], a[3])


func _town_value(a: Array) -> Variant:
	return Career.town_value("roadside", Data.pads, a[0])


func _contracts_run(a: Array) -> Variant:
	var randoms: Array = a[1]
	var drawn := [0]
	var rand := func() -> float:
		drawn[0] += 1
		return randoms[(drawn[0] - 1) % randoms.size()]
	var state := GameState.new()
	state.unlocked.assign(a[0])
	var t0: float = a[3]
	var steps := []
	for op: Array in a[2]:
		var now: float = t0 + op[1]
		var result: Variant = null
		match op[0]:
			"refresh":
				result = Contracts.refresh_board(state, now, rand)
			"task":
				result = Contracts.count_task(state, op[2], now)
			_:
				result = Contracts.claim_contract(state, int(op[2]), now)
		steps.append({"op": op[0], "result": result, "slots": state.contracts.slots.duplicate(true), "cash": state.cash, "gems": state.gems, "counts": state.counts.duplicate()})
	return JSON.parse_string(JSON.stringify(steps))


func _tasks_for(a: Array) -> Variant:
	return Contracts.tasks_for(a[0], a[1], a[2])


func _town_goals(a: Array) -> Variant:
	var s: Dictionary = a[0]
	var state := GameState.new()
	state.unlocked.assign(s.unlocked)
	state.building = s.building
	state.counts = s.counts
	state.stars = s.stars
	state.goals = {"done": s.done.duplicate(), "claimed": []}
	var progress := TownGoals.goals().map(func(g: Dictionary) -> Dictionary: return TownGoals.goal_progress(state, g))
	var fresh := TownGoals.check_goals(state)
	return {"progress": progress, "fresh": fresh, "stars": state.franchise_stars}


func _pick_missions(a: Array) -> Variant:
	return Daily.pick_missions(a[0], a[1], a[2])


## The steps of a few days' play, logging what each returns (as the web case does).
func _daily_run(a: Array) -> Variant:
	var state := GameState.new()
	state.unlocked.append_array(["register", "washer", "bay2", "pump1", "mart"])
	var log: Array = []
	for step: Array in a[0]:
		match step[0]:
			"roll":
				log.append(Daily.roll_day(state, step[1], step[2]))
			"add":
				log.append(Daily.add_progress(state, step[1], step[2]))
			"claim":
				log.append(Daily.claim_mission(state, step[1]))
			"calendar":
				log.append([Daily.days_to_gift(state, step[1]), Daily.claim_calendar(state, step[1]), Daily.claim_calendar(state, step[1]), Daily.claimable(state, step[1])])
	return {"log": log, "daily": state.daily, "gems": state.gems}


func _next_gift(_a: Array) -> Variant:
	var state := GameState.new()
	var out: Array = []
	for i in 8:
		var gift := Wardrobe.next_gift(state)
		out.append(gift.get("id", ""))
		if not gift.is_empty():
			state.wardrobe.owned.append(gift.id)
	return out


func _finish_gems(a: Array) -> Variant:
	return Construction.finish_gems(a[0])


func _halve_build(a: Array) -> Variant:
	var build: Dictionary = a[0].duplicate()
	var now: float = a[1]
	var first := Construction.halve(build, now)
	var after := build.duplicate()
	return [first, after, Construction.seconds_left(build, now), Construction.halve(build, now + 1000.0), build]


func _soonest_build(a: Array) -> Variant:
	var g := GameState.new()
	for i in a[0].size():
		g.building["pad%d" % i] = {"endsAt": a[0][i], "halved": false}
	return Construction.soonest(g)


func _shop_run(a: Array) -> Variant:
	var g := GameState.new()
	var log: Array = []
	for op: Array in a[0]:
		var text := str(op[1])
		var result: Variant = null
		match op[0]:
			"buy":
				result = [Wardrobe.price_of(g, text, op[2]), Wardrobe.buy(g, text, op[2])]
			"level":
				result = [Wardrobe.level_up_cost(g, text), Wardrobe.level_up(g, text)]
			"equip":
				result = Wardrobe.equip(g, text)
			"unequip":
				Wardrobe.unequip(g, text)
			"toggle":
				result = Wardrobe.toggle_decor(g, text)
			"save":
				Wardrobe.save_loadout(g, int(op[1]), op[2], op[3])
			"wear":
				result = [Wardrobe.wear_loadout(g, int(op[1])), range(4).map(func(i: int) -> bool: return Wardrobe.loadout_worn(g, i))]
			"roll":
				Wardrobe.roll_featured(g, text)
				result = [Wardrobe.featured_today(g, text).map(func(i: Dictionary) -> String: return i.id), Wardrobe.featured_affordable(g, text)]
			"gems":
				g.gems += op[1]
			"earn":
				if text != "":
					g.flags.append(text)
				for n: String in a[1]:
					g.counts[n] = g.counts.get(n, 0.0) + op[2]
				g.counts["bestNetWorth"] = maxf(g.counts.get("bestNetWorth", 0.0), op[3])
				var got := Wardrobe.collect_earned(g)
				result = [got.items.map(func(i: Dictionary) -> String: return i.id), got.sets.map(func(s: Dictionary) -> String: return s.id)]
			"title":
				result = [Wardrobe.choose_title(g, text), Wardrobe.shown_title(g)]
			_:
				result = [Wardrobe.claim_ad_gems(g, text), Wardrobe.ad_gems_left(g, text)]
		var look := Wardrobe.hero_look(g)
		log.append({
			"result": result,
			"gems": g.gems,
			"wardrobe": g.wardrobe.duplicate(true),
			"look": [look.outfit.id, look.hat.get("id", ""), look.trail.get("id", "")],
			"brand": Wardrobe.brand_colours(g),
			"decor": Wardrobe.town_decor(g, "roadside", text).map(func(d: Dictionary) -> String: return d.id),
			"collection": Wardrobe.collection(g),
			"sets": Data.shop.sets.map(func(s: Dictionary) -> Dictionary: return Wardrobe.set_progress(g, s)),
			"auto": Wardrobe.auto_loadout(g, "roadside"),
		})
	return log


func _car_of_day(a: Array) -> Variant:
	return Daily.car_of_day(a[0]).id


func _round_pay(a: Array) -> Variant:
	return JobBoard.round_pay(a[0])


func _job_sums(a: Array) -> Variant:
	var ctx := {"next": {} if a[0] == null else a[0], "income_per_minute": a[1]}
	var to_next := JobBoard.seconds_to_next(ctx)
	return {"toNext": "inf" if is_inf(to_next) else to_next, "pay": JobBoard.base_pay(Data.jobs.tuning, ctx)}


func _streak_multiplier(a: Array) -> Variant:
	return JobBoard.streak_multiplier(Data.jobs.tuning, int(a[0]))


## The board played through as the web game's was (the same random numbers, the same hero), every event noted.
func _job_board(a: Array) -> Variant:
	var sc: Dictionary = a[0]
	var randoms: Array = a[1]
	var spots := {}
	for name in a[2]:
		spots[name] = a[2][name].map(func(s: Dictionary) -> Dictionary:
			return {"at": Vector2(s.x, s.z), "id": s.get("id", ""), "needs": s.get("needs", ""), "face": s.get("face", 0.0)})
	var walk := Geo.rect(a[3].minX, a[3].maxX, a[3].minZ, a[3].maxZ)
	var solids: Array = a[4]
	var drawn := [0]
	var board := JobBoard.new(Data.jobs.jobs, Data.jobs.tuning, func() -> float:
		drawn[0] += 1
		return randoms[(drawn[0] - 1) % randoms.size()])
	var hero := Vector2.ZERO
	var speed := 4.0
	var dt := 0.1
	var events := []
	var done := 0
	var pt := func(p: Variant) -> Variant: return [p.x, p.y] if p is Vector2 else null
	for step in int(sc.steps):
		var ctx := {
			"town": "carWash", "hero": hero, "hero_speed": speed, "income_per_minute": float(sc.income),
			"next": {} if sc.next == null else sc.next,
			"built": func(id: String) -> bool: return sc.built.has(id),
			"spots": spots, "allowed": true, "paused": step >= sc.pauseFrom and step < sc.pauseTo, "blocked": false,
			"done": int(sc.done) + done if sc.done != null else -1,
		}
		if sc.limits:
			ctx.reachable = func(p: Vector2) -> bool:
				return p.x > walk.position.x + 0.6 and p.x < walk.end.x - 0.6 and p.y > walk.position.y + 0.6 and p.y < walk.end.y - 0.6
			ctx.free = func(p: Vector2) -> bool:
				return solids.all(func(r: Dictionary) -> bool: return p.x < r.minX - 0.45 or p.x > r.maxX + 0.45 or p.y < r.minZ - 0.45 or p.y > r.maxZ + 0.45)
		for e in board.update(dt, ctx):
			var j: JobBoard.Job = e.job
			if e.kind == "done":
				done += 1
			var ev := {
				"step": step, "kind": e.kind, "id": j.def.id, "pay": j.pay, "golden": j.golden, "multiplier": j.multiplier,
				"limit": j.limit, "left": j.left, "from": pt.call(j.from.at), "to": pt.call(j.to.get("at")),
				"items": j.items.map(func(i: Dictionary) -> Variant: return pt.call(i.at)),
			}
			if e.kind == "picked":
				ev.at = pt.call(e.at)
			events.append(ev)
		var target: Variant = board.target(hero) if sc.keen else null
		if target != null:
			var d := hero.distance_to(target)
			var stride := speed * dt
			hero = target if d <= stride else hero + (target - hero) / d * stride
	return {"events": events, "streak": board.streak, "ignored": board.ignored}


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
