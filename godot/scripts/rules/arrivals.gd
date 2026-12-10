class_name Arrivals
extends RefCounted
## Cars arriving: a new one when the arrival timer says (stars and the sign speed it up), with a ticket of what it
## wants (fuel cars to the forecourt); the golden VIP every few minutes; and the valet moving cars from a long line to
## an idle lane. The web game's src/systems/arrivals.ts.

## The valet walks to a car it moved, then back to its spot after this long.
const VALET_CALL_SECONDS := 4.0

## A new car only comes on where the road is clear this far either side.
const SPAWN_ROOM := 6.0
## Turning onto a road lane, a car cuts the corner by this much.
const CORNER := 1.6
## Half a long car: a waiting spot this far in from the lot's front edge keeps the car off the road.
const HALF_CAR := 1.9

## The town's story: a rival across the road takes some customers (below 1).
var rate_factor := 1.0
## The town's story: a rush where every car comes dirtier and pays more: {"dirt", "payMultiplier"} ({} for none).
var rush := {}
## Where the valet is needed (a car it just moved), or null.
var valet_call: Variant = null
var _forecourt: Forecourt
## () -> bool: the Mini-Mart is selling (snacks can be on a ticket).
var _snacks: Callable
var _valet_timer := 0.0
var _valet_call_age := 0.0
## Golden VIPs still to come in a rewarded convoy, and the gap before the next.
var _convoy_left := 0
var _convoy_timer := 0.0
var _pool: CarPool
var _layout: TownLayout
var _state: GameState
## () -> Array[Station]: the wash lanes.
var _lanes: Callable
var _fx: Fx
var _rand: Callable
var _spawn_timer := INF
var _vip_timer: float


func _init(pool: CarPool, layout: TownLayout, state: GameState, lanes: Callable, forecourt: Forecourt, snacks: Callable, fx: Fx, rand: Callable = randf) -> void:
	_forecourt = forecourt
	_snacks = snacks
	_pool = pool
	_layout = layout
	_state = state
	_lanes = lanes
	_fx = fx
	_rand = rand
	var vip: Dictionary = Data.tuning.vip
	_vip_timer = maxf(vip.firstSeconds - state.play_seconds, vip.minSeconds * rand.call())


## Where the `index`-th waiting car parks in a lane's line.
static func slot_of(lane: Station, index: int, layout: TownLayout) -> Vector2:
	if lane is Tunnel:
		return (lane as Tunnel).slot(index)
	return Vector2(lane.at.x, lane.at.y - layout.queue_gap * (index + 1))


## How many cars can wait in a lane's line on the lot: a longer line would spill onto the road and block it.
static func queue_room(lane: Station, layout: TownLayout) -> int:
	var room := 0
	while room < 10 and slot_of(lane, room, layout).y - HALF_CAR >= layout.lot.position.y - 0.05:
		room += 1
	return room


## Sum of a pad effect over everything built (the bench's patience, the sign's arrivals).
static func unlocked_sum(state: GameState, effect: String) -> float:
	var sum := 0.0
	for pad in Data.pads:
		if state.unlocked.has(pad.id):
			sum += pad.effects.get(effect, 0.0)
	return sum


func update(dt: float) -> void:
	_spawn(dt)
	_spawn_vip(dt)
	_spawn_convoy(dt)
	_rebalance(dt)


func _spawn(dt: float) -> void:
	var sign_bonus := unlocked_sum(_state, "arrivalBonus")
	# The Bunting: cars come more often.
	var interval := Economy.spawn_seconds(Data.tuning.cars.spawnSeconds, _state.stars, Data.tuning.stars.arrivalPerStar, sign_bonus) / rate_factor / Perks.boost_here(_state, "arrivals")
	_spawn_timer = minf(interval, _spawn_timer + dt)
	if _spawn_timer < interval or not _road_clear():
		return
	var types := _available_cars()
	if types.is_empty():
		return
	var picked: Dictionary = types[int(_rand.call() * types.size())]
	var def: Dictionary = rushed(picked, rush) if not rush.is_empty() else picked
	var can_serve := func(need: String) -> bool: return need == "wash" or (need == "fuel" and not _forecourt.pumps.is_empty()) or (need == "snack" and _snacks.call())
	var needs := Tickets.roll_ticket(can_serve, _rand)
	# Once the fuel pump opens, the next car wants fuel and a wash, to show the combo.
	if not _forecourt.pumps.is_empty() and not _state.flags.has("firstCombo"):
		_state.flags.append("firstCombo")
		needs = ["fuel", "wash"]
	if needs[0] == "fuel":
		if _forecourt.has_room():
			_add_fuel_car(def, needs)
			_spawn_timer = 0.0
			return
		# Forecourt full: a car that also wants a wash comes just for that (snacks are only sold at the pumps).
		if not needs.has("wash"):
			return
		needs = ["wash"]
	var lane := wash_lane_for(def, false)
	if lane == null:
		return
	_add_car(def, def, lane, lane.queue.size())
	_spawn_timer = 0.0


