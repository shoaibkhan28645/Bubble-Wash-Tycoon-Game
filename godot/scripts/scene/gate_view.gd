class_name GateView
extends Node3D
## What stands at a gate once it's built (the web game's GateView, src/core/skyportGame.ts): the way up to its plane (air
## stairs, a wide-body's stair truck, or the jet bridge), its podium and glass doors, the ramp pad with its ring, the pads
## for fuel, cases and meals, the chocks and cones round a parked plane; and, as they come, the fuel truck, the sorter's
## belt loader and the caterers' truck.

## Each gate's colour (its cases' and its hold pad's), in order.
const COLOURS: Array[Color] = [Color("#ff5fa8"), Color("#2c62d6"), Color("#3fb84a"), Color("#ff8a3d")]
## Its doors: half as wide in the wing and the pier as in the hall.
const DOORS_HALL := 3.0
const DOORS_LANE := 1.5
const DOOR_INSIDE := 0.34
const GLASS := Color(0.749, 0.933, 0.941, 0.55)
const LIGHT_OFF := Color("#2d3a46")
const LIGHT_WAIT := Color("#ff3b5c")
const LIGHT_DIM := Color("#8a1f33")
const LIGHT_BOARD := Color("#3fff6a")
## Someone this near a door (each way) opens it.
const DOOR_NEAR := Vector2(1.9, 1.6)
## Where the chocks and cones go round each kind of plane: its main wheels, its nose wheel, off its wingtips and its tail.
const KIT := {
	"prop": [Vector2(2.4, 0.5), 3.3, Vector2(5.75, 0.2), -4.9],
	"jet": [Vector2(1.75, -0.55), 5.55, Vector2(7.7, -2.0), -7.6],
	"wide": [Vector2(2.5, -0.786), 7.929, Vector2(11.0, -2.857), -10.857],
}
## Where a fuel hose goes on a plane's wing: out from its middle, along it from its middle.
const HOSE_ON := {"prop": Vector2(3.5, 0.3), "jet": Vector2(3.5, -1.0), "wide": Vector2(5.0, -1.43)}
## The caterers' box rests this high; the truck is all there once it's come this share of the way.
const CATERING_FLOOR := 1.12
const CATERING_THERE := 0.3
## The jet bridge folded right in reaches this far; how it turns and slides out (per second).
const BRIDGE_FOLDED := 7.9
const BRIDGE_GAP := 0.35
const BRIDGE_TURN := 1.6
const BRIDGE_REACH := 1.4
const BRIDGE_WHEEL := 0.32
## How far along a jet its front door is.
const JET_DOOR := 2.45

static var _doors_paint: StandardMaterial3D
static var _lights := {}

var gate: AirportRules.Gate
var _rules: AirportRules
var _plane: Dictionary
var _pad: SpotMark
var _podium_pad: SpotMark
var _fuel_pad: SpotMark
var _hold_pad: SpotMark
var _galley_pad: SpotMark = null
var _ring: RingMark
var _kit := MeshInstance3D.new()
var _leaves: Array[MeshInstance3D] = []
var _lamp := MeshInstance3D.new()
var _leaf: float
var _open := 0.0
var _time := 0.0
var _truck: FuelTruckView = null
var _loader: JointedModel = null
var _loader_run := 0.0
var _bridge: JointedModel = null
var _bridge_lamp: AirLamps = null
var _reach := 0.0
var _wheel := 0.0
var _catering: JointedModel = null
var _catering_sign: Node3D = null
var _lift := 0.0


