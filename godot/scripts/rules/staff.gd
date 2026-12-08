class_name StaffSystem
extends RefCounted
## Staff (the web game's src/systems/staff.ts and staffPlan.ts): each hired helper works the stations of their role,
## always going to the car that has the least patience left, and takes a coffee break between cars after a stretch of
## work. The slice hires the washer; the other roles' rounds (runner, cashier, manager, valet) come with their pads.
## The scene draws each helper from `helpers`.

## Hire pad id -> the role's key in characters.json "staff".
const ROLES := {"washer": "washer", "runner": "runner", "dryerStaff": "dryer", "cashier": "cashier", "valet": "valet", "manager": "manager", "garage": "detailer", "attendant": "attendant", "clerk": "clerk"}
## Stations each role works.
const WORKS := {"washer": ["bay"], "dryerStaff": ["dryer", "wax"], "garage": ["garage", "wax"], "attendant": ["pump"], "clerk": ["counter"]}
## What each worker holds while working a station.
const TOOLS := {"washer": "sponge", "dryerStaff": "towel", "garage": "polisher", "attendant": "nozzle", "manager": "clipboard"}

const RADIUS := 0.45
## How far inside a station's zone staff stand to work.
const SIDE := 0.9


class Helper:
	extends RefCounted
	const ARRIVE := 0.2
	## Re-plan the route this often, in case the way changed; kept waiting by a car this long, find a way round it.
	const REPLAN_SECONDS := 1.5
	const CAR_WAIT_SECONDS := 1.5

	var role: String
	var position: Vector2
	var heading := 0.0
	## Metres a second really covered this frame (the scene picks the walk from it).
	var ground_speed := 0.0
	var target: Vector2
	## The station this helper has taken on (keeps it until that car is done), and the one worked right now.
	var assigned: Station = null
	var working: Station = null
	var on_break := 0.0
	var worked := 0.0
	var _path: Array[Vector2] = []
	var _path_for: Variant = null
	var _held := 0.0
	var _replan := 0.0

	func _init(helper_role: String, start: Vector2) -> void:
		role = helper_role
		position = start
		target = start

	## Follows a route around obstacles to the target; true once there. Waits for a car in the way, and after a while
	## finds a way round it.
	func walk(dt: float, speed: float, nav: NavGrid, cars: Array[Rect2], around_cars: Callable) -> bool:
		var from := position
		var arrived := _step(dt, speed, nav, cars, around_cars)
		ground_speed = position.distance_to(from) / dt if dt > 0.0 else 0.0
		return arrived

	func _step(dt: float, speed: float, nav: NavGrid, cars: Array[Rect2], around_cars: Callable) -> bool:
		if not _path.is_empty() and RoadRules.car_ahead(position, _path[0], cars):
			_held += dt
			if _held > CAR_WAIT_SECONDS:
				_held = 0.0
				_path = around_cars.call(position, target)
				_path_for = target
				_replan = REPLAN_SECONDS
			return false
		_held = 0.0
		var left := position.distance_to(target)
		if left <= ARRIVE:
			# Close enough to count as there, but still step onto the spot itself (a work spot can sit just inside a
			# station's edge).
			position += (target - position) * minf(1.0, (speed * dt) / maxf(left, 1e-6))
			return true
		_replan -= dt
		var moved: bool = _path_for == null or (_path_for as Vector2).distance_to(target) > 0.3
		if moved or _replan <= 0.0 or _path.is_empty():
			_path = nav.find_path(position, target)
			_path_for = target
			_replan = REPLAN_SECONDS
		var budget := speed * dt
		while budget > 0.0 and not _path.is_empty():
			var next: Vector2 = _path[0]
			var d := next - position
			var dist := d.length()
			if dist > 1e-4:
				heading += Geo.turn(heading, Geo.heading(d)) * minf(1.0, dt * 12.0)
			if dist <= budget:
				position = next
				budget -= dist
				_path.pop_front()
			else:
				position += d / dist * budget
				budget = 0.0
		return position.distance_to(target) <= ARRIVE

	func face(point: Vector2) -> void:
		heading = Geo.heading(point - position)


var helpers: Array[Helper] = []
var _layout: TownLayout
var _state: GameState
var _nav: NavGrid
var _nav_key := ""


func _init(layout: TownLayout, state: GameState) -> void:
	_layout = layout
	_state = state
	_nav = NavGrid.new(layout.walk, Data.fixed_solids(layout), RADIUS)


## Hires the helper a built pad provides; they appear on the pad and walk to work.
func hire(pad_id: String) -> void:
	if not ROLES.has(pad_id):
		return
	for h in helpers:
		if h.role == pad_id:
			return
	var helper := Helper.new(pad_id, _layout.pads.get(pad_id, _home(pad_id)))
	helper.target = _home(pad_id)
	helpers.append(helper)


## Where everyone is (cars wait for people in front of them).
func positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for h in helpers:
		out.append(h.position)
	return out


