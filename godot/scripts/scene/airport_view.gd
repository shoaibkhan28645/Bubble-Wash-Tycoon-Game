class_name AirportView
extends TownView
## Skyport International (the drawing half of the web game's src/core/skyportGame.ts): the planes landing, taxiing and
## taking off, the gates, the terminal and everyone in it, the taxis, the shuttle and the limousine, Mogul Air and the rest
## of the airport's trades, the night's lights and the fog.

## The day's light, the night's and the fog's (the web game's SKY_LOOK, NIGHT_LOOK and FOG_LOOK).
const DAY := {"sky": Color("#bfe6ff"), "fog_near": 110.0, "fog_far": 260.0, "sky_light": Color("#f7fbff"), "ground_light": Color("#a4cf8c"), "ambient": 1.35, "sun": Color("#fff1d6"), "strength": 2.75}
const NIGHT := {"sky": Color("#132150"), "fog_near": 70.0, "fog_far": 200.0, "sky_light": Color("#7a8ee0"), "ground_light": Color("#33356f"), "ambient": 0.86, "sun": Color("#9fb0f5"), "strength": 0.55}
const FOG := {"sky": Color("#dfe6ec"), "fog_near": 8.0, "fog_far": 58.0, "sky_light": Color("#eef2f5"), "ground_light": Color("#a7b2bc"), "ambient": 1.0, "sun": Color("#e4e9ee"), "strength": 0.3}
const FOG_MOST := 0.85
## The planes that fly for Mogul Air, in its colours.
const MOGUL_STANDS := ["mogul", "mogul2", "hangar", "skyqueen"]
const TAXI := {"model": "taxi", "scale": 0.92, "size": [1.58, 1.38, 3.42], "paints": ["#ffd24a"]}
const BUS_WHEEL := 0.5
const LIMO_WHEEL := 0.36
## The suitcases' colours: each gate's own, the golden one, and the straps round them.
const CASES := {"case1": "#ff5fa8", "case2": "#2c62d6", "case3": "#3fb84a", "case4": "#ff8a3d", "caseGold": "#ffd24a"}
const GOLD_STRAPS := "#fff6c8"
## The floodlit pool on each stand is this far back from where a plane's nose stops.
const POOLS := {"mogul": 4.5, "mogul2": 4.5, "hangar": 4.5, "vip": 5.0, "cargo": 7.0, "jetwash": 7.0}
## The engines are heard less from a plane well up.
const ENGINES_UP := 25.0
## The big planes: the camera stands further back from this near one, all the way by this near.
const BIG := ["wide", "freighter", "queen"]
const BIG_FAR := 15.0
const BIG_NEAR := 6.0
## How far the camera takes, going out onto the apron, to stand back.
const APRON_BLEND := 3.0
## The hero standing still out there this long while a plane lands or takes off, the camera eases back to show it: this
## far back on a tall screen and a wide one, looking this share of the way to the plane's runway.
const SHOW_AFTER := 0.6
const SHOW_ZOOM := {"tall": 2.3, "wide": 3.4}
const SHOW_SHIFT := {"tall": 0.45, "wide": 0.62}
const SHOW_EASE := 1.8
const WATCH_EASE := 1.2
const FINALE_ROUNDS := 4
const FINALE_APART := 0.45

var _rules: AirportRules
var _raw: Dictionary
var _terminal: TerminalView
var _airline: AirlineView
var _movers: AirportMovers
var _night: AirportNight
var _ambience: AirportAmbience
var _flight_labels: AirportLabels
var _gates: Array[GateView] = []
var _barriers := {}
## What of the land shows once its pad's built: pad id -> [Node3D].
var _later := {}
var _planes := {}
## Passenger -> PersonView; those spare; how many were made.
var _people := {}
var _spare: Array[PersonView] = []
var _made := 0
var _taxis: Array[CarView] = []
var _bus: JointedModel = null
var _bus_door := 0.0
var _limo: JointedModel = null
var _last_x := {}
var _rolled := {}
var _paint := ""
## The light last shown: how dark, and how foggy.
var _light := Vector2(-1, -1)
var _gulls := 0
var _caw_in := 0.0
## Rounds of the finale's fireworks still to go, and seconds until the next.
var _rounds := 0
var _round_in := 0.0
## Seconds the hero has stood still; how far the camera has turned to the runway (0..1); and where it looks there.
var _still_for := 0.0
var _shown_off := 0.0
var _watch_z := 0.0
var _wide_shot := false
var _hide_people := false
var _hide_vehicles := false


