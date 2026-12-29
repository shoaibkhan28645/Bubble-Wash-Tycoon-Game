extends SceneTree
## Plays a whole town with the autopilot (Roadside from a new game; TOWN=willowbrook from a save a web bot arrived there
## with, tests/willowbrook_arrival.json; Starlight and Skyport from the saves the web bot's own games there began with, in
## turn by the seed), on a fake clock, and prints when each pad was bought next to when the web game's bot bought it
## (tests/web_bot_times.json), with a line a minute on how it's going. One game says little (the web bot's own games differ by up to ten minutes): the exit test,
## `npm run godot:pads`, plays sixteen and holds their mean to within 10% of the web bot's.
##   godot --headless --script res://tests/town_run.gd      (MINUTES=60, SEED=7 change the run)

## The web bot's games ran at this rate (1,207 steps a minute in their logs): how long the hero lingers on a pad, and
## so what the bot buys there, depends on it. (STEPS=30 tries another.)
static var DT := 1.0 / (float(OS.get_environment("STEPS")) if OS.get_environment("STEPS") != "" else 20.0)


## Everything earned so far, as the web bot's log allows working out: cash in hand plus all spent on pads and upgrades
## (what's lying on the piles not counted).
func _earned(state: GameState) -> float:
	var total := state.cash
	for pad in Data.pads:
		if state.unlocked.has(pad.id) or state.building.has(pad.id):
			total += pad.cost
	for id in state.pad_paid:
		total += state.pad_paid[id]
	for key: String in state.levels:
		for level in int(state.levels[key]):
			total += UpgradeSystem.cost_of(key, level)
	return total


