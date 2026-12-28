class_name Geo
## Ground geometry shared by the rules. A point on the ground is a Vector2 (x, z): the web game's `Point`. An area is
## a Rect2 from (minX, minZ) to (maxX, maxZ): its `Rect`. The data files write them as {"x", "z"} and
## {"minX", "maxX", "minZ", "maxZ"}.


static func point(d: Dictionary) -> Vector2:
	return Vector2(d.x, d.z)


static func rect(min_x: float, max_x: float, min_z: float, max_z: float) -> Rect2:
	return Rect2(min_x, min_z, max_x - min_x, max_z - min_z)


static func rect_of(d: Dictionary) -> Rect2:
	return rect(d.minX, d.maxX, d.minZ, d.maxZ)


## The spot on the ground under a point.
static func flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


## Inside or on the edge (the web game's insideRect; Rect2.has_point leaves out the far edges).
static func inside(p: Vector2, r: Rect2) -> bool:
	return p.x >= r.position.x and p.x <= r.end.x and p.y >= r.position.y and p.y <= r.end.y


## Whether the straight line from `a` to `b` touches a rectangle.
static func crosses(a: Vector2, b: Vector2, r: Rect2) -> bool:
	var from := 0.0
	var to := 1.0
	for axis in 2:
		var d := b[axis] - a[axis]
		var low := r.position[axis] - a[axis]
		var high := r.end[axis] - a[axis]
		if absf(d) < 1e-9:
			if low > 0.0 or high < 0.0:
				return false
			continue
		from = maxf(from, minf(low / d, high / d))
		to = minf(to, maxf(low / d, high / d))
	return from <= to


## Rounds as JavaScript's Math.round does (halves up, also below zero), so amounts match the web game's.
static func js_round(x: float) -> float:
	return floorf(x + 0.5)


## The web game's Math.atan2(x, z) heading: 0 faces +z, turning towards +x.
static func heading(d: Vector2) -> float:
	return atan2(d.x, d.y)


## The shortest turn from angle `a` to angle `b` (radians), as the web game works it out.
static func turn(a: float, b: float) -> float:
	return atan2(sin(b - a), cos(b - a))


## Someone standing where something solid was just put down (a parked car) steps out of its way: to the nearest free
## spot a little way out along its sides (the web game's src/systems/player.ts stepOutOf). Returns where they end up
## (where they were if not inside it, or nowhere's free).
static func step_out_of(p: Vector2, radius: float, footprint: Rect2, obstacles: Array[Rect2], bounds: Rect2) -> Vector2:
	if p.x <= footprint.position.x or p.x >= footprint.end.x or p.y <= footprint.position.y or p.y >= footprint.end.y:
		return p
	var gap := radius + 0.1
	var best := p
	var best_d := INF
	var spots: Array[Vector2] = []
	var x := footprint.position.x - gap
	while x <= footprint.end.x + gap:
		spots.append(Vector2(x, footprint.position.y - gap))
		spots.append(Vector2(x, footprint.end.y + gap))
		x += 0.25
	var z := footprint.position.y - gap
	while z <= footprint.end.y + gap:
		spots.append(Vector2(footprint.position.x - gap, z))
		spots.append(Vector2(footprint.end.x + gap, z))
		z += 0.25
	for s in spots:
		var d := s.distance_to(p)
		if d >= best_d:
			continue
		if s.x <= bounds.position.x + radius or s.x >= bounds.end.x - radius or s.y <= bounds.position.y + radius or s.y >= bounds.end.y - radius:
			continue
		if obstacles.any(func(r: Rect2) -> bool: return s.distance_to(Vector2(clampf(s.x, r.position.x, r.end.x), clampf(s.y, r.position.y, r.end.y))) < radius):
			continue
		best = s
		best_d = d
	return best