func _init(its_gate: AirportRules.Gate, rules: AirportRules) -> void:
	gate = its_gate
	_rules = rules
	var spot := gate.spot
	var kind := AirFlight.plane_at(spot)
	_plane = Data.airport().planes[kind]
	if spot.has("bridge"):
		_bridge = JointedModel.new("sp_jetbridge", "real")
		_bridge.position = Vector3(spot.bridge.x, 0, spot.bridge.z)
		_bridge.custom_aabb = _bridge.box.grow(6.0)
		_bridge_lamp = AirLamps.new([[Vector3.ZERO, 0.12, "#ffb02e"]])
		_bridge.add_child(_bridge_lamp)
		add_child(_bridge)
		_aim_bridge(10.0, Geo.point(spot.planeDoor), false)
	elif kind == "wide":
		_put("sp_stairtruck", spot.planeDoor)
	else:
		_put("sp_stairs", spot.stairsFoot)
	_put("sp_podium", spot.podium)
	_make_doors()
	_pad = _mark(gate.marshal, 2.2, Color("#22c3c9"))
	_ring = RingMark.new(gate.marshal)
	add_child(_ring)
	_podium_pad = _mark(gate.podium_front, 1.3, Color("#ff5fa8"))
	_fuel_pad = _mark(gate.fuel_spot, 1.5, Color("#ff8a3d"))
	_hold_pad = _mark(gate.hold, 1.5, COLOURS[gate.number % COLOURS.size()])
	if gate.galley != null:
		_galley_pad = _mark(gate.galley, 1.5, Color("#ffb02e"))
		_catering = JointedModel.new("sp_catering", "real")
		_catering.rotation.y = PI / 2.0
		_catering.custom_aabb = _catering.box.grow(2.0)
		_catering_sign = AirSign.make("SKY KITCHEN", 2.6, 0.5, AirSign.AQUA)
		_catering_sign.rotation.y = PI / 2.0
		_catering.add_child(_catering_sign)
		add_child(_catering)
	_kit.mesh = GateView.stand_kit(kind)
	_kit.material_override = Kit.toy
	_kit.position = Vector3(spot.x, 0, spot.noseZ - _plane.length / 2.0)
	_kit.visible = false
	add_child(_kit)


func _put(model: String, at: Dictionary) -> void:
	var node := TownModels.piece(model, Kit.evening)
	node.position = Vector3(at.x, 0, at.z)
	add_child(node)


func _mark(at: Vector2, size: float, tint: Color) -> SpotMark:
	var mark := SpotMark.at(at, size, tint)
	add_child(mark)
	return mark


## Chocks at a plane's wheels, cones off its wingtips and tail: its middle at the origin, nose to +z.
static func stand_kit(kind: String) -> ArrayMesh:
	var k: Array = KIT[kind]
	var wheel: Vector2 = k[0]
	var tip: Vector2 = k[2]
	var all := []
	for at: Vector2 in [wheel, Vector2(-wheel.x, wheel.y), Vector2(0, k[1])]:
		all.append(["sp_chocks", Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(at.x, 0, at.y))])
	for at: Vector2 in [tip, Vector2(-tip.x, tip.y), Vector2(0, k[3])]:
		all.append(["sp_cone", Transform3D(Basis.IDENTITY, Vector3(at.x, 0, at.y))])
	return TownModels.gathered(all)


## The glass doors in its doorway, and the light over them.
func _make_doors() -> void:
	var hall: Dictionary = _rules.layout.raw.hall
	var width := DOORS_HALL if gate.door.x > hall.minX and gate.door.x < hall.maxX else DOORS_LANE
	_leaf = width / 2.0
	if _doors_paint == null:
		_doors_paint = StandardMaterial3D.new()
		_doors_paint.vertex_color_use_as_albedo = true
		_doors_paint.roughness = 1.0
		_doors_paint.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		_doors_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_doors_paint.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
		for colour: Color in [LIGHT_OFF, LIGHT_WAIT, LIGHT_DIM, LIGHT_BOARD]:
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = colour
			_lights[colour] = m
	var doors := Node3D.new()
	doors.position = Vector3(gate.door.x, 0, gate.door.y + DOOR_INSIDE)
	for side: float in [-1.0, 1.0]:
		var leaf := MeshInstance3D.new()
		leaf.mesh = Kit.mesh([
			{"box": Vector3(_leaf, 0.1, 0.1), "color": Color.WHITE, "at": Vector3(0, 2.45, 0)},
			{"box": Vector3(_leaf, 0.1, 0.1), "color": Color.WHITE, "at": Vector3(0, 0.05, 0)},
			{"box": Vector3(0.08, 2.5, 0.1), "color": Color.WHITE, "at": Vector3(-_leaf / 2.0 + 0.04, 1.25, 0)},
			{"box": Vector3(0.08, 2.5, 0.1), "color": Color.WHITE, "at": Vector3(_leaf / 2.0 - 0.04, 1.25, 0)},
			{"box": Vector3(0.05, 0.5, 0.14), "color": Color("#8a9aa6"), "at": Vector3(-side * (_leaf / 2.0 - 0.18), 1.1, 0)},
			{"box": Vector3(_leaf - 0.1, 2.3, 0.04), "color": GLASS, "at": Vector3(0, 1.25, 0)}])
		leaf.material_override = _doors_paint
		leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		leaf.position.x = side * _leaf / 2.0
		doors.add_child(leaf)
		_leaves.append(leaf)
	var box := BoxMesh.new()
	box.size = Vector3(minf(1.6, width * 0.6), 0.14, 0.1)
	_lamp.mesh = box
	_lamp.position.y = 2.68
	_lamp.material_override = _lights[LIGHT_OFF]
	_lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	doors.add_child(_lamp)
	add_child(doors)


