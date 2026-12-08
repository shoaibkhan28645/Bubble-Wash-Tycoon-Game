extends SceneTree
## The Godot version's tests, headless: `godot --headless --path godot --script res://tests/run_tests.gd`
## (`npm run godot:test` in the web game syncs the data and the golden answers first).
##  - golden: the rules' translations give the web game's own answers.
##  - slice: the autopilot plays the Roadside slice at a fixed clock; every pad is bought, near the web game's
##    target minute, cars get washed by the hero and the washer, and nothing gets stuck.

const DT := 1.0 / 30.0
## Minutes the slice may take at most.
const SLICE_MINUTES := 6.0


func _init() -> void:
	var failures: Array[String] = []
	var golden: RefCounted = load("res://tests/golden.gd").new()
	golden.run()
	print("golden: %d cases, %d failed" % [golden.checked, golden.failures.size()])
	failures.append_array(golden.failures.slice(0, 20))
	failures.append_array(_slice())
	for f in failures:
		printerr("FAIL ", f)
	print("RESULT %s" % ("PASS" if failures.is_empty() else "FAIL (%d)" % failures.size()))
	quit(0 if failures.is_empty() else 1)


func _slice() -> Array[String]:
	var failures: Array[String] = []
	seed(7)
	var state := GameState.new()
	var rules := RoadsideRules.new(state)
	var pilot := Autopilot.new(rules)
	var built := {}
	var angry := 0
	var t := 0.0
	var last_cash_change := 0.0
	var last_total := 0.0
	while t < SLICE_MINUTES * 60.0 and not rules.slice_done:
		var before := state.unlocked.size()
		rules.step(DT, pilot.move(DT))
		t += DT
		for id in state.unlocked.slice(before):
			built[id] = t / 60.0
		for f in rules.fx.floaters:
			if f.style == "star":
				angry += 1
		rules.fx.clear()
		var total := state.cash + _sum(state.piles)
		for v in state.pad_paid.values():
			total += v
		if total != last_total:
			last_total = total
			last_cash_change = t
		if t - last_cash_change > 60.0:
			failures.append("slice: no money made for a minute at %.1f min (stuck?)" % (t / 60.0))
			break
	var report := []
	for id in RoadsideRules.SLICE_PADS:
		var pad: Dictionary = Data.pad_by_id(id)
		if not built.has(id) and not state.unlocked.has(id):
			failures.append("slice: %s never built in %d minutes" % [id, SLICE_MINUTES])
			continue
		var minute: float = built.get(id, 0.0)
		report.append("%s %.2f (web target %.1f)" % [id, minute, pad.targetMinute])
		# Within a minute of the web game's target (the autopilot walks the long way round, cars come at random).
		if minute > pad.targetMinute + 1.0:
			failures.append("slice: %s built at minute %.2f, the web game's target is %.1f" % [id, minute, pad.targetMinute])
	print("slice: built ", ", ".join(report), "; cars washed by hand %d, by the washer %d; stars %.2f; angry cars %d" % [rules.paid_by_hand, rules.paid_by_staff, state.stars, angry])
	if rules.paid_by_staff == 0:
		failures.append("slice: the washer never washed a car")
	if state.stars < Data.tuning.stars.start:
		failures.append("slice: stars fell to %.2f" % state.stars)
	if not state.has_flag("washed") or not state.has_flag("collected"):
		failures.append("slice: the tutorial's first steps never happened")
	return failures


func _sum(d: Dictionary) -> float:
	var s := 0.0
	for v in d.values():
		s += v
	return s
