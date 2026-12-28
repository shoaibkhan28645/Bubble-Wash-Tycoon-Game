class_name RoadsideRules
extends TownRules
## The car wash town's own rules: cars and their stations, the forecourt, the Mini-Mart, supplies, the people about
## (the web game's src/core/roadsideGame.ts), the buildings' solid walls (src/systems/buildings.ts) and the tutorial's
## hand (src/core/onboarding.ts).

## The trial slice: the first bay, the cash register, the washer and the second bay. The next pads come with the
## systems they need (the fuel pump's forecourt, the soap shelf's supplies...).
const SLICE_PADS := ["bay1", "register", "washer", "bay2"]
## Someone's kept waiting at a station this long (seconds) before the hand points there.
const WAIT_SECONDS := 6.0
## What the player can't walk through, per building: half width, half depth, and an offset from where it's built.
const BAY_WALLS := [[0.2, 2.48, -2.0, 0.1], [0.2, 2.48, 2.0, 0.1], [0.22, 0.42, -1.95, 1.55]]
## (The web game's src/systems/buildings.ts SOLID.)
const SOLID := {
	"bay1": BAY_WALLS,
	"bay2": BAY_WALLS,
	"register": [[1.0, 0.45]],
	"soap": [[1.1, 0.4]],
	"vending": [[0.65, 0.45]],
	"sign": [[0.35, 0.35]],
	# The tunnel, its water tank and its control box.
	"tunnel": [[2.1, 4.3], [0.5, 0.5, 2.62, 2.6], [0.3, 0.45, -2.42, -1.6]],
	"truck": [[2.2, 1.1]],
	# The contracts board's posts (the board is between them, up high).
	"board": [[1.15, 0.2]],
	# The Duck Fountain's basin.
	"landmark": [[2.2, 2.2]],
	# The dryer's blower towers, its towel rack and laundry basket.
	"dryer": [[0.38, 0.85, -1.95, 0.0], [0.38, 0.85, 1.95, 0.0], [0.25, 0.4, -2.65, 1.25], [0.27, 0.27, -2.65, 0.35]],
	# The wax station's towers and its cart.
	"wax": [[0.36, 0.66, -1.95, 0.0], [0.36, 0.66, 1.95, 0.0], [0.32, 0.42, -2.6, 1.2]],
	# The detailing garage's walls, and its tool chest, tyre stack and vacuum outside.
	"garage": [[0.14, 2.05, -2.0, 0.0], [0.14, 2.05, 2.0, 0.0], [0.27, 0.42, -2.55, -0.5], [0.4, 0.4, -2.55, 1.3], [0.3, 0.3, 2.55, 1.3]],
	# The pump island and the price sign by the road.
	"pump1": [[1.7, 0.5], [0.35, 0.25, -5.9, 4.6]],
	# The shop, and its till out front (render/models/mart.ts MART_TILL_Z).
	"mart": [[2.45, 1.85], [1.15, 0.35, 0.0, 3.6]],
}

var pool := CarPool.new()
var traffic: Traffic
## Drivers out of their cars (the vending machine).
var drivers: WaitingDrivers
## The town going about its day: people strolling the pavements, and cars passing along Main Street.
var strollers: Pedestrians
var passing: PassingTraffic
## How wide a berth a driver on foot gives things (metres).
const DRIVER_NAV_RADIUS := 0.3
## The slice is built: every pad it has is bought.
var slice_done := false
var _waits := {}
var _slice_only: bool


func _init(game_state: GameState, slice_only := true, rand: Callable = randf) -> void:
	_slice_only = slice_only
	super(game_state, rand)


func _make_town() -> void:
	traffic = Traffic.new(pool, layout, state, cash, fx, _on_paid, _rand)
	# Drivers who get out while they wait in line, for a can from the vending machine: they walk round what's built
	# and round the cars.
	drivers = WaitingDrivers.new(layout, func(id: String) -> bool: return state.unlocked.has(id), _driver_path, func(at: Vector2) -> void: traffic.till.sell_snack(at), _rand)
	traffic.drivers = drivers
	strollers = Pedestrians.new(layout.raw.get("walkways", []), Pedestrians.visits_of(layout), _rand)
	passing = PassingTraffic.new(pool, layout, _rand)
	staff = StaffSystem.new(layout, state, cash)
	supplies = Supplies.new(state, layout, traffic.all, fx, func(c: Carrier) -> void:
		if c == hero_carry:
			flag("supplied"))
	Car.rules = RoadRules.new(func() -> Array[Car]: return pool.active, _people, func(p: Vector2) -> String: return Data.road_lane_at(layout, p), func() -> Variant: return hero.position)


