extends RefCounted
## The rules' translations against the web game's own answers (tests/golden/golden.json, written by
## `npm run godot:golden` from the TypeScript rules): every case must come out the same.

const FILE := "res://tests/golden/golden.json"
## Checks whose answers are places on the ground: Godot keeps a Vector2 in single precision (about 7 digits), the web
## game in double, so they agree to a hundred-thousandth of a metre rather than exactly. Money and times are doubles
## in both and must match to the last digit.
const ON_THE_GROUND := ["around_car", "farm_stores", "drive_seconds", "smooth_route_marked", "guide_target", "help_target", "job_board"]
## And these walk there in thousands of small steps, each rounded (or are read off a table of rounded places): to a
## millimetre or so.
const WALKED := ["strollers", "walkups", "farm_traffic", "park_day", "track_frame", "airport_day"]
## Godot's own search may pick another of the equally short ways over the grid, which straightens a little differently.
const ROUTES := ["way_length"]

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
			var tolerance := 1e-5 if ON_THE_GROUND.has(name) else 1e-3 if WALKED.has(name) else 0.16 if ROUTES.has(name) else 1e-9
			if not _same(got, c.expect, tolerance):
				failures.append("%s%s: %s" % [name, _short(c.args), _first_difference(got, c.expect, tolerance)])


static func _short(value: Variant) -> String:
	var text := JSON.stringify(value)
	return text if text.length() <= 300 else text.left(300) + "..."


## Where two answers first differ, deep inside them, and what's there.
func _first_difference(a: Variant, b: Variant, tolerance: float) -> String:
	if a is Array and b is Array:
		for i in mini(a.size(), b.size()):
			if not _same(a[i], b[i], tolerance):
				return "[%d]%s" % [i, _first_difference(a[i], b[i], tolerance)]
	if a is Dictionary and b is Dictionary:
		for k in b:
			if a.has(k) and not _same(a[k], b[k], tolerance):
				return ".%s%s" % [k, _first_difference(a[k], b[k], tolerance)]
	return ": got %s, want %s" % [_short(a), _short(b)]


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


static func _farm() -> TownLayout:
	return TownLayout.new(Data._json("towns/willowbrook/layout"))


static func _pt(a: Array) -> Vector2:
	return Vector2(a[0], a[1])


## The next of a list of random numbers, round and round.
static func _drawing(randoms: Array) -> Callable:
	var drawn := [0]
	return func() -> float:
		drawn[0] += 1
		return randoms[(drawn[0] - 1) % randoms.size()]


func _car_in(a: Array) -> Variant:
	var cars: Array[Rect2] = []
	cars.assign(a[2].map(func(r: Dictionary) -> Rect2: return Geo.rect_of(r)))
	return RoadRules.car_in(_pt(a[0]), _pt(a[1]), cars)


func _around_car(a: Array) -> Variant:
	return RoadRules.around_car(_pt(a[0]), _pt(a[1]), Geo.rect_of(a[2])).map(func(p: Vector2) -> Array: return [p.x, p.y])


