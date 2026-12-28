class_name FarmRules
extends TownRules
## A farm village's own rules (Willowbrook): no cars. Crops ripen in the fields, hens lay and cows give milk; the hero
## (later the farm's staff) picks, packs and bottles them, carries them to the farm stand, and serves the villagers who
## walk up to it from the road, or loads the vans that deliver big orders round the village. The web game's
## src/core/farmGame.ts.

## Helpers take goods to the nearer counter: this many metres of extra walk count as one more crate there.
const OUTLET_WALK := 6.0
## The farmhand's watering round: the first a little after the start, then this often (seconds), if a field is growing;
## looked for again this soon if none is; and given up if it takes longer than this.
const WATER_FIRST_SECONDS := 15.0
const WATER_EVERY_SECONDS := 40.0
const WATER_RETRY_SECONDS := 5.0
const WATER_GIVE_UP_SECONDS := 30.0
## Seconds filling the can at the well, and pouring it over the plot; how far from the well's middle the farmhand
## stands to fill it.
const FILL_SECONDS := 1.3
const POUR_SECONDS := 2.4
const WELL_REACH := 1.75
## Upgrade pads appear once the well is dug; the newcomer's pointing hand helps until the stand has a helper.
const UPGRADES_AFTER := "well"
const GUIDE_UNTIL := "standhand"
## Pads taken out of the game, and what they cost: a save that bought one is paid back.
const RETIRED_PADS := {"tractor": 8250.0, "tractordriver": 17000.0, "combine": 54000.0}
## Half the width of the windmill's tower at the ground (metres): solid.
const WINDMILL_BASE := 2.1
## Near their run the hens cluck now and then (seconds between calls, fewer the more hens there are), heard fully
## within CALL_NEAR metres of it and fading out over CALL_FADE more; walking up, the first call comes this soon.
const CLUCK_EVERY := [2.2, 5.5]
const CALL_NEAR := 4.0
const CALL_FADE := 10.0
const CALL_FIRST := 0.7
## What each kind of animal's upgrade is called.
const HERD := {"hens": "flock", "cows": "herd"}
## Half the length and width of where each van parks; half the size of the egg table and the dairy.
const VAN_SOLID := {"van": Vector2(2.05, 1.0), "tanker": Vector2(2.75, 1.05)}
const TABLE_SOLID := {"hens": Vector2(0.9, 0.45), "cows": Vector2(1.45, 0.8)}
## What the player can't walk through, per building (the web game's src/render/models/farm.ts FARM_SOLIDS).
const SOLID := {
	"stand": [[1.6, 0.3, 0.0, 0.6], [1.5, 0.25, 0.0, -0.85], [0.35, 0.2, -2.2, 0.9]],
	"well": [[0.95, 0.95]],
	"barn": [[4.2, 3.4]],
	"gate": [[0.25, 0.25, -2.4, 0.0], [0.25, 0.25, 2.4, 0.0]],
	# The coop and its nest boxes along the front (its run is solid too).
	"henhouse": [[2.15, 1.55], [1.75, 0.4, 0.1, 1.75]],
	"cowbarn": [[3.5, 2.4]],
	# The feed store's shed with the hopper in front, and the silo behind.
	"feedstore": [[1.4, 1.375, 0.0, 0.075], [0.78, 0.78, 1.9, -1.6]],
	# The bakery's walls, and the bread table in front.
	"bakery": [[2.6, 2.1, 0.0, -0.4], [1.15, 0.45, -0.9, 2.7]],
	# The market's counters, and the shelves behind them (whoever serves stands between).
	"market": [[3.6, 0.35, 0.0, 0.3], [3.6, 0.25, 0.0, -1.35]],
}

enum { IDLE, TO_WELL, FILLING, TO_FIELD, WATERING }

var crops: Crops
var livestock: Livestock
var stock: StandStock
var barn: BarnStore
var bakery: Bakery
var deliveries: Deliveries
var walkups: WalkUps
var traffic: FarmTraffic
var fleet: VanFleet
var machines: FarmMachines
## The vans built (pad ids), in the order they're offered; whether the driver's hired.
var van_ids: Array[String] = []
var auto_vans := false
## The orders board: up with the first van, and standing in front of it asks the scene to open it (which clears this).
var board_up := false
var orders_asked := false
var _board_zone: Rect2
var _on_board_spot := false
## The barn's up; the hands that pick apples only, and the other pickers.
var _stalls: Array[Dictionary] = []
var _pickers: Array[Carrier] = []
var _apple_pickers: Array[Carrier] = []
var _crate_carriers: Array[Carrier] = []
## The farmhand's watering round.
var _water := IDLE
var _water_due := WATER_FIRST_SECONDS
var _water_took := 0.0
var _water_plot: Crops.Plot = null
var _pour := 0.0
## The next cluck at each pen, in seconds.
var _call_in := {}
## This moment (wall-clock ms), looked at once a frame.
var now := 0.0
## The goods the farm makes so far.
var _made: Array[String] = []


