class_name HosesView
extends Node3D
## Fuel hoses (the web game's src/render/models/fuel.ts FuelHoses): drawn while a car is parked at a pump, drooping
## from the pump over to the filler cap at the back of the car.

const HOSE := "#2d3440"
const NOZZLE := "#3fae5a"
const RADIUS := 0.045
const STEPS := 16
const SIDES := 5
## The nozzle's holster, from the pump.
const HOLSTER := Vector3(0.22, 0.86, 0.3)

var _layout: TownLayout
## Pump (Station) -> {"node": MeshInstance3D, "car": Car}.
var _hoses := {}


func _init(layout: TownLayout) -> void:
	_layout = layout


func update(pumps: Array[Station]) -> void:
	for pump in pumps:
		var car := pump.customer
		if car != null and car.state != Car.WAITING and car.state != Car.DONE:
			car = null
		var hose: Dictionary = _hoses.get(pump, {})
		if not hose.is_empty() and hose.car != car:
			(hose.node as Node3D).queue_free()
			_hoses.erase(pump)
			hose = {}
		if car != null and hose.is_empty():
			var node := MeshInstance3D.new()
			node.mesh = _hose(pump, car)
			node.material_override = Kit.toy
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
			_hoses[pump] = {"node": node, "car": car}


func _hose(pump: Station, car: Car) -> ArrayMesh:
	var island: Vector2 = _layout.build_at.get(pump.id, pump.at)
	var side := BuildingView.lane_side(_layout, pump.id)
	var from := Vector3(island.x + side * (BuildingView.PUMP_X + HOLSTER.x), HOLSTER.y, island.y + side * HOLSTER.z)
	var height: float = car.def.size[1]
	var back: float = car.def.size[2] / 2.0 - 0.12
	var to := Vector3(pump.at.x - sin(car.heading) * back, height * 0.5, pump.at.y - cos(car.heading) * back)
	var top := from.lerp(to, 0.55)
	top.y = maxf(from.y, height) + 0.35
	return tube([from, top, to])


## A hose through three points, and its nozzle at the end.
static func tube(points: Array[Vector3]) -> ArrayMesh:
	var a := points[0]
	var b := points[1]
	var c := points[2]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(HOSE))
	var line: Array[Vector3] = []
	for i in STEPS + 1:
		var t := i * 2.0 / STEPS
		line.append(a.cubic_interpolate(b, a - (b - a), c, t) if t < 1.0 else b.cubic_interpolate(c, a, c + (c - b), t - 1.0))
	var rings: Array[PackedVector3Array] = []
	for i in STEPS + 1:
		var along := (line[mini(STEPS, i + 1)] - line[maxi(0, i - 1)]).normalized()
		var across := along.cross(Vector3.UP).normalized()
		var up := across.cross(along)
		var ring := PackedVector3Array()
		for s in SIDES:
			ring.append(line[i] + (across * cos(TAU * s / SIDES) + up * sin(TAU * s / SIDES)) * RADIUS)
		rings.append(ring)
	for i in STEPS:
		for s in SIDES:
			var s1 := (s + 1) % SIDES
			for v: Vector3 in [rings[i][s], rings[i][s1], rings[i + 1][s1], rings[i][s], rings[i + 1][s1], rings[i + 1][s]]:
				st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	return Kit.join(mesh, [{"box": Vector3(0.14, 0.12, 0.2), "color": NOZZLE, "at": c}])
