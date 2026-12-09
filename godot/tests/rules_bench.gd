extends SceneTree
## The rules' cost and the cars' driving over 300 s of autopilot play: milliseconds a frame (each 30 s, with the cars
## out), the slowest frame, frames where two cars' bodies overlap (shallow: brushing sides; deep: well into each other),
## angry customers, and what got built. Not a pass/fail test: compare its numbers before and after a change.
##
##   godot --headless --script res://tests/rules_bench.gd
##
## BENCH_HZ (frames a second, default 60) and BENCH_SEED (default 7) in the environment change the run.


func _init() -> void:
	var hz := OS.get_environment("BENCH_HZ")
	var seed_text := OS.get_environment("BENCH_SEED")
	seed(int(seed_text) if seed_text != "" else 7)
	var dt := 1.0 / (float(hz) if hz != "" else 60.0)
	var state := GameState.new()
	var rules := RoadsideRules.new(state)
	var pilot := Autopilot.new(rules)
	var frames := roundi(300.0 / dt)
	var per_window := roundi(30.0 / dt)
	var all := 0
	var worst := 0
	var window := 0
	var cars_seen := 0
	var windows := []
	var overlaps := 0
	var deep := 0
	var angry := 0
	for i in frames:
		var move := pilot.move(dt)
		var start := Time.get_ticks_usec()
		rules.step(dt, move)
		var took := Time.get_ticks_usec() - start
		all += took
		window += took
		worst = maxi(worst, took)
		cars_seen += rules.pool.active.size()
		if (i + 1) % per_window == 0:
			windows.append("%.2f (%.1f cars)" % [window / 1000.0 / per_window, float(cars_seen) / per_window])
			window = 0
			cars_seen = 0
		for f in rules.fx.floaters:
			if f.style == "star":
				angry += 1
		rules.fx.clear()
		rules.built_queue.clear()
		var shallow_deep := _overlaps(rules.pool.active)
		overlaps += shallow_deep.x
		deep += shallow_deep.y
	print("ms a frame, each 30 s: ", ", ".join(windows))
	print("rules %.3f ms a frame, slowest %.1f ms; overlapping car frames %d (deep %d), angry %d, built %s, stars %.2f" % [
		all / 1000.0 / frames, worst / 1000.0, overlaps, deep, angry, state.unlocked, state.stars])
	quit()


## Pairs of cars out whose bodies overlap (x), and of those, how many deeply (y). Cars in one station are left out.
static func _overlaps(active: Array[Car]) -> Vector2i:
	var cars := active.filter(func(c: Car) -> bool: return c.visible and c.state != Car.ANGRY)
	var found := Vector2i.ZERO
	for a in cars.size():
		for b in range(a + 1, cars.size()):
			var x: Car = cars[a]
			var y: Car = cars[b]
			if x.station != null and x.station == y.station:
				continue
			if RoadRules._overlap(_body(x, 0.0, 0.0), _body(y, 0.0, 0.0)):
				found.x += 1
				if RoadRules._overlap(_body(x, 0.3, 0.2), _body(y, 0.3, 0.2)):
					found.y += 1
	return found


## A car's body as the road rules see it, `shorter` and `narrower` (metres a side) for the deep test.
static func _body(car: Car, shorter: float, narrower: float) -> Dictionary:
	return {"at": car.position, "dir": Vector2(sin(car.heading), cos(car.heading)), "hl": car.def.size[2] / 2.0 - shorter,
		"hw": car.def.size[0] / 2.0 - RoadRules.SIDE_SLACK - narrower}