func _kind() -> String:
	return "farm"


func _flag(name: String) -> String:
	return name + ":" + state.current_town


func _sum(effect: String) -> float:
	return Arrivals.unlocked_sum(state, effect)


func _upgrade(kind: String) -> Dictionary:
	return Data.upgrades.kinds[kind]


func _make_town() -> void:
	now = WallClock.now_ms()
	# The tractor and its driver were retired, and the combine harvester: a save that had bought them, or was building
	# them, gets their price back, and anything part-paid on their pads.
	for id: String in RETIRED_PADS:
		state.cash += RETIRED_PADS[id] if state.unlocked.has(id) or state.building.has(id) else state.pad_paid.get(id, 0.0)
		state.unlocked.erase(id)
		state.staff.erase(id)
		state.building.erase(id)
		state.pad_paid.erase(id)
	# The stand and the first field come with the farm: they're there the moment the hero arrives.
	for pad: Dictionary in Data.pads:
		if pad.cost == 0 and not state.unlocked.has(pad.id):
			state.unlocked.append(pad.id)
	# The hero picks and packs faster in the right outfit.
	hero_carry.hand_speed = func() -> float: return Perks.boost_here(state, "handWork")
	_crate_carriers = [hero_carry]
	_pickers = [hero_carry]
	staff = StaffSystem.new(layout, state, cash)
	crops = Crops.new(state, layout, _grow_speed, _on_harvest)
	livestock = Livestock.new(state, layout, animals, _on_packed, _on_fed)
	stock = StandStock.new(state, func() -> float: return _sum("storage") + Economy.level_step(_upgrade("crates"), state.level("stand.crates")), func(carrier: Carrier, _stand: String) -> void:
		if carrier == hero_carry:
			flag(_flag("stocked"))
			fx.sound("chip"))
	deliveries = Deliveries.new(state, func() -> Array: return van_ids, func() -> Array: return _made, func() -> bool: return auto_vans, _on_delivered, _rand)
	deliveries.trip_scale = func(van: String) -> float: return Economy.level_factor(_upgrade("trip"), state.level(van + ".trip"))
	deliveries.on_hand = _on_hand
	deliveries.on_dropped = func(order: Dictionary) -> void: barn.store(order.good, int(order.loaded))
	traffic = FarmTraffic.new(_people, layout.raw.get("narrows", []))
	fleet = VanFleet.new(traffic)
	# The barn keeps what's unloaded at its doors, and passes it on to the stand and the vans.
	barn = BarnStore.new(state, Geo.rect_of(layout.raw.machines.barnDoor), func() -> float: return Data.tuning.barn.capacity + _sum("storage"))
	bakery = Bakery.new(state, layout.raw.bakery, barn, func() -> float: return Economy.level_factor(_upgrade("oven"), state.level("bakery.oven")), _on_baked)
	# Once the mill is open, the barn keeps a few crates of corn and apples back for it.
	barn.keep = func(good: String) -> int: return int(Data.tuning.bakery.reserve) if bakery.open and (good == "corn" or good == "apple") else 0
	machines = FarmMachines.new(state, layout, traffic, barn, livestock, staff, solids)
	walkups = WalkUps.new(layout, state, Data.tuning.villagers, func() -> float: return _sum("arrivalBonus"), func() -> float: return _sum("patienceBonus") + Perks.here(state, "patience"), _on_served, _on_gave_up, _rand)
	# Villagers wait for the next crate at an empty counter: running out costs sales, not the rating.
	walkups.stocked = func(counter: WalkUps.Counter) -> bool: return stock.total(counter.id) > 0
	staff.carry_plans = {
		"farmhand": _plan_farmhand,
		"orchardhand": _plan_orchardhand,
		"eggcollector": func(carrier: Carrier, _at: Vector2) -> Variant: return _plan_packer("hens", carrier),
		"milker": func(carrier: Carrier, _at: Vector2) -> Variant: return _plan_packer("cows", carrier),
		"baker": func(carrier: Carrier, _at: Vector2) -> Variant: return _plan_baker(carrier),
	}
	_board_zone = Geo.rect_of(layout.raw.boardSpot)


func _open_town() -> void:
	if not state.has_flag(_flag("served")):
		walkups.park_first()


func _arrivals() -> Variant:
	return walkups


func _upgrades_after() -> String:
	return UPGRADES_AFTER


func _ended_flag() -> String:
	return "ended:" + state.current_town


func _set_boost(multiplier: float) -> void:
	walkups.boost = multiplier


func _walls(id: String) -> Array:
	return SOLID.get(id, [])