func _init(rules: AirportRules) -> void:
	_rules = rules
	_raw = rules.layout.raw


func begin() -> void:
	_terminal = TerminalView.new(_rules)
	_airline = AirlineView.new(_rules, look, particles)
	_movers = AirportMovers.new(_rules)
	_night = AirportNight.new(_raw)
	_ambience = AirportAmbience.new(_raw.runway)
	_ambience.on_overhead = func() -> void: _rules.fx.sound("whoosh", 0.22)
	for node: Node in [_terminal, _airline, _movers, _night, _ambience]:
		add_child(node)
	_flight_labels = AirportLabels.new(_rules, labels)
	_watch_z = _raw.runway.z + 8.0
	# A barrier across each of the hall's gate doors till there's a gate behind it.
	for key: String in _raw.gates:
		var door := Geo.point(_raw.gates[key].door)
		if door.x <= _raw.hall.maxX and not _raw.gates[key].has("bridge") and not _rules.built(key):
			var barrier := TownModels.piece("sp_barrier", Kit.evening)
			barrier.position = Vector3(door.x, 0, door.y)
			add_child(barrier)
			_barriers[key] = barrier


func _exit_tree() -> void:
	glow(0.0, 0.0)
	JointedModel.forget()
	PlaneView.forget_shapes()
	TownModels.forget()


func prepare_land(land_model: Node3D) -> void:
	_still(land_model)
	# What's laid as the airport grows: the wing's, the pier's and the VIP lounge's floors, the second runway, the Sky
	# Queen's stand.
	var later := (load("res://exported/skyport_later.glb") as PackedScene).instantiate() as Node3D
	_still(later)
	land_model.add_child(later)
	for part: Node3D in later.get_child(0).get_children():
		var pad := ""
		var name_ := String(part.name)
		if name_.begins_with("runway2"):
			pad = "runway2"
		elif name_.begins_with("queen"):
			pad = "skyqueen"
		else:
			var meshes := part.find_children("*", "MeshInstance3D", true, false)
			var first: Node3D = part if part is MeshInstance3D else meshes[0]
			var middle := TownModels.within(later, first) * (first as MeshInstance3D).get_aabb().get_center()
			pad = "vip" if middle.x < -28.0 else "gate3" if middle.x < 18.0 else "gate4"
		part.visible = false
		if not _later.has(pad):
			_later[pad] = []
		_later[pad].append(part)


## Flat ground and what grows close to it throw no shadow worth drawing; and what's painted, not papered, has bulbs that
## light up after dark (the runway's, the lamp posts').
static func _still(land_model: Node3D) -> void:
	for m: MeshInstance3D in land_model.find_children("*", "MeshInstance3D", true, false):
		var box := m.get_aabb()
		if String(m.name).contains("flat") or String(m.get_parent().name).contains("flat") or box.size.y < 0.1:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var paint := m.mesh.surface_get_material(0) as BaseMaterial3D
		if paint != null and paint.albedo_texture == null and paint.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and (m.mesh as ArrayMesh).surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR:
			m.material_override = Kit.evening


func track() -> String:
	return "skyport"


func reveal_seconds() -> float:
	return 0.6


static func _case(body_colour: String, straps: String) -> Array:
	var parts := [{"box": Vector3(0.44, 0.2, 0.32), "color": body_colour, "at": Vector3(0, 0.1, 0)}, {"box": Vector3(0.12, 0.04, 0.05), "color": "#3b3f4a", "at": Vector3(0, 0.1, 0.18)}]
	for x: float in [-0.11, 0.11]:
		parts.append({"box": Vector3(0.06, 0.21, 0.33), "color": straps, "at": Vector3(x, 0.1, 0)})
	return parts


