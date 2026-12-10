extends SceneTree
## Plays the whole of Roadside with the autopilot (every pad on offer, not just the trial's), on a fake clock, and
## prints when each pad was bought next to when the web game's bot bought it (tests/web_bot_times.json), with a line
## a minute on how it's going. No pass or fail yet: the exit test will hold it to 10% of the web bot.
##   godot --headless --script res://tests/roadside_run.gd      (MINUTES=60, SEED=7 change the run)

const DT := 1.0 / 30.0


## Everything earned so far, as the web bot's log allows working out: cash in hand plus all spent on pads and upgrades
## (what's lying on the piles not counted).
func _earned(state: GameState) -> float:
	var total := state.cash
	for pad in Data.pads:
		if state.unlocked.has(pad.id):
			total += pad.cost
	for id in state.pad_paid:
		total += state.pad_paid[id]
	for key: String in state.levels:
		for level in int(state.levels[key]):
			total += UpgradeSystem.cost_of(key, level)
	return total


func _init() -> void:
	var minutes := float(OS.get_environment("MINUTES")) if OS.get_environment("MINUTES") != "" else 60.0
	seed(int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 7)
	WallClock.fake = 1765000000000.0
	var times: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/web_bot_times.json"))
	var web: Dictionary = times.roadside
	var web_rate: Dictionary = times.get("ownPerMinute", {})
	var state := GameState.new()
	var rules := RoadsideRules.new(state, false)
	var pilot := Autopilot.new(rules)
	var t := 0.0
	var seen := state.unlocked.size()
	var next_report := 60.0
	var gaps: Array[float] = []
	var last_earned := 0.0
	var last_news := {}
	var last_takings := {}
	var last_jobs := 0.0
	var boosted := false
	while t < minutes * 60.0 and state.unlocked.size() < Data.pads.size():
		rules.step(DT, pilot.move(DT))
		rules.fx.clear()
		for toast in rules.toasts:
			print("%5.2f min  %s" % [t / 60.0, toast])
		rules.toasts.clear()
		if not rules.story.news.is_empty() and rules.story.news[0] != last_news:
			last_news = rules.story.news[0]
			print("%5.2f min  story: %s" % [t / 60.0, last_news.beat.id])
		if state.boost_seconds > 0.0 and not boosted:
			print("%5.2f min  double speed for %.0f s" % [t / 60.0, state.boost_seconds])
		boosted = state.boost_seconds > 0.0
		t += DT
		WallClock.fake += DT * 1000.0
		for id in state.unlocked.slice(seen):
			var line := "%5.2f min  %-10s" % [t / 60.0, id]
			if web.has(id):
				var gap: float = (t / 60.0 - web[id]) / web[id] * 100.0
				gaps.append(absf(gap))
				line += "  web bot %5.1f  (%+.0f%%)" % [web[id], gap]
			print(line)
		seen = state.unlocked.size()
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
			last_jobs = rules.jobs_paid
	var tally := {}
	for key: String in pilot.record.upgrades:
		tally[key.get_slice(".", 0)] = tally.get(key.get_slice(".", 0), 0) + 1
	print("upgrades by pad: ", tally)
	print("gave up on: ", pilot.record.gave_up)
	gaps.sort()
	if not gaps.is_empty():
		print("pads %d of %d; off the web bot by %.0f%% at the median, %.0f%% at worst" % [state.unlocked.size(), Data.pads.size(), gaps[gaps.size() / 2], gaps.back()])
	quit()
