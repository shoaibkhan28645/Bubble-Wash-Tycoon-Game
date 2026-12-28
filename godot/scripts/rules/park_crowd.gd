class_name ParkCrowd
extends RefCounted
## The theme park's visitors, its ticket booth and stalls, and its rides. Visitors come along the pavement, line up at
## the ticket booth and buy a ticket, then go round the park ticking off a wish list: each ride or stall they want, the
## one with the shortest line next. Families, pairs of teenagers and couples share a list and wait for each other.
## Visitors who wait too long in a line give up and go home; done, they leave by the gate. The web game's ParkCrowd
## (src/systems/park.ts); the scene draws each visitor from `visitors`.

## Where a visitor is in their day out: on the way to the booth or a stop's line; in a line (the booth's, a stall's or a
## ride's); walking round a ride's platform to a seat; in the seat; walking off after it stopped; on the way to a bench,
## and sitting on it a while; hanging about (every line they want is full, so they wait a moment and look again); waiting
## for the rest of their group (by the way out of a ride); done (or fed up), on the way out of the park.
enum { WALKING, LINE, BOARDING, SEATED, OFF_RIDE, TO_REST, RESTING, IDLE, REGROUP, HOME }

## The stall visitors look in on their way out (not on their wish lists).
const GIFT_SHOP := "giftshop"
## The first visitor at a new park waits this long (as good as for ever).
const FIRST_PATIENCE := 3600.0
## Seconds a visitor hangs about before looking again, when every line they want is full.
const IDLE_SECONDS := 3.0


## One visitor to the park.
class Visitor:
	extends WalkUps.Visitor
	var step := WALKING
	## A child (drawn smaller, and a little slower).
	var child := false
	## What they still want to do, by attraction id (a ride's or a stall's pad), and how many wishes they had when they
	## bought their ticket (all ticked off makes a perfect day).
	var wishes: Array[String] = []
	var wished := 0
	## The ride they're lining up for or on, their seat on it, and their place in its line; and the ride they're walking to,
	## before they take a place in its line.
	var ride: ParkRide = null
	var seat := -1
	var slot := -1
	var ride_heading: ParkRide = null
	## Height above the ground (up on a platform).
	var y := 0.0
	## The bench seat they're resting on ({"at", "facing", "taken"}, or {}), and seconds left there (or waiting about).
	var bench := {}
	var rest_left := 0.0
	## They've had their ticket.
	var ticket := false
	## What they last bought at a stall (its kind: what they're holding), and seconds until they've finished it.
	var bought := ""
	var snack_left := 0.0
	## Had their look in the gift shop on the way out (or passed it by).
	var shopped := false
	## The Visitor of the Day: a celebrity with a long wish list, paying five times over for a perfect day.
	var vip := false
	## On a school trip: one of the class off the school bus.
	var trip := false
	## The family, pair of teenagers or couple they came with, or null.
	var group: Group = null
	## What they've paid so far today.
	var spent := 0.0
	## Off the map.
	var gone := false
	## How many times they've waved (goodbye, after a perfect day): the scene waves them each time it goes up.
	var waves := 0


## Visitors who came together: they share a wish list and go round as one, waiting for each other between rides.
class Group:
	## "family", "teens" or "couple".
	var kind := ""
	var members: Array[Visitor] = []
	## The wish list the first of them to get a ticket made ([] until then); the others get the same.
	var wishes: Array[String] = []


var counters: Array[WalkUps.Counter] = []
var rides: Array[ParkRide] = []
var visitors: Array[Visitor] = []
## The benches' seats: [{"at": Vector2, "facing": float, "taken": Visitor or null}].
var bench_seats: Array[Dictionary] = []
## The town's story: a rival takes some visitors (below 1), or a rush where everyone pays more ({"payMultiplier"}, {}).
var rate_factor := 1.0
var rush := {}
## Rewarded boost: serving goes this much faster.
var boost := 1.0
## (counter) -> bool: it has anything to sell; while it hasn't, its line waits (losing patience at half the rate).
var stocked: Callable = func(_c: WalkUps.Counter) -> bool: return true
## (counter) -> bool: anyone's serving at a window now (its worker, or the hero there). A stall built before its worker's
## hired works only while the hero's there; left alone, it costs its sales, not the rating.
var served: Callable = func(_c: WalkUps.Counter) -> bool: return true
## (ride) -> bool: a worn-out ride may break down now (the game keeps it to one at a time, and not too early).
var can_break: Callable = func(_r: ParkRide) -> bool: return true
## A storm: outdoor rides close (their lines wait without minding); indoor rides and stalls carry on.
var storm := false
## Where the mascot is cheering people up (Vector2, or null): visitors in a line this close lose patience more slowly.
var calm: Variant = null

