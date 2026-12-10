extends SceneTree
## Plays the whole of Roadside with the autopilot (every pad on offer, not just the trial's), on a fake clock, and
## prints when each pad was bought next to when the web game's bot bought it (tests/web_bot_times.json), with a line
## a minute on how it's going. No pass or fail yet: the exit test will hold it to 10% of the web bot.
##   godot --headless --script res://tests/roadside_run.gd      (MINUTES=60, SEED=7 change the run)

const DT := 1.0 / 30.0


func _init() -> void:
	var minutes := float(OS.get_environment("MINUTES")) if OS.get_environment("MINUTES") != "" else 60.0
	seed(int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 7)
	WallClock.fake = 1765000000000.0
	var web: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/web_bot_times.json")).roadside
	var state := GameState.new()
	var rules := RoadsideRules.new(state, false)
	var pilot := Autopilot.new(rules)
	var t := 0.0
	var seen := state.unlocked.size()
	var next_report := 60.0
	var gaps: Array[float] = []
	while t < minutes * 60.0 and state.unlocked.size() < Data.pads.size():
		rules.step(DT, pilot.move(DT))
		rules.fx.clear()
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
			print("        %3.0f min: cash %.0f, next %s (owes %.0f), stars %.2f, cars by hand %d, by staff %d, upgrades %d, going for %s" % [t / 60.0, state.cash, rules.pads.current.get("id", "-"), rules.pads.owed() if not rules.pads.current.is_empty() else 0.0, state.stars, rules.paid_by_hand, rules.paid_by_staff, pilot.record.upgrades.size(), pilot._choice.get("why", "")])
	gaps.sort()
	if not gaps.is_empty():
		print("pads %d of %d; off the web bot by %.0f%% at the median, %.0f%% at worst" % [state.unlocked.size(), Data.pads.size(), gaps[gaps.size() / 2], gaps.back()])
	quit()
