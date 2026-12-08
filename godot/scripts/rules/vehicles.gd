class_name Vehicles
## Routes vehicles drive: how long a route is, where along it a vehicle is, and a route with its corners rounded off
## as a driver takes them. The web game's src/systems/vehicles.ts.


## Length of a route, and how far along it each point is.
static func route_marks(route: Array) -> PackedFloat64Array:
	var marks := PackedFloat64Array([0.0])
	for i in range(1, route.size()):
		marks.append(marks[i - 1] + (route[i] as Vector2).distance_to(route[i - 1]))
	return marks


## Where `distance` along a route is, and which way it faces there: {"at": Vector2, "heading": float}.
static func route_at(route: Array, marks: PackedFloat64Array, distance: float) -> Dictionary:
	var total := marks[marks.size() - 1] if marks.size() > 0 else 0.0
	var d := clampf(distance, 0.0, total)
	for i in range(1, route.size()):
		if d > marks[i] and i < route.size() - 1:
			continue
		var a: Vector2 = route[i - 1]
		var b: Vector2 = route[i]
		var span := marks[i] - marks[i - 1]
		var k := (d - marks[i - 1]) / span if span > 0.0 else 0.0
		return {"at": a + (b - a) * k, "heading": Geo.heading(b - a)}
	return {"at": route[0] if route.size() > 0 else Vector2.ZERO, "heading": 0.0}


## A route with its corners rounded off: each bend an arc of `radius` (less where the straights either side are
## short), as points about `step` apart. The first and last points stay where they are.
static func smooth_route(route: Array, radius: float, step := 0.4) -> Array:
	return smooth_route_marked(route, radius, step).points


## smooth_route, saying how far round the route each point is: `ends[j]` is the last of the route's points (by
## index) that the way has been round by `points[j]` (a corner counts once its bend is done).
## Returns {"points": Array[Vector2], "ends": Array[int]}.
static func smooth_route_marked(route: Array, radius: float, step := 0.4) -> Dictionary:
	var points: Array = []
	var ends: Array = []
	var push := func(p: Vector2, end: int) -> void:
		if points.size() > 0 and p.distance_to(points[points.size() - 1]) <= 1e-3:
			ends[ends.size() - 1] = maxi(ends[ends.size() - 1], end)
			return
		points.append(p)
		ends.append(maxi(end, ends[ends.size() - 1] if ends.size() > 0 else 0))
	if route.is_empty():
		return {"points": points, "ends": ends}
	push.call(route[0], 0)
	for i in range(1, route.size() - 1):
		var a: Vector2 = route[i - 1]
		var b: Vector2 = route[i]
		var c: Vector2 = route[i + 1]
		var in_len := a.distance_to(b)
		var out_len := b.distance_to(c)
		if in_len < 1e-4 or out_len < 1e-4:
			# On top of its neighbour: round it as soon as that's reached.
			if in_len < 1e-4:
				ends[ends.size() - 1] = maxi(ends[ends.size() - 1], i)
			else:
				push.call(b, i)
			continue
		var u := (b - a) / in_len
		var v := (c - b) / out_len
		var cross := u.x * v.y - u.y * v.x
		var turn := absf(atan2(cross, u.x * v.x + u.y * v.y))
		if turn < 1e-3:
			push.call(b, i)
			continue
		# The arc starts and ends this far either side of the corner: no more than the straights allow (all of the
		# first and last, half of one shared with another bend).
		var room := minf(in_len * (1.0 if i == 1 else 0.5), out_len * (1.0 if i == route.size() - 2 else 0.5))
		var half := tan(turn / 2.0)
		var t := minf(radius * half, room)
		var r := t / half
		var start := b - u * t
		var side := 1.0 if cross > 0.0 else -1.0
		var centre := Vector2(start.x - u.y * r * side, start.y + u.x * r * side)
		var n := maxi(1, ceili((r * turn) / step))
		var rx := start.x - centre.x
		var rz := start.y - centre.y
		for k in n + 1:
			var angle := side * turn * (float(k) / n)
			var s := sin(angle)
			var co := cos(angle)
			push.call(Vector2(centre.x + rx * co - rz * s, centre.y + rx * s + rz * co), i if k == n else i - 1)
	if route.size() > 1:
		push.call(route[route.size() - 1], route.size() - 1)
	return {"points": points, "ends": ends}
