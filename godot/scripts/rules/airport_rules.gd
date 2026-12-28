class_name AirportRules
extends TownRules
## An airport's own rules (Skyport): passengers are set down at the kerb, check in at the desk (with the hero, later the
## agent), and wait in their gate's lounge; planes land, are turned round against their departure clock (the gate opened,
## fuel, cases, meals) and are cleared for take-off from the ramp pad, on the beat of its ring for a perfect one. Then the
## terminal grows round it: shops, a kitchen, a tower, the player's own airline, stars, freight, a jet wash and the Sky
## Queen. The web game's src/core/skyportGame.ts; what's only there to see is the scene's (AirportView).

## Upgrade pads appear once the fuel truck's here; the newcomer's pointing hand helps until there's a check-in agent.
const UPGRADES_AFTER := "fuel"
const GUIDE_UNTIL := "agent"
## Standing this close to a spot (each way) is standing on it.
const REACH := 1.0
## On the ramp pad this long with a plane ready clears it, beat or no beat.
const STAND_CLEAR_SECONDS := 0.8
## How hard those at a post work (the hero: 1).
const AGENT_RATE := 0.85
## Sounds are full within this far of the hero (metres) and die away over the next stretch.
const HEAR_NEAR := 16.0
const HEAR_FADE := 60.0
const NAV_RADIUS := 0.3
## The journey's end is said this long after the Sky Queen's built.
const FINALE_DELAY := 2.5
## A catering truck comes up to a jet's back door, and goes, in this long; and where that is.
const CATERING_SECONDS := 2.2
const CATERING_FORWARD := 0.6
const CATERING_OUT := 3.55
const JET_DOOR_BACK := 4.74
## A big plane's tanks take longer to fill.
const TANKS := {"jet": 1.6, "wide": 2.2}
const DARK := 0.5
const HALL_FULL_SECONDS := 14.0
const WRONG_CASE_SECONDS := 3.0
## Half the ground a tower crane takes, by the Sky Queen's stand while she's being built.
const CRANE := 1.65


## What the rules know of a gate that's built.
class Gate:
	extends RefCounted
	var key: String
	## Its place among the gates (0, 1...), and the layout's word on it.
	var number: int
	var spot: Dictionary
	var marshal: Vector2
	var door: Vector2
	var podium_front: Vector2
	var hold: Vector2
	var fuel_spot: Vector2
	## Where a jet's meals go aboard (null: it takes none), and the catering truck's way in: at the plane's door, where it
	## waits, how far it is between them (0 away, 1 at the door).
	var galley: Variant = null
	var catering_door := Vector2.ZERO
	var catering_away := Vector2.ZERO
	var catering := 0.0
	## The hero's on the ramp pad, and for how long while its plane's been ready.
	var on_pad := false
	var stood := 0.0
	## The ramp pad's ring while its plane's ready to go: {"radius", "on_target"}, or {}.
	var ring := {}
	## What's to do there just now: its passengers wait for it to open; its plane wants fuel, cases, meals; someone's at
	## the hose; the sorter's loading it.
	var waiting := false
	var wants_fuel := false
	var wants_cases := false
	var wants_meals := false
	var fuelling := false
	var sorting := false
	var sort_in := 0.0


## Who brings the customers, for the story's rushes.
class Comers:
	extends RefCounted
	var rate_factor := 1.0
	var rush := {}


var rules: Dictionary = Data.tuning.airport
var airfield: Airfield
var passengers: AirPassengers
var vehicles: AirVehicles
var crew: AirCrew
var tower: AirTower
var fog: AirTower.Fog
## Each comes with its pad (null before).
var mogul: MogulAir = null
var vip: AirVip = null
var cargo: CargoDock = null
var wash: AirWash = null
var queen: SkyQueen = null
## The gates built, in the order they opened.
var gates: Array[Gate] = []
## Cases on the belt's cart, waiting to be carried out, in the order they came off (each in its gate's colour: "case1"...,
## or "caseGold").
var belt_cases: Array[String] = []
## Trays on the kitchen's hatch and the café's counter; and what's in: the kitchen, the bag sorter.
var hatch_trays := 0
var cafe_trays := 0
var kitchen := false
var sorter := false
## The rewarded boost: how much faster everyone works.
var boost := 1.0
## Seconds of day and night (once the runway lights are in), and how dark it is now (0..1).
var night_time := 0.0
var dark := 0.0
## The hero stepped up to Mogul Air's board: the scene opens the routes and clears this.
var routes_asked := false
var _comers := Comers.new()
var _nav: NavGrid = null
var _hulls: Array[Rect2] = []
var _stand_solids: Array[Rect2] = []
var _cranes: Array[Rect2] = []
var _tray_in: float
var _wrong_said := 0.0
var _hall_said := 0.0
var _finale_in := -1.0
var _late := {}


func _kind() -> String:
	return "airport"


func _flag(name: String) -> String:
	return name + ":" + state.current_town


func _ended_flag() -> String:
	return _flag("ended")


func built(id: String) -> bool:
	return state.unlocked.has(id)


func count(key: String, n := 1) -> void:
	state.counts[key] = state.counts.get(key, 0) + n


## An upgrade kind's factor at the level bought.
func factor(kind: String, key: String) -> float:
	return Economy.level_factor(Data.upgrades.kinds[kind], state.level(key))


func pile_at(id: String) -> Vector2:
	return layout.piles[id]


## Within `reach` of a spot each way (a square, as the pads are).
static func near(a: Vector2, b: Vector2, reach := REACH) -> bool:
	return absf(a.x - b.x) < reach and absf(a.y - b.y) < reach


## How loud a sound at `at` is to the hero (1 close by, 0 far off).
func hearing(at: Vector2) -> float:
	return clampf(1.0 - (at.distance_to(hero.position) - HEAR_NEAR) / HEAR_FADE, 0.0, 1.0)


func _cash_tuning() -> Dictionary:
	return Data.tuning.cash.merged({"pileCap": Data.tuning.airport.pileCap}, true)


func _upgrades_after() -> String:
	return UPGRADES_AFTER


