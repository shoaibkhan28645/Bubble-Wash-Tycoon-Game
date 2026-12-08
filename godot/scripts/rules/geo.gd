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


## Inside or on the edge (the web game's insideRect; Rect2.has_point leaves out the far edges).
static func inside(p: Vector2, r: Rect2) -> bool:
	return p.x >= r.position.x and p.x <= r.end.x and p.y >= r.position.y and p.y <= r.end.y


## Rounds as JavaScript's Math.round does (halves up, also below zero), so amounts match the web game's.
static func js_round(x: float) -> float:
	return floorf(x + 0.5)


## The web game's Math.atan2(x, z) heading: 0 faces +z, turning towards +x.
static func heading(d: Vector2) -> float:
	return atan2(d.x, d.y)


## The shortest turn from angle `a` to angle `b` (radians), as the web game works it out.
static func turn(a: float, b: float) -> float:
	return atan2(sin(b - a), cos(b - a))