# What happened, for the town: a ticket sold or a stall served (visitor, counter); someone gave up waiting and went home
# (visitor, where: a counter's id, "ride:<id>" or "idle"); a ride went round (ride, launch); someone finished every wish on
# their list and is going home happy (visitor); a ride wore out and broke down (ride); it was fixed, or a worn one serviced
# (ride, by the hero); someone finished their snack here (at, visitor); someone has their ticket and their wishes (visitor).
var on_served: Callable = func(_v: Visitor, _c: WalkUps.Counter) -> void: pass
var on_gave_up: Callable = func(_v: Visitor, _where: String) -> void: pass
var on_launch: Callable = func(_r: ParkRide, _l: Dictionary) -> void: pass
var on_perfect_day: Callable = func(_v: Visitor) -> void: pass
var on_broken: Callable = func(_r: ParkRide) -> void: pass
var on_fixed: Callable = func(_r: ParkRide, _by_hero: bool) -> void: pass
var on_serviced: Callable = func(_r: ParkRide, _by_hero: bool) -> void: pass
var on_litter: Callable = func(_at: Vector2, _v: Visitor) -> void: pass
var on_wishes: Callable = func(_v: Visitor) -> void: pass

## Rides in their opening rush, and the seconds left of it.
var _openings := {}
var _spawn_timer := 0.0
## Figures made so far, and the ones who've left, grown-ups' and children's (to come again).
var _figures := 0
var _spare := {false: [], true: []}
var _layout: TownLayout
var _state: GameState
var _rules: Dictionary = Data.tuning.park
var _entrances: Array[Vector2] = []
var _walkway_z: float
var _leave: Vector2
var _way_out: Array[Vector2] = []
## () -> float: arrival speed-up, and extra patience, from what's built.
var _arrival_bonus: Callable
var _patience_bonus: Callable
## (from, to) -> Array[Vector2]: a walking route between two points round what's built.
var _route: Callable
var _rand: Callable


func _init(layout: TownLayout, state: GameState, arrival_bonus: Callable, patience_bonus: Callable, route: Callable, rand: Callable = randf) -> void:
	_layout = layout
	_state = state
	_arrival_bonus = arrival_bonus
	_patience_bonus = patience_bonus
	_route = route
	_rand = rand
	for p: Dictionary in layout.raw.entrances:
		_entrances.append(Geo.point(p))
	_walkway_z = layout.raw.walkwayZ
	_leave = Geo.point(layout.raw.leave)
	for p: Dictionary in layout.raw.out:
		_way_out.append(Geo.point(p))


## Opens the ticket booth or a stall a built pad provides.
func add_counter(pad_id: String, kind: String) -> void:
	var spot: Dictionary = _layout.raw.counters.get(pad_id, {})
	if not spot.is_empty() and counter(pad_id) == null:
		counters.append(WalkUps.Counter.new(pad_id, kind, spot))


func counter(id: String) -> WalkUps.Counter:
	for c in counters:
		if c.id == id:
			return c
	return null


func ride(id: String) -> ParkRide:
	for r in rides:
		if r.id == id:
			return r
	return null


## The ticket booth, or null.
func booth() -> WalkUps.Counter:
	for c in counters:
		if c.def.serves == "ticket":
			return c
	return null


## Opens a ride a built pad provides (null if it's no ride, or open already).
func add_ride(pad_id: String, kind: String) -> ParkRide:
	var spot: Dictionary = _layout.raw.rides.get(pad_id, {})
	if spot.is_empty() or not Data.rides.has(kind) or ride(pad_id) != null:
		return null
	var r := ParkRide.new(pad_id, Data.rides[kind], spot)
	rides.append(r)
	return r


## A ride just built: for its first few minutes everyone wants a go (it's far likelier to be on a new visitor's list).
func open_ride(id: String) -> void:
	_openings[id] = _rules.opening.seconds


## Seconds left of a ride's opening rush (0: none).
func opening_left(id: String) -> float:
	return _openings.get(id, 0.0)


## Puts out the seats of a built pad's benches.
func add_benches(pad_id: String) -> void:
	var benches: Dictionary = _layout.raw.benches.get(pad_id, {})
	for p: Dictionary in benches.get("seats", []):
		var at := Geo.point(p)
		if not bench_seats.any(func(s: Dictionary) -> bool: return s.at == at):
			bench_seats.append({"at": at, "facing": benches.facing, "taken": null})


## Where visitors are on the ground (the player and staff walk round them).
func positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for v in visitors:
		if v.step != SEATED and v.y == 0.0:
			out.append(v.at)
	return out


