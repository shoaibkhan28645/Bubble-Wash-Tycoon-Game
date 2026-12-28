class_name WalkUps
extends RefCounted
## Walk-up businesses (a farm stand, a market stall): the web game's src/systems/walkups.ts. Visitors on foot come along
## a walkway and in by the counter's way in, join the back of its line, move up as it moves (first come, first
## served), are served at the window by the hero or a worker behind it, pay, and leave by the way out, which is never
## back through the line. A visitor who waits too long gives up, steps out of the line and leaves unhappy. The scene
## draws each visitor from `visitors`.

## What a visitor is doing.
enum { ARRIVING, QUEUED, WAITING, LEAVING, ANGRY }

## The first visitor at a new counter waits this long (as good as for ever).
const FIRST_PATIENCE := 3600.0
## Seconds a visitor waits for a vehicle in their way before walking round it.
const VEHICLE_WAIT_SECONDS := 2.5


## One visitor on foot.
class Visitor:
	## Which of the figures walking about this is (the scene keeps one body for each; a figure who left comes again as
	## someone else).
	var figure: int
	var state := ARRIVING
	## How far serving them has got (0..1).
	var progress := 0.0
	var patience: float
	var patience_max: float
	## The hero had a hand in serving them.
	var manual := false
	## Where they are, which way they face, the points still to walk to, and metres a second covered this frame.
	var at: Vector2
	var heading := 0.0
	var path: Array[Vector2] = []
	var ground_speed := 0.0
	## Carrying their shopping.
	var holding := false
	## Seconds they've waited for a vehicle in their way.
	var held := 0.0
	## The counter they're lining up at (null once served or gone), and the one they're walking in to, before they take a
	## place in its line.
	var counter: Counter = null
	var coming_to: Counter = null
	## The base price they pay (their mood decides the tip).
	var base_pay: float


## A walk-up counter (a stand's window): a line of visitors, served one at a time from behind the counter.
class Counter:
	extends Station
	## Visitors lined up, front first (the front one is at the window once there).
	var line: Array[Visitor] = []
	## Visitors walking in to it, not in line yet.
	var coming := 0
	## Where visitors stand, front first; which way they face at the window; the way in (to beside the back of the line)
	## and out (from the window, off the map); and how one leaving early steps out of the line first.
	var spots: Array[Vector2] = []
	var facing: float
	var enter: Array[Vector2] = []
	var exit: Array[Vector2] = []
	var aside: Vector2
	## Out of what it sells (a park stall waiting for supplies): nothing to do there till it's restocked.
	var out_of_stock := false
	## Where a worker counts as serving, as the map has it (`zone` is that with some room round it).
	var serving_zone: Rect2

	func _init(pad_id: String, station_kind: String, spot: Dictionary) -> void:
		serving_zone = Geo.rect_of(spot.zone)
		super(pad_id, station_kind, serving_zone.get_center(), serving_zone.size, Data.station_def(station_kind).padding)
		# Workers stand behind the middle of the counter.
		side = at
		for list: Array in [[spots, spot.queue], [enter, spot.enter], [exit, spot.exit]]:
			for p: Dictionary in list[1]:
				list[0].append(Geo.point(p))
		spots.resize(mini(spots.size(), int(def.get("queueSpots", spots.size()))))
		facing = spot.facing
		aside = Geo.point(spot.aside)

	## The visitor at the window, waiting to be served, or null.
	func front() -> Visitor:
		return line[0] if not line.is_empty() and line[0].state == WAITING else null

	## Someone at the window to serve (and something to sell them): staff don't stand at a stall with nothing to sell.
	func needs_work() -> bool:
		return front() != null and not out_of_stock

	func is_idle() -> bool:
		return line.is_empty()

	## Room for one more in line.
	func has_room() -> bool:
		return line.size() < spots.size()


var counters: Array[Counter] = []
var visitors: Array[Visitor] = []
## The town's story: a rival takes some visitors (below 1), or a rush where every visitor pays more ({"payMultiplier"};
## {} for none; dirt doesn't apply on foot).
var rate_factor := 1.0
var rush := {}
## The farm's vehicles on their way (their footprints) this frame: visitors don't walk through them.
var vehicles: Array[Rect2] = []
## Rewarded boost: serving goes this much faster.
var boost := 1.0
## (counter) -> bool: it has anything to sell; while it hasn't, its line waits without losing patience.
var stocked: Callable = func(_c: Counter) -> bool: return true
## Figures made so far, and the ones who've left (to come again).
var _figures := 0
var _spare: Array[int] = []
var _spawn_timer := 0.0
var _layout: TownLayout
var _state: GameState
## {"spawnSeconds", "patience", "walkSpeed", "pay": [low, high]}.
var _rules: Dictionary
var _entrances: Array[Vector2] = []
var _walkway_z: float
## () -> float: arrival speed-up, and extra patience, from what's built.
var _arrival_bonus: Callable
var _patience_bonus: Callable
## (visitor, counter): served; (visitor): gave up.
var _on_served: Callable
var _on_gave_up: Callable
var _rand: Callable


