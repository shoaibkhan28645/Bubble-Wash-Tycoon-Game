class_name TerminalView
extends Node3D
## The terminal and what's worked in it (the web game's src/core/skyportGame.ts and src/render/models/airport.ts): the
## check-in hall with its sliding doors, the desk, the baggage belt and its cart; then the lounge's seats, the café,
## duty-free, the wing and the pier with their security lanes, the kitchen, the control tower and the bag sorter.

## The hall's doors slide this far, and open for anyone this near them (each way).
const DOOR_SLIDE := 2.6
const DOOR_NEAR := Vector2(3.4, 2.8)
## Two beams of seats in each row, this far either side of a lounge's middle; the rows from its north wall (a third where
## it's deep enough).
const SEAT_BEAMS := [-2.75, 2.55]
const SEAT_ROWS := [1.0, 2.9, 4.8]
const SEAT_DEEP := 6.0
## The café's table and chairs, from its counter.
const CAFE_TABLE := Vector2(-3.3, -0.5)
const CART_CASES := 12

var _rules: AirportRules
var _raw: Dictionary
var _hall: JointedModel
var _hoarding: Node3D
var _open := 0.0
var _time := 0.0
var _belt: JointedModel = null
var _belt_run := 0.0
var _flap_swing := 0.0
var _cafe: JointedModel = null
var _cup := 0.0
var _duty: JointedModel = null
var _lanes := {}
var _kitchen: JointedModel = null
var _tower: JointedModel = null
var _tower_lamps: AirLamps
var _sorter: JointedModel = null
var _sorter_lamps: AirLamps
var _sorter_run := 0.0
var _arm := 0.0
var _trays := 0


func _init(rules: AirportRules) -> void:
	_rules = rules
	_raw = rules.layout.raw
	_hall = JointedModel.new("sp_hall", "real")
	add_child(_hall)
	for key: String in _raw.gates:
		if _hall.spots.has("hall_" + key) or _hall.spots.has(key):
			AirSign.on(_hall, key, AirSign.make("GATE %d" % (_raw.gates.keys().find(key) + 1), 3.5, 0.78, AirSign.NAVY, AirSign.SUN), 0.0)
	AirSign.on(_hall, "entry", AirSign.make("DEPARTURES", 5.3, 0.62, AirSign.NAVY), 0.0)
	_hoarding = _put("sp_hoarding", Vector2.ZERO)
	var desk := _put("sp_desk", Geo.point(_raw.desk.at))
	AirSign.on(desk, "sign", AirSign.make("CHECK-IN", 4.0, 0.78, AirSign.NAVY, AirSign.SUN))
	_put("sp_queue", Geo.point(_raw.desk.at) + Vector2(0, 1.0))


func _put(model: String, at: Vector2, heading := 0.0) -> Node3D:
	var node := TownModels.piece(model, Kit.evening)
	node.position = Vector3(at.x, 0, at.y)
	node.rotation.y = heading
	add_child(node)
	return node


func _mover(model: String, at: Vector2, heading := 0.0) -> JointedModel:
	var node := JointedModel.new(model, "real")
	node.position = Vector3(at.x, 0, at.y)
	node.rotation.y = heading
	add_child(node)
	return node


# --- What's bought ----------------------------------------------------------------------------------------------------


func add_belt() -> Node3D:
	_belt = _mover("sp_belt", Geo.point(_raw.belt.at))
	return _belt


## The seats of every lounge that's open.
func add_seats(lounge: Dictionary) -> Node3D:
	var room := Geo.rect_of(lounge)
	var all := []
	for row in SEAT_ROWS.size():
		if row == 2 and room.size.y < SEAT_DEEP:
			break
		for x: float in SEAT_BEAMS:
			all.append(["sp_seats_b" if row % 2 else "sp_seats_a", Transform3D(Basis.IDENTITY, Vector3(room.get_center().x + x, 0, room.position.y + SEAT_ROWS[row] + 0.08))])
	return _many(all)


func _many(all: Array) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = TownModels.gathered(all)
	node.material_override = Kit.toy
	add_child(node)
	return node


func add_cafe() -> Node3D:
	var at := Geo.point(_raw.cafe.at)
	_cafe = _mover("sp_cafe", at, PI)
	AirSign.on(_cafe, "sign", AirSign.make("SKY CAFÉ", 1.8, 0.38, AirSign.NAVY, AirSign.SUN))
	AirSign.on(_cafe, "menu", AirSign.make("COFFEE · CAKES · SANDWICHES", 2.9, 0.5, AirSign.NAVY), 0.05)
	# (It stands by a wall facing away from the camera: its name on the menu board's back too.)
	AirSign.on(_cafe, "menu", AirSign.make("SKY CAFÉ", 2.6, 0.6, AirSign.NAVY, AirSign.SUN), 0.0, 0.11)
	_put("sp_cafetable", at + CAFE_TABLE)
	return _cafe


