class_name StaffSystem
extends RefCounted
## Staff (the web game's src/systems/staff.ts and staffPlan.ts): each hired helper works the stations of their role,
## always going to the car that has the least patience left, and takes a coffee break between cars after a stretch of
## work. The runner carries supplies from the shelf, the cashier banks the cash piles, the manager walks a round of
## the businesses (standing by a golden VIP's car while it's served), the valet goes to a car it moved. The scene
## draws each helper from `helpers`.

## Hire pad id -> the role's key in characters.json "staff".
const ROLES := {"washer": "washer", "runner": "runner", "dryerStaff": "dryer", "cashier": "cashier", "valet": "valet", "manager": "manager", "garage": "detailer", "attendant": "attendant", "clerk": "clerk",
	"standhand": "standhand", "farmhand": "farmhand", "eggcollector": "eggcollector", "milker": "milker", "baker": "baker", "marketstaff": "marketstaff", "orchardhand": "orchardhand",
	"seller": "seller", "operator": "operator", "vendor": "vendor", "mechanic": "mechanic", "snackrunner": "snackrunner", "janitor": "janitor", "boats": "dockhand", "mascot": "mascot", "crew": "crew",
	"dispatcher": "dispatcher", "fueler": "fueler", "caterer": "caterer", "barista": "barista", "dutyclerk": "dutyclerk", "controller": "controller", "marshal": "marshal", "cargocrew": "cargocrew", "engineer": "engineer", "celebrity": "celebrity", "photographer": "photographer"}
## Stations each role works.
const WORKS := {"washer": ["bay"], "dryerStaff": ["dryer", "wax"], "garage": ["garage", "wax"], "attendant": ["pump"], "clerk": ["counter"], "standhand": ["stand"], "marketstaff": ["stall"],
	"seller": ["booth", "cart", "giftshop"], "vendor": ["ringtoss", "burger"]}
## Roles that carry a stack on their back: supplies, or crates of produce.
const CARRIES := ["runner", "farmhand", "eggcollector", "milker", "baker", "orchardhand", "snackrunner"]
## What each worker holds while working a station.
const TOOLS := {"washer": "sponge", "dryerStaff": "towel", "garage": "polisher", "attendant": "nozzle", "manager": "clipboard", "farmhand": "can", "mechanic": "wrench", "janitor": "broom", "engineer": "wrench"}

## The manager's note at each stop of the round; a stop given up on after this long (a car in the way).
const NOTE_SECONDS := 2.6
const STOP_GIVE_UP_SECONDS := 25.0
## The cashier stays bent over a pile this long after picking it up.
const PICK_UP_SECONDS := 0.7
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
	## The back of a role that carries (CARRIES), else null.
	var carrier: Carrier = null
	## Doing something with their hands where they stand (the manager's note, the farmhand watering), and what they face
	## meanwhile.
	var acting := 0.0
	var act_face: Variant = null
	## The tool's in hand while they walk (the farmhand's full watering can).
	var holding := false
	## How many times they've waved (the park's mascot, at the crowd): the scene waves them each time it goes up.
	var waves := 0
	## The cashier bent over a pile.
	var hold := 0.0
	## The manager: which stop of the round, how long at it, and keeping an eye on a golden VIP.
	var round := 0
	var stop_time := 0.0
	var watching := false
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
## How each of a town's own carrying roles plans its round, by role: (carrier, at: Vector2) -> Vector2 or null (home).
var carry_plans := {}
## How each of a town's own walking roles plans its round, by role: (at: Vector2) -> Vector2 or null (home).
var walk_plans := {}
## Extra speed (a multiplier) and carry (items) per role: {"farmhand": {"speed", "carry"}} once the pickup's here.
var bonuses := {}
var _layout: TownLayout
var _state: GameState
var _cash: CashSystem
var _nav: NavGrid
var _nav_key := 0