## Two people carrying goods about the farm to a timetable: everything it grows, keeps, bakes, sells and sends off.
func _farm_stores(a: Array) -> Variant:
	var script: Dictionary = a[0]
	var layout := _farm()
	var state := GameState.new()
	var log: Array = []
	var places: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
	var carriers: Array = []
	for b in 2:
		var back := Carrier.new(func() -> Vector2: return places[b], func() -> int: return int(script.most[b]))
		back.hand_speed = func() -> float: return script.speeds[b]
		carriers.append(back)
	var who := func(c: Carrier) -> int: return carriers.find(c)
	var time: Array[float] = [script.start]
	var crops := Crops.new(state, layout, func(field: String) -> float: return 1.5 if field == "orchard" else 1.25, func(c: Carrier, plot: Crops.Plot) -> void: log.append("pick %d %s" % [who.call(c), plot.id]))
	crops.add_field("field1", "veg")
	crops.add_field("field2", "corn")
	crops.add_field("orchard", "apple")
	var livestock := Livestock.new(state, layout, func(pen: String) -> float: return 6.0 if pen == "henhouse" else 2.0, func(c: Carrier, pen: Livestock.Pen) -> void: log.append("pack %d %s" % [who.call(c), pen.id]), func(c: Carrier) -> void: log.append("feed %d" % who.call(c)))
	livestock.add_pen("henhouse", time[0])
	livestock.add_pen("cowbarn", time[0])
	livestock.add_feeder("feedstore")
	var stock := StandStock.new(state, func() -> float: return 2.0, func(c: Carrier, id: String) -> void: log.append("drop %d %s" % [who.call(c), id]))
	var barn := BarnStore.new(state, Geo.rect_of(layout.raw.machines.barnDoor), func() -> float: return 40.0)
	var bakery := Bakery.new(state, layout.raw.bakery, barn, func() -> float: return 1.25, func(c: Carrier, good: String) -> void: log.append("bake %d %s" % [who.call(c), good]))
	bakery.start(time[0])
	barn.keep = func(good: String) -> int: return int(Data.tuning.bakery.reserve) if good == "corn" or good == "apple" else 0
	var vans := ["van", "tanker"]
	var deliveries := Deliveries.new(state, func() -> Array: return vans, func() -> Array: return ["veg", "corn", "eggs", "milk", "apple", "bread", "pie"], func() -> bool: return script.auto, func(order: Dictionary, van: String) -> void: log.append("paid %d %s" % [order.pay, van]), _drawing(script.randoms))
	deliveries.on_hand = func(good: String) -> float:
		var n := barn.count(good) + bakery.made(good)
		if good == "eggs" or good == "milk":
			n += livestock.packs(livestock.pen("henhouse" if good == "eggs" else "cowbarn"))
		return n + crops.plots.filter(func(p: Crops.Plot) -> bool: return p.crop == good and crops.ripe(p, time[0])).size()
	deliveries.on_dropped = func(order: Dictionary) -> void: log.append("dropped %s %d %d" % [order.good, order.loaded, barn.store(order.good, int(order.loaded))])
	deliveries.trip_scale = func(van: String) -> float: return 0.9 if van == "van" else 1.0
	var stands := ["stand", "market"].map(func(id: String) -> Dictionary: return {"id": id, "zone": Geo.rect_of(layout.raw.counters[id].zone)})
	var at := [0, 0]
	var left := [0, 0]
	var seen := []
	var dt := 0.05
	for step in int(script.steps):
		time[0] += dt * 1000.0 * script.rate + (script.away[1] if step == script.away[0] else 0.0)
		var now := time[0]
		for b in 2:
			var tour: Array = script.tours[b]
			var spot: Array = tour[at[b] % tour.size()]
			places[b] = Vector2(spot[0], spot[1])
			left[b] += 1
			if left[b] >= spot[2]:
				at[b] += 1
				left[b] = 0
		crops.update(dt, now, carriers)
		livestock.update(dt, now, carriers)
		bakery.update(dt, now, carriers)
		deliveries.update(now)
		for van: String in vans:
			deliveries.load_van(van, Geo.rect_of(layout.raw.vans[van].bay), carriers, func(c: Carrier) -> void: log.append("load %d %s" % [who.call(c), van]))
		barn.update(dt, carriers, "stand" if step % 2 == 0 else "market", stock, vans, deliveries)
		stock.update(stands, carriers)
		if not script.auto and step % int(script.pick) == 0:
			for van: String in vans:
				for order: Dictionary in deliveries.orders():
					if deliveries.assign(order.id, van):
						log.append("sent %d %s" % [order.id, van])
		if step % int(script.basket) == 0:
			log.append("basket " + ",".join(stock.take_basket("stand" if step % int(2 * script.basket) == 0 else "market")))
		for back: Carrier in carriers:
			back.update(dt)
		if step % 120 == 0:
			seen.append({
				"stacks": carriers.map(func(c: Carrier) -> Array: return c.stack.duplicate()),
				"supplies": state.supplies.duplicate(),
				"plots": state.plots.duplicate(),
				"deliveries": state.deliveries.duplicate(true),
				"trips": vans.map(func(v: String) -> float: return deliveries.trip_progress(v, now)),
				"grown": crops.plots.map(func(p: Crops.Plot) -> float: return crops.growth(p, now)),
				"log": log.duplicate(),
			})
			log.clear()
	return seen