## Not while the hero's the only one at the counter (the tutorial, till the stand helper's hired): a job then leaves the
## line to give up.
func _jobs_allowed() -> bool:
	return state.unlocked.has(GUIDE_UNTIL)


## The farm grows more: what the hero puts down is simply gone.
func put_down() -> void:
	if hero_carry.clear().is_empty():
		return
	fx.burst("smoke", Vector3(hero.position.x, 1.3, hero.position.y), 8, 1.6, 0.5)
	fx.sound("drop")


## How fast a field grows: the well, the field's own upgrade, the Scarecrow (and the Beehives, for the orchard).
func _grow_speed(field: String) -> float:
	var fruit := Perks.boost_here(state, "fruit") if field == "orchard" else 1.0
	return ((1.0 + _sum("growBonus")) * Perks.boost_here(state, "grow") * fruit) / Economy.level_factor(_upgrade("grow"), state.level(field + ".grow"))


## How many animals a pen has, with its upgrade.
func animals(pen_id: String) -> float:
	var kind: String = layout.raw.pens.get(pen_id, {}).get("animal", "")
	if kind == "":
		return 0.0
	var upgrade := _upgrade(HERD[kind])
	return Livestock.def(kind).count + Economy.level_step(upgrade, minf(upgrade.get("max", 0.0), state.level(pen_id + "." + HERD[kind])))


## The goods the farm makes so far.
func made_goods() -> Array[String]:
	return _made


func _add_here(id: String) -> void:
	var effects: Dictionary = Data.pad_by_id(id).get("effects", {})
	if effects.has("counter"):
		walkups.add_counter(id, effects.counter)
		_stalls.assign(walkups.counters.map(func(c: WalkUps.Counter) -> Dictionary: return {"id": c.id, "zone": c.serving_zone}))
	if effects.has("field"):
		crops.add_field(id, effects.field)
	if effects.has("pen"):
		livestock.add_pen(id, now)
		var pen := livestock.pen(id)
		if pen != null:
			# Nobody walks through the run, the pasture, the egg table or the dairy.
			var half: Vector2 = TABLE_SOLID[pen.animal]
			solids.append(pen.run)
			solids.append(Rect2(pen.table - half, half * 2.0))
	if effects.has("feeder"):
		livestock.add_feeder(id)
	if effects.has("van"):
		_add_van(id)
	if effects.has("driver"):
		auto_vans = true
	staff.hire(id)
	machines.built(id)
	if id == "bakery":
		bakery.start(now)
	if id == "windmill":
		var at := Geo.point(layout.raw.windmill)
		solids.append(Rect2(at, Vector2.ZERO).grow(WINDMILL_BASE))
	_made = ["veg"]
	if state.unlocked.has("field2"):
		_made.append("corn")
	for pen in livestock.pens:
		_made.append(Livestock.def(pen.animal).good)
	if state.unlocked.has("orchard"):
		_made.append("apple")
	if state.unlocked.has("bakery"):
		_made.append("bread")
		_made.append("pie")
	# Only the hero and the farmhand pick crops (the egg collector just walks across the fields), and the orchard picker
	# apples.
	_crate_carriers = [hero_carry]
	_crate_carriers.append_array(staff.carriers())
	_pickers = [hero_carry]
	_apple_pickers = []
	for role: String in ["farmhand", "orchardhand"]:
		var helper := staff.helper_of(role)
		if helper != null:
			(_pickers if role == "farmhand" else _apple_pickers).append(helper.carrier)


func _add_van(id: String) -> void:
	# In the order they're offered, as the web game lists them.
	van_ids.assign(Data.pads.filter(func(p: Dictionary) -> bool: return p.get("effects", {}).has("van") and state.unlocked.has(p.id)).map(func(p: Dictionary) -> String: return p.id))
	var spot: Dictionary = layout.raw.vans.get(id, {})
	if not spot.is_empty():
		var out: Array = spot.route.map(func(p: Dictionary) -> Vector2: return Geo.point(p))
		fleet.add_round(id, "fm_tanker" if id == "tanker" else "fm_van", out, spot.back.map(func(p: Dictionary) -> Vector2: return Geo.point(p)))
		# Where it parks is solid (people walk round to its bay), lengthwise along its way out.
		var half: Vector2 = VAN_SOLID.get(id, VAN_SOLID.van)
		var way: Vector2 = (out[1] - out[0]).abs()
		if way.y >= way.x:
			half = Vector2(half.y, half.x)
		solids.append(Rect2(out[0] - half, half * 2.0))
	if not board_up:
		board_up = true
		var at := Geo.point(layout.raw.board)
		solids.append(Geo.rect(at.x - 1.1, at.x + 1.1, at.y - 0.25, at.y + 0.25))