func _arrivals() -> Variant:
	return _comers


func _set_boost(multiplier: float) -> void:
	boost = multiplier


func _jobs_allowed() -> bool:
	return built(GUIDE_UNTIL)


func pay_bonus() -> float:
	return 1.0 + Arrivals.unlocked_sum(state, "payBonus")


func patience_bonus() -> float:
	return Arrivals.unlocked_sum(state, "patienceBonus") + Perks.here(state, "patience")


func max_passengers() -> int:
	return int(rules.passengers.max + (rules.shuttle.extra if built("shuttle") else 0.0))


# --- What's built -------------------------------------------------------------------------------------------------


func _make_town() -> void:
	# The check-in desk and Gate 1 come with the airfield: there the moment the hero arrives.
	for pad: Dictionary in Data.pads:
		if pad.cost == 0 and not built(pad.id):
			state.unlocked.append(pad.id)
	staff = StaffSystem.new(layout, state, cash)
	for box: Array in Data.airport().solids.start:
		solids.append(Geo.rect(box[0], box[1], box[2], box[3]))
	for spot: Dictionary in layout.raw.gates.values():
		_stand_solids.append_array(_stand_boxes(spot))
	_tray_in = rules.kitchen.seconds
	# (Goldsby Air's colours come last: the others fly in any but theirs.)
	var goldsby: int = Data.airport().liveries.size() - 1
	airfield = Airfield.new(layout.raw, rules, goldsby, _rand)
	airfield.on_touchdown = _on_touchdown
	airfield.on_parked = _on_parked
	airfield.on_pushback = func(f: AirFlight) -> void:
		fx.sound("honk", _heard(f) * 0.6)
		fx.sound("spool", _heard(f))
	airfield.on_airborne = func(f: AirFlight) -> void: fx.sound("whoosh", maxf(0.35, _heard(f)))
	airfield.on_gone = _on_gone
	airfield.terms = func(gate: String) -> Dictionary:
		# The next flight in comes on the tower's card (the controller's pick if nobody's chosen); Goldsby Air flies the hops.
		if not built("tower") or not layout.raw.gates.has(gate):
			return {}
		var card := tower.take(crew.has("controller"))
		return {"kind": card.kind, "fare": card.fare, "cases": card.cases, "clock": card.clock, "livery": goldsby if card.kind == "hopper" else card.livery}
	passengers = AirPassengers.new(layout.raw, rules, airfield, _rand)
	passengers.way = route
	passengers.gate_speed = func(gate: String) -> float: return 1.0 / factor("speed", gate + ".speed")
	passengers.on_checked_in = _on_checked_in
	passengers.on_served = _on_served
	passengers.on_gave_up = _on_gave_up
	passengers.on_boarded = _on_boarded
	vehicles = AirVehicles.new(self)
	crew = AirCrew.new(self)
	tower = AirTower.new(rules.tower, goldsby, _rand)
	fog = AirTower.Fog.new(rules.fog, _rand)


func _open_town() -> void:
	if state.building.has("skyqueen"):
		_put_up_cranes()
	# The first plane's on short final as the hero arrives; a few passengers are already in line.
	airfield.send("gate1", 0.5)
	for i in int(rules.passengers.opening):
		passengers.spawn(Geo.point(layout.raw.desk.window), 0.0, true)
	# (A Sky Queen built before the journey ended here: its finale, once.)
	if built("skyqueen") and not state.has_flag(_ended_flag()):
		_end_journey()


func _add_here(id: String) -> void:
	for box: Array in Data.airport().solids.built.get(id, {}).get("gone", []):
		var gone := Geo.rect(box[0], box[1], box[2], box[3])
		for i in solids.size():
			if solids[i].is_equal_approx(gone):
				solids.remove_at(i)
				break
	for box: Array in Data.airport().solids.built.get(id, {}).get("add", []):
		solids.append(Geo.rect(box[0], box[1], box[2], box[3]))
	_nav = null
	var effects: Dictionary = Data.pad_by_id(id).get("effects", {})
	if effects.has("gate"):
		_open_gate(effects.gate)
	if effects.has("lounge"):
		passengers.seats = AirPassengers.seat_spots()
		passengers.reseat()
	if effects.has("shop"):
		passengers.open[effects.shop] = true
	if effects.has("kitchen"):
		kitchen = true
	if effects.has("sorter"):
		sorter = true
		# (Cases on the hero's back go to the sorter too.)
		for i in range(hero_carry.stack.size() - 1, -1, -1):
			if hero_carry.stack[i].begins_with("case"):
				belt_cases.append(hero_carry.stack.pop_at(i))
	if effects.has("pier"):
		passengers.pier_lane = true
	if effects.has("shuttle"):
		vehicles.add_bus()
	if effects.has("airline"):
		mogul = MogulAir.new(self, _rand)
		mogul.open()
	if effects.has("vip"):
		vehicles.add_limo()
		vip = AirVip.new(self)
		airfield.open_gate("vip", 0.0, true)
	if effects.has("cargo"):
		cargo = CargoDock.new(self)
		airfield.open_gate("cargo", 8.0 if pads != null else 0.0)
	if effects.has("hangar") and mogul != null:
		mogul.open_hangar()
	if effects.has("fleet") and mogul != null:
		mogul.grow()
	if effects.has("runway2"):
		airfield.runway2 = true
		tower.close_hops()
		if pads != null:
			fx.floater("🛫 " + Words.t("runwayTwo"), Vector3(hero.position.x, 4.5, hero.position.y), "star")
			fx.floater("👋 " + Words.t("goldsbyGone"), Vector3(hero.position.x, 5.7, hero.position.y), "star")
	if effects.has("jetwash"):
		wash = AirWash.new(self)
		airfield.open_gate("jetwash", 0.0, true)
	if effects.has("skyqueen"):
		_take_down_cranes()
	crew.hire(id)


func _add_built(id: String, animate: bool) -> void:
	super(id, animate)
	if id == "skyqueen":
		queen = SkyQueen.new(self, animate)