func add_duty_free() -> Node3D:
	_duty = _mover("sp_dutyfree", Geo.point(_raw.dutyfree.at), PI)
	AirSign.on(_duty, "sign", AirSign.make("DUTY FREE", 4.4, 0.4, AirSign.NAVY, AirSign.PINK))
	AirSign.on(_duty, "sign", AirSign.make("DUTY FREE", 4.4, 0.4, AirSign.NAVY, AirSign.PINK), 0.0, 0.16)
	return _duty


func add_wing() -> Node3D:
	_hoarding.visible = false
	var wing := _put("sp_wing", Vector2.ZERO)
	AirSign.on(wing, "gate3", AirSign.make("GATE 3", 2.3, 0.78, AirSign.NAVY, AirSign.SUN), 0.0)
	AirSign.on(wing, "apron", AirSign.make("RAMP", 3.3, 0.5, AirSign.NAVY), 0.0)
	_add_lane("security", 0.0)
	return wing


func add_pier() -> Node3D:
	var pier := _put("sp_pier", Vector2.ZERO)
	AirSign.on(pier, "gate4", AirSign.make("GATE 4", 2.3, 0.74, AirSign.NAVY, AirSign.SUN), 0.54)
	_add_lane("pierSecurity", PI / 2.0)
	return pier


## A security lane, at its arch.
func _add_lane(id: String, heading: float) -> void:
	var lane := _mover("sp_security", Geo.point(_raw[id].arch), heading)
	var at: Vector3 = lane.spots.lamp
	var lamps := AirLamps.new([[at, 0.11, "#2c8a4a"], [at, 0.11, "#ffb02e"], [at, 0.11, "#3fff6a"]])
	lane.add_child(lamps)
	_lanes[id] = {"model": lane, "lamps": lamps, "run": 0.0, "swing": 0.0, "line": 0, "flash": 0.0}


func add_kitchen() -> Node3D:
	_kitchen = _mover("sp_kitchen", Geo.point(_raw.kitchen.at))
	AirSign.on(_kitchen, "sign", AirSign.make("SKY KITCHEN", 5.2, 0.62, AirSign.NAVY, AirSign.SUN))
	_trays = _rules.hatch_trays
	return _kitchen


func add_tower() -> Node3D:
	_tower = _mover("sp_tower", Geo.point(_raw.tower.at))
	AirSign.on(_tower, "sign", AirSign.make("TOWER", 2.4, 0.56, AirSign.NAVY, AirSign.SUN))
	var at: Vector3 = _tower.spots.beacon
	_tower_lamps = AirLamps.new([[at, 0.24, "#3fff6a"], [at, 0.24, "#ffffff"]])
	_tower.add_child(_tower_lamps)
	return _tower


func add_sorter() -> Node3D:
	_sorter = _mover("sp_sorter", Geo.point(_raw.sorter.at))
	var at: Vector3 = _sorter.spots.lamp
	_sorter_lamps = AirLamps.new([[at, 0.1, "#2c8a4a"], [at, 0.1, "#ffd24a"], [at, 0.1, "#3fb84a"]])
	_sorter.add_child(_sorter_lamps)
	return _sorter


# --- Each frame -------------------------------------------------------------------------------------------------------


## `near`: whoever might be passing through its doors; `seen(at, reach)`: whether that's on the screen; `steam(at)`: a puff
## from the kitchen's chimney.
func update(dt: float, near: Array[Vector2], seen: Callable, steam: Callable) -> void:
	_time += dt
	_open_hall(dt, near)
	if _belt != null and seen.call(_belt.position, 4.0):
		_run_belt(dt)
	if _cafe != null:
		_cup = fmod(_cup + dt * 0.8, TAU)
		if seen.call(_cafe.position, 4.0):
			_cafe.spin("cup", Vector3(0, _cup, 0))
			_cafe.pose()
	if _duty != null and seen.call(_duty.position, 5.0):
		_duty.spin("turn", Vector3(0, fmod(_time * 0.9, TAU), 0))
		_duty.pose()
	for id: String in _lanes:
		_run_lane(dt, id, seen)
	if _kitchen != null:
		if _rules.hatch_trays > _trays:
			steam.call(_kitchen.position + (_kitchen.spots.steam as Vector3))
		_trays = _rules.hatch_trays
		if seen.call(_kitchen.position, 7.0):
			_kitchen.spin("fan1", Vector3(0, fmod(_time * 5.0, TAU), 0))
			_kitchen.spin("fan2", Vector3(0, fmod(_time * 6.0, TAU), 0))
			# Every few seconds the lid lifts to show the dish, and settles again.
			var t := fmod(_time, 7.0)
			_kitchen.spin("lid", Vector3(0, 0, 0.9 * sin(t / 1.6 * PI) if t < 1.6 else 0.0))
			_kitchen.pose()
	if _tower != null and seen.call(_tower.position + Vector3(0, 9, 0), 12.0):
		_tower.spin("radar", Vector3(0, fmod(_time * 1.7, TAU), 0))
		_tower.pose()
		_tower_lamps.lit = 0 if fmod(_time, 1.0) >= 0.6 else (1 if fmod(_time, 2.0) < 1.0 else 2)
	if _sorter != null and seen.call(_sorter.position, 5.0):
		_run_sorter(dt)