func _init(layout: TownLayout, state: GameState, cash: CashSystem) -> void:
	_layout = layout
	_state = state
	_cash = cash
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
	if CARRIES.has(pad_id):
		# Fresh Mint (the brand theme): one more carried by every member of staff.
		helper.carrier = Carrier.new(func() -> Vector2: return helper.position, func() -> int: return int(Data.tuning.supplies.carryBase + Economy.level_step(Data.upgrades.kinds.staffCarry, _state.level(pad_id + ".staffCarry")) + bonuses.get(pad_id, {}).get("carry", 0.0) + Perks.here(_state, "staffCarry")))
		# Staff pick and pack faster too in the Royal Purple theme.
		helper.carrier.hand_speed = func() -> float: return Perks.boost_here(_state, "staffWork")
	helpers.append(helper)


## The helper in a role, or null.
func helper_of(role: String) -> Helper:
	for h in helpers:
		if h.role == role:
			return h
	return null


## A helper stops where they are for a while, doing something with their hands (the farmhand watering), facing `face`.
func act(role: String, seconds: float, face: Vector2) -> void:
	var helper := helper_of(role)
	if helper != null:
		helper.acting = seconds
		helper.act_face = face


## Still busy with what `act` gave them.
func is_acting(role: String) -> bool:
	var helper := helper_of(role)
	return helper != null and helper.acting > 0.0


## The backs of everyone who carries: the runner's supplies, the farm helpers' crates and cartons.
func carriers() -> Array[Carrier]:
	var out: Array[Carrier] = []
	for h in helpers:
		if h.carrier != null:
			out.append(h.carrier)
	return out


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


## One frame. `supplies`: what the runner carries (null in a town without them); `player_at(station) -> bool`: the hero
## is working it (staff leave it to them); `valet_call`: where the valet is needed (a car it just moved), or null;
## `cars`: every car's footprint (helpers wait for them, or go round).
func update(dt: float, stations: Array[Station], supplies: Supplies, obstacles: Array[Rect2], player_at: Callable, valet_call: Variant, cars: Array[Rect2]) -> void:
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
		var speed: float = Data.tuning.staff.walkSpeed * bonuses.get(helper.role, {}).get("speed", 1.0) * Perks.boost_here(_state, "staffWalk")
		if _take_break(dt, helper):
			helper.ground_speed = 0.0
			continue
		if helper.acting > 0.0:
			helper.acting -= dt
			if helper.act_face != null:
				helper.face(helper.act_face)
			helper.ground_speed = 0.0
			continue
		if helper.role == "runner":
			if supplies != null:
				_plan_run(helper, stations, supplies)
		elif carry_plans.has(helper.role):
			helper.assigned = null
			var to: Variant = carry_plans[helper.role].call(helper.carrier, helper.position)
			helper.target = to if to != null else _home(helper.role)
		elif walk_plans.has(helper.role):
			helper.assigned = null
			var to: Variant = walk_plans[helper.role].call(helper.position)
			helper.target = to if to != null else _home(helper.role)
		elif helper.role == "cashier":
			_plan_cashier(dt, helper)
		elif helper.role == "manager":
			_plan_manager(dt, helper, stations)
		elif helper.role == "valet":
			helper.assigned = null
			helper.target = valet_call if valet_call != null else _home(helper.role)
		else:
			helper.assigned = pick_station(stations, WORKS.get(helper.role, []), helper.assigned, skip)
			helper.target = side_of(helper.assigned, SIDE) if helper.assigned != null else _home(helper.role)
		var there := helper.walk(dt, speed, _nav, cars, around_cars)
		if there and helper.role == "manager":
			_manager_arrived(helper, stations)
		# Work starts as soon as the helper is beside the station, even before the exact spot.
		var station := helper.assigned
		helper.working = station if station != null and Geo.inside(helper.position, station.zone) else null
		if helper.working != null and there:
			helper.face(helper.working.at)
		if not there or helper.working != null or helper.carrier != null:
			helper.worked += dt
		if helper.carrier != null:
			helper.carrier.update(dt)