func _open_town() -> void:
	traffic.till.on_angry = suggestions.lost_customer
	# A new game opens on a muddy car in the first bay, ready to wash.
	if not state.has_flag("washed"):
		traffic.arrivals.park_first_car()


func _arrivals() -> Variant:
	return traffic.arrivals


func _convoys() -> Arrivals:
	return traffic.arrivals


func _offers(id: String) -> bool:
	return not _slice_only or SLICE_PADS.has(id)


func _set_boost(multiplier: float) -> void:
	traffic.boost = multiplier


func _walls(id: String) -> Array:
	return SOLID.get(id, [])


func _jobs_allowed() -> bool:
	return not Guide.tutorial_active(state)


func _daily_here() -> void:
	_update_day_car()


func step(dt: float, move: Vector2) -> void:
	super(dt, move)
	slice_done = _slice_only and SLICE_PADS.all(func(id: String) -> bool: return state.unlocked.has(id))


func _place_vehicles() -> void:
	Car.tick += 1
	car_rects.clear()
	for car in pool.active:
		if car.visible and car.state != Car.ANGRY:
			car_rects.append(car.footprint())


func _work_town(dt: float) -> void:
	staff.update(dt, traffic.all(), supplies, solids, func(s: Station) -> bool: return Geo.inside(hero.position, s.zone), traffic.valet_call(), car_rects)
	var carriers: Array = [hero_carry]
	carriers.append_array(staff.carriers())
	supplies.update(dt, carriers)
	hero_carry.update(dt)
	# Washing a car, or working at a rush job (polishing the VIP car).
	hero.scrubbing = traffic.update(dt, _work, supplies)
	passing.update(dt, strollers.positions())
	strollers.update(dt, car_rects)


func _add_here(id: String) -> void:
	traffic.add_station(id)
	staff.hire(id)
	if id == "vending":
		drivers.ready = true


## Everyone on foot: cars wait for people in front of them.
func _people() -> Array[Vector2]:
	var out: Array[Vector2] = [hero.position]
	out.append_array(staff.positions())
	out.append_array(traffic.mart.positions())
	out.append_array(drivers.positions())
	out.append_array(strollers.positions())
	return out


## A driver's walk to the vending machine and back: round what's built and round the cars.
func _driver_path(from: Vector2, to: Vector2) -> Array[Vector2]:
	var solid: Array[Rect2] = []
	solid.append_array(solids)
	solid.append_array(_fixed)
	solid.append_array(car_rects)
	return NavGrid.new(walkable, solid, DRIVER_NAV_RADIUS).find_path(from, to)


## Puts down everything on the hero's back: it goes back on the shelf, as far as there's room.
func put_down() -> void:
	var gone := hero_carry.clear()
	if gone.is_empty():
		return
	for item in gone:
		supplies.put_back(item)
	fx.burst("smoke", Vector3(hero.position.x, 1.3, hero.position.y), 8, 1.6, 0.5)
	fx.sound("drop")


## The Car of the Day (src/core/meta.ts): once a day, a minute into a session, after the tutorial, a special car that
## pays ten times the best regular car on the lot.
func _update_day_car() -> void:
	var rules: Dictionary = Data.daily.carOfDay
	if state.daily.get("carOfDayDate", "") == _today or Guide.tutorial_active(state) or clock < rules.afterSeconds:
		return
	var day := Daily.car_of_day(_today)
	var def := day.duplicate()
	def.id = "day:" + day.id
	def.unlockedBy = null
	def.dirt = "muddy"
	def.basePay = 0
	def.payMultiplier = rules.payMultiplier
	def.patience = rules.patience
	def.special = true
	if not traffic.arrivals.add_special(def, rules.patience):
		return
	state.daily.carOfDayDate = _today
	toasts.append("🌟 Car of the Day: %s! Pays 10×" % day.name)
	save_asked = true


## Who is working each station this frame: the player, staff, or both (the faster counts).
func _work(station: Station) -> Dictionary:
	var by_staff := staff.rate_for(station)
	# The hero works by hand, faster in some outfits and hats.
	var by_player := Perks.boost_here(state, "handWork") if Geo.inside(hero.position, station.zone) else 0.0
	return {"rate": maxf(by_staff, by_player), "by_player": by_player > 0.0 and by_player >= by_staff}


