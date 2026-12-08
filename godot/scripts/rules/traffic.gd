class_name Traffic
extends RefCounted
## Every car's journey: arrive from the road, wait in a bay's line, get washed, pay and leave. Patience drains while
## waiting; tips and stars follow from it. The web game's src/systems/traffic.ts, for the hand-wash bays (the
## forecourt, tunnel, finishing stations and Mini-Mart come with their pads).

const BUBBLE_SECONDS := 0.07

var bays: Array[Station] = []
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
	arrivals = Arrivals.new(pool, layout, state, lanes, fx, rand)
	_journeys = Journeys.new(self, layout, till, _departures)


## Adds the station a built pad provides: a hand-wash bay (or a finishing station).
func add_station(pad_id: String) -> void:
	var pad = Data.pad_by_id(pad_id)
	if pad == null:
		return
	var kind: String = "bay" if pad.effects.has("bay") else ("pump" if pad.effects.has("pump") else pad.effects.get("station", ""))
	if kind.is_empty() or not _layout.pads.has(pad_id):
		return
	for s in all():
		if s.id == pad_id:
			return
	var def := Data.station_def(kind)
	if def.flow == "forecourt" or def.flow == "conveyor" or def.get("size") == null:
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
	return bays + finishing


## The wash lanes: the bays.
func lanes() -> Array[Station]:
	return bays


## One frame: cars arrive, lines move up, stations are worked. `work(station) -> {"rate", "by_player"}`; `supplies`
## (null until the soap shelf): `take(station) -> bool`. True if the player is washing a car.
func update(dt: float, work: Callable, supplies: Object = null) -> bool:
	arrivals.update(dt)
	var player_working := false
	for lane in lanes():
		_journeys.advance_queue(lane)
		for car in lane.queue.duplicate():
			_wait(dt, car)
	for station in all():
		if _serve(dt, station, work.call(station), supplies):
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


## Mood bubbles over every car that is waiting.
func _update_moods() -> void:
	moods.clear()
	for lane in lanes():
		for car in lane.queue:
			if car.state == Car.QUEUED:
				moods.append({"car": car, "beside": false})
	for station in all():
		if station.customer != null and station.customer.state == Car.WAITING:
			moods.append({"car": station.customer, "beside": true})
