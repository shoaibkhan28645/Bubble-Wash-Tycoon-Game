class_name FarmMachines
extends RefCounted
## The farm's machines (the web game's src/core/farmMachines.ts, without the drawing): the farm pickup, parked on the
## track between the fields, which the farmhand loads as he picks and which takes each full load to the barn doors
## (backing out again, and backing into its spot when it's home); and the feed truck that comes from town when the
## feed store runs low. Both drive as the farm's vans do (FarmTraffic).

enum { PARKED, OUT, UNLOADING, BACK }

## It sets off with this many crates aboard once nobody has loaded it for a while (or with a full bed).
const MIN_LOAD := 4

## The pickup, once it's bought: its driver, its bed and what it's doing.
var pickup: FarmTraffic.Driver = null
var bed: Carrier
var phase := PARKED
## The feed truck's visits.
var fleet: VanFleet
## Behind the parked pickup's tailgate, where it's loaded.
var tailgate: Rect2
var _idle := 0.0
var _timer := 0.0
var _out: Array
var _back: Array
var _visit: Array
var _state: GameState
var _traffic: FarmTraffic
var _barn: BarnStore
var _livestock: Livestock
var _staff: StaffSystem
var _solids: Array[Rect2]


## `solids`: the town's solid ground; where the pickup parks is added to it.
func _init(state: GameState, layout: TownLayout, traffic: FarmTraffic, barn: BarnStore, livestock: Livestock, staff: StaffSystem, solids: Array[Rect2]) -> void:
	_state = state
	_traffic = traffic
	_barn = barn
	_livestock = livestock
	_staff = staff
	_solids = solids
	fleet = VanFleet.new(traffic)
	var spots: Dictionary = layout.raw.machines
	tailgate = Geo.rect_of(spots.pickupBay)
	_out = FarmTraffic.legs_of([{"path": spots.pickupOut}])
	_back = FarmTraffic.legs_of(spots.pickupBack)
	_visit = FarmTraffic.legs_of(spots.feedTruckVisit)
	# Crates left on the old tractor's trailer (a save from before it was retired) go into the barn.
	for good: String in Data.good_ids:
		var left := int(state.supplies.get("trailer." + good, 0))
		if left > 0:
			barn.store(good, left)
		state.supplies.erase("trailer." + good)


## The pickup is parked, to be loaded at its tailgate.
func pickup_waiting() -> bool:
	return pickup != null and phase == PARKED


## A pad was built (or was already built on arrival).
func built(id: String) -> void:
	if id == "pickup" and pickup == null:
		_build_pickup()
	elif id == "feedtruck":
		fleet.add_visit("feedtruck", "fm_feedtruck", _visit)


func _build_pickup() -> void:
	# With the pickup parked by the plots the farmhand never walks to the barn: they pick faster and stack more.
	_staff.bonuses["farmhand"] = Data.tuning.machines.pickup.farmhand
	var size: Vector2 = VanFleet.SIZES.fm_pickup
	pickup = _traffic.add("pickup", size.x, size.y)
	_park()
	# Where it parks is solid (people walk round to its tailgate), lengthwise along the track.
	_solids.append(pickup.footprint())
	bed = Carrier.new(func() -> Vector2: return pickup.position, func() -> int: return int(Data.tuning.machines.pickup.bed))
	for good: String in Data.good_ids:
		for i in int(_state.supplies.get("pickup." + good, 0)):
			bed.push(good)


func _park() -> void:
	var route: Array = _out[0].path
	_traffic.park(pickup, route[0], Geo.heading(route[1] - route[0]))
	phase = PARKED
	_idle = 0.0


## The bed's crates, kept in the save.
func _save_bed(good: String) -> void:
	_state.supplies["pickup." + good] = bed.count(good)


## One frame: the pickup is loaded from `carriers` at its bay and runs to the barn; the feed truck comes and goes.
func update(dt: float, now: float, carriers: Array) -> void:
	if pickup != null:
		_run_pickup(dt, carriers)
	if _state.unlocked.has("feedtruck"):
		_run_feed_truck(now)
	if not fleet.vehicles.is_empty():
		var trip: float = Data.tuning.machines.feedTruck.trip
		fleet.update(dt, func(_id: String) -> float: return feed_trip(now), func(_id: String) -> float: return trip)


func _run_pickup(dt: float, carriers: Array) -> void:
	_idle += dt
	match phase:
		PARKED:
			# Anyone carrying crops behind the tailgate hands them up, one crate at a time.
			for carrier: Carrier in carriers:
				if bed.full():
					break
				if carrier.timer > 0.0 or carrier.stack.is_empty() or not Geo.inside(carrier.position(), tailgate):
					continue
				var good: String = carrier.stack.back()
				carrier.remove(good)
				bed.push(good)
				_save_bed(good)
				carrier.timer = Data.tuning.supplies.handSeconds
				_idle = 0.0
			# Off when it's full (or has a load and nobody's loading it), and the main track's clear.
			if (bed.full() or (bed.stack.size() >= MIN_LOAD and _idle >= Data.tuning.machines.pickup.wait)) and _traffic.clear(pickup, _out):
				_traffic.plan(pickup, _out, 0.0, true)
				phase = OUT
		OUT:
			if _traffic.drive(pickup, dt):
				phase = UNLOADING
				_timer = 0.0
		UNLOADING:
			# Crate by crate in at the barn doors; if the barn's full, it brings the rest back.
			_timer -= dt
			if _timer <= 0.0 and not bed.stack.is_empty() and _barn.has_room():
				_timer = Data.tuning.machines.pickup.unloadSeconds
				var good: String = bed.stack.back()
				bed.remove(good)
				_save_bed(good)
				_barn.store(good, 1)
			# Backs out of the barn's track, drives up the main track and backs into its spot: once the main track's
			# clear (it waits at the barn doors, out of the way).
			if (bed.stack.is_empty() or not _barn.has_room()) and _traffic.clear(pickup, _back):
				_traffic.plan(pickup, _back, 0.0, true)
				phase = BACK
		BACK:
			if _traffic.drive(pickup, dt):
				_park()
	bed.update(dt)


## How far through its visit the feed truck is (0..1), or -1 when it isn't on one.
func feed_trip(now: float) -> float:
	if not _state.plots.has("feedtruck.left") or not _state.plots.has("feedtruck.back"):
		return -1.0
	var left: float = _state.plots["feedtruck.left"]
	return minf(1.0, (now - left) / maxf(1.0, _state.plots["feedtruck.back"] - left))


## The feed truck: a visit from town whenever the feed store runs low.
func _run_feed_truck(now: float) -> void:
	var rules: Dictionary = Data.tuning.machines.feedTruck
	if feed_trip(now) >= 0.0:
		if now < _state.plots["feedtruck.back"]:
			return
		# Home again: the feed went into the store at the stop.
		_state.supplies[Livestock.FEED] = minf(Data.tuning.feed.cap, _livestock.feed() + rules.feed)
		_state.plots.erase("feedtruck.left")
		_state.plots.erase("feedtruck.back")
		return
	if _livestock.hungry():
		_state.plots["feedtruck.left"] = now
		_state.plots["feedtruck.back"] = now + rules.trip * 1000.0