## A new park opens with a visitor already waiting at the ticket booth's window: the first thing to do is right there.
## They wait as long as it takes.
func park_first() -> void:
	var b := booth()
	if b == null or not b.line.is_empty():
		return
	var visitor := _new_visitor(b.spots[0], false, FIRST_PATIENCE)
	visitor.counter = b
	visitor.state = WalkUps.WAITING
	visitor.step = LINE
	visitor.heading = b.facing
	b.line.append(visitor)


## One frame. `work(counter) -> {"rate", "by_player"}`: how hard each counter is being worked (the hero or a worker behind
## it); `lever(ride) -> {"hero", "staff", "mechanic", "wait_full"}`: who stands at each ride's lever. True if the hero
## served someone.
func update(dt: float, work: Callable, lever: Callable) -> bool:
	for id: String in _openings.keys():
		if _openings[id] <= dt:
			_openings.erase(id)
		else:
			_openings[id] -= dt
	_spawn(dt)
	for visitor: Visitor in visitors.duplicate():
		_walk(dt, visitor)
	var player_working := false
	for c in counters:
		var front := c.front() as Visitor
		c.out_of_stock = not stocked.call(c)
		var rate: Dictionary = work.call(c)
		if front != null and rate.rate > 0.0 and not c.out_of_stock:
			if rate.by_player:
				front.manual = true
				player_working = true
			front.progress = minf(1.0, front.progress + (dt * rate.rate * boost) / c.def.get("seconds", 1.0))
			if front.progress >= 1.0:
				_serve(c, front)
		front = c.front() as Visitor
		c.show_progress(front != null, front.progress if front != null else 0.0, false)
	for r in rides:
		r.paused = storm and not r.def.get("indoor", false)
		_run_ride(dt, r, lever.call(r))
	for visitor: Visitor in visitors.duplicate():
		if visitor.snack_left > 0.0:
			visitor.snack_left -= dt
			# Finished: the wrapper's dropped (unless they're up on a ride or in a seat; then on the next step).
			if visitor.snack_left <= 0.0:
				if visitor.step == WALKING or visitor.step == LINE or visitor.step == IDLE:
					visitor.holding = false
					on_litter.call(visitor.at, visitor)
				else:
					visitor.snack_left = 0.5
		if visitor.step != LINE:
			continue
		# Sheltering from a storm in an outdoor ride's line, nobody minds the wait.
		if visitor.ride != null and visitor.ride.paused:
			continue
		var slower: float = _rules.mascot.calmFactor if calm != null and visitor.at.distance_to(calm) < _rules.mascot.calmRadius else 1.0
		visitor.patience -= (dt / 2.0 if visitor.counter != null and not stocked.call(visitor.counter) else dt) * slower
		if visitor.patience <= 0.0:
			_give_up(visitor)
	for visitor: Visitor in visitors.duplicate():
		match visitor.step:
			RESTING:
				visitor.rest_left -= dt
				if visitor.rest_left <= 0.0:
					_stand_up(visitor)
			REGROUP:
				visitor.rest_left -= dt
				if visitor.rest_left <= 0.0:
					_leave_group(visitor)
					if visitor.step == REGROUP:
						_next(visitor)
			IDLE:
				visitor.rest_left -= dt
				visitor.patience -= dt
				if visitor.patience <= 0.0:
					_give_up(visitor)
				elif visitor.rest_left <= 0.0:
					var b := booth()
					if visitor.ticket:
						_next(visitor)
					elif b != null and b.line.size() < b.spots.size():
						b.coming += 1
						visitor.coming_to = b
						_join_counter(visitor, b)
					else:
						visitor.rest_left = IDLE_SECONDS
	return player_working


func _new_visitor(at: Vector2, child: bool, patience: float) -> Visitor:
	var v := Visitor.new()
	if _spare[child].is_empty():
		v.figure = _figures
		_figures += 1
	else:
		v.figure = _spare[child].pop_back()
	v.child = child
	v.at = at
	v.base_pay = _rules.visitors.ticket * rush.get("payMultiplier", 1.0)
	v.patience = patience
	v.patience_max = patience
	visitors.append(v)
	return v


func _entrance() -> Vector2:
	return _entrances[floori(_rand.call() * _entrances.size())]


func _patience() -> float:
	return _rules.visitors.patience * (1.0 + _patience_bonus.call())


## On their way to the ticket booth, `along` first (the pavement's corner by its way in).
func _to_booth(visitor: Visitor, b: WalkUps.Counter, along: Vector2) -> void:
	visitor.coming_to = b
	b.coming += 1
	visitor.path = [along]
	visitor.path.append_array(b.enter)


