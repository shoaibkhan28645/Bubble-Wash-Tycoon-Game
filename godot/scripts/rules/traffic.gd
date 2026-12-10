class_name Traffic
extends RefCounted
## Every car's journey: arrive from the road, fill up at the forecourt, wait in a wash lane's line, get washed (by
## hand in a bay or on the tunnel's conveyor), on through the finishing stations, pay and leave; the drivers who want
## a snack walk over to the Mini-Mart while they fill up. Patience drains while waiting; tips and stars follow from
## it. The web game's src/systems/traffic.ts.

const BUBBLE_SECONDS := 0.07

var bays: Array[Station] = []
var tunnel: Tunnel = null
var forecourt: Forecourt
## The Mini-Mart across the road, where drivers at the pumps buy snacks.
var mart: Mart
## Drivers who get out while waiting in line (the vending machine): an object with update(dt, lanes) and positions(),
## or null.
var drivers: Object = null
## Dryer, waxing station and garage, in the order cars visit them.
var finishing: Array[Station] = []
var arrivals: Arrivals
## Wash speed multiplier (2 during the rewarded speed boost).
var boost := 1.0
## Every car waiting, for the mood bubbles: [{"car", "beside"}] (beside: at a station, not in a line).
var moods: Array[Dictionary] = []
var till: Till
var _layout: TownLayout
var _state: GameState
var _fx: Fx
var _departures: Departures
var _journeys: Journeys
var _bubble_timer := 0.0


func _init(pool: CarPool, layout: TownLayout, state: GameState, cash: CashSystem, fx: Fx, on_paid: Callable, rand: Callable = randf) -> void:
	_layout = layout
	_state = state
	_fx = fx
	till = Till.new(layout, state, cash, fx, on_paid)
	_departures = Departures.new(pool, fx, func(_car: Car) -> void: pass)
	forecourt = Forecourt.new(layout)
	# (Served, the snack goes on the car's bill.)
	mart = Mart.new(layout, func(_car: Car, at: Vector2) -> void:
		fx.floater("🥤", Vector3(at.x, 2.2, at.y), "tip")
		fx.sound("pick"))
	arrivals = Arrivals.new(pool, layout, state, lanes, forecourt, mart.selling, fx, rand)
	_journeys = Journeys.new(self, layout, till, _departures)


## Where the valet is needed (a car it just moved), or null.
func valet_call() -> Variant:
	return arrivals.valet_call


## Calls `fn` whenever a customer leaves unhappy.
func on_lost_customer(fn: Callable) -> void:
	till.on_angry = fn


## Adds the station a built pad provides: a bay, a fuel pump, the tunnel, the dryer, waxing station or garage.
func add_station(pad_id: String) -> void:
	var pad = Data.pad_by_id(pad_id)
	if pad == null:
		return
	if pad.effects.get("mart", false):
		mart.is_open = true
	var kind: String = "bay" if pad.effects.has("bay") else ("pump" if pad.effects.has("pump") else pad.effects.get("station", ""))
	if kind.is_empty() or not _layout.pads.has(pad_id):
		return
	for s in all():
		if s.id == pad_id:
			return
	var def := Data.station_def(kind)
	if def.flow == "forecourt":
		forecourt.add_pump(pad_id)
		return
	if def.flow == "conveyor":
		tunnel = Tunnel.new(_layout.pads[pad_id], _layout.sizes.tunnel)
		return
	if def.get("size") == null:
		return
	var station := Station.new(pad_id, kind, _layout.pads[pad_id], _layout.sizes[def.size], def.padding)
	# Washers stand inside the bay, between the car and its outer wall.
	station.side = Station.work_spot(def, station.at)
	if def.flow == "lane":
		bays.append(station)
	else:
		finishing.append(station)
		finishing.sort_custom(func(a: Station, b: Station) -> bool: return a.at.y < b.at.y)


func all() -> Array[Station]:
	var out: Array[Station] = bays.duplicate()
	if tunnel != null:
		out.append(tunnel)
	out.append_array(finishing)
	out.append_array(forecourt.pumps)
	if mart.is_open:
		out.append(mart.counter)
	return out


## The wash lanes: the bays and the tunnel.
func lanes() -> Array[Station]:
	if tunnel == null:
		return bays
	var out: Array[Station] = bays.duplicate()
	out.append(tunnel)
	return out


## A car is in the tunnel (its brushes spin fast).
func tunnel_busy() -> bool:
	return tunnel != null and not tunnel.inside.is_empty()


## One frame: cars arrive, lines move up, stations are worked. `work(station) -> {"rate", "by_player"}`; `supplies`
## (null until the soap shelf): `take(station) -> bool`. True if the player is washing a car.
func update(dt: float, work: Callable, supplies: Object = null) -> bool:
	arrivals.update(dt)
	var player_working := false
	for lane in lanes():
		_journeys.advance_queue(lane)
		for car in lane.queue.duplicate():
			_wait(dt, car)
	if drivers != null:
		drivers.update(dt, lanes())
	forecourt.advance()
	for car in forecourt.line.duplicate():
		_wait(dt, car)
	for station: Station in bays + finishing + forecourt.pumps:
		if _serve(dt, station, work.call(station), supplies):
			player_working = true
	if tunnel != null:
		tunnel.run(dt * boost, _state.level("tunnel.speed"), supplies,
			func(car: Car) -> void: _bubbles(dt, car),
			func(car: Car) -> void: _finish_job(tunnel, car),
			func(car: Car) -> void: _journeys.drain_patience(car, dt),
			func(car: Car) -> void: _journeys.move_on(dt, tunnel, car))
	if mart.is_open:
		var till_work: Dictionary = work.call(mart.counter)
		# The checkout's speed upgrade (the clerk's own is in their rate).
		mart.update(dt, till_work.rate / Economy.level_factor(Data.upgrades.kinds.speed, _state.level("mart.speed")), boost)
		if till_work.by_player and mart.counter.serving:
			player_working = true
	_departures.update(dt)
	_update_moods()
	return player_working