## A new game opens on a muddy car already in the first bay, ready to wash (the best moment first, no waiting). It
## waits as long as it takes, and pays for the first build (the cash register).
func park_first_car() -> void:
	var lanes: Array = _lanes.call()
	var types := _available_cars()
	if lanes.is_empty() or types.is_empty():
		return
	var lane: Station = lanes[0]
	if lane.customer != null or not lane.queue.is_empty():
		return
	var def: Dictionary = types[0]
	var car := _pool.acquire()
	var pay_def := def.duplicate()
	pay_def.payMultiplier = Data.tuning.onboarding.firstCarPays / def.basePay
	var muddy := def.duplicate()
	muddy.dirt = "muddy"
	car.spawn(muddy, lane.at, [], lane.at, pay_def)
	car.patience_max = Data.tuning.onboarding.firstCarPatience
	car.patience = car.patience_max
	lane.queue.append(car)


## Golden VIP: first at 5:00 of play, then every 3-5 minutes; joins the shortest bay line.
func _spawn_vip(dt: float) -> void:
	_vip_timer -= dt * Perks.boost_here(_state, "vipChance")
	if _vip_timer > 0.0:
		return
	if not _add_vip():
		_vip_timer = 5.0
		return
	var vip: Dictionary = Data.tuning.vip
	_vip_timer = vip.minSeconds + _rand.call() * (vip.maxSeconds - vip.minSeconds)


## A golden VIP in a bay line. Pays 5x (its payMultiplier) the best regular car on the lot.
func _add_vip() -> bool:
	if not _road_clear():
		return false
	var vip: Variant = null
	for c in Data.cars:
		if c.get("vip", false):
			vip = c
	var best := _best_car()
	if vip == null or best.is_empty():
		return false
	var lane := wash_lane_for(vip, true)
	if lane == null:
		return false
	var pay_def: Dictionary = vip.duplicate()
	pay_def.basePay = best.basePay
	var car := _add_car(vip, pay_def, lane, lane.queue.size())
	car.wants_detail = true
	_fx.sound("vip")
	return true


## Rewarded ad: a convoy of golden VIPs, a few seconds apart.
func call_convoy(cars: int) -> void:
	_convoy_left += cars


func _spawn_convoy(dt: float) -> void:
	_convoy_timer -= dt
	if _convoy_left <= 0 or _convoy_timer > 0.0:
		return
	if _add_vip():
		_convoy_left -= 1
	_convoy_timer = Data.ads.convoy.spacingSeconds


## The Car of the Day: joins the shortest bay line and pays its multiplier on the best regular car. False if there's
## no room.
func add_special(def: Dictionary, patience: float) -> bool:
	if not _road_clear():
		return false
	var best := _best_car()
	var lane := wash_lane_for(def, false) if not best.is_empty() else null
	if lane == null:
		return false
	var pay_def := def.duplicate()
	pay_def.basePay = best.basePay
	var car := _add_car(def, pay_def, lane, lane.queue.size())
	car.patience_max = patience
	car.patience = patience
	car.wants_detail = true
	_fx.sound("vip")
	return true


func _best_car() -> Dictionary:
	var best := {}
	for car in _available_cars():
		if best.is_empty() or car.basePay > best.basePay:
			best = car
	return best


## No car where a new one comes on along the road (passing traffic uses the lane too).
func _road_clear() -> bool:
	var z := road_in()
	for car in _pool.active:
		if absf(car.position.y - z) < 1.2 and absf(car.position.x - _layout.spawn_x) < SPAWN_ROOM:
			return false
	return true


## Where cars drive in along the road: the near side.
func road_in() -> float:
	return _layout.road_z + _layout.road_lane