## A new visitor when the timer says (stars and what's built bring them sooner), on their way to the ticket booth.
func _spawn(dt: float) -> void:
	var b := booth()
	if b == null:
		return
	# The Topiary Garden: visitors come more often.
	var interval: float = Economy.spawn_seconds(_rules.visitors.spawnSeconds, _state.stars, Data.tuning.stars.arrivalPerStar, _arrival_bonus.call()) / rate_factor / Perks.boost_here(_state, "arrivals")
	_spawn_timer += dt
	if _spawn_timer < interval:
		return
	if b.line.size() + b.coming >= b.spots.size() * 2 or visitors.size() >= _rules.visitors.max:
		return
	_spawn_timer = 0.0
	var from := _entrance()
	var patience := _patience()
	var corner := Vector2(b.enter[0].x, _walkway_z)
	# Now and then a family, a pair of teenagers or a couple, walking in together.
	if _rand.call() < _rules.groups.chance and visitors.size() + 3 <= _rules.visitors.max:
		var group := Group.new()
		group.kind = _pick(_rules.groups.kinds)
		var family := group.kind == "family"
		var size: int = 2 + floori(_rand.call() * 2.0) if family else 2
		for i in size:
			var visitor := _new_visitor(from + Vector2(i * 0.6, (i % 2) * 0.4), family and i > 0, patience)
			visitor.group = group
			group.members.append(visitor)
			_to_booth(visitor, b, corner)
		return
	_to_booth(_new_visitor(from, _rand.call() < _rules.visitors.childChance, patience), b, corner)


## One of `weights`' keys, picked in proportion to its weight.
func _pick(weights: Dictionary) -> String:
	var total := 0.0
	for key: String in weights:
		total += weights[key]
	var at: float = _rand.call() * total
	for key: String in weights:
		at -= weights[key]
		if at < 0.0:
			return key
	return weights.keys().back()


## The Visitor of the Day arrives at an entrance and heads for the ticket booth: a celebrity with a long wish list and
## plenty of patience. Null if there's no booth yet.
func spawn_vip() -> Visitor:
	var b := booth()
	if b == null:
		return null
	var from := _entrance()
	var visitor := _new_visitor(from, false, _patience() * _rules.vip.patience)
	visitor.vip = true
	_to_booth(visitor, b, Vector2(from.x, _walkway_z))
	return visitor


## Room in the park for a busload (a few more than it lets in on foot).
func _bus_room() -> int:
	return maxi(0, int(_rules.visitors.max + _rules.bus.extra) - visitors.size())


## A school trip: `count` children step off the school bus at `at` and head for the ticket booth; they want the rides
## children like, and wait well.
func spawn_trip(at: Vector2, count: int) -> Array[Visitor]:
	var b := booth()
	var children: Array[Visitor] = []
	if b == null:
		return children
	for i in mini(count, _bus_room()):
		var from := at + Vector2((i % 6) * 0.5, floorf(i / 6.0) * 0.5)
		var visitor := _new_visitor(from, true, _patience() * _rules.school.patience)
		visitor.trip = true
		_to_booth(visitor, b, Vector2(from.x, _walkway_z))
		children.append(visitor)
	return children


## A busload: `count` visitors step off at `at`, one behind another, and head for the ticket booth. How many did.
func spawn_group(at: Vector2, count: int) -> int:
	var b := booth()
	if b == null:
		return 0
	var n := mini(count, _bus_room())
	for i in n:
		var from := at + Vector2(i * 0.55, 0.0)
		_to_booth(_new_visitor(from, _rand.call() < _rules.visitors.childChance, _patience()), b, Vector2(from.x, _walkway_z))
	return n


## Fills every free seat of a ride with a rider, sitting already (to look at a full ride).
func seat_everyone(r: ParkRide) -> void:
	for i in r.seats.size():
		if r.seats[i] != null:
			continue
		var visitor := _new_visitor(r.seat_point(i), _rand.call() < _rules.visitors.childChance, _rules.visitors.patience)
		visitor.ticket = true
		visitor.wishes = [r.id]
		visitor.wished = 1
		visitor.ride = r
		visitor.seat = i
		visitor.step = SEATED
		visitor.state = WalkUps.WAITING
		visitor.y = r.def.deck
		r.seats[i] = visitor


