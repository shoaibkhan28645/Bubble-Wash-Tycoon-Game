class_name AirRoute
extends RefCounted
## A way along the ground for a plane: points joined by straight lines, with how far along each is (the web game's
## src/systems/airport.ts Route). In double precision: planes go a long way out.

var xs: PackedFloat64Array
var zs: PackedFloat64Array
var total: float
var _lengths := PackedFloat64Array([0.0])


func _init(points: Array) -> void:
	for p: Array in points:
		xs.append(p[0])
		zs.append(p[1])
	for i in range(1, xs.size()):
		_lengths.append(_lengths[i - 1] + _far(xs[i] - xs[i - 1], zs[i] - zs[i - 1]))
	total = _lengths[-1]


static func _far(dx: float, dz: float) -> float:
	return sqrt(dx * dx + dz * dz)


## The point `s` metres along, and which way the route runs there: [x, z, heading (0 = +z)].
func at(s: float) -> Array[float]:
	var d := clampf(s, 0.0, total)
	var i := 1
	while i < xs.size() - 1 and _lengths[i] < d:
		i += 1
	var dx := xs[i] - xs[i - 1]
	var dz := zs[i] - zs[i - 1]
	var span := _lengths[i] - _lengths[i - 1]
	var k := (d - _lengths[i - 1]) / (span if span != 0.0 else 1.0)
	return [xs[i - 1] + dx * k, zs[i - 1] + dz * k, atan2(dx, dz)]


## The same way with its corners rounded off (a turn of about `radius` metres at each).
static func rounded(points: Array, radius: float, steps := 7) -> Array:
	var out := [points[0]]
	for i in range(1, points.size() - 1):
		var a: Array = points[i - 1]
		var b: Array = points[i]
		var c: Array = points[i + 1]
		var ab := _far(b[0] - a[0], b[1] - a[1])
		var bc := _far(c[0] - b[0], c[1] - b[1])
		var d := minf(radius, minf(ab / 2.0, bc / 2.0))
		var p1 := [b[0] - ((b[0] - a[0]) / ab) * d, b[1] - ((b[1] - a[1]) / ab) * d]
		var p2 := [b[0] + ((c[0] - b[0]) / bc) * d, b[1] + ((c[1] - b[1]) / bc) * d]
		for k in steps + 1:
			var t := float(k) / steps
			var u := 1.0 - t
			out.append([u * u * p1[0] + 2.0 * u * t * b[0] + t * t * p2[0], u * u * p1[1] + 2.0 * u * t * b[1] + t * t * p2[1]])
	out.append(points[-1])
	return out