## A car in off the road at `turn_x`, to `goal`, with its patience and wishes set.
func _new_car(def: Dictionary, pay_def: Dictionary, turn_x: float, goal: Vector2, needs: Array) -> Car:
	var car := _pool.acquire()
	var z := road_in()
	var road := Vector2(_layout.spawn_x, z)
	# Round the corner off the road rather than pivot on the spot: a long car's tail would swing across the far lane.
	var into := signf(goal.y - z)
	if into == 0.0:
		into = 1.0
	car.spawn(def, road, [Vector2(turn_x - CORNER, z), Vector2(turn_x, z + into * CORNER)], goal, pay_def, needs)
	car.patience_max = def.patience * (1.0 + unlocked_sum(_state, "patienceBonus") + Perks.here(_state, "patience"))
	car.patience = car.patience_max
	car.wants_detail = _rand.call() < Data.station_def("garage").get("chance", 0.0)
	return car


## A car that wants fuel (first): in at the forecourt entry, to wait for a pump.
func _add_fuel_car(def: Dictionary, needs: Array) -> void:
	var spot := _forecourt.wait_spot()
	_forecourt.line.append(_new_car(def, def, spot.x, spot, needs))


func _add_car(def: Dictionary, pay_def: Dictionary, lane: Station, index: int) -> Car:
	var car := _new_car(def, pay_def, lane.at.x, slot_of(lane, index, _layout), ["wash"])
	lane.queue.insert(index, car)
	for i in lane.queue.size():
		if lane.queue[i] != car:
			lane.queue[i].drive_to(slot_of(lane, i, _layout))
	return car


## Least-busy wash lane this car may use that has room (a VIP may squeeze into a full line, but never onto the road).
func wash_lane_for(def: Dictionary, vip: bool) -> Station:
	var best: Station = null
	var best_load := INF
	for lane: Station in _lanes.call():
		if not Lanes.can_use(def.dirt, vip, lane.kind):
			continue
		var capacity := _capacity(lane)
		var used := lane.queue.size() + ((lane as Tunnel).inside.size() if lane is Tunnel else (1 if lane.customer != null else 0))
		if (not vip and used >= capacity) or lane.queue.size() >= queue_room(lane, _layout):
			continue
		if used / capacity < best_load:
			best = lane
			best_load = used / capacity
	return best


func _capacity(lane: Station) -> float:
	if lane is Tunnel:
		return Tunnel.capacity + Data.station_def("tunnel").get("queueSpots", 0.0)
	return 1.0 + Economy.queue_spots(Data.tuning.cars.queueSpots, Data.upgrades.kinds.get("queue"), _state.level(lane.id + ".queue"))


## The kinds of car coming now: those whose pad is built.
func _available_cars() -> Array:
	var out := []
	for car in Data.cars:
		if car.unlockedBy != null and _state.unlocked.has(car.unlockedBy):
			out.append(car)
	return out


## Valet: when a lane sits idle and another has cars waiting, drive one over.
func _rebalance(dt: float) -> void:
	_valet_timer -= dt
	_valet_call_age += dt
	if _valet_call_age > VALET_CALL_SECONDS:
		valet_call = null
	if _valet_timer > 0.0 or not _state.unlocked.has("valet"):
		return
	_valet_timer = Data.tuning.valet.checkSeconds
	var lanes: Array = _lanes.call()
	var move := Lanes.pick_rebalance(lanes)
	if move.is_empty():
		return
	var car: Car = move.car
	var from: Station = move.from
	var to: Station = move.to
	# It drives across the lot in front of the lanes in between: only while nobody is waiting in them.
	var left := minf(from.at.x, to.at.x)
	var right := maxf(from.at.x, to.at.x)
	for lane: Station in lanes:
		if lane.at.x > left and lane.at.x < right and not lane.queue.is_empty():
			return
	from.queue.pop_front()
	for i in from.queue.size():
		from.queue[i].drive_to(slot_of(from, i, _layout))
	var target := slot_of(to, to.queue.size(), _layout)
	var p := car.position
	# Pull out sideways, then drive along to the other line.
	var z := maxf(p.y, target.y)
	car.follow([Vector2(p.x, z), Vector2(target.x, z), target])
	car.state = Car.ARRIVING
	to.queue.append(car)
	valet_call = p
	_valet_call_age = 0.0


## A car in a rush: dirtier (swamp mud stays swamp mud, so it still goes to the tunnel) and paying more.
static func rushed(def: Dictionary, a_rush: Dictionary) -> Dictionary:
	var out := def.duplicate()
	out.dirt = "swamp" if def.dirt == "swamp" else a_rush.dirt
	out.payMultiplier = def.get("payMultiplier", 1.0) * a_rush.payMultiplier
	return out