## Everyone on foot: vehicles wait for people in front of them.
func _people() -> Array:
	var out: Array[Vector2] = [hero.position]
	out.append_array(staff.positions())
	out.append_array(walkups.positions())
	return out


## Nobody walks through a vehicle on its way (parked ones stand on solid spots of their own).
func _place_vehicles() -> void:
	now = WallClock.now_ms()
	traffic.tick()
	car_rects = traffic.footprints()


func _work_town(dt: float) -> void:
	var stations: Array[Station] = []
	stations.assign(walkups.counters)
	staff.update(dt, stations, null, solids, func(s: Station) -> bool: return Geo.inside(hero.position, s.zone), null, car_rects)
	_water_round(dt)
	machines.update(dt, now, _crate_carriers)
	crops.update(dt, now, _pickers)
	crops.update(dt, now, _apple_pickers, "apple")
	livestock.update(dt, now, _crate_carriers)
	bakery.update(dt, now, _crate_carriers)
	deliveries.update(now)
	for van in van_ids:
		deliveries.load_van(van, Geo.rect_of(layout.raw.vans[van].bay), _crate_carriers, func(carrier: Carrier) -> void:
			if carrier == hero_carry:
				fx.sound("chip"))
	if state.unlocked.has("barn"):
		var stand := _outlet(null)
		barn.update(dt, _crate_carriers, stand.id if stand != null else "", stock, van_ids, deliveries)
	if not van_ids.is_empty():
		fleet.update(dt, func(van: String) -> float: return deliveries.trip_progress(van, now), func(van: String) -> float: return Data.tuning.vans[van].trip)
	# Standing in front of the orders board opens it (once each time).
	var on_spot := board_up and Geo.inside(hero.position, _board_zone)
	if on_spot and not _on_board_spot:
		orders_asked = true
	_on_board_spot = on_spot
	stock.update(_stalls, _crate_carriers)
	hero_carry.update(dt)
	walkups.vehicles = traffic.footprints()
	var serving := walkups.update(dt, _work)
	hero.scrubbing = serving or crops.harvesting.has(hero_carry) or livestock.packing.has(hero_carry) or bakery.packing.has(hero_carry)
	_animal_calls(dt)


## How hard each counter is worked this frame: the hero behind it, or a worker (the faster counts), sped up by its
## upgrade. Nobody can sell from an empty stand.
func _work(counter: WalkUps.Counter) -> Dictionary:
	if stock.total(counter.id) == 0:
		return {"rate": 0.0, "by_player": false}
	var by_staff := staff.rate_for(counter)
	var by_player := Perks.boost_here(state, "handWork") if Geo.inside(hero.position, counter.zone) else 0.0
	return {"rate": maxf(by_staff, by_player) / Economy.level_factor(_upgrade("speed"), state.level(counter.id + ".speed")), "by_player": by_player > 0.0 and by_player >= by_staff}


## The hero gives an order to a van, at the board. False if it can't be done.
func send_order(order_id: float, van: String) -> bool:
	if not deliveries.assign(order_id, van):
		return false
	flag(_flag("sent"))
	fx.sound("click")
	save_asked = true
	return true


# --- What the farm's work brings ----------------------------------------------------------------------------------


func _on_harvest(carrier: Carrier, plot: Crops.Plot) -> void:
	state.counts["harvest"] = state.counts.get("harvest", 0) + 1
	if carrier == hero_carry:
		fx.floater("+1 " + Data.crops[plot.crop].icon, Vector3(plot.at.x, 1.6, plot.at.y), "star")
		fx.sound("pop")
	fx.burst("sparkle", Vector3(plot.at.x, 0.4, plot.at.y), 8, 3.0, 0.8)


func _on_packed(carrier: Carrier, pen: Livestock.Pen) -> void:
	if carrier != hero_carry:
		return
	flag(_flag("packed" if pen.animal == "hens" else "bottled"))
	fx.floater("+1 " + Data.goods[Livestock.def(pen.animal).good].icon, Vector3(pen.table.x, 1.6, pen.table.y), "star")
	fx.sound("pop")


func _on_fed(carrier: Carrier) -> void:
	var at: Vector2 = livestock.feed_at()
	fx.burst("sparkle", Vector3(at.x, 0.6, at.y - 1.0), 10, 3.0, 0.8)
	if carrier == hero_carry:
		fx.sound("chip")


func _on_baked(carrier: Carrier, good: String) -> void:
	if carrier != hero_carry:
		return
	flag(_flag("baked"))
	fx.floater("+1 " + Data.goods[good].icon, Vector3(bakery.table.x, 1.6, bakery.table.y), "star")
	fx.sound("pop")