func _init() -> void:
	var minutes := float(OS.get_environment("MINUTES")) if OS.get_environment("MINUTES") != "" else 60.0
	var game := int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 7
	seed(game)
	WallClock.fake = 1765000000000.0
	var times: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/web_bot_times.json"))
	var town := OS.get_environment("TOWN") if OS.get_environment("TOWN") != "" else "roadside"
	var web: Dictionary = times.get(town, {})
	var web_rate: Dictionary = times.get("ownPerMinute", {}) if town == "roadside" else {}
	var state := GameState.new()
	if town != "roadside":
		var starts: Array = times.get(town + "Starts", [])
		var start := "%s_arrival" % town if starts.is_empty() else "arrivals/%s_%d" % [town, int(starts[(game - 1) % starts.size()])]
		state = SaveFormat.parse(FileAccess.get_file_as_string("res://tests/%s.json" % start)).state
		WallClock.fake = state.saved_at
	var rules := Empire.open_town(state)
	var pilot := Autopilot.new(rules)
	# No two of the web bot's games start in step: the page's first frame is as long as it is, and the bot takes over some
	# 0.15-0.2 s in and first taps the screen 1.15 s later (measured in its games). It decides which upgrade panels it
	# catches open in the first minutes, and with every game starting on the beat, sixteen were as good as four.
	var t := randf() * DT
	rules.step(t, Vector2.ZERO)
	for i in randi_range(3, 4):
		rules.step(DT, Vector2.ZERO)
		t += DT
	pilot.first_tap(1.15)
	# Bought: paid for (its building may still be going up), as the web bot counts it.
	var known := {}
	for id in state.unlocked:
		known[id] = true
	var next_report := 60.0
	var gaps: Array[float] = []
	var off := 0
	var last_earned := 0.0
	var last_news := {}
	# TRACE=3.0-4.5: what the autopilot goes for, minute by minute in that span.
	var trace := OS.get_environment("TRACE").split("-")
	var last_why := ""
	var last_takings := {}
	var last_jobs := 0.0
	var boosted := false
	# Seconds spent on each thing this minute (what the autopilot goes for).
	var spent := {}
	var upgrades_seen := 0
	while t < minutes * 60.0 and state.unlocked.size() < Data.pads.size():
		rules.step(DT, pilot.move(DT))
		rules.fx.clear()
		var doing: String = pilot._choice.get("why", "none")
		spent[doing] = spent.get(doing, 0.0) + DT
		while upgrades_seen < pilot.record.upgrades.size():
			print("%5.2f min  upgrade %s" % [t / 60.0, pilot.record.upgrades[upgrades_seen]])
			upgrades_seen += 1
		if trace.size() == 2 and t / 60.0 >= float(trace[0]) and t / 60.0 <= float(trace[1]) and pilot._choice.get("why", "") != last_why:
			last_why = pilot._choice.get("why", "")
			print("%5.2f min  -> %s  (cash %.0f, piles %s, next %s owes %.0f)" % [t / 60.0, last_why, state.cash, state.piles, rules.pads.current.get("id", "-"), rules.pads.owed() if not rules.pads.current.is_empty() else 0.0])
		for toast in rules.toasts:
			print("%5.2f min  %s" % [t / 60.0, toast])
		rules.toasts.clear()
		if not rules.story.news.is_empty() and rules.story.news[0] != last_news:
			last_news = rules.story.news[0]
			print("%5.2f min  story: %s" % [t / 60.0, last_news.beat.get("id", last_news.beat.get("headline", ""))])
		if state.boost_seconds > 0.0 and not boosted:
			print("%5.2f min  double speed for %.0f s" % [t / 60.0, state.boost_seconds])
		boosted = state.boost_seconds > 0.0
		t += DT
		WallClock.fake += DT * 1000.0
		var bought := []
		for id in state.unlocked + state.building.keys():
			if not known.has(id):
				known[id] = true
				bought.append(id)
		for id in bought:
			var line := "%5.2f min  %-10s" % [t / 60.0, id]
			if web.has(id):
				var gap: float = (t / 60.0 - web[id]) / web[id] * 100.0
				# Within 10%, or within the web bot's log's own resolution (a tenth of a minute).
				var near := absf(gap) <= 10.0 or absf(t / 60.0 - web[id]) <= 0.1
				gaps.append(0.0 if near else absf(gap))
				off += 0 if near else 1
				line += "  web bot %5.2f  (%+.0f%%)%s" % [web[id], gap, "" if near else "  <- off"]
			print(line)
		if t >= next_report:
			next_report += 60.0
			var earned := _earned(state)
			print("        %3.0f min: earned %.0f (%.0f/min), on piles %.0f, cash %.0f, next %s (owes %.0f), stars %.2f, own %.0f/min (web %s), cars by hand %d, by staff %d, upgrades %d, jobs %d ($%.0f), going for %s" % [t / 60.0, earned, earned - last_earned, state.piles.values().reduce(func(a: float, b: float) -> float: return a + b, 0.0), state.cash, rules.pads.current.get("id", "-"), rules.pads.owed() if not rules.pads.current.is_empty() else 0.0, state.stars, state.auto_rate, web_rate.get(str(int(round(t / 60.0))), "-"), rules.paid_by_hand, rules.paid_by_staff, pilot.record.upgrades.size(), int(state.counts.get("jobs", 0)), rules.jobs_paid, pilot._choice.get("why", "")])
			last_earned = earned
			var paid := {"jobs": rules.jobs_paid - last_jobs}
			for k in rules.takings:
				paid[k] = roundf(rules.takings[k] - last_takings.get(k, 0.0))
			print("              paid this minute: ", paid)
			last_takings = rules.takings.duplicate()
			for k in spent:
				spent[k] = snappedf(spent[k], 0.1)
			print("              seconds spent: ", JSON.stringify(spent))
			spent = {}
			last_jobs = rules.jobs_paid
	var tally := {}
	for key: String in pilot.record.upgrades:
		tally[key.get_slice(".", 0)] = tally.get(key.get_slice(".", 0), 0) + 1
	print("upgrades by pad: ", tally)
	print("gave up on: ", pilot.record.gave_up)
	gaps.sort()
	if not gaps.is_empty():
		print("pads %d of %d; %d of %d within 10%% of the web bot (or 6 s); %.0f%% off at worst" % [state.unlocked.size(), Data.pads.size(), gaps.size() - off, gaps.size(), gaps.back()])
	quit()