## Suitcases in their gates' colours, the freighter's crates, the kitchen's trays and the star's juice.
func items() -> Dictionary:
	var out := {
		"cargo": AirlineView.crate(),
		"tray": [
			{"box": Vector3(0.46, 0.04, 0.32), "color": "#c9d2dc", "at": Vector3(0, 0.02, 0)},
			{"ball": [0.09, 8], "color": "#eef2f6", "at": Vector3(-0.11, 0.06, 0)},
			{"ball": [0.09, 8], "color": "#eef2f6", "at": Vector3(0.11, 0.06, 0)},
			{"disc": [0.04, 0.07, 8], "color": "#ffffff", "at": Vector3(0, 0.07, 0.11)},
			{"box": Vector3(0.1, 0.03, 0.06), "color": "#ff8a3d", "at": Vector3(0, 0.05, -0.1)}],
		"juice": [
			{"disc": [0.065, 0.22, 10], "color": "#ff8a3d", "at": Vector3(0, 0.11, 0)},
			{"disc": [0.072, 0.05, 10], "color": "#d8f6f8", "at": Vector3(0, 0.245, 0)},
			{"disc": [0.012, 0.22, 5], "color": "#ff5fa8", "at": Vector3(0.025, 0.32, 0)},
			{"disc": [0.05, 0.018, 10], "color": "#ffd24a", "at": Vector3(-0.065, 0.25, 0)}],
	}
	for kind: String in CASES:
		out[kind] = _case(CASES[kind], GOLD_STRAPS if kind == "caseGold" else "#ffffff")
	return out


func build(id: String) -> Node3D:
	for part: Node3D in _later.get(id, []):
		part.visible = true
	var effects: Dictionary = Data.pad_by_id(id).get("effects", {})
	var node: Node3D = null
	if effects.has("wing"):
		node = _terminal.add_wing()
		_night.add_room(Geo.rect_of(_raw.wing))
	if effects.has("pier"):
		node = _terminal.add_pier()
		_night.add_room(Geo.rect_of(_raw.pier))
	if effects.has("gate"):
		var view := _open_gate(effects.gate)
		if node == null:
			node = view
	if effects.has("fuel"):
		for gate in _gates:
			node = gate.add_truck()
	if effects.has("lounge"):
		for gate in _gates:
			node = _terminal.add_seats(gate.gate.spot.lounge)
	if effects.has("bags"):
		node = _terminal.add_belt()
	if effects.has("shop"):
		node = _terminal.add_cafe() if effects.shop == "cafe" else _terminal.add_duty_free()
	if effects.has("kitchen"):
		node = _terminal.add_kitchen()
	if effects.has("tower"):
		node = _terminal.add_tower()
	if effects.has("sorter"):
		node = _terminal.add_sorter()
		for gate in _gates:
			gate.add_loader()
	if effects.has("shuttle"):
		node = TownModels.piece("sp_busstop", Kit.evening)
		node.position = Vector3(_raw.shuttle.stop.x, 0, _raw.shuttle.stop.z)
		AirSign.on(node, "sign", AirSign.make("SHUTTLE", 0.92, 0.5, AirSign.NAVY), 0.06)
		add_child(node)
	if effects.has("airline"):
		node = _airline.add_office()
		_light_stand("mogul")
	if effects.has("fleet"):
		_light_stand("mogul2")
	if effects.has("hangar"):
		node = _airline.add_hangar()
		_light_stand("hangar")
	if effects.has("vip"):
		node = _airline.add_vip()
		_night.add_room(Geo.rect_of(_raw.vip.lounge))
		_light_stand("vip")
	if effects.has("cargo"):
		node = _airline.add_cargo()
		_light_stand("cargo")
	if effects.has("jetwash"):
		node = _airline.add_wash()
		_light_stand("jetwash")
	if effects.has("runway2"):
		_night.add_runway()
	if effects.has("skyqueen"):
		node = _airline.add_queen()
		_night.add_stand(SkyQueen.middle())
	return node


func _light_stand(id: String) -> void:
	var stand: Dictionary = _raw.stands[id]
	_night.add_stand(Vector2(stand.x, stand.noseZ - POOLS[id]))


func _open_gate(key: String) -> GateView:
	var view := GateView.new(_rules.gate_of(key), _rules)
	add_child(view)
	_gates.append(view)
	_night.add_stand(Vector2(view.gate.spot.x, view.gate.spot.noseZ - 5.0))
	if _barriers.has(key):
		(_barriers[key] as Node).queue_free()
		_barriers.erase(key)
	if _rules.built("fuel"):
		view.add_truck()
	if _rules.built("seats"):
		_terminal.add_seats(view.gate.spot.lounge)
	if _rules.sorter:
		view.add_loader()
	return view


# --- Each frame -------------------------------------------------------------------------------------------------------