## Their wish list, once they have a ticket: two to four (or `count`) of the rides and stalls built, picked by how popular
## each is, in the order they'll go. Everyone wants at least one ride. `likes`: how many times as much this sort of
## visitor likes some of them.
func _wish_list(count: int, likes: Dictionary) -> Array[String]:
	var options: Array[Dictionary] = []
	for r in rides:
		options.append({"id": r.id, "weight": r.def.wish * likes.get(r.id, 1.0) * (_rules.opening.wish if _openings.has(r.id) else 1.0)})
	var b := booth()
	for c in counters:
		if c != b and _rules.wishes.get(c.kind) is float:
			options.append({"id": c.id, "weight": _rules.wishes[c.kind] * likes.get(c.kind, 1.0)})
	if count < 0:
		var low: float = _rules.wishes.count[0]
		var high: float = _rules.wishes.count[1]
		count = int(low) + floori(_rand.call() * (high - low + 1.0))
	var n := mini(options.size(), count)
	var wishes: Array[String] = []
	while wishes.size() < n:
		var total := 0.0
		for o in options:
			total += o.weight
		var at: float = _rand.call() * total
		var i := options.size() - 1
		for k in options.size():
			at -= options[k].weight
			if at < 0.0:
				i = k
				break
		wishes.append(options.pop_at(i).id)
	if not rides.is_empty() and not wishes.any(func(w: String) -> bool: return ride(w) != null):
		var id := rides[floori(_rand.call() * rides.size())].id
		if wishes.is_empty():
			wishes.append(id)
		else:
			wishes[0] = id
	return wishes


func _serve(c: WalkUps.Counter, visitor: Visitor) -> void:
	visitor.progress = 0.0
	_leave_counter_line(visitor)
	on_served.call(visitor, c)
	# Served (the tip's paid on how long they waited): the next wait starts afresh.
	visitor.patience = visitor.patience_max
	if not visitor.ticket:
		visitor.ticket = true
		var group := visitor.group
		if group != null and not group.wishes.is_empty():
			visitor.wishes = group.wishes.duplicate()
		else:
			var kind := group.kind if group != null else "family" if visitor.trip else ""
			visitor.wishes = _wish_list(int(_rules.vip.wishes) if visitor.vip else -1, _rules.groups.likes.get(kind, {}))
			if group != null:
				group.wishes = visitor.wishes.duplicate()
		visitor.wished = visitor.wishes.size()
		on_wishes.call(visitor)
	else:
		visitor.wishes.erase(c.id)
		visitor.bought = c.kind
		visitor.holding = true
		# A souvenir goes home with them; a snack's wrapper gets dropped when it's finished.
		visitor.snack_left = 0.0 if c.kind == GIFT_SHOP else Economy.between(_rules.litter.afterSeconds, _rand)
	visitor.state = WalkUps.LEAVING
	visitor.step = WALKING
	# Out by the counter's way out, then on to the next thing.
	visitor.path = c.exit.slice(1)


## On to their next wish (the one with the shortest line), a rest on a bench now and then, or home.
func _next(visitor: Visitor) -> void:
	if visitor.group == null:
		_next_alone(visitor)
		return
	var others := _groupmates(visitor)
	if others.any(func(m: Visitor) -> bool: return m.step != REGROUP):
		# Wait by the way out for the others (patiently, for a while).
		visitor.step = REGROUP
		visitor.rest_left = _rules.groups.waitSeconds
		visitor.path.clear()
		visitor.coming_to = null
		visitor.ride_heading = null
		return
	# All here: the first decides, and the rest go along.
	_next_alone(visitor)
	for m in others:
		_follow(m, visitor)


## The rest of a visitor's group still in the park (not on their way home).
func _groupmates(visitor: Visitor) -> Array[Visitor]:
	var out: Array[Visitor] = []
	if visitor.group != null:
		for m in visitor.group.members:
			if m != visitor and m.step != HOME and not m.gone:
				out.append(m)
	return out


## Leaves their group (they've gone home, or the others gave up waiting): the rest carry on without them.
func _leave_group(visitor: Visitor) -> void:
	var group := visitor.group
	if group == null:
		return
	group.members.erase(visitor)
	visitor.group = null
	# Anyone left waiting for them may now be all there.
	for m in group.members:
		if m.step == REGROUP and not m.gone:
			if group.members.all(func(o: Visitor) -> bool: return o.step == REGROUP or o.step == HOME or o.gone):
				_next(m)
			return


## A group member goes where `leader` decided: the same ride or stall, a rest, home.
func _follow(member: Visitor, leader: Visitor) -> void:
	member.coming_to = null
	member.ride_heading = null
	var going := leader.ride_heading.id if leader.ride_heading != null else ""
	var counting := leader.coming_to.id if leader.coming_to != null else ""
	member.wishes = member.wishes.filter(func(w: String) -> bool: return leader.wishes.has(w) or w == going or w == counting)
	if leader.step == HOME:
		member.shopped = leader.shopped
		_go_home(member)
		return
	var r := leader.ride_heading
	if r != null and r.has_room():
		_head_for_ride(member, r)
		return
	var c := leader.coming_to
	if c != null and c.line.size() + c.coming < c.spots.size():
		_head_for_counter(member, c)
		return
	# A rest, or no room alongside: they make their own way for now.
	_next_alone(member)