func _on_paid(paid: Dictionary) -> void:
	# The town's counts and contracts (src/core/town.ts): vending sales (no car) don't count.
	var car: Car = paid.car
	if car != null:
		var tasks := Contracts.tasks_for(car.def.id, car.served, car.stages)
		if tasks.has("combo"):
			state.counts["combo"] = int(state.counts.get("combo", 0)) + 1
		if tasks.has("wash"):
			state.counts["carWashes"] = int(state.counts.get("carWashes", 0)) + 1
		var finished := false
		for task in tasks:
			if not Contracts.count_task(state, task, WallClock.now_ms()).is_empty():
				finished = true
		if finished:
			toasts.append("📋 Contract done! Claim it at the contracts board")
			fx.sound("mission")
	# Today's missions (src/core/meta.ts onPaid).
	count_mission("earn", paid.amount)
	if car == null:
		if paid.get("snack", false):
			count_mission("snack")
	else:
		if car.served.has("fuel"):
			count_mission("fuel")
		if car.served.has("snack"):
			count_mission("snack")
		if car.served.size() > 1:
			count_mission("combo")
		if car.served.has("wash"):
			count_mission("wash")
			if not paid.automated:
				count_mission("handWash")
			if paid.tip > 0.0:
				count_mission("tips")
			if car.vip:
				count_mission("vip")
			if car.def.id == "monster":
				count_mission("monster")
			if car.stages.any(func(st: Dictionary) -> bool: return st.id == "detail"):
				count_mission("detail")
	var kind := "snack" if paid.get("snack", false) else "bonus" if paid.bonus else "staff" if paid.automated else "hand"
	takings[kind] = takings.get(kind, 0.0) + paid.amount
	# The town's steady staff takings: what it earns while the hero is away (one-offs left out).
	if paid.automated and not paid.bonus:
		income.add(clock, paid.amount)
	if paid.automated:
		paid_by_staff += 1
	else:
		paid_by_hand += 1
	if not paid.automated or paid.bonus:
		flag("washed")


## What the hand points at this frame: the tutorial, then help with what's holding things up.
func _guide(dt: float) -> Dictionary:
	var first: Car = traffic.bays[0].customer if not traffic.bays.is_empty() else null
	var per_item: float = Data.tuning.stations.usesPerItem
	# The station lowest on its supply, if it's nearly out (an empty one stops its cars).
	var low: Station = null
	var lowest := INF
	for s in traffic.all():
		if s.supply == "":
			continue
		var stock: float = state.supplies.get(s.id + "." + s.supply, 0.0)
		if stock <= per_item and stock < lowest:
			low = s
			lowest = stock
	# A car waiting in a bay with nobody washing it (the work that pays for the next build).
	var next_car: Variant = null
	for b in traffic.bays:
		if b.customer != null and b.customer.state == Car.WAITING and staff.rate_for(b) == 0.0:
			next_car = b.customer.position
			break
	var pump_car: Car = traffic.forecourt.pumps[0].customer if not traffic.forecourt.pumps.is_empty() else null
	if pump_car != null and pump_car.manual and pump_car.served.has("fuel"):
		flag("fueled")
	var upgrade_at: Variant = layout.upgrade_pads.get("bay1")
	var upgrade_cost := UpgradeSystem.cost_of("bay1.speed", int(state.level("bay1.speed")))
	# Shown while the next pad is at least four upgrades away: the first builds aren't held up by it.
	var saving := pads.current.is_empty() or pads.owed() >= 4.0 * upgrade_cost
	var upgrade := state.unlocked.has("bay2") and upgrade_at != null and saving and state.cash >= upgrade_cost
	var pile := cash.fullest_pile()
	var view := {
		"first_car": first.position if first != null and (first.state == Car.WAITING or first.state == Car.ENTERING) else null,
		"pile": pile.get("at"),
		"pile_cash": pile.get("cash", 0.0),
		"pile_cap": cash.pile_cap(),
		"pad": {} if pads.current.is_empty() else {"at": pads.at, "owed": pads.owed()},
		"shelf": layout.pads.get("soap") if state.unlocked.has("soap") else null,
		"low_station": low.at if low != null else null,
		"carrying": low != null and hero_carry.count(low.supply) > 0,
		"low_on_soap": low != null and low.supply == "soap",
		"waiting": _kept(dt),
		"fuel_car": pump_car.position if pump_car != null and pump_car.state == Car.WAITING else null,
		"next_car": next_car,
		"upgrade": upgrade_at if upgrade else null,
	}
	return Guide.guide_target(state, view) if Guide.tutorial_active(state) else Guide.help_target(state, view)


## The station where someone's been kept waiting longest with nobody to serve them (over WAIT_SECONDS), or {}.
func _kept(dt: float) -> Dictionary:
	var worst: Station = null
	for s in traffic.all():
		var someone: bool = s.serving if s is Mart.Counter else s.customer != null and s.customer.state == Car.WAITING
		if not someone or staff.rate_for(s) > 0.0:
			_waits.erase(s)
			continue
		_waits[s] = _waits.get(s, 0.0) + dt
		if _waits[s] >= WAIT_SECONDS and (worst == null or _waits[s] > _waits[worst]):
			worst = s
	if worst == null:
		return {}
	return {"at": worst.side if worst.side != null else worst.at, "kind": worst.kind}