## The fuel truck comes.
func add_truck() -> FuelTruckView:
	if _truck == null:
		_truck = FuelTruckView.new(Geo.point(gate.spot.truck))
		add_child(_truck)
	return _truck


## The sorter's belt loader, at the hold.
func add_loader() -> JointedModel:
	if _loader == null:
		_loader = JointedModel.new("sp_beltloader", "real")
		var side := -1.0 if gate.hold.x < gate.spot.x else 1.0
		_loader.position = Vector3(gate.spot.x + side * (_plane.half + 0.15), 0, gate.hold.y)
		_loader.rotation.y = PI if side < 0.0 else 0.0
		add_child(_loader)
	return _loader


## One frame. `near`: whoever might be passing through its doors; `seen(at, reach)`: whether that's on the screen.
func update(dt: float, near: Array[Vector2], seen: Callable) -> void:
	_time += dt
	var flight := _rules.airfield.at(gate.key)
	var parked := flight if flight != null and flight.phase == AirFlight.PARKED and not flight.cleared else null
	_work_doors(dt, parked, near)
	_work_bridge(dt, flight, parked)
	_work_catering(dt, flight)
	visible = seen.call(Vector3(gate.spot.x, 2.0, gate.spot.noseZ - 2.0), 16.0)
	if not visible:
		return
	_podium_pad.visible = gate.waiting
	_podium_pad.update(dt, gate.waiting and AirportRules.near(_rules.hero.position, gate.podium_front, 1.3))
	_fuel_pad.visible = gate.wants_fuel
	_fuel_pad.update(dt, gate.fuelling)
	_hold_pad.visible = gate.wants_cases
	_hold_pad.update(dt, gate.wants_cases and AirportRules.near(_rules.hero.position, gate.hold, 1.1))
	if _galley_pad != null:
		_galley_pad.visible = gate.wants_meals
		_galley_pad.update(dt, gate.wants_meals and AirportRules.near(_rules.hero.position, gate.galley, 1.1))
	if parked != null:
		_fuel_pad.progress = parked.fuel
		_hold_pad.progress = parked.cases / maxf(1.0, parked.needs_cases)
		if _galley_pad != null:
			_galley_pad.progress = parked.meals / maxf(1.0, parked.needs_meals)
	_ring.show_ring(gate.ring)
	_pad.update(dt, gate.on_pad or not gate.ring.is_empty())
	_kit.visible = flight != null and flight.phase == AirFlight.PARKED
	if _truck != null:
		var wing: Variant = null
		if gate.fuelling and flight != null:
			var on: Vector2 = HOSE_ON[flight.kind]
			var side := 1.0 if flight.kind != "prop" and _truck.position.x > gate.spot.x else -1.0
			wing = Vector3(gate.spot.x + side * on.x, _plane.wingY - (0.05 if flight.kind == "prop" else 0.0), flight.z + on.y)
		_truck.serve(dt, gate.wants_fuel, wing)
	if _loader != null and gate.sorting:
		# (Up the slope towards the hold, and up by its rise.)
		_loader_run = fmod(_loader_run + dt * 0.9, 0.33)
		_loader.shift("belt", Vector3(-_loader_run * 0.96, _loader_run * 0.28, 0))
		_loader.pose()


