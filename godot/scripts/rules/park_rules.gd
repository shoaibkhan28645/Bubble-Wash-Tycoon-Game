class_name ParkRules
extends TownRules
## A theme park's own rules (Starlight Fun Park): no cars and no crops. Visitors come along the pavement and buy a
## ticket at the booth (the hero sells them, later the ticket seller), then go round the rides and stalls on their wish
## lists. A ride fills seat by seat and goes round when it's full, or when the hero (later its operator) pulls its
## lever: a full ride pays a bonus, and a lever pulled the moment the last seat fills is a perfect launch, with a tip.
## The web game's src/core/parkGame.ts; what's only there to see (the marquee lights, the rockets, the parade's people)
## is the scene's (ParkView).

## Upgrade pads appear once the candy floss cart is built (one thing at a time); the newcomer's pointing hand helps until
## the ticket booth has a seller.
const UPGRADES_AFTER := "cart"
const GUIDE_UNTIL := "seller"
## Standing this close to a ride's lever spot is standing on it.
const LEVER_REACH := 0.6
## A perfect-launch rush job comes for a ride with this share of a load on it or in line.
const PERFECT_JOB_LOAD := 0.75
## Visitors walk round what's built, this far clear; and a metre across the grass is worth this many along a path: they
## keep to the paths, and step off near where they're going.
const NAV_RADIUS := 0.35
const OFF_PATH := 2.5
## Half the width of a tree's trunk (at its size 1), a lamp post's foot, a bin and a flower bed, solid; and of the box a
## lever stands in, this far from where the hero stands to pull it.
const TRUNK := 0.32
const LAMP_POST := 0.16
const BIN := 0.32
const FLOWER_BED := 1.0
const LEVER_BOX := Vector2(0.32, 0.3)
const LEVER_AWAY := 0.65
## The hero picks up litter this close (like cash); the janitor sweeps it up from this close, for this long.
const LITTER_REACH := 0.8
const SWEEP_REACH := 0.6
const SWEEP_SECONDS := 1.1
## Which zones' rides each operator launches (rides.json `zone`).
const OPERATOR_ZONES := {"operator": ["kiddie", "midway"], "boats": ["lakeside"], "crew": ["thrill"]}
## Sounds are full within this far of the hero (metres) and die away over the next stretch; fireworks carry further.
const HEAR_NEAR := 10.0
const HEAR_FADE := 28.0
const BANG_NEAR := 24.0
const BANG_FADE := 50.0
## A broken-down ride puffs smoke this often (seconds); the Visitor of the Day and the festival are looked for this often.
const SMOKE_SECONDS := 0.45
const VIP_CHECK_SECONDS := 5.0
const FESTIVAL_CHECK_SECONDS := 20.0
## The fireworks go off once it's this dark; and a night ride pays more from here.
const SHOW_DARK := 0.6
const NIGHT_DARK := 0.5
## What each stall hands over (held while walking away), and its icon; the supplies' icons.
const STALL_GOODS := {"cart": {"tool": "floss", "icon": "🍭"}, "ringtoss": {"tool": "plush", "icon": "🧸"}, "burger": {"tool": "burger", "icon": "🍔"}, "giftshop": {"tool": "balloon", "icon": "🎈"}}
const SUPPLY_ICONS := {"sugar": "🍬", "buns": "🥯", "prizes": "🎁"}

var crowd: ParkCrowd
var park_supplies: ParkSupplies
var litter := Litter.new()
## How each ride's seats move, by its id.
var motions := {}
## The delivery truck, the tour bus and the school bus.
var truck: ParkVehicle
var bus: ParkVehicle
var school_bus: ParkVehicle
## How far into the evening it is (0 by day, 1 at night), how much of a storm there is to see (0..1).
var evening := 0.0
var storm_mix := 0.0
var storm_left := 0.0
## The park's own clock, once the lights are up: day, then evening, then day again.
var day_time := 0.0
## A festival weekend (Saturday or Sunday, once the park has its lights): double fireworks, a parade, more visitors.
var festival := false
## The dev flag that starts one now; and a parade is due (the scene starts it and clears this).
var festival_forced := false
var parade_due := false
## The fireworks show is on; the park is spotless.
var show_on := false
var spotless := false
## The school trip in the park: {"left", "rides", "goal"}, or {}.
var trip := {}
## Whose wishes are over their head: [{"visitor", "left"}] (the Visitor of the Day's, INF).
var bubbles: Array[Dictionary] = []
## Who's given up where (the tests look): a window's line, a ride's, or "idle" (every line they wanted full).
var gave_up := {}
var _nav: NavGrid = null
var _nav_solids := -1
var _spotless_for := 0.0
var _sweeping := {}
var _mascot_line: Variant = null
var _photo_in: float
var _wave_in := 0.0
var _smoke_in := 0.0
var _truck_in: float
var _bus_in: float
var _school_in: float
var _vip_in: float
var _festival_in := 0.0
var _parade_in: float
var _rules: Dictionary = Data.tuning.park


func _kind() -> String:
	return "park"


func _flag(name: String) -> String:
	return name + ":" + state.current_town


func _sum(effect: String) -> float:
	return Arrivals.unlocked_sum(state, effect)


func _built(effect: String) -> bool:
	return state.unlocked.any(func(id: String) -> bool: return Data.pad_by_id(id).get("effects", {}).has(effect))


func _count(key: String, n := 1) -> void:
	state.counts[key] = state.counts.get(key, 0) + n


## The park takes far more a ride than a car wash: its piles hold more before the cashier comes.
func _cash_tuning() -> Dictionary:
	return Data.tuning.cash.merged({"pileCap": Data.tuning.park.pileCap}, true)