## How hard staff are working a station this frame (0 if nobody).
func rate_for(station: Station) -> float:
	for h in helpers:
		if h.working == station and h.on_break <= 0.0:
			return Data.tuning.staff.workRate * Perks.boost_here(_state, "staffWork") / Economy.level_factor(Data.upgrades.kinds.get("staffSpeed"), _state.level(h.role + ".staffSpeed"))
	return 0.0


## One frame. `player_at(station) -> bool`: the hero is working it (staff leave it to them); `cars`: every car's
## footprint (helpers wait for them, or go round).
func update(dt: float, stations: Array[Station], obstacles: Array[Rect2], player_at: Callable, cars: Array[Rect2]) -> void:
	_refresh_nav(obstacles)
	var with_cars: Array = [null]
	var around_cars := func(from: Vector2, to: Vector2) -> Array[Vector2]:
		if with_cars[0] == null:
			var solid: Array[Rect2] = []
			solid.append_array(obstacles)
			solid.append_array(Data.fixed_solids(_layout))
			solid.append_array(cars)
			with_cars[0] = NavGrid.new(_layout.walk, solid, RADIUS)
		return (with_cars[0] as NavGrid).find_path(from, to)
	# Golden VIPs are the player's to serve, until the manager is hired.
	var manager := _state.unlocked.has("manager")
	for helper in helpers:
		var skip := func(station: Station) -> bool:
			if player_at.call(station) or (not manager and station.customer != null and station.customer.vip):
				return true
			for other in helpers:
				if other != helper and other.assigned == station:
					return true
			return false
		# The speed upgrade makes them quicker at the job, not on their feet: they walk at a natural pace.
		var speed: float = Data.tuning.staff.walkSpeed * Perks.boost_here(_state, "staffWalk")
		if _take_break(dt, helper):
			helper.ground_speed = 0.0
			continue
		helper.assigned = pick_station(stations, WORKS.get(helper.role, []), helper.assigned, skip)
		helper.target = side_of(helper.assigned, SIDE) if helper.assigned != null else _home(helper.role)
		var there := helper.walk(dt, speed, _nav, cars, around_cars)
		# Work starts as soon as the helper is beside the station, even before the exact spot.
		var station := helper.assigned
		helper.working = station if station != null and Geo.inside(helper.position, station.zone) else null
		if helper.working != null and there:
			helper.face(helper.working.at)
		if not there or helper.working != null:
			helper.worked += dt


## Coffee break after a stretch of work, but never in the middle of a car. True while on break.
func _take_break(dt: float, helper: Helper) -> bool:
	if helper.on_break > 0.0:
		helper.on_break -= dt
		return helper.on_break > 0.0
	if helper.role == "manager" or helper.worked < Data.tuning.staff.workSeconds or (helper.assigned != null and helper.assigned.needs_work()):
		return false
	helper.worked = 0.0
	var kinds: Dictionary = Data.upgrades.kinds
	var kind = kinds.get("stamina") if helper.role == "washer" else kinds.get("staffSpeed")
	var key := "washer.stamina" if helper.role == "washer" else helper.role + ".staffSpeed"
	helper.on_break = Data.tuning.staff.breakSeconds * Economy.level_factor(kind, _state.level(key)) * (1.0 - Perks.here(_state, "breaks"))
	helper.assigned = null
	helper.working = null
	return true


## Rebuilds the walkable grid when something solid is built.
func _refresh_nav(obstacles: Array[Rect2]) -> void:
	var key := ""
	for o in obstacles:
		key += "%s,%s|" % [o.position.x, o.position.y]
	if key == _nav_key:
		return
	_nav_key = key
	var solid: Array[Rect2] = []
	solid.append_array(obstacles)
	solid.append_array(Data.fixed_solids(_layout))
	_nav = NavGrid.new(_layout.walk, solid, RADIUS)


func _home(role: String) -> Vector2:
	return _layout.staff_spots.get(role, _layout.player_start)


## Which station a worker should serve. Keeps the current job until that car is done; otherwise picks the waiting car
## with the least patience left, skipping stations the player is already working (staffPlan.ts pickStation).
static func pick_station(stations: Array[Station], kinds: Array, current: Station, skip: Callable) -> Station:
	if current != null and current.needs_work():
		return current
	var best: Station = null
	for station in stations:
		if not kinds.has(station.kind) or not station.needs_work() or skip.call(station):
			continue
		if best == null or _patience_left(station) < _patience_left(best):
			best = station
	return best


static func _patience_left(station: Station) -> float:
	var car := station.customer
	return car.patience / car.patience_max if car != null else 1.0


## Where a worker stands beside a station: its own spot, else the side nearer the middle of the lot.
static func side_of(station: Station, gap: float) -> Vector2:
	if station.side != null:
		return station.side
	var left := station.at.x <= 0.0 or station.kind != "bay"
	return Vector2(station.zone.position.x + gap if left else station.zone.end.x - gap, station.at.y)