func _walkups(a: Array) -> Variant:
	var script: Dictionary = a[0]
	var state := GameState.new()
	var log: Array = []
	var clock := [0]
	var served := func(v: WalkUps.Visitor, c: WalkUps.Counter) -> void: log.append([clock[0], "served", c.id, v.patience, v.base_pay, v.manual])
	var walkups := WalkUps.new(_farm(), state, Data.tuning.villagers, func() -> float: return 0.2, func() -> float: return script.patience, served, func(v: WalkUps.Visitor) -> void: log.append([clock[0], "left", v.at.x]), _drawing(script.randoms))
	walkups.add_counter("stand", "stand")
	walkups.park_first()
	walkups.stocked = func(c: WalkUps.Counter) -> bool: return c.id != "stand" or clock[0] < script.dry[0] or clock[0] >= script.dry[1]
	if script.rush > 1:
		walkups.rush = {"dirt": "dusty", "payMultiplier": script.rush}
	var seen := []
	for step in int(script.steps):
		clock[0] = step
		if step == 3000:
			walkups.add_counter("market", "stall")
		walkups.vehicles.clear()
		if step >= script.carAt[0] and step < script.carAt[1]:
			walkups.vehicles.append(Geo.rect_of(script.car))
		var w: Array = script.work.filter(func(o: Array) -> bool: return step >= o[0] and step < o[1])[0]
		var busy := walkups.update(script.dt, func(c: WalkUps.Counter) -> Dictionary: return {"rate": w[2 if c.id == "stand" else 3], "by_player": w[4] == 1.0})
		if step % 100 == 0:
			seen.append([busy, walkups.counters.map(func(c: WalkUps.Counter) -> Array: return [c.line.size(), c.coming]), walkups.visitors.map(func(v: WalkUps.Visitor) -> Array: return [v.at.x, v.at.y, v.state, v.patience, v.progress]), log.duplicate()])
			log.clear()
	return seen


func _nav(a: Array) -> NavGrid:
	var solid: Array[Rect2] = []
	for r: Dictionary in a[1]:
		solid.append(Geo.rect(r.minX, r.maxX, r.minZ, r.maxZ))
	# (The park's: its paving, and what a metre off it costs.)
	var paved: Array[Rect2] = []
	if a.size() > 5:
		paved.assign(a[5].map(func(r: Dictionary) -> Rect2: return Geo.rect_of(r)))
	return NavGrid.new(Geo.rect(a[0].minX, a[0].maxX, a[0].minZ, a[0].maxZ), solid, a[2], paved, a[6] if a.size() > 6 else 1.0)


func _walkable_cells(a: Array) -> Variant:
	var nav := _nav(a)
	var rows := []
	var z: float = a[0].minZ + 0.25
	while z < a[0].maxZ:
		var row := ""
		var x: float = a[0].minX + 0.25
		while x < a[0].maxX:
			row += "." if nav.is_free(Vector2(x, z)) else "#"
			x += 0.5
		rows.append(row)
		z += 0.5
	return rows


func _way_length(a: Array) -> Variant:
	var at := Vector2(a[3].x, a[3].z)
	var length := 0.0
	for p in _nav(a).find_path(at, Vector2(a[4].x, a[4].z)):
		length += at.distance_to(p)
		at = p
	return length