func _head_for_ride(visitor: Visitor, r: ParkRide) -> void:
	r.coming += 1
	visitor.ride_heading = r
	visitor.step = WALKING
	visitor.state = WalkUps.ARRIVING
	visitor.path = _route.call(visitor.at, r.enter)


func _head_for_counter(visitor: Visitor, c: WalkUps.Counter) -> void:
	c.coming += 1
	visitor.coming_to = c
	visitor.step = WALKING
	visitor.state = WalkUps.ARRIVING
	visitor.path = _route.call(visitor.at, c.enter.back())


## How long the line for an attraction is, people on their way to it counted (INF: no room).
func _busy(id: String) -> float:
	var r := ride(id)
	if r != null:
		return float(r.line.size() + r.coming) if r.has_room() else INF
	var c := counter(id)
	return float(c.line.size() + c.coming) if c != null and c.line.size() + c.coming < c.spots.size() else INF


func _next_alone(visitor: Visitor) -> void:
	visitor.coming_to = null
	visitor.ride_heading = null
	var free := bench_seats.find_custom(func(s: Dictionary) -> bool: return s.taken == null)
	if free >= 0 and visitor.group == null and not visitor.wishes.is_empty() and visitor.wished > visitor.wishes.size() and _rand.call() < _rules.wishes.rest:
		bench_seats[free].taken = visitor
		visitor.bench = bench_seats[free]
		visitor.step = TO_REST
		visitor.path = _route.call(visitor.at, visitor.bench.at)
		return
	# Done: on the way out, a look in the gift shop (if there's room in its line, and they fancy it).
	if visitor.wishes.is_empty() and not visitor.shopped:
		visitor.shopped = true
		for c in counters:
			if c.kind == GIFT_SHOP:
				if c.line.size() + c.coming < c.spots.size() and _rand.call() < _rules.giftshop.chance:
					visitor.wishes = [c.id]
				break
	if visitor.wishes.is_empty():
		_go_home(visitor)
		return
	var goal := ""
	var shortest := INF
	for w in visitor.wishes:
		var busy := _busy(w)
		if busy < shortest:
			goal = w
			shortest = busy
	if goal == "":
		# Every line they want is full: they hang about a moment (getting impatient) and look again.
		visitor.step = IDLE
		visitor.rest_left = IDLE_SECONDS
		visitor.path.clear()
		return
	var r := ride(goal)
	if r != null:
		_head_for_ride(visitor, r)
	else:
		_head_for_counter(visitor, counter(goal))


## The entrance nearest a place on the pavement.
func _nearer_end(x: float) -> Vector2:
	var best := _entrances[0]
	for e in _entrances:
		if absf(e.x - x) < absf(best.x - x):
			best = e
	return best


## Home time: to the gate and out along the pavement, by the nearer end.
func _go_home(visitor: Visitor) -> void:
	if visitor.group != null and _groupmates(visitor).is_empty():
		visitor.group.members.erase(visitor)
		visitor.group = null
	if visitor.wished > 0 and visitor.wishes.is_empty() and visitor.state != WalkUps.ANGRY:
		on_perfect_day.call(visitor)
	visitor.step = HOME
	visitor.coming_to = null
	visitor.ride_heading = null
	var path: Array[Vector2] = _route.call(visitor.at, _leave)
	path.append_array(_way_out)
	path.append(_nearer_end(_way_out.back().x))
	visitor.path = path


## Lines up at a counter, from beside the back of its line: to the next free spot, at the back.
func _join_counter(visitor: Visitor, c: WalkUps.Counter) -> void:
	if visitor.coming_to != null:
		visitor.coming_to.coming -= 1
	visitor.coming_to = null
	visitor.counter = c
	visitor.state = WalkUps.ARRIVING
	visitor.step = LINE
	c.line.append(visitor)
	var spot := c.spots[c.line.size() - 1]
	visitor.path = [Vector2(c.enter.back().x, spot.y), spot]


## Lines up for a ride: in at the back, and along the snake of spots to the first free one.
func _join_ride(visitor: Visitor, r: ParkRide) -> void:
	r.coming -= 1
	visitor.ride_heading = null
	visitor.ride = r
	visitor.step = LINE
	visitor.state = WalkUps.ARRIVING
	r.line.append(visitor)
	visitor.slot = r.line.size() - 1
	visitor.path.clear()
	for k in range(r.queue.size() - 1, visitor.slot - 1, -1):
		visitor.path.append(r.queue[k])


func _leave_counter_line(visitor: Visitor) -> void:
	var c := visitor.counter
	visitor.counter = null
	if c == null:
		return
	c.line.erase(visitor)
	# Everyone behind steps up a spot.
	for k in c.line.size():
		var v := c.line[k]
		var spot := c.spots[k]
		if not v.path.is_empty():
			v.path[v.path.size() - 1] = spot
		elif v.at != spot:
			v.path = [spot]
			v.state = WalkUps.QUEUED