## A car in line: drive up and lose patience.
func _wait(dt: float, car: Car) -> void:
	car.update(dt, Data.tuning.cars.speed)
	if car.state == Car.ARRIVING and car.is_arrived():
		car.state = Car.QUEUED
	if car.state != Car.QUEUED:
		return
	car.waited += dt
	_journeys.drain_patience(car, dt)


## The car in a bay or finishing station: drive in, get served, then move on. True if the player worked it.
func _serve(dt: float, station: Station, w: Dictionary, supplies: Object) -> bool:
	var car := station.customer
	if car == null:
		station.show_progress(false, 0.0, false)
		return false
	car.update(dt, Data.tuning.cars.speed)
	if car.state == Car.ENTERING and car.is_arrived():
		car.state = Car.WAITING
		# Pulled up at a pump: the driver who wants a snack walks over to the Mini-Mart.
		if station.def.flow == "forecourt" and car.wants("snack"):
			if mart.selling():
				mart.send_shopper(car, station)
			else:
				car.needs = car.needs.filter(func(n: String) -> bool: return n != "snack")
	var by_player := false
	var stalled := false
	if car.state == Car.WAITING:
		if not car.supplied and not station.supply.is_empty() and supplies != null:
			car.supplied = supplies.take(station)
		stalled = not station.supply.is_empty() and not car.supplied
		if w.rate > 0.0 and not stalled:
			by_player = w.by_player
			if by_player:
				car.manual = true
			var seconds := Economy.job_seconds(station.id, station.kind, car.def.dirt, _state.unlocked, _state.levels, by_player)
			car.progress = minf(1.0, car.progress + (dt * w.rate * boost) / seconds)
			# Hand washing scrubs the mud off as it goes.
			if station.def.serves == "wash":
				car.clean = car.progress
				car.look_clean = car.clean
			if station.def.fx == "fuel":
				_fx.sound("glug")
			else:
				_bubbles(dt, car)
			if car.progress >= 1.0:
				_finish_job(station, car)
		else:
			_journeys.drain_patience(car, dt)
	var hurry: bool = station.def.ring == "gauge" and car.patience / car.patience_max < Data.tuning.customers.moodHappy
	station.show_progress(car.state == Car.WAITING, car.progress, stalled, hurry)
	if car.state == Car.DONE:
		_journeys.move_on(dt, station, car)
	return by_player


func _bubbles(dt: float, car: Car) -> void:
	_bubble_timer -= dt
	if _bubble_timer > 0.0:
		return
	var p := car.position
	var width: float = car.def.size[0]
	_fx.burst("bubble", Vector3(p.x, 0.9 + randf() * 0.6, p.y), 2, 1.6, width)
	_fx.burst("water", Vector3(p.x, 1.4, p.y), 3, 3.2, width)
	_bubble_timer = BUBBLE_SECONDS


func _finish_job(station: Station, car: Car) -> void:
	car.state = Car.DONE
	car.timer = 0.0
	var def := station.def
	if def.serves != null:
		car.served.append(def.serves)
	# Every stage built at the stations it stands in for.
	for at in def.stages:
		car.stages.append_array(Economy.built_stages(_state.unlocked, at))
	# Quality is the wash's: it doesn't stack with the other stations a car passes.
	if def.serves == "wash":
		car.quality = Economy.level_factor(Data.upgrades.kinds.get("quality"), _state.level(station.id + ".quality"))
	var p := car.position
	var width: float = car.def.size[0]
	if def.fx == "fuel":
		_fx.burst("sparkle", Vector3(p.x, 1.2, p.y), 10, 4.0, width)
		_fx.sound("fueled")
		return
	_fx.burst("sparkle", Vector3(p.x, 1.4, p.y), 26 if def.fx == "polish" else 16, 5.0, width)
	_fx.sound("sparkle")


## A car is being served at a station of this kind.
func busy(kind: String) -> bool:
	for s in finishing:
		if s.kind == kind and s.customer != null and s.customer.state == Car.WAITING:
			return true
	return false


## A driver bought a can at the vending machine.
func sell_snack(at: Vector2) -> void:
	till.sell_snack(at)


## Mood bubbles over every car that is waiting.
func _update_moods() -> void:
	moods.clear()
	for lane in lanes():
		for car in lane.queue:
			if car.state == Car.QUEUED:
				moods.append({"car": car, "beside": false})
	for car in forecourt.line:
		if car.state == Car.QUEUED:
			moods.append({"car": car, "beside": false})
	for station: Station in bays + finishing:
		if station.customer != null and station.customer.state == Car.WAITING:
			moods.append({"car": station.customer, "beside": true})
	# At the pump the gauge ring shows while filling up; the bubble only if it then waits for room in a wash lane.
	for pump in forecourt.pumps:
		if pump.customer != null and pump.customer.state == Car.DONE:
			moods.append({"car": pump.customer, "beside": true})
	if tunnel != null:
		for car in tunnel.inside:
			if car.state == Car.WAITING and not car.supplied:
				moods.append({"car": car, "beside": true})