func _init(layout: TownLayout, state: GameState, rules: Dictionary, arrival_bonus: Callable, patience_bonus: Callable, on_served: Callable, on_gave_up: Callable, rand: Callable = randf) -> void:
	_layout = layout
	_state = state
	_rules = rules
	for p: Dictionary in layout.raw.entrances:
		_entrances.append(Geo.point(p))
	_walkway_z = layout.raw.walkwayZ
	_arrival_bonus = arrival_bonus
	_patience_bonus = patience_bonus
	_on_served = on_served
	_on_gave_up = on_gave_up
	_rand = rand


## Opens the counter a built pad provides.
func add_counter(pad_id: String, kind: String) -> void:
	var spot: Dictionary = _layout.raw.counters.get(pad_id, {})
	if spot.is_empty() or counters.any(func(c: Counter) -> bool: return c.id == pad_id):
		return
	counters.append(Counter.new(pad_id, kind, spot))


func _new_visitor(at: Vector2, base_pay: float, patience: float) -> Visitor:
	var v := Visitor.new()
	if _spare.is_empty():
		v.figure = _figures
		_figures += 1
	else:
		v.figure = _spare.pop_back()
	v.at = at
	v.base_pay = base_pay
	v.patience = patience
	v.patience_max = patience
	visitors.append(v)
	return v


## A new town opens with a visitor already waiting at the first window, as the car wash opens on a car in the bay: the
## first thing to do is right there. They wait as long as it takes.
func park_first() -> void:
	if counters.is_empty() or not counters[0].line.is_empty():
		return
	var counter := counters[0]
	var visitor := _new_visitor(counter.spots[0], Geo.js_round((_rules.pay[0] + _rules.pay[1]) / 2.0), FIRST_PATIENCE)
	visitor.heading = counter.facing
	visitor.counter = counter
	visitor.state = WAITING
	counter.line.append(visitor)


## Where visitors are (vehicles stop for them).
func positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for v in visitors:
		out.append(v.at)
	return out


## One frame. `rate(counter) -> {"rate", "by_player"}`: how hard each counter is being worked (the hero or a worker
## behind it). Returns true if the hero served someone.
func update(dt: float, rate: Callable) -> bool:
	_spawn(dt)
	var player_working := false
	for visitor: Visitor in visitors.duplicate():
		_walk(dt, visitor)
	for counter in counters:
		var front := counter.front()
		var work: Dictionary = rate.call(counter)
		if front != null and work.rate > 0.0:
			if work.by_player:
				front.manual = true
				player_working = true
			front.progress = minf(1.0, front.progress + (dt * work.rate * boost) / counter.def.get("seconds", 1.0))
			if front.progress >= 1.0:
				_serve(counter, front)
		front = counter.front()
		counter.show_progress(front != null, front.progress if front != null else 0.0, false)
	for visitor: Visitor in visitors.duplicate():
		if visitor.state != QUEUED and visitor.state != WAITING:
			continue
		if visitor.counter != null and not stocked.call(visitor.counter):
			continue
		visitor.patience -= dt
		if visitor.patience <= 0.0:
			_give_up(visitor)
	return player_working


## A new visitor when the timer says (the stars and what's built speed it up), heading for the shortest line. They take
## a place in it when they get there, so a long walk in doesn't hold up the line; as many again as it has spots can be
## on their way. One who finds the line full walks on by.
func _spawn(dt: float) -> void:
	if counters.is_empty():
		return
	_spawn_timer += dt
	# The Pumpkin Patch: shoppers come more often.
	var interval: float = Economy.spawn_seconds(_rules.spawnSeconds, _state.stars, Data.tuning.stars.arrivalPerStar, _arrival_bonus.call()) / rate_factor / Perks.boost_here(_state, "arrivals")
	if _spawn_timer < interval:
		return
	var counter: Counter = null
	var fewest := 0
	for c in counters:
		var busy := c.line.size() + c.coming
		if busy < c.spots.size() * 2 and (counter == null or busy < fewest):
			counter = c
			fewest = busy
	if counter == null:
		return
	_spawn_timer = 0.0
	var from := _entrances[floori(_rand.call() * _entrances.size())]
	var low: float = _rules.pay[0]
	var high: float = _rules.pay[1]
	var pay: float = Geo.js_round(low + (high - low) * _rand.call()) * rush.get("payMultiplier", 1.0)
	var visitor := _new_visitor(from, pay, _rules.patience * (1.0 + _patience_bonus.call()))
	# Along the walkway, then in by the counter's way in.
	visitor.coming_to = counter
	counter.coming += 1
	visitor.path.append(Vector2(counter.enter[0].x, _walkway_z))
	visitor.path.append_array(counter.enter)