func _drive_seconds(a: Array) -> Variant:
	return FarmTraffic.new(func() -> Array: return [], _farm().raw.narrows).seconds(FarmTraffic.legs_of(a[1]), a[2])


func _farm_traffic(a: Array) -> Variant:
	var drives: Dictionary = a[0]
	var people: Array = a[2]
	var clock := [0]
	var where := func() -> Array:
		return people.map(func(w: Array) -> Vector2: return _pt(w[0]).lerp(_pt(w[1]), absf(fmod(clock[0] / w[2], 2.0) - 1.0)))
	var traffic := FarmTraffic.new(where, a[1])
	var legs := {}
	for name: String in drives:
		traffic.add(name, drives[name].size[0], drives[name].size[1])
		legs[name] = FarmTraffic.legs_of(drives[name].legs)
	var seen := []
	for step in 3600:
		clock[0] = step
		traffic.tick()
		for driver in traffic.drivers:
			var d: Dictionary = drives[driver.id]
			if d.at.has(float(step)):
				traffic.plan(driver, legs[driver.id], d.speed, d.claim)
			if driver.visible and traffic.drive(driver, 0.05):
				traffic.hide(driver)
		if step % 30 == 0:
			seen.append([traffic.drivers.map(func(d: FarmTraffic.Driver) -> Array: return [d.position.x, d.position.y, sin(d.facing), cos(d.facing), d.speed, d.signal_side] if d.visible else []), traffic.clear(traffic.drivers[4], legs.pickupBack)])
	return seen


func _evening_at(a: Array) -> Variant:
	return ParkCrowd.evening_at(a[0], Data.tuning.park.evening)


func _shelf_bonus(a: Array) -> Variant:
	return Prizes.shelf_bonus(int(a[0]))


func _track_frame(a: Array) -> Variant:
	var track := ParkTrack.new(a[0])
	var s := track.distance_at(a[1])
	var f := track.frame(s + a[2])
	return [s, f.origin.x, f.origin.y, f.origin.z, f.basis.x.x, f.basis.x.y, f.basis.x.z, f.basis.y.x, f.basis.y.y, f.basis.y.z]


func _track_nearest(a: Array) -> Variant:
	return ParkTrack.new(a[0]).nearest(Vector2(a[1], a[2]))


## Where seat `i` is, turned by a hair: no two seats are exactly as far from the steps, so rounding doesn't pick one.
func _turned_seat(i: int, ride: ParkRide) -> Vector2:
	return ride.around(ride.def.seatStart + i * TAU / ride.seats.size() + ride.angle + 0.013, ride.def.seatRadius)