func update(dt: float) -> void:
	look_through()
	_light_up()
	if _rules.state.building.has("skyqueen"):
		for part: Node3D in _later.get("skyqueen", []):
			part.visible = true
		_airline.begin_queen()
	_show_planes(dt)
	_show_passengers()
	_show_road(dt)
	var near: Array[Vector2] = [_rules.hero.position]
	for p in _rules.passengers.all:
		if not p.seated:
			near.append(p.at)
	for helper: StaffSystem.Helper in _rules.staff.helpers:
		if helper.ground_speed > PersonView.STANDING:
			near.append(helper.position)
	_terminal.update(dt, near, sees, _steam)
	for gate in _gates:
		gate.update(dt, near, sees)
	_airline.update(dt, sees)
	_movers.update(dt, sees)
	_ambience.update(dt)
	_watch(dt)
	_finale(dt)
	_flight_labels.update(dt, camera)
	_listen(dt)


func piles() -> Array:
	return _terminal.piles() + _airline.piles()


func _steam(at: Vector3) -> void:
	if particles.visible and sees(at, 3.0):
		particles.puff(at, Vector3.ZERO, 4)


func _show_planes(dt: float) -> void:
	var colour := AirlineView.colour(_rules.state)
	var landing: Array[Vector3] = []
	var flying := {}
	for f in _rules.airfield.flights:
		flying[f] = true
		var view: PlaneView = _planes.get(f)
		var ours := MOGUL_STANDS.has(f.gate)
		if view == null:
			var liveries: Array = Data.airport().liveries
			view = PlaneView.new(f.kind, {"accent": colour, "accent2": "#ffffff"} if ours else liveries[f.livery % liveries.size()])
			add_child(view)
			_planes[f] = view
		elif ours and colour != _paint:
			view.paint({"accent": colour, "accent2": "#ffffff"})
		var length: float = Data.airport().planes[f.kind].length
		view.show_flight(f, dt, not _hide_vehicles and sees(Vector3(f.x, f.y / 2.0 + 2.0, f.z), length * 0.75 + f.y / 2.0))
		if f.phase in [AirFlight.APPROACH, AirFlight.ROLLOUT, AirFlight.TAKEOFF, AirFlight.LINEUP] or (f.phase == AirFlight.CLIMB and f.y < 30.0):
			landing.append(Vector3(f.x + sin(f.heading) * (length / 2.0 + 0.5), f.y, f.z + cos(f.heading) * (length / 2.0 + 0.5)))
	_paint = colour
	for f: AirFlight in _planes.keys():
		if not flying.has(f):
			(_planes[f] as Node).queue_free()
			_planes.erase(f)
	_night.update(dt, _rules.dark, landing)


func _show_passengers() -> void:
	var here := {}
	for p in _rules.passengers.all:
		here[p] = true
		var view: PersonView = _people.get(p)
		if view == null:
			view = _spare.pop_back() if not _spare.is_empty() else _new_passenger()
			_people[p] = view
		if _hide_people or not sees_person(p.at, p.up):
			view.rest(true)
			continue
		view.rest(false)
		view.seated = p.seated
		view.up = p.up
		view.show_at(p.at, p.heading, p.ground_speed)
	for p: AirPassengers.Passenger in _people.keys():
		if not here.has(p):
			var view: PersonView = _people[p]
			view.rest(true)
			_spare.push_front(view)
			_people.erase(p)


## The next passenger: most of them with a case.
func _new_passenger() -> PersonView:
	var visitors: Array = Data.characters.visitors
	var view := PersonView.new(visitors[_made % visitors.size()], look, "case")
	_made += 1
	view.holding = _made % 3 != 0
	add_child(view)
	return view


# --- The road ---------------------------------------------------------------------------------------------------------


func _show_road(dt: float) -> void:
	var road := _rules.vehicles
	for i in road.taxis.size():
		while _taxis.size() <= i:
			var made := CarView.new()
			made.set_type(TAXI, 0)
			made.set_clean("dusty", 1.0)
			add_child(made)
			_taxis.append(made)
		var taxi := road.taxis[i]
		var view := _taxis[i]
		view.visible = taxi.here() and not _hide_vehicles and sees(Vector3(taxi.x, 0.6, taxi.z), 3.5)
		view.position = Vector3(taxi.x, 0, taxi.z)
		view.rotation.y = taxi.heading
		if view.visible:
			view._animate(dt, taxi.speed > 0.1, taxi.speed < 0.1, 0, 0.0)
	if road.bus != null:
		if _bus == null:
			_bus = _road_model("sp_shuttle")
			var sign_ := AirSign.make("AIRPORT", 1.5, 0.28, Color("#111820"), Color("#ffb02e"))
			AirSign.on(_bus, "sign", sign_)
		_bus_door += ((1.0 if road.bus.state == AirVehicles.STOP else 0.0) - _bus_door) * minf(1.0, dt * 5.0)
		_bus.shift("door", Vector3(-0.08 * _bus_door, 0, _bus_door))
		_roll(_bus, road.bus, BUS_WHEEL)
	if road.limo != null:
		if _limo == null:
			_limo = _road_model("sp_limo")
		_roll(_limo, road.limo, LIMO_WHEEL)