## Lines up at a counter, from beside the back of its line: to the next free spot, at the back.
func _join(visitor: Visitor, counter: Counter) -> void:
	counter.coming -= 1
	visitor.coming_to = null
	visitor.counter = counter
	visitor.state = ARRIVING
	counter.line.append(visitor)
	var spot := counter.spots[counter.line.size() - 1]
	visitor.path = [Vector2(counter.enter.back().x, spot.y), spot]


func _serve(counter: Counter, visitor: Visitor) -> void:
	visitor.progress = 0.0
	_leave_line(visitor)
	visitor.state = LEAVING
	visitor.holding = true
	_on_served.call(visitor, counter)
	# Out by the way out, from the window.
	visitor.path = counter.exit.slice(1)


## Out of patience: steps out of the line and leaves by the way out, unhappy and unserved.
func _give_up(visitor: Visitor) -> void:
	var counter := visitor.counter
	_leave_line(visitor)
	visitor.state = ANGRY
	_on_gave_up.call(visitor)
	if counter == null:
		return
	visitor.path = [visitor.at + counter.aside]
	visitor.path.append_array(counter.exit.slice(1))


func _leave_line(visitor: Visitor) -> void:
	var counter := visitor.counter
	visitor.counter = null
	if counter == null:
		return
	counter.line.erase(visitor)
	# Everyone behind steps up a spot.
	for k in counter.line.size():
		var v := counter.line[k]
		var spot := counter.spots[k]
		if not v.path.is_empty():
			v.path[v.path.size() - 1] = spot
		elif v.at != spot:
			v.path = [spot]
			v.state = QUEUED


func _walk(dt: float, visitor: Visitor) -> void:
	visitor.ground_speed = 0.0
	if visitor.path.is_empty():
		return
	# A vehicle in the way: wait for it to pass, and if it stands there, walk round it.
	var car := RoadRules.car_in(visitor.at, visitor.path[0], vehicles)
	if car >= 0:
		visitor.held += dt
		if visitor.held < VEHICLE_WAIT_SECONDS:
			return
		visitor.held = 0.0
		var way := RoadRules.around_car(visitor.at, visitor.path[0], vehicles[car])
		way.append_array(visitor.path)
		visitor.path = way
	else:
		visitor.held = 0.0
	var budget: float = _rules.walkSpeed * dt
	while budget > 0.0 and not visitor.path.is_empty():
		var d := visitor.path[0] - visitor.at
		var dist := d.length()
		if dist > 1e-4:
			visitor.heading = Geo.heading(d)
		if dist <= budget:
			visitor.at = visitor.path.pop_front()
			budget -= dist
		else:
			visitor.at += d / dist * budget
			budget = 0.0
	visitor.ground_speed = _rules.walkSpeed
	if visitor.path.is_empty():
		_arrive(visitor)


func _arrive(visitor: Visitor) -> void:
	# Beside the counter they came for: into its line, or on their way if it's full (no harm done).
	var to := visitor.coming_to
	if to != null and visitor.counter == null:
		if to.has_room():
			_join(visitor, to)
			return
		# Full: they turn round and go back the way they came, off the map by the nearer end of the walkway.
		to.coming -= 1
		visitor.coming_to = null
		visitor.state = LEAVING
		var back := to.enter.slice(0, -1)
		back.reverse()
		var street := Vector2(to.enter[0].x, _walkway_z)
		var away := _entrances[0]
		for e in _entrances:
			if absf(e.x - street.x) < absf(away.x - street.x):
				away = e
		back.append(street)
		back.append(away)
		visitor.path = back
		return
	if visitor.counter != null:
		# At the window (front of the line): wait to be served, facing the counter. Further back: wait in line.
		visitor.state = WAITING if visitor.counter.line[0] == visitor else QUEUED
		visitor.heading = visitor.counter.facing
		return
	# Walked off the map: gone.
	visitors.erase(visitor)
	_spare.append(visitor.figure)