## A day in the park, played from the same script as the web game's: who comes and what they want, the lines, the rides, the
## stalls and their supplies, the litter.
func _park_day(a: Array) -> Variant:
	var script: Dictionary = a[0]
	var layout := TownLayout.new(Data._json("towns/starlight/layout"))
	var state := GameState.new()
	state.stars = script.stars
	var drawn := [0]
	var rand := func() -> float:
		drawn[0] += 1
		return script.randoms[(drawn[0] - 1) % script.randoms.size()]
	var clock := [0]
	var log: Array = []
	var note := func(what: Array) -> void: log.append([clock[0]] + what)
	var supplies := ParkSupplies.new(state)
	var litter := Litter.new(rand)
	var places: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
	var carriers: Array = []
	for b in 2:
		carriers.append(Carrier.new(func() -> Vector2: return places[b], func() -> int: return int(script.most[b])))
	var second: bool = script.stars > 4.0
	var route := func(from: Vector2, to: Vector2) -> Array[Vector2]:
		var way: Array[Vector2] = [to]
		if from != to:
			way.push_front((from + to) / 2.0 + Vector2(1.0, 0.0))
		return way
	var crowd := ParkCrowd.new(layout, state, func() -> float: return 0.45 if second else 0.15, func() -> float: return 0.2 - litter.patience_penalty(), route, rand)
	crowd.on_served = func(v: ParkCrowd.Visitor, c: WalkUps.Counter) -> void:
		supplies.use(c)
		note.call(["served", c.id, v.patience, v.base_pay, v.manual])
		if c.kind == "ringtoss":
			note.call(["plush", Prizes.win(state, rand).get("id", "")])
	crowd.on_gave_up = func(v: ParkCrowd.Visitor, where: String) -> void: note.call(["left", where, v.at.x])
	crowd.on_launch = func(r: ParkRide, l: Dictionary) -> void: note.call(["launch", r.id, l.riders, l.full, l.perfect, l.by, l.serviced])
	crowd.on_perfect_day = func(v: ParkCrowd.Visitor) -> void: note.call(["perfect", v.wished])
	crowd.on_broken = func(r: ParkRide) -> void: note.call(["broke", r.id])
	crowd.on_fixed = func(r: ParkRide, by_hero: bool) -> void: note.call(["fixed", r.id, by_hero])
	crowd.on_serviced = func(r: ParkRide, by_hero: bool) -> void: note.call(["serviced", r.id, by_hero])
	crowd.on_litter = func(at: Vector2, _v: ParkCrowd.Visitor) -> void:
		var piece := litter.drop(at, clock[0] >= script.bins)
		if not piece.is_empty():
			note.call(["litter", piece.at.x, piece.at.y, piece.kind])
	crowd.on_wishes = func(v: ParkCrowd.Visitor) -> void: note.call(["wishes", v.wishes.duplicate()])
	var stalls := func() -> Array[WalkUps.Counter]: return crowd.counters.filter(func(c: WalkUps.Counter) -> bool: return ParkSupplies.STALL_SUPPLY.has(c.kind))
	crowd.stocked = supplies.has_stock
	crowd.can_break = func(_r: ParkRide) -> bool: return not crowd.rides.any(func(r: ParkRide) -> bool: return r.broken)
	var work := func(c: WalkUps.Counter) -> Dictionary:
		var w: Array = script.work.filter(func(o: Array) -> bool: return clock[0] >= o[0] and clock[0] < o[1])[0]
		return {"rate": w[2], "by_player": w[3] == 1.0 and crowd.counters.find(c) == (clock[0] / 200) % crowd.counters.size()}
	crowd.served = func(c: WalkUps.Counter) -> bool: return work.call(c).rate > 0.0
	var turn := func(on: Array, ahead: int) -> int: return (clock[0] / int(on[1]) + ahead) % crowd.rides.size() if clock[0] % int(on[1]) < on[0] else -1
	var lever := func(r: ParkRide) -> Dictionary:
		var i := crowd.rides.find(r)
		var hero: bool = turn.call(script.hero, 0) == i
		return {"hero": hero, "staff": not hero and turn.call(script.staff, 1) == i, "mechanic": r.broken and clock[0] % 1500 < 400, "wait_full": clock[0] >= script.waitFull[0] and clock[0] < script.waitFull[1]}
	var at := [0, 0]
	var left := [0, 0]
	var seen := []
	for step in int(script.steps):
		clock[0] = step
		for b: Array in script.builds:
			if int(b[0]) != step:
				continue
			match b[1]:
				"counter":
					crowd.add_counter(b[2], b[3])
					supplies.fill_stall(crowd.counter(b[2]))
				"ride":
					var ride := crowd.add_ride(b[2], b[3])
					ride.wear_scale = script.wearScale
					ride.seat_at = _turned_seat.bind(ride)
					if step > 0:
						crowd.open_ride(b[2])
				"benches":
					crowd.add_benches(b[2])
				"shed":
					supplies.open_shed(stalls.call())
		if step == 0:
			crowd.park_first()
		if step == 6000:
			for r in crowd.rides:
				r.set_seats(int(r.def.seats) + 2)
		for e: Array in script.extra:
			if int(e[0]) == step:
				match e[1]:
					"group":
						crowd.spawn_group(_pt(script.bus), int(e[2]))
					"trip":
						crowd.spawn_trip(_pt(script.bus), int(e[2]))
					"vip":
						crowd.spawn_vip()
		crowd.storm = step >= script.storm[0] and step < script.storm[1]
		crowd.rush = {"payMultiplier": script.rush[2]} if step >= script.rush[0] and step < script.rush[1] else {}
		crowd.calm = _pt(script.calm) if step >= script.calm[2] and step < script.calm[3] else null
		var busy := crowd.update(script.dt, work, lever)
		for b in 2:
			var tour: Array = script.tours[b]
			var spot: Array = tour[at[b] % tour.size()]
			places[b] = _pt(spot)
			left[b] += 1
			if left[b] >= spot[2]:
				at[b] += 1
				left[b] = 0
			carriers[b].update(script.dt)
		supplies.update(carriers, stalls.call(), Geo.rect_of(layout.raw.shed.door), func(_c: Carrier) -> void: pass, func(_c: Carrier, _s: WalkUps.Counter) -> void: pass)
		if step % int(script.truck) == 0 and supplies.wants_truck():
			note.call(["truck", supplies.deliver()])
		if step % int(script.pick[1]) == 0:
			var near: Vector2 = litter.nearest(Vector2(0, 5)).get("at", Vector2.ZERO)
			note.call(["mess", litter.mess_at(Vector2(0, 5)), litter.pick_up(near, 1.2).size()])
		if step % 100 == 0:
			seen.append([
				busy, drawn[0],
				crowd.counters.map(func(c: WalkUps.Counter) -> Array: return [c.line.size(), c.coming, c.out_of_stock]),
				crowd.rides.map(func(r: ParkRide) -> Array: return [r.phase, r.line.size(), r.coming, r.seated(), r.boarding(), sin(r.angle), r.wear, r.fixing, r.bonus_runs, crowd.opening_left(r.id)]),
				crowd.visitors.map(func(v: ParkCrowd.Visitor) -> Array: return [v.at.x, v.at.y, v.y, v.step, v.patience, v.path.size(), v.wishes.size(), v.child]),
				carriers.map(func(c: Carrier) -> Array: return c.stack.duplicate()),
				log.duplicate(),
			])
			log.clear()
	return seen