## A van is back: its order pays out at the yard.
func _on_delivered(order: Dictionary, van: String) -> void:
	# The Blue-Ribbon Trophy: the Buyer of the Day pays more.
	var buyer := Perks.here(state, "buyerOfDay") if order.get("special") == "buyer" else 0.0
	var pay := Geo.js_round(order.pay * (1.0 + _sum("payBonus") + buyer))
	cash.add("yard", pay)
	var at: Vector2 = layout.piles.get("yard", Geo.point(layout.raw.vans[van].route[0]))
	fx.floater("+%s 🚚" % Economy.format_cash(pay), Vector3(at.x, 1.4, at.y), "cash")
	# The county fair also pays gems, and a prize ribbon.
	if order.get("gems", 0) > 0:
		state.gems += order.gems
		state.counts["ribbon"] = state.counts.get("ribbon", 0) + 1
		fx.floater("🎀 +%d 💎" % int(order.gems), Vector3(at.x, 2.3, at.y), "star")
	fx.sound("ching")
	_on_paid(pay, 0.0, auto_vans, order.has("special"))


func _on_served(visitor: WalkUps.Visitor, counter: WalkUps.Counter) -> void:
	var basket := stock.take_basket(counter.id)
	var price := 0.0
	var icons := ""
	for good in basket:
		price += Data.goods[good].price
		icons += Data.goods[good].icon
	var quality := Economy.level_factor(_upgrade("quality"), state.level(counter.id + ".quality"))
	# The farmers' market's shoppers pay top prices.
	var market: float = Data.tuning.market.premium if counter.kind == "stall" else 1.0
	var pay := Geo.js_round(price * quality * (1.0 + _sum("payBonus")) * market * walkups.rush.get("payMultiplier", 1.0))
	# A bigger tip from a shopper the hero (or the staff) served, with the right perk.
	var tip := Geo.js_round(Economy.tip_for(pay, visitor.patience / visitor.patience_max, Data.tuning.customers) * Perks.boost_here(state, "tips" if visitor.manual else "staffTips"))
	cash.add(counter.id, pay + tip)
	var at: Vector2 = layout.piles.get(counter.id, counter.at)
	fx.floater("+%s %s" % [Economy.format_cash(pay), icons], Vector3(at.x, 1.2, at.y), "cash")
	if tip > 0.0:
		fx.floater("+%s tip" % Economy.format_cash(tip), Vector3(at.x + 0.6, 1.9, at.y), "tip")
	state.stars = Economy.next_stars(state.stars, "happy" if tip > 0.0 else "okay", Data.tuning.stars)
	fx.sound("ching")
	_on_paid(pay + tip, tip, not visitor.manual, false)


func _on_gave_up(visitor: WalkUps.Visitor) -> void:
	suggestions.lost_customer()
	state.stars = Economy.next_stars(state.stars, "angry", Data.tuning.stars)
	fx.floater("😠", Vector3(visitor.at.x, 2.2, visitor.at.y), "star")
	fx.sound("pop")


func _on_paid(amount: float, _tip: float, automated: bool, bonus: bool) -> void:
	count_mission("earn", amount)
	var kind := "bonus" if bonus else "staff" if automated else "hand"
	takings[kind] = takings.get(kind, 0.0) + amount
	if automated:
		paid_by_staff += 1
	else:
		paid_by_hand += 1
	# The town's steady staff takings: what it earns while the hero is elsewhere (one-offs left out).
	if automated and not bonus:
		income.add(clock, amount)
	else:
		flag(_flag("served"))


## How many of a good the farm has to hand: in the barn, on the bread table, packed at the pens, ripe in the fields.
func _on_hand(good: String) -> float:
	var n := maxi(0, barn.count(good) - int(barn.keep.call(good))) + bakery.made(good)
	for kind: String in HERD:
		if Livestock.def(kind).good == good:
			var pen := livestock.first(kind)
			n += livestock.packs(pen) if pen != null else 0
	for plot in crops.plots:
		if plot.crop == good and crops.ripe(plot, now):
			n += 1
	return n


# --- Where the farm's staff go ------------------------------------------------------------------------------------


func _bay(van: String) -> Vector2:
	return Geo.rect_of(layout.raw.vans[van].bay).get_center()


## The bay of the first van in the yard waiting for a good: {"at", "more"} or {}.
func _bay_wanting(good: String) -> Dictionary:
	for van in van_ids:
		var wants := deliveries.wants(van)
		if wants.get("good") == good:
			return {"at": _bay(van), "more": wants.more}
	return {}


## The first van bay waiting for something on a carrier's back, or null.
func _bay_for(carrier: Carrier) -> Variant:
	if carrier.stack.is_empty():
		return null
	for van in van_ids:
		var wants := deliveries.wants(van)
		if not wants.is_empty() and carrier.count(wants.good) > 0:
			return _bay(van)
	return null