func _open_gate(key: String) -> void:
	var g := Gate.new()
	g.key = key
	g.number = layout.raw.gates.keys().find(key)
	g.spot = layout.raw.gates[key]
	g.marshal = Geo.point(g.spot.marshal)
	g.door = Geo.point(g.spot.door)
	g.podium_front = Airfield.podium_front(g.spot)
	g.hold = Geo.point(g.spot.hold)
	g.fuel_spot = Geo.point(g.spot.fuelSpot)
	if g.spot.has("galley"):
		# The catering truck at a jet's back door (a little ahead of it, clear of the tailplane), coming and going from past
		# its wingtip.
		g.galley = Geo.point(g.spot.galley)
		var plane: Dictionary = Data.airport().planes[AirFlight.plane_at(g.spot)]
		var back: float = JET_DOOR_BACK * plane.length / Data.airport().planes.jet.length
		var side: float = g.spot.x + plane.radius + 0.03
		g.catering_door = Vector2(side + CATERING_OUT, g.spot.noseZ - plane.length / 2.0 - back + CATERING_FORWARD)
		g.catering_away = g.catering_door + Vector2(g.spot.x + plane.span / 2.0 + 0.5 - side, 0.0)
	# The first gate's first plane is nearly down as the hero arrives; a new gate's comes after a moment.
	gates.append(g)
	airfield.open_gate(key, 2.0 if pads != null else 0.0 if gates.size() == 1 else 6.0)
	passengers.gates.assign(layout.raw.gates.keys().filter(func(k: String) -> bool: return built(k)))
	passengers.screened.assign(passengers.gates.filter(func(k: String) -> bool: return k == "gate4" or layout.raw.gates[k].has("bridge")))


func gate_of(key: String) -> Gate:
	for g in gates:
		if g.key == key:
			return g
	return null


func _on_started(id: String) -> void:
	super(id)
	if id == "skyqueen":
		_put_up_cranes()


## The Sky Queen's being put together: two tower cranes by her stand.
func _put_up_cranes() -> void:
	for at: Dictionary in layout.raw.skyqueen.cranes:
		_cranes.append(Rect2(Geo.point(at) - Vector2.ONE * CRANE, Vector2.ONE * CRANE * 2.0))
	solids.append_array(_cranes)
	_nav = null


func _take_down_cranes() -> void:
	for box in _cranes:
		solids.erase(box)
	_cranes.clear()


## Skyport is the last town: once the Sky Queen's built, the whole journey's done.
func _on_built(id: String) -> void:
	super(id)
	if Data.pad_by_id(id).get("effects", {}).get("endOfContent", false) and not state.has_flag(_ended_flag()):
		_end_journey()


func _end_journey() -> void:
	flag(_ended_flag())
	_finale_in = FINALE_DELAY


# --- What's solid, and the way round it ---------------------------------------------------------------------------


## What's solid of a plane standing with its middle at (x, mid), nose to +z: its fuselage; and its wheels (and its
## propellers, or the engines under its wing) either side.
static func _hull_box(kind: String, x: float, mid: float) -> Rect2:
	var p: Dictionary = Data.airport().planes[kind]
	return Geo.rect(x - p.half, x + p.half, mid + p.tail, mid + p.nose)