func _ring_at(a: Array) -> Variant:
	return AirFlight.ring_at(a[0], Data.tuning.airport.ring)


func _flight_pay(a: Array) -> Variant:
	var flight := AirFlight.new(1, "gate1", Data._json("towns/skyport/layout").gates.gate1, 0, {}, Data.tuning.airport, 60.0)
	flight.boarded = int(a[0])
	flight.seats = int(a[1])
	flight.late = a[2]
	flight.marshalled = a[3]
	flight.meals = int(a[4])
	flight.needs_meals = int(a[5])
	return AirFlight.pay(flight, a[6], int(a[7]), Data.tuning.airport)


func _air_road(a: Array) -> Variant:
	var users: Array[AirRoad.User] = []
	for u: Array in a[0]:
		users.append(AirRoad.User.new(u[0], u[1], int(u[2]), u[3]))
	var far := func(x: float) -> Variant: return x if is_finite(x) else null
	return [far.call(AirRoad.west_limit(users, users[0])), far.call(AirRoad.east_limit(users, users[0])), AirRoad.swing_out(users, users[0]), AirRoad.may_turn(users, users[0]), AirRoad.ease_to(a[1], a[2], 0.047)]


## Numbers read out one after another, round and round.
static func _rolls(list: Array, drawn := [0]) -> Callable:
	drawn[0] = 0
	return func() -> float:
		drawn[0] += 1
		return list[(drawn[0] - 1) % list.size()]