## Where goods go to be sold: the stand or the market, whichever has least (and room), the market on a tie. From
## somewhere on the farm (`from`), a longer walk counts as more there already (one crate every OUTLET_WALK m). Null
## before there's any.
func _outlet(from: Variant) -> WalkUps.Counter:
	var best: WalkUps.Counter = null
	var least := INF
	for c in walkups.counters:
		if not stock.has_room(c.id):
			continue
		var load_there := stock.total(c.id) + (c.at.distance_to(from) / OUTLET_WALK if from != null else 0.0)
		if best == null or load_there < least or (load_there == least and c.kind == "stall" and best.kind != "stall"):
			best = c
			least = load_there
	if best == null and not walkups.counters.is_empty():
		best = walkups.counters[0]
	return best


## Middle of a stand's serving zone: where crates are handed over.
static func _drop_at(counter: WalkUps.Counter) -> Vector2:
	return counter.serving_zone.get_center()


## Deliver now rather than fill up first: the helper's back is half full and the stand has run out, or the helper is at
## the stand already, still handing things over.
func _deliver_now(carrier: Carrier, stand: WalkUps.Counter) -> bool:
	if stand == null or carrier.stack.is_empty() or not stock.has_room(stand.id):
		return false
	if StandStock.in_reach(carrier.position(), stand.serving_zone):
		return true
	return stock.total(stand.id) == 0 and carrier.stack.size() >= ceili(carrier.capacity() / 2.0)


## The growing vegetable or corn plot nearest a point (the orchard's trees are left to their picker), or null.
func _growing_plot(at: Vector2) -> Crops.Plot:
	var best: Crops.Plot = null
	var best_distance := INF
	for plot in crops.plots:
		if plot.crop == "apple" or crops.ripe(plot, now):
			continue
		var d := plot.at.distance_to(at)
		if d < best_distance:
			best = plot
			best_distance = d
	return best


## The old well at work: now and then (unless their load is full), the farmhand fills a watering can at the well and
## waters a field that's still growing (the well's faster crops, there to see).
func _water_round(dt: float) -> void:
	var hand := staff.helper_of("farmhand")
	if hand == null or not state.unlocked.has("well"):
		return
	var well: Vector2 = layout.pads.well
	if _water == IDLE:
		_water_due -= dt
		if _water_due > 0.0 or hand.carrier.full():
			return
		_water_plot = _growing_plot(hand.position)
		if _water_plot == null:
			_water_due = WATER_RETRY_SECONDS
			return
		_water = TO_WELL
		_water_took = 0.0
		return
	# Something in the way for too long: give it up until next time.
	_water_took += dt
	if _water_took > WATER_GIVE_UP_SECONDS:
		hand.holding = false
		_water = IDLE
		_water_due = WATER_EVERY_SECONDS
		return
	match _water:
		TO_WELL:
			if hand.position.distance_to(_fill_spot()) <= 0.4:
				staff.act("farmhand", FILL_SECONDS, well)
				hand.holding = true
				fx.burst("water", Vector3(well.x, 1.1, well.y), 6, 1.6, 0.3)
				_water = FILLING
		FILLING:
			if not staff.is_acting("farmhand"):
				# The plot may have ripened meanwhile: the nearest one still growing.
				var next := _growing_plot(hand.position)
				if next != null:
					_water_plot = next
				_water = TO_FIELD
		TO_FIELD:
			if hand.position.distance_to(_water_plot.at) <= 0.5:
				staff.act("farmhand", POUR_SECONDS, _water_plot.at)
				hand.holding = false
				fx.sound("spray")
				_water = WATERING
				_pour = 0.0
		WATERING:
			_pour -= dt
			if _pour <= 0.0:
				_pour = 0.18
				fx.burst("water", Vector3(_water_plot.at.x + (randf() - 0.5) * 1.6, 0.9, _water_plot.at.y + (randf() - 0.5) * 1.6), 3, 1.4, 0.4)
			if not staff.is_acting("farmhand"):
				_water = IDLE
				_water_due = WATER_EVERY_SECONDS
				_water_plot = null


func _fill_spot() -> Vector2:
	return layout.pads.well - Vector2(WELL_REACH, 0.0)


func _any_ripe(crop: String, taken := Callable()) -> bool:
	return crops.plots.any(func(p: Crops.Plot) -> bool: return p.crop == crop and crops.ripe(p, now) and not (taken.is_valid() and taken.call(p)))