func _work_doors(dt: float, parked: AirFlight, near: Array[Vector2]) -> void:
	var boarding := parked != null and parked.boarding
	var open := boarding
	if not open:
		for p in near:
			if absf(p.x - gate.door.x) < DOOR_NEAR.x and absf(p.y - gate.door.y) < DOOR_NEAR.y:
				open = true
				break
	_open += ((1.0 if open else 0.0) - _open) * minf(1.0, dt * 5.0)
	for i in 2:
		_leaves[i].position.x = (-1.0 if i == 0 else 1.0) * (_leaf / 2.0 + _leaf * 0.92 * _open)
	_lamp.material_override = _lights[LIGHT_BOARD if boarding else ((LIGHT_WAIT if fmod(_time, 1.0) < 0.6 else LIGHT_DIM) if gate.waiting else LIGHT_OFF)]


## To the jet's door once it's parked, back as it's cleared to go.
func _work_bridge(dt: float, flight: AirFlight, parked: AirFlight) -> void:
	if _bridge == null:
		return
	var door := Geo.point(gate.spot.planeDoor)
	if flight != null and (flight.phase == AirFlight.PARKED or flight.phase == AirFlight.TAXI_IN):
		door = Vector2(flight.x + _plane.radius + 0.05, flight.z + JET_DOOR)
	_aim_bridge(dt, door, parked != null)


func _aim_bridge(dt: float, door: Vector2, docked: bool) -> void:
	var to := door - Vector2(_bridge.position.x, _bridge.position.z)
	_bridge.rotation.y += (atan2(-to.x, -to.y) - _bridge.rotation.y) * minf(1.0, dt * BRIDGE_TURN)
	var want := maxf(0.0, to.length() - BRIDGE_GAP - BRIDGE_FOLDED) if docked else 0.0
	var by := (want - _reach) * minf(1.0, dt * BRIDGE_REACH)
	_reach += by
	_wheel = fmod(_wheel - by / BRIDGE_WHEEL, TAU)
	_bridge.shift("outer", Vector3(0, 0, -_reach))
	_bridge.spin("wheels", Vector3(_wheel, 0, 0))
	# The cab squares up to the fuselage (which runs along z), whichever way the tunnel turned.
	_bridge.spin("cab", Vector3(0, PI / 2.0 - _bridge.rotation.y, 0))
	_bridge.pose()
	_bridge_lamp.position = _bridge.where(_bridge.joint("cab")) * Vector3(0, 2.65, 0)
	_bridge_lamp.lit = 1 if absf(by) > dt * 0.05 and fmod(_time, 0.8) < 0.4 else 0


## The caterers' truck: up to the back door while the plane wants meals, its box up at the door till they're aboard, then
## away past the wingtip before it moves.
func _work_catering(dt: float, flight: AirFlight) -> void:
	if _catering == null:
		return
	var there := minf(1.0, gate.catering / CATERING_THERE)
	_catering.visible = there > 0.01
	var wanted := flight != null and flight.phase == AirFlight.PARKED and not flight.cleared and flight.meals < flight.needs_meals
	var height: float = _plane.sill - CATERING_FLOOR
	_lift += ((height if wanted and gate.catering >= 1.0 else 0.0) - _lift) * minf(1.0, dt * 1.2)
	if not _catering.visible:
		return
	var at := AirportRules.catering_at(gate)
	_catering.position = Vector3(at.x, 0, at.y)
	_catering.scale = Vector3.ONE * maxf(0.01, there * there * (3.0 - 2.0 * there))
	_catering.shift("box", Vector3(0, _lift, 0))
	_catering.spin("arma", Vector3(-minf(0.9, _lift * 0.75), 0, 0))
	_catering.spin("armb", Vector3(minf(0.9, _lift * 0.75), 0, 0))
	_catering.pose()
	_catering_sign.position = _catering.where(_catering.joint("box")).origin + Vector3(1.15, 1.1, 0)