func _airline(a: Array) -> Variant:
	var random := _rolls(a[0], [0])
	var store := {}
	var airline := Airline.new(Data.tuning.airport.airline, store, Data.tuning.airport.hangar, random)
	var trips := []
	for n in 60:
		var k := n % 2
		airline.wears = n > 10
		var next := airline.next(k)
		var chosen := airline.choose(airline.cities[int(random.call() * 12)].id if n % 5 == 0 else next.id, k)
		airline.depart(1.0 + (n % 3) * 0.2, k)
		var home := [airline.away_of(k), airline.update(20.0, k), airline.update(400.0, k), airline.update(1.0, k)]
		var back := airline.homecoming(1.1, k)
		if not back.is_empty():
			back.city = back.city.id
		if airline.worn(k) and n % 3 == 0:
			airline.service(k)
		trips.append([next.id, chosen.get("id", ""), home, back if not back.is_empty() else null, airline.opened_count(), airline.souvenir_count(), airline.full_sets(), airline.fare_bonus(), airline.wear_of(k), airline.fresh_of(k), airline.worn(k), airline.unlocked(3)])
	return [trips, store]


func _air_tower(a: Array) -> Variant:
	var random := _rolls(a[0], [0])
	var tower := AirTower.new(Data.tuning.airport.tower, 7, random)
	var cards := []
	for n in 40:
		if n % 3 == 1:
			tower.choose(n % 4)
		if n % 7 == 1:
			tower.choose(n % 4)
		if n == 30:
			tower.close_hops()
		cards.append([tower.chosen, tower.best(), tower.take(n % 2 == 0), tower.cards.duplicate(true)])
	var fog := AirTower.Fog.new(Data.tuning.airport.fog, random)
	var banks := []
	for n in 900:
		var turned := fog.update(0.9)
		if turned or n % 50 == 0:
			banks.append([n, turned, fog.down, fog.level, fog.timer])
	return [cards, banks]


func _celebrity(a: Array) -> Variant:
	var star := Celebrity.new(Data.tuning.airport.vip, a[0])
	var seen := []
	for w: Variant in a[1] + [2, 2, 2]:
		seen.append([star.grant(Celebrity.WISHES[int(w)]), star.update(20.0), star.patience, star.happy(), star.done])
	return seen