## The manager walks a round of the businesses with a clipboard, stopping at each for a note; while a golden VIP is
## being served, they stand by its car.
func _plan_manager(dt: float, helper: Helper, stations: Array[Station]) -> void:
	helper.assigned = null
	var vip := _vip_station(stations)
	helper.watching = vip != null
	if vip != null:
		helper.target = Vector2(vip.at.x + 1.6, vip.zone.end.y + 0.3)
		return
	helper.stop_time += dt
	if helper.stop_time > STOP_GIVE_UP_SECONDS:
		helper.stop_time = 0.0
		helper.round += 1
	var stops := _round_stops()
	helper.target = Geo.point(stops[helper.round % stops.size()]) if not stops.is_empty() else _home("manager")


## At a stop: a note on the clipboard, facing the business, then on to the next. By a VIP: keep an eye on it.
func _manager_arrived(helper: Helper, stations: Array[Station]) -> void:
	if helper.watching:
		var vip := _vip_station(stations)
		if vip != null:
			helper.act_face = vip.at
			helper.acting = 1.0
		return
	var stops := _round_stops()
	if stops.is_empty():
		return
	var stop: Dictionary = stops[helper.round % stops.size()]
	helper.act_face = Geo.point(stop.look)
	helper.acting = NOTE_SECONDS
	helper.round += 1
	helper.stop_time = 0.0


## The stops of the manager's round at the businesses built so far.
func _round_stops() -> Array:
	return _layout.raw.get("managerRound", []).filter(func(s: Dictionary) -> bool: return _state.unlocked.has(s.after))


## The station serving a golden VIP right now, if any.
static func _vip_station(stations: Array[Station]) -> Station:
	for s in stations:
		var car := s.customer
		if car != null and car.vip and (car.state == Car.ENTERING or car.state == Car.WAITING):
			return s
	return null


## Cashier: walk to the fullest cash pile and bank it; wait by the register when all is collected.
func _plan_cashier(dt: float, helper: Helper) -> void:
	helper.assigned = null
	# Stay bent over the pile for a moment after picking it up.
	helper.hold = maxf(0.0, helper.hold - dt)
	if helper.hold > 0.0:
		return
	if _cash.update(helper.position):
		helper.target = helper.position
		helper.hold = PICK_UP_SECONDS
		return
	var pile := _cash.fullest_pile()
	helper.target = Vector2(pile.at.x + 0.6, pile.at.y + 0.6) if not pile.is_empty() else _home("cashier")


func _plan_run(helper: Helper, stations: Array[Station], supplies: Supplies) -> void:
	var plan := plan_runner(helper.carrier, stations, _state, supplies)
	helper.assigned = null
	if plan.kind == "drop":
		helper.target = side_of(plan.station, SIDE)
	elif plan.kind == "shelf" and _layout.pads.has("soap"):
		helper.target = _layout.pads.soap + Vector2(0, 1)
	else:
		helper.target = _home("runner")


## Runner: deliver what's carried to the emptiest station that has room; otherwise go to the shelf if something is
## needed (also to swap back items nobody wants); otherwise wait at home (staffPlan.ts planRunner): {"kind": "drop",
## "station"}, {"kind": "shelf"} or {"kind": "home"}.
static func plan_runner(carrier: Carrier, stations: Array[Station], state: GameState, supplies: Supplies) -> Dictionary:
	var per_item: float = Data.tuning.stations.usesPerItem
	var top := Supplies.max_uses()
	var drop: Station = null
	var lowest := INF
	for station in stations:
		var type := station.supply
		if type.is_empty() or not carrier.stack.has(type):
			continue
		var stock: float = state.supplies.get(station.id + "." + type, 0.0)
		if stock + per_item <= top and stock < lowest:
			drop = station
			lowest = stock
	if drop != null:
		return {"kind": "drop", "station": drop}
	var wanted := false
	var surplus := false
	for t in supplies.types():
		var n := supplies.need(t, [carrier])
		wanted = wanted or n > 0
		surplus = surplus or n < 0
	if wanted and (not carrier.full() or surplus):
		return {"kind": "shelf"}
	return {"kind": "home"}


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
	var key := obstacles.hash()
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