func _leave_ride_line(visitor: Visitor) -> void:
	var r := visitor.ride
	if r == null:
		return
	var i := r.line.find(visitor)
	if i < 0:
		return
	r.line.remove_at(i)
	# Everyone behind moves up, spot by spot along the snake.
	for k in r.line.size():
		var v := r.line[k]
		if k >= v.slot:
			continue
		for s in range(v.slot - 1, k - 1, -1):
			v.path.append(r.queue[s])
		v.slot = k
		v.state = WalkUps.QUEUED


## Out of patience: steps out of the line and goes home, unhappy. At a stall that has sold out, or that nobody's serving
## (a new stall before its worker's hired, with the hero elsewhere), nobody's cross (it costs sales, not the rating): they
## let that wish go and try something else. And someone who never got into a line at all (every one they wanted was full)
## just walks on.
func _give_up(visitor: Visitor) -> void:
	var c := visitor.counter
	# Where: a window's line, a ride's, or hanging about with every line they want full.
	var where := c.id if c != null else "ride:" + visitor.ride.id if visitor.ride != null else "idle"
	if c != null and visitor.ticket and (c.out_of_stock or (c != booth() and not served.call(c))):
		_leave_counter_line(visitor)
		visitor.wishes.erase(c.id)
		visitor.patience = visitor.patience_max
		visitor.state = WalkUps.LEAVING
		_next(visitor)
		return
	var quiet := visitor.step == IDLE
	if c != null:
		_leave_counter_line(visitor)
		visitor.path = [visitor.at + c.aside]
	else:
		_leave_ride_line(visitor)
		visitor.ride = null
		visitor.path.clear()
	visitor.state = WalkUps.LEAVING if quiet else WalkUps.ANGRY
	_leave_group(visitor)
	if not quiet:
		on_gave_up.call(visitor, where)
	if not visitor.ticket:
		# Never got in: back along the pavement.
		visitor.step = HOME
		var b := booth()
		if b != null:
			var back := b.enter.slice(1)
			back.reverse()
			visitor.path.append_array(back)
		visitor.path.append(Vector2(visitor.at.x, _walkway_z))
		visitor.path.append(_nearer_end(visitor.at.x))
		return
	var path := visitor.path.duplicate()
	_go_home(visitor)
	path.append_array(visitor.path)
	visitor.path = path


func _stand_up(visitor: Visitor) -> void:
	if not visitor.bench.is_empty():
		visitor.bench.taken = null
	visitor.bench = {}
	_next(visitor)


## A ride's round: riders step on while it loads, the lever (or a full load) sends it round, then they step off.
func _run_ride(dt: float, r: ParkRide, at: Dictionary) -> void:
	var fixer: bool = at.hero or at.get("mechanic", false)
	if r.repair(dt, fixer):
		on_fixed.call(r, at.hero)
	elif r.service(dt, fixer):
		on_serviced.call(r, at.hero)
	var pulled := r.lever(dt, at.hero, at.staff, at.get("wait_full", false))
	if not pulled.is_empty():
		on_launch.call(r, r.launch(pulled.by, pulled.perfect))
	var running := r.phase == ParkRide.RUNNING
	r.turn(dt)
	# Worn out, it gives up as it stops (once the riders are safely off it goes no more).
	if running and r.phase != ParkRide.RUNNING and r.wear >= 1.0 and can_break.call(r):
		r.broken = true
		r.fixing = 0.0
		on_broken.call(r)
	# Those riding go round with their seats.
	for i in r.seats.size():
		var v := r.seats[i]
		if v != null and v.step == SEATED:
			v.at = r.seat_point(i)
	if r.phase == ParkRide.LOADING:
		var free := r.seats.find(null)
		if free < 0 or r.line.is_empty() or not r.line[0].path.is_empty() or r.servicing() or (r.ready.is_valid() and not r.ready.call(free)):
			return
		# Riders step on sooner with the hero at the lever in the Firework Trail.
		var pace: float = Perks.boost_here(_state, "rideFill") if at.hero else 1.0
		if r.next_step(dt * pace, _rules.rides.boardStagger):
			_board(r, r.line[0])
	elif r.phase == ParkRide.UNLOADING:
		var next := -1
		for i in r.seats.size():
			if r.seats[i] != null and r.seats[i].step == SEATED:
				next = i
				break
		if next < 0:
			r.phase = ParkRide.LOADING
			r.time = 0.0
		elif (not r.ready.is_valid() or r.ready.call(next)) and r.next_step(dt, _rules.rides.unloadStagger):
			_step_off(r, next)