## A day at the airport, played from the same script as the web game's: every plane's way in and out, every passenger from
## the taxi to their seat.
func _airport_day(a: Array) -> Variant:
	var script: Dictionary = a[0]
	var map: Dictionary = Data._json("towns/skyport/layout")
	var rules: Dictionary = Data.tuning.airport
	var drawn := [0]
	var random := _rolls(script.randoms, drawn)
	var clock := [0]
	var log: Array = []
	var note := func(what: Array) -> void: log.append([clock[0]] + what)
	var tower := AirTower.new(rules.tower, 7, random)
	var field := Airfield.new(map, rules, 7, random)
	field.on_touchdown = func(f: AirFlight) -> void: note.call(["down", f.gate, f.livery])
	field.on_parked = func(f: AirFlight) -> void:
		note.call(["parked", f.gate, f.clock])
		f.needs_fuel = clock[0] > 3000
		f.needs_cases = 0 if f.kind == "prop" else int(Geo.js_round(3.0 * f.card.get("cases", 1.0)))
		f.marshalled = f.id % 3 == 0
	field.on_pushback = func(f: AirFlight) -> void: note.call(["back", f.gate, f.boarded])
	field.on_airborne = func(f: AirFlight) -> void: note.call(["up", f.gate])
	field.on_gone = func(f: AirFlight) -> void: note.call(["gone", f.gate, f.late])
	field.terms = func(gate: String) -> Dictionary: return tower.take(gate == "gate1") if clock[0] > 1500 else {}
	var pax := AirPassengers.new(map, rules, field, random)
	pax.on_checked_in = func(p: AirPassengers.Passenger) -> void: note.call(["in", p.gate, p.spot, p.manual, p.plan.duplicate()])
	pax.on_served = func(p: AirPassengers.Passenger, at: String, manual: bool) -> void: note.call(["served", at, p.gate, manual])
	pax.on_gave_up = func(p: AirPassengers.Passenger) -> void: note.call(["left", p.at.x])
	pax.on_boarded = func(p: AirPassengers.Passenger, f: AirFlight) -> void: note.call(["aboard", p.gate, f.boarded])
	pax.way = func(from: Vector2, to: Vector2) -> Array[Vector2]:
		var way: Array[Vector2] = [to]
		if from != to:
			way.push_front((from + to) / 2.0 + Vector2(1.0, 0.0))
		return way
	pax.gate_speed = func(gate: String) -> float: return 1.4 if gate == "gate2" else 1.0
	pax.screened = ["gate3", "gate4"]
	var kerb: Array = map.kerb.map(Geo.point)
	var seen := []
	for step in int(script.steps):
		clock[0] = step
		for b: Array in script.builds:
			if int(b[0]) != step:
				continue
			var what: String = b[1]
			if what.begins_with("gate"):
				pax.gates.append(what)
				field.open_gate(what, 1.5 if step > 0 else 0.0)
			elif what == "cafe" or what == "dutyfree":
				pax.open[what] = true
			elif what == "seats":
				pax.seats = AirPassengers.seat_spots()
				pax.reseat()
			elif what == "pier":
				pax.pier_lane = true
			elif what == "runway2":
				field.runway2 = true
				tower.close_hops()
			elif what == "skyqueen":
				field.open_gate(what, 0.0, true)
				field.park(what)
			else:
				field.open_gate(what, 2.0, what != "cargo")
		if step == 0:
			field.send("gate1", 0.5)
			for i in 6:
				pax.spawn(kerb[0], 0.2, true)
		var every := int(script.arrive)
		if step % every == 0:
			note.call(["taxi", pax.spawn(kerb[(step / every) % 2], 0.2)])
		if step % 150 == 0:
			note.call(["bus", pax.arrive(Geo.point(map.shuttle.stop), 0.1)])
		field.paused = step % int(script.fog[0]) > script.fog[0] - script.fog[1]
		var stands := ["mogul", "mogul2", "vip", "jetwash", "hangar", "skyqueen"]
		for k in stands.size():
			if step % 1300 == 200 * k + 50:
				field.call_plane(stands[k])
		for f in field.flights:
			if f.phase != AirFlight.PARKED or f.cleared:
				continue
			f.fuel = minf(1.0, f.fuel + script.dt / 3.0)
			if step % 30 == 0:
				f.cases += 1
			if f.seats == 0:
				f.cleared = f.parked_for > 9.0
				continue
			f.boarding = f.boarding or f.parked_for > script.turn[0]
			if f.ready_for > script.turn[1]:
				f.cleared = true
				f.perfect = AirFlight.ring_at(f.ready_for, rules.ring).on_target
				note.call(["cleared", f.gate, f.perfect, f.clock])
		pax.update(script.dt, {"rate": script.desk if step % 700 < 560 else 0.0, "by_player": step < 2000}, script.speed,
			func(id: String) -> Dictionary: return {"rate": 1.0 if step % 1000 < script.shops[0 if id == "cafe" else 1] else 0.0, "by_player": step % 2000 < 1000})
		field.update(script.dt * script.speed)
		if step % 100 == 0:
			seen.append([
				drawn[0],
				field.flights.map(func(f: AirFlight) -> Array: return [f.gate, f.phase, f.x, f.y, f.z, sin(f.heading), f.pitch, f.bank, f.speed, f.engines, f.boarded, f.walking, f.waiting, f.clock, f.ready_for, f.travelled, f.kind]),
				pax.all.map(func(p: AirPassengers.Passenger) -> Array: return [p.state, p.at.x, p.up, p.at.y, sin(p.heading), p.seated, p.patience, p.path.size(), p.gate, p.spot]),
				pax.progress, pax.counters.cafe.line.size(), pax.counters.security.progress,
				pax.gates.map(func(g: String) -> int: return pax.room(g)), pax.can_arrive(), field.calling("vip"), log.duplicate(),
			])
			log.clear()
	return seen