## The farmhand's round: pick the nearest ripe plot until the crate stack is full (or nothing's ripe), then stock the
## stand. Hungry hens come first: then corn is picked before anything else, and taken to the feed store.
func _plan_farmhand(carrier: Carrier, at: Vector2) -> Variant:
	# On the watering round: to the well, then to the growing plot.
	if _water == TO_WELL or _water == FILLING:
		return _fill_spot()
	if (_water == TO_FIELD or _water == WATERING) and _water_plot != null:
		return _water_plot.at
	var stand := _outlet(at)
	var full := carrier.full()
	var feed_at: Variant = livestock.feed_at()
	var feeding := feed_at != null and livestock.hungry() and livestock.wants_feed()
	if feeding and carrier.count("corn") > 0 and (full or not _any_ripe("corn")):
		return feed_at
	# Plots to leave alone: the one the hero is picking, and the apple trees once the orchard has its own picker.
	var picker := state.unlocked.has("orchardhand")
	var taken := func(p: Crops.Plot) -> bool: return (picker and p.crop == "apple") or Geo.inside(hero.position, p.rect)
	if feeding and not full and not _deliver_now(carrier, stand):
		var corn := crops.nearest_ripe(at, now, func(p: Crops.Plot) -> bool: return p.crop != "corn" or taken.call(p))
		if corn != null:
			return corn.at
	if feeding and carrier.count("corn") > 0:
		return feed_at
	# The pickup parked between the fields: pick, and hand it all up at the tailgate (it takes it to the barn).
	if machines.pickup_waiting():
		var next: Crops.Plot = null if full else crops.nearest_ripe(at, now, taken)
		if not carrier.stack.is_empty() and next == null:
			return machines.tailgate.get_center()
		return next.at if next != null else null
	# A van waiting for a crop: pick that crop first, while any is ripe.
	var wanted := ""
	for van in van_ids:
		var good: String = deliveries.wants(van).get("good", "")
		if good == "veg" or good == "corn":
			wanted = good
			break
	var wanted_ripe := wanted != "" and _any_ripe(wanted, taken)
	var ripe: Crops.Plot = null if full else crops.nearest_ripe(at, now, func(p: Crops.Plot) -> bool: return (wanted_ripe and p.crop != wanted) or taken.call(p))
	var bay: Variant = _bay_for(carrier)
	if bay != null and ripe == null:
		return bay
	# Apples for the mill, while it's short of them: everything picked goes in at the barn doors (the barn passes it on).
	var mill: bool = bakery.open and carrier.count("apple") > 0 and barn.count("apple") < Data.tuning.bakery.reserve and barn.has_room()
	if mill and ripe == null:
		return barn.door.get_center()
	if ripe != null and not _deliver_now(carrier, stand):
		return ripe.at
	if bay != null:
		return bay
	if mill:
		return barn.door.get_center()
	if not carrier.stack.is_empty() and stand != null and stock.has_room(stand.id):
		return _drop_at(stand)
	return null


## The orchard picker's round: the nearest ripe apple tree until their back is full (or none is ripe), then in at the
## barn doors (the barn passes the apples on: the bakery's pies, the stalls, the vans). With the barn full, to whichever
## stall has room.
func _plan_orchardhand(carrier: Carrier, at: Vector2) -> Variant:
	var next: Crops.Plot = null
	if not carrier.full():
		next = crops.nearest_ripe(at, now, func(p: Crops.Plot) -> bool: return p.crop != "apple" or Geo.inside(hero.position, p.rect))
	if not carrier.stack.is_empty() and next == null:
		if barn.has_room():
			return barn.door.get_center()
		var stall := _outlet(at)
		if stall != null and stock.has_room(stall.id):
			return _drop_at(stall)
	return next.at if next != null else null


## The egg collector's and the milker's rounds: pack cartons or bottles at their pen, then take them to a van waiting
## for them, or else to the stand (sooner if it's empty).
func _plan_packer(kind: String, carrier: Carrier) -> Variant:
	var stand := _outlet(carrier.position())
	var pen := livestock.first(kind)
	var good: String = Livestock.def(kind).good
	var bay := _bay_wanting(good)
	var packs := livestock.packs(pen) if pen != null else 0
	var has := carrier.count(good)
	if not bay.is_empty() and has > 0 and (carrier.full() or packs == 0 or has >= bay.more):
		return bay.at
	if packs > 0 and not carrier.full() and (not bay.is_empty() or not _deliver_now(carrier, stand)):
		return pen.zone.get_center()
	if not bay.is_empty() and has > 0:
		return bay.at
	if not carrier.stack.is_empty() and stand != null and stock.has_room(stand.id):
		return _drop_at(stand)
	return null


## The baker's round: pick up the baking at the bread table, then to a van wanting it, or to the barn (nearer than the
## counters, and it passes the baking on to them and the vans), or to the stand or market.
func _plan_baker(carrier: Carrier) -> Variant:
	var stand := _outlet(carrier.position())
	var bay: Variant = _bay_for(carrier)
	var baked := bakery.total()
	if bay != null and (carrier.full() or baked == 0):
		return bay
	if not carrier.full() and baked > 0 and not _deliver_now(carrier, stand):
		return bakery.zone.get_center()
	if bay != null:
		return bay
	if carrier.stack.is_empty():
		return null
	if barn.has_room():
		return barn.door.get_center()
	if stand != null and stock.has_room(stand.id):
		return _drop_at(stand)
	return null