## The front of the line steps on, and walks (round the platform, or straight) to the free seat nearest the steps.
func _board(r: ParkRide, visitor: Visitor) -> void:
	var seat := -1
	var nearest := INF
	for i in r.seats.size():
		if r.seats[i] == null:
			var gap := r.seat_point(i).distance_to(r.steps)
			if seat < 0 or gap < nearest:
				seat = i
				nearest = gap
	_leave_ride_line(visitor)
	# Patience is for a wait: on board, the next wait starts afresh.
	visitor.patience = visitor.patience_max
	visitor.slot = -1
	r.seats[seat] = visitor
	visitor.seat = seat
	visitor.step = BOARDING
	visitor.path = r.board_path(seat)


## A rider gets off: round the platform to the steps, down, and on with their day.
func _step_off(r: ParkRide, seat: int) -> void:
	var visitor := r.seats[seat]
	r.seats[seat] = null
	visitor.step = OFF_RIDE
	visitor.state = WalkUps.LEAVING
	visitor.seat = -1
	visitor.wishes.erase(r.id)
	visitor.path = r.off_path(seat)
	visitor.path.append_array(r.exit)


func _walk(dt: float, visitor: Visitor) -> void:
	visitor.ground_speed = 0.0
	if visitor.step == SEATED or visitor.step == RESTING or visitor.step == IDLE or visitor.step == REGROUP:
		return
	var speed: float = _rules.visitors.walkSpeed * (0.9 if visitor.child else 1.0)
	var budget := speed * dt
	var moving := not visitor.path.is_empty()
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
	visitor.y = visitor.ride.height_at(visitor.at) if visitor.ride != null and (visitor.step == BOARDING or visitor.step == OFF_RIDE) else 0.0
	if moving:
		visitor.ground_speed = speed
		if visitor.path.is_empty():
			_arrive(visitor)


func _arrive(visitor: Visitor) -> void:
	match visitor.step:
		WALKING:
			var c := visitor.coming_to
			if c != null and visitor.counter == null:
				if c.line.size() < c.spots.size():
					_join_counter(visitor, c)
					return
				c.coming -= 1
				visitor.coming_to = null
				visitor.wishes.erase(c.id)
				if visitor.ticket:
					_next(visitor)
				else:
					# The ticket line's full (a busload came at once): they wait about and try again.
					visitor.step = IDLE
					visitor.rest_left = IDLE_SECONDS
				return
			var r := visitor.ride_heading
			if r != null:
				if r.line.size() < r.queue.size():
					_join_ride(visitor, r)
				else:
					r.coming -= 1
					visitor.ride_heading = null
					visitor.wishes.erase(r.id)
					_next(visitor)
				return
			# Out of a counter's way out (a ticket, a stall): on to the next wish.
			if visitor.ticket:
				_next(visitor)
		LINE:
			# At the window (front of a counter's line): wait to be served, facing it. Further back: wait in line.
			if visitor.counter != null:
				visitor.state = WalkUps.WAITING if visitor.counter.line[0] == visitor else WalkUps.QUEUED
				visitor.heading = visitor.counter.facing
			elif visitor.ride != null:
				visitor.state = WalkUps.QUEUED
				# Facing the next spot up the line (the front faces the ride).
				var on := visitor.ride.queue[visitor.slot - 1] if visitor.slot > 0 else visitor.ride.steps
				visitor.heading = Geo.heading(on - visitor.at)
		BOARDING:
			visitor.step = SEATED
			visitor.state = WalkUps.WAITING
			visitor.at = visitor.ride.seat_point(visitor.seat)
		OFF_RIDE:
			visitor.ride = null
			visitor.y = 0.0
			_next(visitor)
		TO_REST:
			if visitor.bench.is_empty():
				_next(visitor)
				return
			visitor.step = RESTING
			visitor.rest_left = Economy.between(_rules.wishes.restSeconds, _rand)
			visitor.heading = visitor.bench.facing
		HOME:
			# Walked off the map: gone. (Out of the group they came with, so nothing keeps them.)
			visitors.erase(visitor)
			visitor.gone = true
			if visitor.group != null:
				visitor.group.members.erase(visitor)
				visitor.group = null
			_spare[visitor.child].append(visitor.figure)


## 0 by day, 1 at night: the park's day of `day` seconds, then an evening, fading between.
static func evening_at(seconds: float, rules: Dictionary) -> float:
	var t := fmod(seconds, rules.day + rules.evening)
	if t < rules.day - rules.fade:
		return 0.0
	if t < rules.day:
		return (t - (rules.day - rules.fade)) / rules.fade
	if t < rules.day + rules.evening - rules.fade:
		return 1.0
	return 1.0 - (t - (rules.day + rules.evening - rules.fade)) / rules.fade