func _road_model(model: String) -> JointedModel:
	var view := JointedModel.new(model, "box")
	view.custom_aabb = view.box.grow(1.2)
	add_child(view)
	return view


func _roll(view: JointedModel, vehicle: AirVehicles.Vehicle, wheel: float) -> void:
	var at := Vector3(vehicle.x, 0, vehicle.z)
	_rolled[view] = fmod(_rolled.get(view, 0.0) + (at.distance_to(view.position) if view.visible else 0.0) / wheel, TAU)
	view.visible = vehicle.here() and not _hide_vehicles
	view.position = at
	view.rotation.y = vehicle.heading
	if not view.visible or not sees(at + Vector3(0, 1.5, 0), 6.0):
		return
	view.spin("wheel_f", Vector3(_rolled[view], 0, 0))
	view.spin("wheel_r", Vector3(_rolled[view], 0, 0))
	view.pose()


# --- The light, and what's heard ----------------------------------------------------------------------------------------


## The day turning to night, and the fog coming down.
func _light_up() -> void:
	var now := Vector2(_rules.dark, _rules.fog.level * FOG_MOST if _rules.built("tower") else 0.0)
	var step := maxf(absf(now.x - _light.x), absf(now.y - _light.y))
	if step == 0.0 or (step < 0.002 and now.x > 0.0 and now.x < 1.0 and now.y > 0.0):
		return
	_light = now
	look.shift(mixed(mixed(DAY, NIGHT, now.x), FOG, now.y))
	glow(now.x, now.x)


## The engines, as loud as the nearest one running; and gulls on the apron, while there are some to shoo.
func _listen(dt: float) -> void:
	if sounds == null:
		return
	var engines := 0.0
	for f in _rules.airfield.flights:
		engines = maxf(engines, f.engines * _rules.hearing(Vector2(f.x, f.z)) * (0.5 if f.y > ENGINES_UP else 1.0))
	sounds.loop("engines", engines)
	var job := _rules.jobs.active()
	if job == null or job.def.id != "birds" or job.items.is_empty():
		return
	_caw_in -= dt
	if _caw_in <= 0.0:
		_caw_in = 1.6 + randf() * 2.2
		_rules.fx.sound("caw", _rules.hearing(job.items[0].at) * 0.8)


## The whole journey is done: confetti and fireworks round the hero, and a cheer.
func celebrate() -> void:
	_rounds = FINALE_ROUNDS
	_round_in = 0.0
	_rules.fx.sound("cheer")


func _finale(dt: float) -> void:
	if _rounds == 0:
		return
	_round_in -= dt
	if _round_in > 0.0:
		return
	_rounds -= 1
	_round_in = FINALE_APART
	var at := Vector3(_rules.hero.position.x, 0, _rules.hero.position.y)
	_rules.fx.burst("confetti", at + Vector3((randf() - 0.5) * 4.0, 2.5, (randf() - 0.5) * 3.0), 30, 6.0, 0.8)
	_rules.fx.burst("sparkle", at + Vector3(0, 3, 0), 12, 5.0, 1.2)
	_rules.fx.sound("firework", 0.7)


# --- The camera -------------------------------------------------------------------------------------------------------


## How far back the camera stands at a place: as close as in the other towns indoors and by the road, further back out on
## the apron, and further still by a big plane on the ground, so it fits on the screen.
func _zoom_at(at: Vector2) -> float:
	var zooms: Dictionary = _rules.rules.zoom
	var out := 1.0 if Geo.inside(at, Geo.rect_of(_raw.skyqueen.apron)) else clampf((_raw.apron.maxZ + APRON_BLEND / 2.0 - at.y) / APRON_BLEND, 0.0, 1.0)
	var near := 0.0
	if out > 0.0:
		for f in _rules.airfield.flights:
			if BIG.has(f.kind) and f.y <= 1.0:
				var gap: float = at.distance_to(Vector2(f.x, f.z)) - Data.airport().planes[f.kind].length / 2.0
				near = maxf(near, clampf((BIG_FAR - gap) / (BIG_FAR - BIG_NEAR), 0.0, 1.0))
	return lerpf(zooms.inside, zooms.apron, out) + (zooms.big - zooms.apron) * near * out