## The hall's doors slide open while anyone's within a step or two of them.
func _open_hall(dt: float, near: Array[Vector2]) -> void:
	var someone := false
	for p in near:
		if absf(p.x - _raw.entrance.x) < DOOR_NEAR.x and absf(p.y - _raw.hall.maxZ) < DOOR_NEAR.y:
			someone = true
			break
	var to := 1.0 if someone else 0.0
	if absf(to - _open) < 0.001:
		return
	_open += (to - _open) * minf(1.0, dt * 5.0)
	_hall.shift("doorl", Vector3(-DOOR_SLIDE * _open, 0, 0))
	_hall.shift("doorr", Vector3(DOOR_SLIDE * _open, 0, 0))
	_hall.pose()


## While cases are coming the slats run and the hatch's rubber flaps swing.
func _run_belt(dt: float) -> void:
	var running := not _rules.belt_cases.is_empty() and _rules.airfield.flights.any(func(f: AirFlight) -> bool:
		return f.phase == AirFlight.PARKED and f.cases < f.needs_cases and _raw.gates.has(f.gate))
	_flap_swing += ((1.0 if running else 0.0) - _flap_swing) * minf(1.0, dt * 8.0)
	if running:
		_belt_run = fmod(_belt_run + dt * 0.7, 0.25)
	elif _flap_swing < 0.01:
		return
	_belt.shift("slats", Vector3(0, 0, -_belt_run))
	for k in 4:
		_belt.spin("flap%d" % k, Vector3(0.35 * _flap_swing * maxf(0.0, sin(_time * 4.5 + k * 1.3)), 0, 0))
	_belt.pose()


func _run_lane(dt: float, id: String, seen: Callable) -> void:
	var lane: Dictionary = _lanes[id]
	var line: int = _rules.passengers.counters[id].line.size()
	if line < lane.line:
		lane.flash = 0.6
	lane.line = line
	lane.flash = maxf(0.0, lane.flash - dt)
	var model: JointedModel = lane.model
	if not seen.call(model.position, 4.0):
		return
	var busy := line > 0
	(lane.lamps as AirLamps).lit = 4 if lane.flash > 0.0 else 2 if busy else 1
	lane.swing += ((1.0 if busy else 0.0) - lane.swing) * minf(1.0, dt * 8.0)
	if busy:
		lane.run = fmod(lane.run + dt * 0.6, 0.28)
	elif lane.swing < 0.01:
		return
	model.shift("belt", Vector3(lane.run, 0, 0))
	for k in 4:
		model.spin("flap%d" % k, Vector3(0, 0, 0.4 * lane.swing * maxf(0.0, sin(_time * 4.0 + k * 1.4))))
	model.pose()


func _run_sorter(dt: float) -> void:
	var busy := _rules.gates.any(func(g: AirportRules.Gate) -> bool:
		var f := _rules.airfield.parked_at(g.key)
		return f != null and f.cases < f.needs_cases)
	if busy:
		_sorter_run = fmod(_sorter_run + dt * 0.7, 0.28)
	_sorter_lamps.lit = (2 if fmod(_time, 0.5) < 0.25 else 4) if busy else 1
	var swing := 0.55 * maxf(0.0, sin(_time * 5.0)) if busy else 0.0
	_arm += (swing - _arm) * minf(1.0, dt * 10.0)
	_sorter.shift("belt", Vector3(_sorter_run, 0, 0))
	_sorter.spin("arm", Vector3(0, _arm, 0))
	_sorter.pose()


## What's waiting to be carried: the cases on the belt's cart, the trays on the kitchen's hatch and the café's counter.
func piles() -> Array:
	var out := []
	if _belt != null and not _rules.belt_cases.is_empty():
		out.append([_rules.belt_cases.slice(0, CART_CASES), Transform3D(Basis.IDENTITY, _belt.position), func(i: int) -> Vector3:
			@warning_ignore("integer_division")
			return Vector3(0.42 if i % 2 else -0.42, 0.6 + (i / 6) * 0.33, -1.1 - ((i / 2) % 3) * 0.8)])
	if _kitchen != null and _rules.hatch_trays > 0:
		out.append([_trays_of(_rules.hatch_trays), _shelf(_kitchen.position + (_kitchen.spots.hatch as Vector3)), func(i: int) -> Vector3:
			@warning_ignore("integer_division")
			return Vector3(0, (i / 3) * 0.06, ((i % 3) - 1) * 0.42) / GoodsView.PILE_SCALE])
	if _cafe != null and _rules.cafe_trays > 0:
		out.append([_trays_of(_rules.cafe_trays), _shelf(_cafe.position + Vector3(0.9, 1.08, -0.05)), func(i: int) -> Vector3:
			@warning_ignore("integer_division")
			return Vector3(((i % 4) - 1.5) * 0.2, (i / 4) * 0.06, 0)])
	return out


## A counter's top, for things as big as they are when carried.
static func _shelf(at: Vector3) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3.ONE * GoodsView.PILE_SCALE), at)


static func _trays_of(count: int) -> Array[String]:
	var out: Array[String] = []
	out.resize(count)
	out.fill("tray")
	return out