func _make_town() -> void:
	# A ride's (or the gate's) quality upgrade became its ticket price: an older save's levels move across.
	for pad: Dictionary in Data.pads:
		if pad.id != "booth" and not pad.get("effects", {}).has("ride"):
			continue
		var old: float = state.levels.get(pad.id + ".quality", 0)
		if old > 0:
			state.levels[pad.id + ".price"] = maxf(old, state.levels.get(pad.id + ".price", 0))
			state.levels.erase(pad.id + ".quality")
	# The ticket booth and the carousel come with the park: they're there the moment the hero arrives.
	for pad: Dictionary in Data.pads:
		if pad.cost == 0 and not state.unlocked.has(pad.id):
			state.unlocked.append(pad.id)
	_photo_in = _rules.mascot.photoSeconds
	_truck_in = _rules.supplies.truckSeconds / 2.0
	_bus_in = _rules.bus.seconds / 3.0
	_school_in = _rules.school.firstSeconds
	_vip_in = _rules.vip.afterSeconds
	_parade_in = _rules.festival.firstParadeSeconds
	staff = StaffSystem.new(layout, state, cash)
	park_supplies = ParkSupplies.new(state)
	# With fireworks, half as many visitors again come for the evening show; the Hot-Air Balloon brings more too.
	crowd = ParkCrowd.new(layout, state,
		func() -> float: return _sum("arrivalBonus") + (_rules.fireworks.crowd * evening if _built("fireworks") else 0.0) + (_rules.festival.crowd if festival else 0.0) + Perks.here(state, "eveningArrivals") * evening,
		func() -> float: return _sum("patienceBonus") - litter.patience_penalty() + Perks.here(state, "patience"),
		_way, _rand)
	crowd.on_served = _on_served
	crowd.on_gave_up = _on_gave_up
	crowd.on_launch = _on_launch
	crowd.on_perfect_day = _on_perfect_day
	crowd.on_broken = _on_broken
	crowd.on_fixed = _on_fixed
	crowd.on_serviced = _on_serviced
	crowd.on_wishes = _show_wishes
	crowd.on_litter = func(at: Vector2, _visitor: ParkCrowd.Visitor) -> void:
		# The Light-up Fountain: visitors drop less litter.
		if _rand.call() >= Perks.here(state, "litterDrop"):
			litter.drop(at, _built("bins"))
	crowd.stocked = park_supplies.has_stock
	# A worn ride breaks down only once the park's got going, and one at a time.
	crowd.can_break = func(_ride: ParkRide) -> bool: return state.counts.get("riders", 0) >= _rules.rides.breakAfterRiders and not crowd.rides.any(func(r: ParkRide) -> bool: return r.broken)
	crowd.served = func(counter: WalkUps.Counter) -> bool: return _work(counter).rate > 0.0
	staff.carry_plans = {"snackrunner": _plan_snack_runner}
	# One operator a zone, walking from lever to lever: the ride operator in Kiddie Corner and the Midway, the dock hand
	# at Lakeside (the boats and the sky swings), the coaster crew in the Thrill Zone.
	staff.walk_plans = {
		"operator": func(_at: Vector2) -> Variant: return _lever_in(OPERATOR_ZONES.operator),
		"crew": func(_at: Vector2) -> Variant: return _lever_or(OPERATOR_ZONES.crew, "coaster"),
		"boats": func(_at: Vector2) -> Variant: return _lever_or(OPERATOR_ZONES.boats, "boats"),
		"mascot": _plan_mascot,
		"mechanic": _plan_mechanic,
		"janitor": func(at: Vector2) -> Variant: return _sweeping.at if not _sweeping.is_empty() else litter.nearest(at).get("at"),
	}
	var stop: Dictionary = layout.raw.busStop
	truck = ParkVehicle.new("pk_truck", layout.raw.shed.truckIn, layout.raw.shed.truckOut, _on_truck, true)
	bus = ParkVehicle.new("pk_bus", stop.busIn, stop.busOut, _on_bus)
	school_bus = ParkVehicle.new("pk_schoolbus", stop.busIn, stop.busOut, _on_school_bus)
	# What stands in the park from the start: the gate's posts, the flower beds, the trees and the lamps.
	_wall_off("gate", Vector2((layout.raw.gate.minX + layout.raw.gate.maxX) / 2.0, layout.raw.hedgeZ))
	for bed: Dictionary in layout.raw.flowerBeds:
		solids.append(_around(Geo.point(bed), Vector2(FLOWER_BED, FLOWER_BED)))
	for tree: Dictionary in layout.raw.trees:
		solids.append(_around(Geo.point(tree), Vector2.ONE * TRUNK * tree.get("size", 1.0)))
	for lamp: Dictionary in layout.raw.lamps:
		solids.append(_around(Geo.point(lamp), Vector2(LAMP_POST, LAMP_POST)))


func _open_town() -> void:
	boosts.broken = broken_rides
	boosts.fix_all = fix_all
	if not state.has_flag(_flag("served")):
		crowd.park_first()


func prizes_found() -> int:
	return Prizes.shelf(state).size() if state.unlocked.has("ringtoss") else -1


func chips() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ride in crowd.rides:
		var left := crowd.opening_left(ride.id)
		if left > 0.0:
			out.append({"icon": "🎉", "text": Words.t("openingChip", {"name": ride.def.name, "time": Words.clock(left)}), "tone": "party"})
			break
	if spotless:
		out.append({"icon": "✨", "text": Words.t("spotlessChip", {"percent": roundi(_rules.spotless.bonus * 100.0)}), "tone": "good"})
	if not trip.is_empty():
		out.append({"icon": "🚌", "text": Words.t("tripChip", {"rides": int(trip.rides), "goal": int(trip.goal), "time": Words.clock(trip.left)}), "tone": "trip"})
	if festival:
		out.append({"icon": "🎉", "text": Words.t("festivalChip"), "tone": "party"})
	return out


func _arrivals() -> Variant:
	return crowd


func _upgrades_after() -> String:
	return UPGRADES_AFTER


func _ended_flag() -> String:
	return _flag("ended")


func _set_boost(multiplier: float) -> void:
	crowd.boost = multiplier


## Not while the hero's the only one at the counter (the tutorial, till the ticket seller's hired): a job then leaves
## the line to give up.
func _jobs_allowed() -> bool:
	return state.unlocked.has(GUIDE_UNTIL)


## Never while a school trip is on.
func _jobs_blocked() -> bool:
	return not trip.is_empty()