## The hens' voices, near their pens: {"cluck", how loud} goes to the scene as a sound with its loudness.
func _animal_calls(dt: float) -> void:
	for pen in livestock.pens:
		if pen.animal != "hens":
			continue
		var away := hero.position.distance_to(hero.position.clamp(pen.run.position, pen.run.end))
		var loud := clampf(1.0 - (away - CALL_NEAR) / CALL_FADE, 0.0, 1.0)
		# Out of earshot: the next time the hero comes near, they're heard soon after.
		if loud < 0.05:
			_call_in[pen.id] = CALL_FIRST
			continue
		_call_in[pen.id] = _call_in.get(pen.id, CALL_FIRST) - dt
		if _call_in[pen.id] > 0.0:
			continue
		fx.sound("cluck", loud)
		_call_in[pen.id] = (CLUCK_EVERY[0] + randf() * (CLUCK_EVERY[1] - CLUCK_EVERY[0])) / sqrt(minf(animals(pen.id), 6.0))


# --- The pointing hand --------------------------------------------------------------------------------------------


## A pointing hand for a newcomer to the farm: pick the ripe crops, carry them to the stand, serve, collect the cash,
## then on to the next pad, until the stand has a helper.
func _guide(_dt: float) -> Dictionary:
	var van_step := _van_guide()
	if not van_step.is_empty():
		return van_step
	# The first baking: pick it up at the bread table.
	if bakery.open and bakery.total() > 0 and not state.has_flag(_flag("baked")) and not state.unlocked.has("baker"):
		return _step(bakery.zone.get_center(), "guideBakery")
	if state.unlocked.has(GUIDE_UNTIL):
		return _milk_guide()
	if walkups.counters.is_empty():
		return {}
	var stand := walkups.counters[0]
	var waiting := stand.front() != null
	if not state.has_flag(_flag("served")):
		if stock.total(stand.id) > 0 and (hero_carry.stack.is_empty() or state.has_flag(_flag("stocked"))):
			return _step(_drop_at(stand), "guideServe") if waiting else {}
		return _harvest_or_stock(stand)
	var pile := cash.fullest_pile()
	if not pile.is_empty():
		return _step(pile.at, "guideCash")
	# The first eggs: pack a carton, then take it to the stand. (Not with a full back, which has no room for one: the
	# web game's hand points there all the same.)
	var coop := livestock.first("hens")
	if coop != null and not hero_carry.full() and not state.has_flag(_flag("packed")) and livestock.packs(coop) > 0:
		return _step(coop.zone.get_center(), "guideEggs")
	if hero_carry.count("eggs") > 0 and stock.stock(stand.id, "eggs") == 0:
		return _step(_drop_at(stand), "guideStock")
	# Someone waiting at an empty stand: go and pick more.
	if waiting and stock.total(stand.id) == 0 and not state.unlocked.has("farmhand"):
		return _harvest_or_stock(stand)
	return _step(pads.at, "guideBuild") if not pads.current.is_empty() and state.cash >= pads.owed() else {}


func _harvest_or_stock(stand: WalkUps.Counter) -> Dictionary:
	var ripe := crops.nearest_ripe(hero.position, now)
	if not hero_carry.stack.is_empty() and (hero_carry.full() or ripe == null):
		return _step(_drop_at(stand), "guideStock")
	return _step(ripe.at, "guideHarvest") if ripe != null else {}


func _milk_guide() -> Dictionary:
	var cows := livestock.first("cows")
	if cows == null or state.has_flag(_flag("bottled")) or livestock.packs(cows) == 0:
		return {}
	return _step(cows.zone.get_center(), "guideMilk")


## Until the driver comes, the vans need the hero: pick an order on the board, then carry the goods into the van.
func _van_guide() -> Dictionary:
	if van_ids.is_empty() or auto_vans:
		return {}
	for van in van_ids:
		var wants := deliveries.wants(van)
		if not wants.is_empty() and hero_carry.count(wants.good) > 0:
			return _step(_bay(van), "guideLoadVan")
	if not state.has_flag(_flag("sent")) and not deliveries.orders().is_empty() and van_ids.any(func(v: String) -> bool: return deliveries.at_yard(v) and deliveries.order_of(v).is_empty()):
		return _step(_board_zone.get_center(), "guideOrders")
	return _milk_guide()


static func _step(at: Vector2, text: String) -> Dictionary:
	return {"at": at, "text": text}