func zoom(hero_at: Vector2, wide_screen: bool) -> float:
	_wide_shot = wide_screen
	var close := _zoom_at(hero_at)
	return maxf(close, SHOW_ZOOM.wide if wide_screen else SHOW_ZOOM.tall) if _watching() else close


func focus(hero_at: Vector2) -> Vector2:
	return Vector2(hero_at.x, lerpf(hero_at.y, _watch_z, (SHOW_SHIFT.wide if _wide_shot else SHOW_SHIFT.tall) * _shown_off))


static func _coming_in(f: AirFlight) -> bool:
	return (f.phase == AirFlight.APPROACH and f.approach > 0.3) or f.phase == AirFlight.ROLLOUT


static func _going_up(f: AirFlight) -> bool:
	return f.phase == AirFlight.TAKEOFF or (f.phase == AirFlight.CLIMB and f.y < 24.0)


## The hero's standing still out on the apron while a plane lands or takes off.
func _watching() -> bool:
	return _still_for > SHOW_AFTER and _rules.hero.position.y < _raw.hall.minZ + 2.0 and _rules.airfield.flights.any(func(f: AirFlight) -> bool: return _coming_in(f) or _going_up(f))


## Towards the runway the plane's on: the second one for a take-off there, while nothing's landing on the first.
func _watch(dt: float) -> void:
	_still_for = 0.0 if _rules.hero.moving else _still_for + dt
	_shown_off += ((1.0 if _watching() else 0.0) - _shown_off) * (1.0 - exp(-dt * SHOW_EASE))
	var second: float = _raw.runway2.z
	var on_two := _rules.airfield.runway2 and _rules.airfield.flights.any(func(f: AirFlight) -> bool: return (f.phase == AirFlight.LINEUP or _going_up(f)) and absf(f.z - second) < 3.0) and not _rules.airfield.flights.any(_coming_in)
	_watch_z += ((second if on_two else float(_raw.runway.z)) + 8.0 - _watch_z) * (1.0 - exp(-dt * WATCH_EASE))


# --- The rest ---------------------------------------------------------------------------------------------------------


## A case left behind, or a gull.
func job_thing(kind: String) -> Node3D:
	var node: Node3D = null
	match kind:
		"lostcase":
			node = _one("sp_case%d" % (int(_rules.state.counts.get("jobs", 0)) % 6))
		"bird":
			node = _one("sp_gull")
			node.rotation.y = fmod(_gulls * 2.4, TAU)
			_gulls += 1
	return node


func _one(model: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = TownModels.mesh(model)
	node.material_override = Kit.toy
	return node


## Someone late for their flight, with their case.
func job_person(_i: int, _child: bool) -> PersonView:
	var visitors: Array = Data.characters.visitors
	var person := PersonView.new(visitors[(int(_rules.state.counts.get("jobs", 0)) + 3) % visitors.size()], look, "case")
	person.holding = true
	return person


## The first of each sort of thing that comes later: each kind of plane, the bus, the ring, the night's lights.
func warm(stage: Node3D, ahead: Vector3) -> void:
	for kind: String in ["prop", "jet"]:
		var plane := PlaneView.new(kind, Data.airport().liveries[0])
		plane.position = ahead + Vector3(0, 0, -8)
		stage.add_child(plane)
		plane.stand(0.0, {"engines": 1.0, "door": 0.0, "hold": 0.0, "galley": 0.0, "flaps": 0.0, "gear": 1.0, "steer": 0.0, "roll": 0.0, "taxi": true})
	var person := PersonView.new(Data.characters.visitors[0], look, "case")
	person.holding = true
	stage.add_child(person)
	person.show_at(Vector2(ahead.x, ahead.z), 0.0, 0.0)
	var mark := SpotMark.new(1.0, Color.WHITE)
	mark.progress = 0.5
	stage.add_child(mark)
	var ring := RingMark.new(Vector2.ZERO)
	ring.show_ring({"radius": 1.0, "on_target": false})
	stage.add_child(ring)
	_night.warm()


func read_ahead() -> void:
	TownModels.read_ahead("sp")


func about() -> String:
	var out := 0
	for p: AirPassengers.Passenger in _people:
		out += 1 if (_people[p] as PersonView).visible else 0
	return "%d passengers (%d on the screen), %d planes" % [_people.size(), out, _planes.size()]


func hide_for_test(people: bool, vehicles: bool) -> void:
	_hide_people = people
	_hide_vehicles = vehicles