static func _part_boxes(kind: String, x: float, mid: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for q: Dictionary in Data.airport().planes[kind].parts:
		for side: float in [-1.0, 1.0]:
			out.append(Geo.rect(x + side * q.x - q.hx, x + side * q.x + q.hx, mid + q.z - q.hz, mid + q.z + q.hz))
	return out


## A stand, taken as if its plane were parked on it.
static func _stand_boxes(spot: Dictionary) -> Array[Rect2]:
	var kind := AirFlight.plane_at(spot)
	var mid: float = spot.noseZ - Data.airport().planes[kind].length / 2.0
	var out: Array[Rect2] = [_hull_box(kind, spot.x, mid)]
	out.append_array(_part_boxes(kind, spot.x, mid))
	return out


## The planes on or near their stands, the hangar's doors while they're shut, the jet wash's gantry, the catering trucks
## at (or on their way to and from) a jet.
func _place_vehicles() -> void:
	car_rects.clear()
	_hulls.clear()
	for f in airfield.flights:
		if (f.phase == AirFlight.TAXI_IN or f.phase == AirFlight.PARKED or f.phase == AirFlight.PUSHBACK) and f.z >= layout.raw.taxiway.z + 5.0:
			_hulls.append(_hull_box(f.kind, f.x, f.z))
		if f.phase == AirFlight.PARKED:
			car_rects.append_array(_part_boxes(f.kind, f.x, f.z))
	car_rects.append_array(_hulls)
	if mogul != null and mogul.hangar and not mogul.doors_open:
		var hall := Geo.rect_of(layout.raw.hangar.hall)
		var third := hall.size.x / 3.0
		car_rects.append(Geo.rect(hall.position.x + third, hall.end.x - third, hall.position.y - 0.85, hall.position.y - 0.05))
	if wash != null:
		var hall := Geo.rect_of(layout.raw.jetwash.hall)
		for x: float in [hall.position.x + 0.9, hall.end.x - 0.9]:
			car_rects.append(Geo.rect(x - 0.4, x + 0.4, wash.gantry - 0.65, wash.gantry + 0.65))
	var box: Array = Data.airport().catering
	for g in gates:
		if g.catering > 0.05:
			# (Its nose to +x: its length lies along x.)
			var at := catering_at(g)
			car_rects.append(Geo.rect(at.x + box[2] + 0.08, at.x + box[3] - 0.08, at.y + box[0] + 0.08, at.y + box[1] - 0.08))


## Where a gate's catering truck is now.
static func catering_at(g: Gate) -> Vector2:
	return g.catering_away.lerp(g.catering_door, g.catering * g.catering * (3.0 - 2.0 * g.catering))


func _path_solids() -> Array[Rect2]:
	return _stand_solids


## The way round what's built for passengers and the crew: a walking grid, made again whenever something is (or a barrier
## goes), with every stand taken as if a plane were parked on it.
func route(from: Vector2, to: Vector2) -> Array[Vector2]:
	if _nav == null:
		var solid: Array[Rect2] = []
		solid.append_array(solids)
		solid.append_array(_stand_solids)
		for stand: Dictionary in layout.raw.stands.values():
			solid.append_array(_stand_boxes(stand))
		var walk := layout.walk
		_nav = NavGrid.new(Geo.rect(walk.position.x, walk.end.x, walk.position.y, layout.road_z - 2.0), solid, NAV_RADIUS)
	return _nav.find_path(from, to)


# --- A frame ------------------------------------------------------------------------------------------------------


func _work_town(dt: float) -> void:
	hero.scrubbing = false
	# A plane rolling onto its stand eases the hero out of its way.
	for hull in _hulls:
		hero.position = HeroMotion.push_out(hero.position, Data.tuning.player.radius, hull)
	hero_carry.update(dt)
	# Cases off the cart onto the hero's back. (Not once there's a sorter: only it loads them then, and a plane would wait
	# for good for the ones carried off.)
	if not sorter and not belt_cases.is_empty() and not hero_carry.full() and hero_carry.timer <= 0.0 and Geo.inside(hero.position, Geo.rect_of(layout.raw.belt.pick)):
		_take(belt_cases.pop_front(), rules.bags.handSeconds)
	_wrong_said -= dt
	airfield.update(dt)
	for g in gates:
		_work_gate(dt, g)
	crew.update(dt)
	_work_kitchen(dt)
	if mogul != null:
		mogul.update(dt)
	if vip != null:
		vehicles.update_limo(dt, vip.star != null)
		vip.update(dt, _rand)
	crew.marshal(dt)
	if cargo != null:
		cargo.update(dt)
		crew.cargo(dt)
	if mogul != null:
		mogul.work_hangar(dt, _rand)
		crew.mechanic(dt)
	if wash != null:
		wash.update(dt, _rand)
	crew.manager(dt, _rand)
	if queen != null:
		queen.update(dt)
	vehicles.update_bus(dt, boost)
	_fog_and_night(dt)
	passengers.update(dt, _desk_service(), boost, _shop_service)
	# The Plane-Spotter Scope: passengers come more often.
	vehicles.update_taxis(dt, (1.0 + Arrivals.unlocked_sum(state, "arrivalBonus")) * (1.0 + (state.stars - Data.tuning.stars.start) * Data.tuning.stars.arrivalPerStar) * _comers.rate_factor * boost * Perks.boost_here(state, "arrivals"), _rand)
	_say_late()
	# The hall's full and the line's stuck: say so, now and then.
	_hall_said -= dt
	if _hall_said <= 0.0 and passengers.line.size() >= 4 and not passengers.room_anywhere():
		_hall_said = HALL_FULL_SECONDS
		fx.floater(Words.t("hallFull"), Vector3(layout.raw.desk.at.x, 3.6, layout.raw.desk.at.z), "star")
	if _finale_in >= 0.0:
		_finale_in -= dt
		if _finale_in < 0.0:
			# Not over another card or panel: after them.
			if _something_open():
				_finale_in = 0.5
			else:
				content_ended = true


func _heard(f: AirFlight) -> float:
	return hearing(Vector2(f.x, f.z))


## Something onto the hero's back.
func _take(item: String, seconds: float) -> void:
	hero_carry.push(item)
	hero_carry.timer = seconds
	fx.sound("pick")


## Fog, once there's a tower: now and then nothing can land until it lifts (the planes waiting land one after another).
## Night and day, once the runway lights are in.
func _fog_and_night(dt: float) -> void:
	if built("tower"):
		if fog.update(dt):
			if fog.down:
				flag("fog:skyport")
			fx.floater("🌫️ " + Words.t("fogIn") if fog.down else "☀️ " + Words.t("fogOut"), Vector3(hero.position.x, 4.0, hero.position.y), "star")
		airfield.paused = fog.down
	if built("lights"):
		night_time += dt
		dark = ParkCrowd.evening_at(night_time, rules.night)


## How hard the check-in desk is worked this frame: the hero behind it, or the agent (whichever's faster).
func _desk_service() -> Dictionary:
	var speed := 1.0 / factor("speed", "checkin.speed")
	return _service(Geo.rect_of(layout.raw.desk.zone), speed, crew.work_rate("agent", "agent", speed * AGENT_RATE))


## The same for a shop's counter: the hero, or its assistant.
func _shop_service(id: String) -> Dictionary:
	if not built(id):
		return {"rate": 0.0, "by_player": false}
	var speed := 1.0 / factor("speed", id + ".speed")
	return _service(Geo.rect_of(layout.raw[id].zone), speed, crew.work_rate("barista" if id == "cafe" else "clerk", "shops", speed * AGENT_RATE))


func _service(zone: Rect2, speed: float, by_staff: float) -> Dictionary:
	var by_player := speed * Perks.boost_here(state, "handWork") if Geo.inside(hero.position, zone) else 0.0
	return {"rate": maxf(by_player, by_staff), "by_player": by_player > 0.0 and by_player >= by_staff}


# --- The gates ----------------------------------------------------------------------------------------------------


## A gate's colour of case (Gate 1 pink, 2 blue, 3 green, 4 orange, in order); and whether a case goes into its hold: its
## own colour, or the golden one (any hold takes it).
func case_of(gate: String) -> String:
	return "case%d" % (layout.raw.gates.keys().find(gate) % 4 + 1)


func case_fits(item: String, gate: String) -> bool:
	return item == "caseGold" or item == case_of(gate)


## The first case on the cart for a gate (its place), or -1.
func case_for_gate(gate: String) -> int:
	for i in belt_cases.size():
		if case_fits(belt_cases[i], gate):
			return i
	return -1


func _say_over(at: Vector2, height: float, text: String, style := "star") -> void:
	fx.floater(text, Vector3(at.x, height, at.y), style)


## Opens a gate for boarding.
func open_boarding(g: Gate, f: AirFlight, level := 1.0) -> void:
	f.boarding = true
	_say_over(g.door, 3.2, "🚪 " + Words.t("gateOpen"))
	fx.sound("chime", level)


## The golden case: a gem.
func _golden_case(at: Vector2) -> void:
	state.gems += 1
	_say_over(at, 2.2, "💎 " + Words.t("goldenCase"), "tip")
	count("goldenCases")


## The sorter puts a gate's cases aboard (its own colour, or a golden one) from the belt; true while it is.
func _sort_into(dt: float, g: Gate, f: AirFlight) -> bool:
	if not sorter or f == null or f.cases >= f.needs_cases:
		return false
	var i := case_for_gate(g.key)
	if i < 0:
		return false
	g.sort_in -= dt * boost
	if g.sort_in > 0.0:
		return true
	g.sort_in = 1.0 / rules.sorter.perSecond
	f.cases += 1
	if belt_cases.pop_at(i) == "caseGold":
		_golden_case(g.hold)
	if f.cases >= f.needs_cases:
		_say_over(g.hold, 2.6, "🧳 " + Words.t("bagsLoaded"))
	return true


## A tray of meals into a jet's galley (the hero's, or the runner's).
func load_meal(f: AirFlight) -> void:
	var at := Geo.point(f.spot.get("galley", f.spot.hold))
	f.meals += 1
	fx.sound("drop", hearing(at))
	count("meals")
	if f.meals >= f.needs_meals:
		_say_over(at, 2.6, "🍱 " + Words.t("mealsLoaded"))


## The hero's work at a gate this frame: marshalling, opening it, fuelling, loading cases, and clearance.
func _work_gate(dt: float, g: Gate) -> void:
	var flight := airfield.at(g.key)
	var me := hero.position
	var on := near(me, g.marshal, rules.marshal.reach)
	var f := flight if flight != null and flight.phase == AirFlight.PARKED and not flight.cleared else null
	# Guiding it in: on the ramp pad as it comes down the line to the stand.
	if flight != null and flight.phase == AirFlight.TAXI_IN and on and flight.z > layout.raw.taxiway.z + 4.0:
		flight.marshalled = true
	# Opening the gate: at the podium.
	if f != null and not f.boarding and near(me, g.podium_front, 1.3):
		flag(_flag("gate"))
		open_boarding(g, f)
	g.waiting = f != null and not f.boarding and f.waiting > 0
	_fuel(dt, g, f)
	# Cases: the sorter's belt loader puts them aboard; before it, the hero's stack into the hold, one at a time.
	g.sorting = _sort_into(dt, g, f)
	g.wants_cases = f != null and f.cases < f.needs_cases and not sorter
	if g.wants_cases and hero_carry.timer <= 0.0 and near(me, g.hold, 1.1):
		_load_case(g, f)
	# Meals: a jet's trays go aboard at its galley.
	g.wants_meals = f != null and f.meals < f.needs_meals
	if g.wants_meals and g.galley != null and hero_carry.timer <= 0.0 and near(me, g.galley, 1.1) and hero_carry.remove("tray"):
		hero_carry.timer = rules.meals.handSeconds
		load_meal(f)
	# The catering truck: up to the back door once the jet's parked and wants meals, then away past the wingtip before it
	# moves (it's under the wing's way).
	if g.galley != null:
		g.catering = clampf(g.catering + (1.0 if g.wants_meals else -1.0) * dt / CATERING_SECONDS, 0.0, 1.0)
	# Clearance: stepping onto the ramp pad when it's ready (on the ring for a perfect take-off).
	g.ring = {}
	if f != null and f.ready():
		g.ring = AirFlight.ring_at(f.ready_for, rules.ring)
		if on and not g.on_pad:
			clear_flight(f, g, g.ring.on_target)
		elif on:
			g.stood += dt
			if g.stood >= STAND_CLEAR_SECONDS:
				clear_flight(f, g, false)
	else:
		g.stood = 0.0
	g.on_pad = on


## Fuel: by the hose (or the ground handler's, or the fuel crew's, there).
func _fuel(dt: float, g: Gate, f: AirFlight) -> void:
	g.wants_fuel = f != null and f.needs_fuel and f.fuel < 1.0
	g.fuelling = g.wants_fuel and (near(hero.position, g.fuel_spot) or crew.fuelling(f))
	if not g.fuelling:
		return
	var before := f.fuel
	# (A jet's tanks take longer; the gate's speed upgrade quickens it.)
	f.fuel = minf(1.0, f.fuel + dt * boost / (rules.fuel.seconds * TANKS.get(f.kind, 1.0) * factor("speed", g.key + ".speed")))
	if floori(before * 5.0) != floori(f.fuel * 5.0):
		fx.sound("glug", hearing(g.fuel_spot))
	if f.fuel >= 1.0:
		_say_over(g.fuel_spot, 2.6, "⛽ " + Words.t("fuelFull"))
		fx.sound("fueled")


## A case off the hero's back into a hold. (Only its own colour goes in, or the golden one; that one's a gem.)
func _load_case(g: Gate, f: AirFlight) -> void:
	for item in hero_carry.stack:
		if not case_fits(item, g.key):
			continue
		hero_carry.remove(item)
		hero_carry.timer = rules.bags.handSeconds
		f.cases += 1
		fx.sound("drop")
		if item == "caseGold":
			_golden_case(g.hold)
			fx.burst("sparkle", Vector3(g.hold.x, 1.2, g.hold.y), 18, 3.5, 1.0)
			fx.sound("reward")
		if f.cases >= f.needs_cases:
			_say_over(g.hold, 2.6, "🧳 " + Words.t("bagsLoaded"))
		return
	if _wrong_said <= 0.0 and hero_carry.stack.any(func(item: String) -> bool: return item.begins_with("case")):
		_wrong_said = WRONG_CASE_SECONDS
		_say_over(g.hold, 2.4, "🎨 " + Words.t("wrongCase"))


## Clears a flight for take-off: it pays for every seat, and more for leaving full and on time.
func clear_flight(f: AirFlight, g: Gate, perfect: bool, by_crew := false) -> void:
	f.cleared = true
	f.perfect = perfect
	var night := built("lights") and dark >= DARK
	var fare: float = rules.planes[f.kind].fare * factor("price", g.key + ".price") * pay_bonus() * (1.0 + rules.night.pay if night else 1.0) * f.card.get("fare", 1.0) * (1.0 + (mogul.airline.fare_bonus() if mogul != null else 0.0))
	var streak_key := _flag("streak")
	var streak := int(state.counts.get(streak_key, 0))
	# The Flying Helmet raises the on-time bonus; the Golden Jumbo, what an on-time flight pays; the Sky Captain's Cap, a
	# perfect take-off's tip.
	var on_time := not f.late
	var helmet := Perks.boost_here(state, "onTime")
	var terms := rules if helmet == 1.0 else rules.merged({"flight": rules.flight.merged({"onTimeBonus": rules.flight.onTimeBonus * helmet}, true)}, true)
	var pay := AirFlight.pay(f, fare, streak, terms)
	if on_time:
		pay = Geo.js_round(pay * Perks.boost_here(state, "onTimePay"))
	var tip := Geo.js_round(pay * rules.flight.perfectTip * Perks.boost_here(state, "takeoff")) if perfect else 0.0
	cash.add(g.key, pay + tip)
	var top := Vector2(f.x, f.z)
	_say_over(pile_at(g.key), 1.2, "+%s ✈️" % Economy.format_cash(pay), "cash")
	if f.full():
		_say_over(top, 6.1, "🎉 " + Words.t("flightFull"))
	if night:
		_say_over(top, 7.0, "🌙 " + Words.t("nightFlight"))
		count("nightFlights")
	if f.kind == "jet":
		count("jets")
	if f.kind == "wide":
		count("widebodies")
	state.counts[streak_key] = streak + 1 if on_time else 0
	if on_time:
		count("ontime")
		count_mission("onTime")
		flag(_flag("ontime"))
		_say_over(top, 5.2, "🕐 " + Words.t("flightOnTime"))
		fx.burst("confetti", Vector3(f.x, 3.4, f.z + 3.0), 26, 4.5, 1.2)
	if perfect:
		count("perfectTakeoff")
		count_mission("perfectTakeoff")
		_say_over(g.marshal, 3.0, "⭐ %s +%s" % [Words.t("perfectTakeoff"), Economy.format_cash(tip)], "tip")
		fx.burst("sparkle", Vector3(g.marshal.x, 1.2, g.marshal.y), 20, 4.0, 1.0)
		fx.sound("reward")
	else:
		fx.sound("ching")
	state.stars = Economy.next_stars(state.stars, "happy" if on_time else "okay", Data.tuning.stars)
	flag(_flag("cleared"))
	paid(pay + tip, by_crew)
	save_asked = true


## A flight past its time to go: said once, and a star's worth of grumbling.
func _say_late() -> void:
	for f in airfield.flights:
		if f.late and not _late.has(f.id):
			_late[f.id] = true
			state.stars = Economy.next_stars(state.stars, "angry", Data.tuning.stars)
			_say_over(Vector2(f.x, f.z), 5.2, "⏱ " + Words.t("flightLate"))
			fx.sound("pop")


# --- The kitchen --------------------------------------------------------------------------------------------------


## Where trays go on the café's counter: from its open end, by the barista.
func cafe_drop() -> Vector2:
	var zone := Geo.rect_of(layout.raw.cafe.zone)
	return Vector2(zone.end.x + 0.75, zone.get_center().y)


## The kitchen cooks a tray every few seconds while its hatch has room; the hero picks them up there and leaves them at
## the café.
func _work_kitchen(dt: float) -> void:
	if not kitchen:
		return
	_tray_in -= dt * boost / factor("speed", "kitchen.speed")
	if _tray_in <= 0.0:
		_tray_in = rules.kitchen.seconds
		if hatch_trays < rules.kitchen.shelf:
			hatch_trays += 1
			if hearing(Geo.point(layout.raw.kitchen.hatch)) > 0.6:
				fx.sound("ding")
	var me := hero.position
	if hatch_trays > 0 and not hero_carry.full() and hero_carry.timer <= 0.0 and near(me, Geo.point(layout.raw.kitchen.pick)):
		hatch_trays -= 1
		_take("tray", rules.meals.handSeconds)
	if built("cafe") and cafe_trays < rules.kitchen.cafeShelf and hero_carry.timer <= 0.0 and (Geo.inside(me, Geo.rect_of(layout.raw.cafe.zone)) or near(me, cafe_drop(), 0.9)) and hero_carry.remove("tray"):
		cafe_trays += 1
		hero_carry.timer = rules.meals.handSeconds
		fx.sound("drop")


## Everything on the hero's back put down: cases back on the baggage cart (their flights still need them), crates back on
## the cargo dock and trays back at the kitchen's hatch while there's room; a star's juice is just gone.
func put_down() -> void:
	var items := hero_carry.clear()
	for item in items:
		if item.begins_with("case"):
			belt_cases.append(item)
		elif item == "cargo" and cargo != null:
			cargo.crates = mini(cargo.crates + 1, int(rules.cargo.stack))
		elif item == "tray":
			hatch_trays = mini(hatch_trays + 1, int(rules.kitchen.shelf))
	if not items.is_empty():
		fx.burst("smoke", Vector3(hero.position.x, 1.3, hero.position.y), 8, 1.6, 0.5)
		fx.sound("drop")


## Chooses a flight waiting to land at the tower (or un-chooses it).
func choose_card(i: int) -> void:
	tower.choose(i)
	fx.sound("click")


# --- What the flights bring ---------------------------------------------------------------------------------------


func _on_touchdown(f: AirFlight) -> void:
	# A puff of smoke off each main wheel.
	for side: float in [-1.9, 1.9]:
		fx.burst("smoke", Vector3(f.x - 0.5, 0.3, f.z + side), 5, 1.0, 0.3)
	fx.sound("whoosh", _heard(f) * 0.7)
	fx.sound("screech", _heard(f))


func _on_parked(f: AirFlight) -> void:
	if not layout.raw.gates.has(f.gate):
		_on_stand(f)
		return
	f.needs_fuel = built("fuel")
	# (A jet has twice the passengers, and their cases; a wide-body three times; the tower's card more or fewer.)
	var wide := f.kind == "wide"
	if built("bags"):
		f.needs_cases = int(Geo.js_round(rules.bags.cases * (2.0 if f.kind == "jet" else rules.wide.cases if wide else 1.0) * f.card.get("cases", 1.0)))
	if kitchen and (f.kind == "jet" or wide):
		f.needs_meals = int(Geo.js_round(rules.meals.trays * (rules.wide.meals if wide else 1.0)))
	for i in f.needs_cases:
		belt_cases.append("caseGold" if _rand.call() < rules.caseGold else case_of(f.gate))
	# More to do: longer to do it in. (The Vintage Biplane: longer still.)
	var extra: float = (rules.fuel.clockSeconds if f.needs_fuel else 0.0) + (rules.bags.clockSeconds if f.needs_cases > 0 else 0.0) + (rules.meals.clockSeconds if f.needs_meals > 0 else 0.0)
	var slack := Perks.boost_here(state, "flightSlack")
	f.clock = (f.clock + extra) * slack
	f.clock_max = (f.clock_max + extra) * slack
	if f.marshalled:
		f.clock += rules.marshal.clockSeconds
		f.clock_max += rules.marshal.clockSeconds
		var at := Geo.point(f.spot.marshal)
		_say_over(at, 2.4, "👍 " + Words.t("niceParking"))
		fx.burst("sparkle", Vector3(at.x, 1.2, at.y), 12, 3.0, 0.8)
		fx.sound("sparkle")


## A plane on a stand that isn't a gate's: Mogul Air home from a trip (on its own stand, or in the hangar), a star's
## private jet, a freighter, a jet in for a wash, the Sky Queen. None of them runs late.
func _on_stand(f: AirFlight) -> void:
	f.clock = 1e9
	f.clock_max = 1e9
	var k := mogul.plane_of(f.gate) if mogul != null else -1
	if k >= 0:
		mogul.parked(f, k)
		return
	match f.gate:
		"vip":
			vip.meet(f)
		"cargo":
			cargo.parked(f)
		"jetwash":
			wash.parked(f)
		"skyqueen":
			if queen != null:
				queen.parked(f)


func _on_gone(f: AirFlight) -> void:
	_late.erase(f.id)
	if mogul != null:
		mogul.gone(f, mogul.plane_of(f.gate))
	if f.gate == "skyqueen" and queen != null:
		queen.gone()
	if wash != null:
		wash.gone(f)


# --- What the passengers bring ------------------------------------------------------------------------------------


## Something was paid (`automated`: with nobody but the crew working for it).
func paid(amount: float, automated: bool) -> void:
	count_mission("earn", amount)
	count_mission("airEarn", amount)
	var kind := "staff" if automated else "hand"
	takings[kind] = takings.get(kind, 0.0) + amount
	if automated:
		paid_by_staff += 1
		# The town's steady crew takings: what it earns while the hero is elsewhere.
		income.add(clock, amount)
	else:
		paid_by_hand += 1


## The landmark's own bonus on the check-in desk's tickets (everything else has it through pay_bonus).
func _queen_bonus() -> float:
	return 1.0 + (Data.pad_by_id("skyqueen").effects.get("payBonus", 0.0) if built("skyqueen") else 0.0)


func _on_checked_in(p: AirPassengers.Passenger) -> void:
	var pay := Geo.js_round(rules.passengers.ticket * factor("price", "checkin.price") * _queen_bonus())
	var tip := Geo.js_round(Economy.tip_for(pay, p.patience / p.patience_max, Data.tuning.customers) * Perks.boost_here(state, "tips" if p.manual else "staffTips"))
	cash.add("checkin", pay + tip)
	# (Checked in at the shuttle station: the ticket shows where they got off.)
	var at := pile_at("checkin")
	if p.at.distance_to(at) > 6.0:
		at = p.at
	_say_over(at, 1.2, "+" + Economy.format_cash(pay), "cash")
	if tip > 0.0:
		_say_over(at + Vector2(0.6, 0.0), 1.9, "+%s tip" % Economy.format_cash(tip), "tip")
	state.stars = Economy.next_stars(state.stars, "happy" if tip > 0.0 else "okay", Data.tuning.stars)
	if p.manual:
		flag(_flag("served"))
	fx.sound("ching")
	paid(pay + tip, not p.manual)


func _on_served(_p: AirPassengers.Passenger, id: String, by_hero: bool) -> void:
	if AirPassengers.LANES.has(id):
		fx.sound("scan", hearing(Geo.point(layout.raw[id].arch)))
		return
	# The Spinning Globe: passengers spend more at the café and duty-free.
	var price: float = rules.shops[id].price * factor("price", id + ".price") * pay_bonus() * Perks.boost_here(state, "shopSpend")
	var icon := "☕" if id == "cafe" else "🛍️"
	if id == "cafe" and cafe_trays > 0:
		cafe_trays -= 1
		price *= rules.shops.cafe.meal
		icon = "🥪"
	var pay := Geo.js_round(price)
	cash.add(id, pay)
	var at := pile_at(id)
	_say_over(at, 1.4, "%s +%s" % [icon, Economy.format_cash(pay)], "cash")
	state.stars = Economy.next_stars(state.stars, "happy", Data.tuning.stars)
	count("coffees" if id == "cafe" else "dutyfree")
	if id == "cafe":
		count_mission("coffees")
	fx.sound("ching", hearing(at))
	paid(pay, not by_hero)


func _on_gave_up(p: AirPassengers.Passenger) -> void:
	suggestions.lost_customer()
	state.stars = Economy.next_stars(state.stars, "angry", Data.tuning.stars)
	_say_over(p.at, 2.2, "😠")
	fx.sound("pop")


func _on_boarded(_p: AirPassengers.Passenger, f: AirFlight) -> void:
	count("boarded")
	count_mission("boardPax")
	if f.full():
		_say_over(Vector2(f.x, f.z), 4.6, "👥 " + Words.t("boardingDone"))
		fx.sound("sparkle")


# --- What's said on screen ----------------------------------------------------------------------------------------


func chips() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if built("tower") and fog.down:
		out.append({"icon": "🌫️", "text": Words.t("fogIn"), "tone": ""})
	var streak := int(state.counts.get(_flag("streak"), 0))
	if streak >= 2:
		out.append({"icon": "🔥", "text": Words.t("onTimeStreak", {"n": streak}), "tone": "party"})
	return out


static func _step(at: Vector2, text: String) -> Dictionary:
	return {"at": at, "text": text}


## Where the hand points. Each job's hint stays until someone's hired to do it: the gates and clearance until the ramp
## dispatcher, fuel and cases until the ground handler, the rest (the newcomer's tutorial) until the check-in agent.
func _guide(_dt: float) -> Dictionary:
	var parked: Array[Gate] = gates.filter(func(g: Gate) -> bool:
		var f := airfield.parked_at(g.key)
		return f != null and not f.cleared)
	if not built("dispatcher"):
		for g in parked:
			if airfield.parked_at(g.key).ready():
				return _step(g.marshal, "guideClear")
		for g in parked:
			var f := airfield.parked_at(g.key)
			if not f.boarding and f.waiting > 0:
				return _step(g.podium_front, "guideGate")
	# Enough for the next thing (as often as not the crew who'll take a chore off the hero's hands): that first.
	var has_next := not pads.current.is_empty()
	if has_next and state.cash >= pads.owed():
		return _step(pads.at, "guideBuild")
	var chore := _guide_stands()
	if chore.is_empty():
		chore = _guide_terminal(parked)
	if not chore.is_empty():
		return chore
	# A jet in the wash, the first few times: the controls make it quicker.
	if wash != null and wash.flight != null and state.counts.get("washes", 0) < 3 and not near(hero.position, wash.control, AirWash.REACH):
		return _step(wash.control, "guideJetWash")
	return {} if built(GUIDE_UNTIL) else _guide_newcomer(has_next)


## The stands' work: a star's wishes, Mogul Air's first routes, a freighter's crates, the Sky Queen's send-off, a plane in
## the hangar.
func _guide_stands() -> Dictionary:
	if vip != null and vip.star != null and vip.stage == AirVip.WAITING:
		var granted := vip.star.granted
		if not granted.has("carpet"):
			return _step(vip.spots.carpet, "guideCarpet")
		if not granted.has("juice"):
			return _step(vip.member.position + Vector2(1.0, 0.0), "guideStar") if hero_carry.count("juice") > 0 else _step(vip.spots.juice, "guideJuice")
		if not granted.has("limo"):
			return _step(vip.spots.limo, "guideLimo")
	if mogul != null:
		for k in mogul.fleet:
			if mogul.airline.route_of(k).is_empty() and mogul.can_send(k):
				return _step(mogul.board, "guideRoutes")
	if cargo != null and not built("cargocrew") and cargo.freighter() != null:
		if hero_carry.count("cargo") > 0:
			return _step(cargo.drop, "guideLoad")
		if cargo.crates > 0 and not hero_carry.full():
			return _step(cargo.dock, "guideCrates")
	if queen != null and not queen.ring.is_empty() and state.counts.get("tours", 0) < 2:
		return _step(queen.pad, "guideSendOff")
	if mogul != null and not built("engineer") and mogul.in_service() != null:
		return _step(mogul.service_spot, "guideService")
	return {}


## The terminal's: meals for a jet, a shop's line with nobody serving, fuel, cases (each until there's someone for it).
func _guide_terminal(parked: Array[Gate]) -> Dictionary:
	if not built("caterer"):
		for g in parked:
			if not g.wants_meals or g.galley == null:
				continue
			if hero_carry.count("tray") > 0:
				return _step(g.galley, "guideGalley")
			if hatch_trays > 0:
				return _step(Geo.point(layout.raw.kitchen.pick), "guideTrays")
			break
	if not built("shops"):
		for id: String in ["cafe", "dutyfree"]:
			var zone := Geo.rect_of(layout.raw[id].zone)
			if built(id) and not passengers.counters[id].line.is_empty() and not Geo.inside(hero.position, zone):
				return _step(zone.get_center(), "guideCafe" if id == "cafe" else "guideDutyFree")
	var by_hand := not built("handler")
	if by_hand and not crew.has("fueler"):
		for g in parked:
			if airfield.parked_at(g.key).needs_fuel and airfield.parked_at(g.key).fuel < 1.0:
				return _step(g.fuel_spot, "guideFuelPlane")
	var light: Array[Gate] = parked.filter(func(g: Gate) -> bool: return g.wants_cases)
	# (Carrying another gate's cases: to that gate's hold first. Said even with a handler: they're picked up just by walking
	# past the cart, and the plane they belong to can't leave without them.)
	for g in light:
		if hero_carry.stack.any(func(item: String) -> bool: return case_fits(item, g.key)):
			return _step(g.hold, "guideHold")
	if by_hand and not light.is_empty() and not belt_cases.is_empty():
		return _step(Geo.point(layout.raw.belt.side), "guideBelt")
	return {}


func _guide_newcomer(has_next: bool) -> Dictionary:
	# The very first plane: wave it in.
	if not state.has_flag(_flag("cleared")) and passengers.line.is_empty():
		for g in gates:
			var f := airfield.at(g.key)
			if f != null and f.phase == AirFlight.TAXI_IN:
				return _step(g.marshal, "guideMarshal")
	var pile := cash.fullest_pile()
	var in_pile: float = state.piles.get(pile.id, 0.0) if not pile.is_empty() else 0.0
	# Cash that buys the next thing is worth leaving the desk for.
	if not pile.is_empty() and has_next and state.cash + in_pile >= pads.owed():
		return _step(pile.at, "guideCash")
	# The line at the desk (nothing to say while the hero's behind it).
	if not passengers.line.is_empty() and passengers.room_anywhere() and not crew.has("agent"):
		var zone := Geo.rect_of(layout.raw.desk.zone)
		return {} if Geo.inside(hero.position, zone) else _step(zone.get_center(), "guideCheckin")
	return _step(pile.at, "guideCash") if in_pile > 0.0 else {}