## A perfect launch: on a ride that's working and busy, with most of a load on it or in line (the hero on its lever holds
## it for the rest).
func _job_usable(def: Dictionary, spot: Dictionary) -> bool:
	if def.pattern != "signal":
		return true
	var ride := crowd.ride(spot.get("id", ""))
	if ride == null or ride.broken or ride.paused:
		return false
	var taken := ride.seats.reduce(func(n: int, v: Variant) -> int: return n + (1 if v != null else 0), 0) as int
	return taken + ride.line.size() >= ceili(ride.seats.size() * PERFECT_JOB_LOAD)


## What the hero puts down goes back in the shed.
func put_down() -> void:
	var items := hero_carry.clear()
	if items.is_empty():
		return
	for item: String in items:
		park_supplies.put_back(item)
	fx.burst("smoke", Vector3(hero.position.x, 1.3, hero.position.y), 8, 1.6, 0.5)
	fx.sound("drop")


static func _around(at: Vector2, half: Vector2) -> Rect2:
	return Rect2(at - half, half * 2.0)


## What's solid about a building standing at `at` (park.json `solids`: the web game's PARK_SOLIDS).
func _wall_off(id: String, at: Vector2) -> void:
	for box in _boxes(id, at):
		solids.append(box)


static func _boxes(id: String, at: Vector2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for b: Array in Data.park().solids.get(id, []):
		var middle := at + Vector2(b[2] if b.size() > 2 else 0.0, b[3] if b.size() > 3 else 0.0)
		out.append(_around(middle, Vector2(b[0], b[1])))
	return out


## Visitors find their way round what's built (the grid is made again when something new goes up).
func _way(from: Vector2, to: Vector2) -> Array[Vector2]:
	if _nav == null or _nav_solids != solids.size():
		var solid: Array[Rect2] = []
		solid.append_array(solids)
		solid.append_array(_fixed)
		var paved: Array[Rect2] = []
		paved.assign(layout.raw.paths.map(func(r: Dictionary) -> Rect2: return Geo.rect_of(r)))
		paved.append(Geo.rect_of(layout.raw.plaza))
		_nav = NavGrid.new(layout.walk, solid, NAV_RADIUS, paved, OFF_PATH)
		_nav_solids = solids.size()
	return _nav.find_path(from, to)


func _add_built(id: String, animate: bool) -> void:
	super(id, animate)
	if animate and crowd.ride(id) != null:
		crowd.open_ride(id)
	# Bought standing on its pad, in the middle of where it goes up: the hero steps out of it (a stall's counter and
	# walls would otherwise shut them in, its side doors too narrow to squeeze through).
	var at: Variant = layout.build_at.get(id, layout.pads.get(id))
	if not animate or at == null:
		return
	var footprint := Rect2()
	for box in _boxes(id, at):
		footprint = box if footprint.size == Vector2.ZERO else footprint.merge(box)
	if footprint.size != Vector2.ZERO:
		var solid: Array[Rect2] = []
		solid.append_array(solids)
		solid.append_array(_fixed)
		hero.position = Geo.step_out_of(hero.position, Data.tuning.player.radius, footprint, solid, layout.walk)


func _add_here(id: String) -> void:
	var effects: Dictionary = Data.pad_by_id(id).get("effects", {})
	if effects.has("ride"):
		_add_ride(id, effects.ride)
	else:
		var at: Variant = layout.build_at.get(id, layout.pads.get(id))
		if at != null:
			_wall_off(id, at)
	if effects.has("counter"):
		crowd.add_counter(id, effects.counter)
		if ParkSupplies.STALL_SUPPLY.has(effects.counter):
			park_supplies.fill_stall(crowd.counter(id))
	if effects.has("supplies"):
		park_supplies.open_shed(stalls())
	if effects.has("bins"):
		for bin: Dictionary in layout.raw.bins:
			solids.append(_around(Geo.point(bin), Vector2(BIN, BIN)))
	if layout.raw.benches.has(id):
		crowd.add_benches(id)
	staff.hire(id)


func _add_ride(id: String, kind: String) -> void:
	var ride := crowd.add_ride(id, kind)
	if ride == null:
		return
	motions[id] = RideMotion.new(ride)
	ride.wear = state.supplies.get("wear." + id, 0.0)
	ride.broken = state.supplies.get("broken." + id, 0.0) > 0.0
	ride.bonus_runs = int(state.supplies.get("serviced." + id, 0.0))
	_wall_off(id, ride.at)
	# (The coaster's and the flume's legs.)
	for box: Array in Data.park().tracks.get(id, {}).get("solids", []):
		solids.append(Geo.rect(box[0], box[1], box[2], box[3]))
	solids.append(_around(lever_box(ride), LEVER_BOX))


## Where a ride's lever stands: a step from where the hero stands to pull it, towards the ride.
static func lever_box(ride: ParkRide) -> Vector2:
	var way := Geo.heading(ride.at - ride.lever_at)
	return ride.lever_at + Vector2(sin(way), cos(way)) * LEVER_AWAY


## The stalls that use supplies.
func stalls() -> Array[WalkUps.Counter]:
	return crowd.counters.filter(func(c: WalkUps.Counter) -> bool: return ParkSupplies.STALL_SUPPLY.has(c.kind))


## How loud a sound at `at` is to the hero (1 close by, 0 far off).
func hearing(at: Vector2, near := HEAR_NEAR, fade := HEAR_FADE) -> float:
	return clampf(1.0 - (at.distance_to(hero.position) - near) / fade, 0.0, 1.0)


## Over a ride, `height` up: where its sign, and what's said about it, floats.
static func over_ride(ride: ParkRide, height: float) -> Vector3:
	var at := ride.steps if ride.def.get("sign", "") == "steps" else ride.at
	return Vector3(at.x, height, at.y)


func _level(key: String) -> float:
	return state.level(key)


func _factor(kind: String, key: String) -> float:
	return Economy.level_factor(Data.upgrades.kinds[kind], state.level(key))


# --- A frame ------------------------------------------------------------------------------------------------------


func _work_town(dt: float) -> void:
	var stations: Array[Station] = []
	stations.assign(crowd.counters)
	staff.update(dt, stations, null, solids, func(s: Station) -> bool: return Geo.inside(hero.position, s.zone), null, car_rects)
	for ride in crowd.rides:
		ride.time_scale = _factor("speed", ride.id + ".speed")
		ride.wear_scale = _factor("sturdy", ride.id + ".sturdy")
		ride.wait_scale = _factor("launch", operator_of(ride) + ".launch")
		ride.set_seats(int(ride.def.seats) + int(_level(ride.id + ".seats")))
	var serving := crowd.update(dt, _work, _lever)
	# Fixing a broken-down ride at its lever: the hero gets busy with their hands, and sparks fly.
	hero.scrubbing = serving or crowd.rides.any(func(r: ParkRide) -> bool: return (r.broken or r.servicing()) and _near(hero.position, r.lever_at))
	_smoke(dt)
	_mechanic_works()
	_janitor_sweeps()
	_pick_up_litter()
	# Supplies: picked up at the shed's door, handed over behind the stalls.
	hero_carry.update(dt)
	var carriers: Array = [hero_carry]
	carriers.append_array(staff.carriers())
	park_supplies.update(carriers, stalls(), Geo.rect_of(layout.raw.shed.door), func(carrier: Carrier) -> void:
		if carrier == hero_carry:
			fx.sound("chip"),
		func(carrier: Carrier, _stall: WalkUps.Counter) -> void:
			if carrier == hero_carry:
				flag(_flag("stocked"))
				fx.sound("pop"))
	_truck_in -= dt
	if _truck_in <= 0.0:
		_truck_in = _rules.supplies.truckSeconds
		if park_supplies.wants_truck():
			truck.send()
	truck.update(dt)
	for ride in crowd.rides:
		motions[ride.id].update(dt)
		state.supplies["wear." + ride.id] = ride.wear
		state.supplies["broken." + ride.id] = 1.0 if ride.broken else 0.0
		state.supplies["serviced." + ride.id] = float(ride.bonus_runs)
	_day_and_storm(dt)
	_look_for_vip(dt)
	_update_bubbles(dt)
	_look_for_litter(dt)
	# The fireworks show over the lake, every evening once there's a barge.
	var show := _built("fireworks") and evening > SHOW_DARK
	if show and not show_on:
		_count("shows")
	show_on = show
	_buses(dt)
	_school_trip(dt)
	_festival(dt)
	_mascot(dt)


static func _near(p: Variant, q: Vector2, reach := LEVER_REACH) -> bool:
	return p != null and (p as Vector2).distance_to(q) <= reach


## Where a member of staff is, or null.
func _staff_at(role: String) -> Variant:
	var helper := staff.helper_of(role)
	return helper.position if helper != null else null


## How hard each counter is worked this frame: the hero behind it, or a worker (the faster counts), sped up by its
## upgrade.
func _work(counter: WalkUps.Counter) -> Dictionary:
	var by_staff := staff.rate_for(counter)
	var by_player := Perks.boost_here(state, "handWork") if Geo.inside(hero.position, counter.zone) else 0.0
	return {"rate": maxf(by_staff, by_player) / _factor("speed", counter.id + ".speed"), "by_player": by_player > 0.0 and by_player >= by_staff}


## Who's at a ride's lever. The hero on it takes it over: the operator leaves the launching to them.
func _lever(ride: ParkRide) -> Dictionary:
	var at_it := _near(hero.position, ride.lever_at)
	var by_staff := false
	if not at_it:
		for role: String in OPERATOR_ZONES:
			by_staff = by_staff or (OPERATOR_ZONES[role].has(ride.def.zone) and _near(_staff_at(role), ride.lever_at))
	var job := jobs.active() if jobs != null else null
	return {
		"hero": at_it,
		"staff": by_staff,
		"mechanic": _near(_staff_at("mechanic"), ride.lever_at),
		# Out for a perfect launch on this ride (a rush job): stepping on waits for a full load.
		"wait_full": at_it and job != null and job.def.pattern == "signal" and job.from.get("id", "") == ride.id,
	}


## Who operates a ride: the ride operator, the dock hand or the coaster crew (by its zone); and whether they're hired.
static func operator_of(ride: ParkRide) -> String:
	for role: String in OPERATOR_ZONES:
		if OPERATOR_ZONES[role].has(ride.def.zone):
			return role
	return "operator"


func has_operator(ride: ParkRide) -> bool:
	return state.unlocked.has(operator_of(ride))


## A broken ride smokes; whoever's fixing or servicing one makes sparks.
func _smoke(dt: float) -> void:
	_smoke_in -= dt
	if _smoke_in > 0.0:
		return
	_smoke_in = SMOKE_SECONDS
	for ride in crowd.rides:
		var by_lever := Vector3(ride.lever_at.x, 1.0, ride.lever_at.y)
		if ride.servicing():
			fx.burst("sparkle", by_lever, 5, 3.0, 0.4)
		if not ride.broken:
			continue
		fx.burst("smoke", Vector3(ride.at.x, 2.6, ride.at.y), 2, 1.2, 0.4)
		if _near(hero.position, ride.lever_at) or _near(_staff_at("mechanic"), ride.lever_at):
			fx.burst("sparkle", by_lever, 6, 3.0, 0.4)


## The mechanic at work on a ride, wrench in hand.
func _mechanic_works() -> void:
	var at: Variant = _staff_at("mechanic")
	if at == null or staff.is_acting("mechanic"):
		return
	for ride in crowd.rides:
		if (ride.broken or ride.servicing()) and _near(at, ride.lever_at):
			staff.act("mechanic", 0.4, ride.at)
			return


## The janitor sweeps up the litter they've walked to.
func _janitor_sweeps() -> void:
	if not _sweeping.is_empty() and not staff.is_acting("janitor"):
		litter.pieces.erase(_sweeping)
		fx.burst("smoke", Vector3(_sweeping.at.x, 0.3, _sweeping.at.y), 3, 1.0, 0.2)
		_sweeping = {}
	var at: Variant = _staff_at("janitor")
	if at == null or not _sweeping.is_empty():
		return
	var piece := litter.nearest(at)
	if not piece.is_empty() and _near(at, piece.at, SWEEP_REACH):
		_sweeping = piece
		piece.taken = true
		staff.act("janitor", SWEEP_SECONDS, piece.at)


## The hero picks up litter by walking over it (the Confetti trail, from further away).
func _pick_up_litter() -> void:
	for piece in litter.pick_up(hero.position, maxf(LITTER_REACH, Perks.here(state, "litter"))):
		if not _sweeping.is_empty() and piece.id == _sweeping.id:
			_sweeping = {}
		fx.burst("sparkle", Vector3(piece.at.x, 0.4, piece.at.y), 5, 2.0, 0.4)
		_count("litter")
		count_mission("litter")
		fx.sound("pop")


## The day turns to evening and back, once the lights are up; the storm comes with the haunted house, once.
func _day_and_storm(dt: float) -> void:
	var lights := _built("evenings")
	if lights:
		day_time += dt
	if state.unlocked.has("haunted") and not state.has_flag(_flag("storm")):
		flag(_flag("storm"))
		storm_left = _rules.storm.seconds
	storm_left = maxf(0.0, storm_left - dt)
	crowd.storm = storm_left > 0.0
	storm_mix += ((1.0 if crowd.storm else 0.0) - storm_mix) * minf(1.0, dt * 0.6)
	evening = ParkCrowd.evening_at(day_time, _rules.evening) if lights else 0.0


## The Visitor of the Day: once a day, once the park has enough to show them.
func _look_for_vip(dt: float) -> void:
	_vip_in -= dt
	if _vip_in > 0.0:
		return
	_vip_in = VIP_CHECK_SECONDS
	var today_number := float(Daily.local_date(WallClock.now_ms()).replace("-", ""))
	if state.supplies.get("vip.day", 0.0) == today_number or crowd.rides.size() + crowd.counters.size() - 1 < _rules.vip.attractions:
		return
	var vip := crowd.spawn_vip()
	if vip == null:
		return
	_show_wishes(vip)
	state.supplies["vip.day"] = today_number
	toasts.append("⭐ " + Words.t("vipArrived"))
	fx.sound("vip")


## Wish bubbles: what each visitor wants, over their head for a moment once they have a ticket (the Visitor of the Day's
## all day).
func _show_wishes(visitor: ParkCrowd.Visitor) -> void:
	if not bubbles.any(func(b: Dictionary) -> bool: return b.visitor == visitor):
		bubbles.append({"visitor": visitor, "left": INF if visitor.vip else float(_rules.wishBubbleSeconds)})


func _update_bubbles(dt: float) -> void:
	for b in bubbles:
		b.left -= dt
	bubbles = bubbles.filter(func(b: Dictionary) -> bool: return b.left > 0.0 and not b.visitor.gone)


## A wish's icon: the ride's, or what the stall hands over.
func wish_icon(id: String) -> String:
	var ride := crowd.ride(id)
	if ride != null:
		return ride.def.icon
	var counter := crowd.counter(id)
	return STALL_GOODS.get(counter.kind, {}).get("icon", "") if counter != null else ""


## Spotless: no litter on the ground for a while, with a crowd in (once there's a snack to drop a wrapper from) pays a
## little more until the next wrapper drops.
func _look_for_litter(dt: float) -> void:
	var clean: bool = litter.pieces.is_empty() and crowd.visitors.size() >= _rules.spotless.minVisitors and state.unlocked.has("cart")
	_spotless_for = _spotless_for + dt if clean else 0.0
	var now_spotless: bool = _spotless_for >= _rules.spotless.seconds
	if now_spotless and not spotless:
		var at := hero.position
		fx.floater("✨ " + Words.t("spotless"), Vector3(at.x, 2.6, at.y), "star")
		fx.burst("sparkle", Vector3(at.x, 1.6, at.y), 16, 3.0, 1.0)
		fx.sound("sparkle")
		_count("spotless")
	spotless = now_spotless


## The tour bus and the school bus (never both at the stop), once there's a stop.
func _buses(dt: float) -> void:
	if _built("bus"):
		_bus_in -= dt
		if _bus_in <= 0.0 and not school_bus.busy:
			_bus_in = _rules.bus.seconds
			bus.send()
		_school_in -= dt
		if _school_in <= 0.0 and trip.is_empty() and not bus.busy:
			_school_in = _rules.school.everySeconds
			school_bus.send()
	bus.update(dt)
	school_bus.update(dt)


func _on_bus() -> void:
	var at := Geo.point(layout.raw.busStop.stop)
	var riders: Array = _rules.bus.riders
	var n := crowd.spawn_group(at, int(Geo.js_round(Economy.between(riders, _rand))))
	if n > 0:
		fx.floater("🚌 +%d" % n, Vector3(at.x, 2.6, at.y), "star")


## A school trip: a class, and enough rides in time earns a reward.
func _on_school_bus() -> void:
	var at := Geo.point(layout.raw.busStop.stop)
	var kids := crowd.spawn_trip(at, int(_rules.school.children))
	if kids.is_empty():
		return
	trip = {"left": float(_rules.school.seconds), "rides": 0, "goal": kids.size() * int(_rules.school.ridesPerChild)}
	fx.floater("🎒 +%d" % kids.size(), Vector3(at.x, 2.6, at.y), "star")
	toasts.append("🚌 " + Words.t("tripArrived", {"goal": trip.goal, "minutes": Geo.js_round(_rules.school.seconds / 60.0)}))
	fx.sound("vip")


## The delivery truck brings the shed a load when it's running low.
func _on_truck() -> void:
	var boxes := park_supplies.deliver()
	var door := Geo.rect_of(layout.raw.shed.door).get_center()
	if boxes > 0:
		fx.floater("📦 +%d" % boxes, Vector3(door.x, 2.4, door.y), "star")


## The school trip's countdown: the class's rides, against the clock.
func _school_trip(dt: float) -> void:
	if trip.is_empty():
		return
	trip.left -= dt
	if trip.rides >= trip.goal:
		var reward := maxf(_rules.school.minCash, Geo.js_round(state.auto_rate * _rules.school.minutesOfIncome))
		cash.add("booth", reward)
		state.gems += int(_rules.school.gems)
		var at := hero.position
		fx.floater("🎒 %s +%s +%d💎" % [Words.t("tripDone"), Economy.format_cash(reward), int(_rules.school.gems)], Vector3(at.x, 3.0, at.y), "tip")
		fx.burst("confetti", Vector3(at.x, 2.2, at.y), 40, 5.0, 1.0)
		fx.sound("reward")
		_count("trips")
		_on_paid(reward, 0.0, false, true)
		trip = {}
	elif trip.left <= 0.0:
		toasts.append("🚌 " + Words.t("tripOver", {"rides": trip.rides, "goal": trip.goal}))
		trip = {}


## A festival weekend: Saturdays and Sundays, once the park has its lights.
func _festival(dt: float) -> void:
	_festival_in -= dt
	if _festival_in <= 0.0:
		_festival_in = FESTIVAL_CHECK_SECONDS
		var date := Time.get_datetime_dict_from_datetime_string(Daily.local_date(WallClock.now_ms()), true)
		var on: bool = ((date.weekday == Time.WEEKDAY_SATURDAY or date.weekday == Time.WEEKDAY_SUNDAY) and _built("evenings")) or festival_forced
		if on and not festival:
			toasts.append("🎉 " + Words.t("festivalOn"))
			fx.sound("mission")
		festival = on
	if festival:
		_parade_in -= dt
		if _parade_in <= 0.0:
			_parade_in = _rules.festival.paradeSeconds
			parade_due = true


## Starry the mascot: cheers up the line they're by (waving now and then), and poses for photos.
func _mascot(dt: float) -> void:
	var at: Variant = _staff_at("mascot")
	var by_line: bool = at != null and _mascot_line != null and (at as Vector2).distance_to(_mascot_line + Vector2(1.3, 0.6)) < 0.8
	crowd.calm = at if by_line else null
	if not by_line:
		return
	_wave_in -= dt
	_photo_in -= dt
	if _wave_in <= 0.0:
		_wave_in = _rules.mascot.waveSeconds
		staff.helper_of("mascot").waves += 1
	if _photo_in > 0.0:
		return
	_photo_in = _rules.mascot.photoSeconds
	var pile := ""
	for ride in crowd.rides:
		if pile == "" and ride.queue.has(_mascot_line):
			pile = ride.id
	for counter in crowd.counters:
		if pile == "" and counter.spots.has(_mascot_line):
			pile = counter.id
	if pile == "":
		return
	var tip: float = _rules.mascot.photoTip
	cash.add(pile, tip)
	fx.floater("📸 +%s" % Economy.format_cash(tip), Vector3(at.x, 2.6, at.y), "tip")
	fx.burst("sparkle", Vector3(at.x, 1.6, at.y), 8, 3.0, 0.5)


# --- What the park's work brings ----------------------------------------------------------------------------------


## What a ride's ticket (or a stall's sale) is worth, with its ticket price or quality upgrades.
func _quality(id: String) -> float:
	return _factor("quality", id + ".quality") * _factor("price", id + ".price")


func _pay_bonus() -> float:
	return 1.0 + _sum("payBonus") + (_rules.spotless.bonus if spotless else 0.0)


func _on_paid(amount: float, _tip: float, automated: bool, bonus := false) -> void:
	count_mission("earn", amount)
	count_mission("parkEarn", amount)
	var kind := "bonus" if bonus else "staff" if automated else "hand"
	takings[kind] = takings.get(kind, 0.0) + amount
	if automated:
		paid_by_staff += 1
	else:
		paid_by_hand += 1
	# The town's steady staff takings: what it earns while the hero is elsewhere (one-offs left out).
	if automated and not bonus:
		income.add(clock, amount)


func _on_served(visitor: ParkCrowd.Visitor, counter: WalkUps.Counter) -> void:
	var ticket := counter == crowd.booth()
	var base: float = visitor.base_pay if ticket else float(_rules.stalls.get(counter.kind, 0.0))
	var goods: Dictionary = STALL_GOODS.get(counter.kind, {})
	if not ticket:
		park_supplies.use(counter)
	# In a storm the stalls do a roaring trade (the booth doesn't: nobody comes to a park in the rain for its own sake).
	var storm: float = _rules.storm.pay if crowd.storm and not ticket else 1.0
	# Litter lying about near it puts people off a little.
	var mess := litter.mess_at(counter.at)
	var pay := Geo.js_round(base * _quality(counter.id) * _pay_bonus() * storm * (1.0 - mess) * crowd.rush.get("payMultiplier", 1.0))
	if counter.kind == "ringtoss":
		_count("prizes")
		count_mission("prize")
		# Now and then the prize is a plush the shelf hasn't got yet.
		var plush := Prizes.win(state, _rand)
		if not plush.is_empty():
			_count("shelf")
			fx.floater("%s %s" % [plush.icon, Words.t("newPlush", {"found": Prizes.shelf(state).size(), "all": Prizes.PLUSH.size()})], Vector3(counter.at.x, 3.2, counter.at.y), "star")
			fx.burst("confetti", Vector3(counter.at.x, 2.4, counter.at.y), 24, 4.0, 0.8)
			fx.sound("reward")
			save_asked = true
	# A bigger tip from a visitor the hero (or the staff) served, with the right perk.
	var tip := Geo.js_round(Economy.tip_for(pay, visitor.patience / visitor.patience_max, Data.tuning.customers) * Perks.boost_here(state, "tips" if visitor.manual else "staffTips"))
	cash.add(counter.id, pay + tip)
	visitor.spent += pay + tip
	var at: Vector2 = layout.piles.get(counter.id, counter.at)
	fx.floater("+%s %s%s" % [Economy.format_cash(pay), "🎟️" if ticket else goods.get("icon", ""), " 🗑️" if mess > 0.0 else ""], Vector3(at.x, 1.2, at.y), "cash")
	if tip > 0.0:
		fx.floater("+%s tip" % Economy.format_cash(tip), Vector3(at.x + 0.6, 1.9, at.y), "tip")
	state.stars = Economy.next_stars(state.stars, "happy" if tip > 0.0 else "okay", Data.tuning.stars)
	if visitor.manual:
		flag(_flag("served"))
	fx.sound("ching")
	_on_paid(pay + tip, tip, not visitor.manual)


func _on_gave_up(visitor: ParkCrowd.Visitor, where: String) -> void:
	suggestions.lost_customer()
	gave_up[where] = gave_up.get(where, 0) + 1
	state.stars = Economy.next_stars(state.stars, "angry", Data.tuning.stars)
	fx.floater("💔" if visitor.vip else "😠", Vector3(visitor.at.x, 2.2, visitor.at.y), "star")
	if visitor.vip:
		toasts.append("💔 " + Words.t("vipGaveUp"))
	fx.sound("pop")


func _on_launch(ride: ParkRide, launch: Dictionary) -> void:
	var rules: Dictionary = _rules.rides
	var storm: float = _rules.storm.pay if crowd.storm and ride.def.get("indoor", false) else 1.0
	var night: float = 1.0 + _rules.fireworks.nightPay if _built("fireworks") and evening >= NIGHT_DARK else 1.0
	var seat: float = ride.def.price * _quality(ride.id) * _pay_bonus() * storm * night * (1.0 + Prizes.shelf_bonus(Prizes.shelf(state).size())) * crowd.rush.get("payMultiplier", 1.0)
	var mess := litter.mess_at(ride.at)
	# The Flamingo suit sells more tickets on the hero's own launches; the Ringmaster Hat makes perfect ones pay more.
	var by_hero: bool = launch.by == "hero"
	var hero_boost := Perks.boost_here(state, "rideTickets") if by_hero else 1.0
	var full: float = 1.0 + rules.fullBonus if launch.full else 1.0
	var pay := Geo.js_round(launch.riders * seat * (1.0 - mess) * full * (1.0 + rules.serviceBonus if launch.serviced else 1.0) * hero_boost)
	var tip := Geo.js_round(pay * rules.perfectTip * Perks.boost_here(state, "perfectLaunch")) if launch.perfect else 0.0
	cash.add(ride.id, pay + tip)
	for rider in ride.seats:
		if rider == null:
			continue
		rider.spent += Geo.js_round(seat * (1.0 - mess) * full)
		if not trip.is_empty() and rider.trip and rider.step == ParkCrowd.SEATED:
			trip.rides += 1
	var at: Vector2 = layout.piles.get(ride.id, ride.lever_at)
	fx.floater("+%s %s%s" % [Economy.format_cash(pay), ride.def.icon, " 🗑️" if mess > 0.0 else ""], Vector3(at.x, 1.2, at.y), "cash")
	var top := over_ride(ride, 4.6)
	if launch.full:
		fx.floater("🎉 " + Words.t("fullHouse"), top, "star")
	if launch.perfect:
		# A rush job may be waiting for just this: a perfect launch on this ride, by the hero.
		if by_hero:
			jobs.send_signal("perfect:" + ride.id)
		fx.floater("⭐ %s +%s" % [Words.t("perfectLaunch"), Economy.format_cash(tip)], top + Vector3(0.0, 0.9, 0.0), "tip")
		fx.burst("sparkle", Vector3(ride.lever_at.x, 1.4, ride.lever_at.y), 18, 4.0, 0.9)
	fx.burst("sparkle", Vector3(ride.at.x, 3.8, ride.at.y), 26 if launch.full else 10, 5.0, 1.2)
	_count("riders", launch.riders)
	if launch.full:
		_count("fullhouse")
		count_mission("fullRide")
		flag(_flag("fullhouse"))
	if launch.perfect:
		_count("perfect")
	if by_hero:
		flag(_flag("launched"))
	state.stars = Economy.next_stars(state.stars, "happy" if launch.full else "okay", Data.tuning.stars)
	if by_hero:
		fx.sound("mission" if launch.full else "ching")
	else:
		fx.sound("ching", hearing(ride.at))
	if launch.full or launch.perfect:
		fx.sound("cheer", hearing(ride.at))
	_on_paid(pay + tip, tip, not by_hero)


func _on_perfect_day(visitor: ParkCrowd.Visitor) -> void:
	var at := visitor.at
	fx.floater("❤️", Vector3(at.x, 2.3, at.y), "star")
	visitor.waves += 1
	if visitor.vip:
		# The Visitor of the Day had a perfect day: they pay five times over.
		var bonus := Geo.js_round(visitor.spent * (_rules.vip.pay - 1.0))
		cash.add("booth", bonus)
		fx.floater("⭐ %s +%s" % [Words.t("vipPaid"), Economy.format_cash(bonus)], Vector3(at.x, 3.2, at.y), "tip")
		fx.burst("confetti", Vector3(at.x, 2.0, at.y), 40, 5.0, 1.0)
		_count("vipDays")
		fx.sound("reward")
		_on_paid(bonus, bonus, false, true)
	elif visitor.spent > 0.0:
		# Anyone else with a perfect day tips on their way out (the Statue of You: a bigger tip).
		var tip := Geo.js_round(visitor.spent * _rules.perfectDay.tip * Perks.boost_here(state, "perfectDay"))
		cash.add("booth", tip)
		fx.floater("❤️ %s +%s" % [Words.t("perfectDayTip"), Economy.format_cash(tip)], Vector3(at.x, 2.9, at.y), "tip")
		_on_paid(tip, tip, true)
	state.stars = Economy.next_stars(state.stars, "happy", Data.tuning.stars)
	_count("perfectDay")
	count_mission("perfectDay")


func _on_broken(ride: ParkRide) -> void:
	var top := over_ride(ride, 4.2)
	fx.floater("🔧 " + Words.t("brokeDown"), top, "star")
	fx.burst("smoke", Vector3(top.x, 2.4, top.z), 14, 2.5, 0.8)
	_count("breakdowns")
	flag(_flag("broke"))
	fx.sound("pop")


func _on_serviced(ride: ParkRide, _by_hero: bool) -> void:
	var top := over_ride(ride, 4.2)
	fx.floater("🛠️ " + Words.t("rideServiced", {"runs": _rules.rides.serviceRuns}), top, "star")
	fx.burst("sparkle", Vector3(top.x, 2.6, top.z), 18, 4.0, 1.0)
	_count("services")
	_count("upkeep")
	fx.sound("upgrade")


func _on_fixed(ride: ParkRide, by_hero: bool) -> void:
	_say_fixed(ride)
	_count("fixes")
	_count("upkeep")
	count_mission("fix")
	if by_hero:
		flag(_flag("fixed"))
	fx.sound("mission")


func _say_fixed(ride: ParkRide) -> void:
	var top := over_ride(ride, 4.2)
	fx.floater("✅ " + Words.t("fixedRide"), top, "star")
	fx.burst("sparkle", Vector3(top.x, 2.6, top.z), 22, 4.0, 1.0)


## How many rides have broken down; and the rewarded fix: every one runs again at once.
func broken_rides() -> int:
	return crowd.rides.reduce(func(n: int, r: ParkRide) -> int: return n + (1 if r.broken else 0), 0)


func fix_all() -> void:
	for ride in crowd.rides:
		if ride.broken:
			ride.broken = false
			ride.fixing = 0.0
			ride.wear = 0.0
			_say_fixed(ride)


# --- Where the park's staff go ------------------------------------------------------------------------------------


## The lever of the ride in `zones` that most needs launching (full first, then the longest wait), or null.
func _lever_in(zones: Array) -> Variant:
	var best: ParkRide = null
	for r in crowd.rides:
		if not zones.has(r.def.zone) or r.phase != ParkRide.LOADING or r.seated() == 0 or r.broken or r.paused:
			continue
		if best == null or int(r.is_full()) > int(best.is_full()) or (r.is_full() == best.is_full() and r.waited > best.waited):
			best = r
	return best.lever_at if best != null else null


## The same, or by one ride's lever meanwhile.
func _lever_or(zones: Array, home: String) -> Variant:
	var at: Variant = _lever_in(zones)
	var ride := crowd.ride(home)
	return at if at != null or ride == null else ride.lever_at


## Starry the mascot goes to the longest line and cheers it up: beside it, not in it.
func _plan_mascot(_at: Vector2) -> Variant:
	var best: Variant = null
	var most := -1
	for ride in crowd.rides:
		if ride.line.size() > most:
			best = ride.queue[ride.queue.size() / 2]
			most = ride.line.size()
	for c in crowd.counters:
		if c.line.size() > most:
			best = c.spots[1] if c.spots.size() > 1 else c.at
			most = c.line.size()
	if best == null or most == 0:
		return null
	_mascot_line = best
	return best + Vector2(1.3, 0.6)


## The mechanic's round: to the lever of a broken-down ride, to fix it there; or of the most worn, to service it.
func _plan_mechanic(_at: Vector2) -> Variant:
	var worn: ParkRide = null
	for ride in crowd.rides:
		if ride.broken:
			return ride.lever_at
		if ride.wear >= _rules.rides.serviceAt and not ride.paused and (worn == null or ride.wear > worn.wear):
			worn = ride
	return worn.lever_at if worn != null else null


## The snack runner's round: boxes from the shed, then to the stall that needs what's on their back.
func _plan_snack_runner(carrier: Carrier, _at: Vector2) -> Variant:
	var list := stalls()
	var stall := park_supplies.stall_for(list, carrier)
	var more: bool = not carrier.full() and park_supplies.wanted(list, carrier.stack) != ""
	if stall != null and not more:
		return stall.serving_zone.get_center()
	if more and park_supplies.open:
		return Geo.rect_of(layout.raw.shed.door).get_center()
	return stall.serving_zone.get_center() if stall != null else null


# --- The pointing hand --------------------------------------------------------------------------------------------


## A pointing hand for a newcomer: sell the tickets, launch the carousel, collect the cash, then build.
func _guide(_dt: float) -> Dictionary:
	var help := _help_step()
	if not help.is_empty():
		return help
	if state.unlocked.has(GUIDE_UNTIL):
		return {}
	var booth := crowd.booth()
	var carousel: ParkRide = crowd.rides[0] if not crowd.rides.is_empty() else null
	if booth != null and booth.front() != null and not state.has_flag(_flag("served")):
		return _step(booth.serving_zone.get_center(), "guideTickets")
	if carousel != null and carousel.phase == ParkRide.LOADING and carousel.seated() > 0 and not state.has_flag(_flag("launched")):
		return _step(carousel.lever_at, "guideLever")
	var pile := cash.fullest_pile()
	if not pile.is_empty():
		return _step(pile.at, "guideCash")
	# A pad that can be bought: buying it takes a moment, so it comes before serving (or in a busy park, the hand would
	# keep the hero at the booth however much cash there was).
	if not pads.current.is_empty() and state.cash >= pads.owed():
		return _step(pads.at, "guideBuild")
	# Someone waiting at a window with nobody behind it.
	for c in crowd.counters:
		if c.front() != null and staff.rate_for(c) == 0.0 and not Geo.inside(hero.position, c.zone):
			return _step(c.serving_zone.get_center(), "guideTickets" if c == booth else "guideCart")
	return {}


## A breakdown, every time until there's a mechanic (a broken ride's line all go home cross, and only the hero can fix
## it); the first empty stall, the first time.
func _help_step() -> Dictionary:
	if not state.unlocked.has("mechanic"):
		for ride in crowd.rides:
			if ride.broken:
				return _step(ride.lever_at, "guideFix")
	if not park_supplies.open or state.unlocked.has("snackrunner") or state.has_flag(_flag("stocked")):
		return {}
	var list := stalls()
	var stall := park_supplies.stall_for(list, hero_carry)
	if stall != null:
		return _step(stall.serving_zone.get_center(), "guideSupplies")
	if list.any(func(c: WalkUps.Counter) -> bool: return park_supplies.stock(c.id) == 0) and park_supplies.wanted(list, hero_carry.stack) != "":
		return _step(Geo.rect_of(layout.raw.shed.door).get_center(), "guideShed")
	return {}


static func _step(at: Vector2, text: String) -> Dictionary:
	return {"at": at, "text": text}
