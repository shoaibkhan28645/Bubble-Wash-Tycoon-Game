class_name AirCrew
extends RefCounted
## Skyport's crew (the web game's src/core/skyportGame.ts): the ground handler, the ramp dispatcher, the fuel crew, the
## catering runner, the marshal, the cargo crew, the mechanic and the manager on their rounds; the check-in agent, the
## barista, the duty-free clerk and the tower controller at their posts. Each goes from job to job the way round what's
## built, and home between. The scene draws them as it does any staff (they're StaffSystem.Helpers).

enum { IDLE, HOME, TO_BELT, TO_HOLD, TO_FUEL, FUELLING, TO_GATE, TO_PAD, TO_HATCH, TO_GALLEY, TO_CAFE, TO_DOCK, TO_DROP, TO_WORK, WORKING }

const SPEED := 3.3
## A plane's been ready (or its gate's been wanting opening) this long before the dispatcher sees to it.
const DISPATCH_WAIT := 1.6
## The dispatcher waits on the service road.
const ROAD_Z := 9.0
## The manager's stroll, metres a second.
const STROLL := 1.9
## Pads that hire someone, the role each plays (characters.json `staff`), and the layout's spot they stand at.
const HIRES := {
	"agent": [["agent", "seller", 0.0]],
	"handler": [["handler", "attendant", 0.0]],
	"dispatcher": [["dispatcher", "dispatcher", 0.0]],
	"fuelcrew": [["fueler", "fueler", 0.0]],
	"caterer": [["caterer", "caterer", 0.0]],
	"shops": [["barista", "barista", PI], ["clerk", "dutyclerk", PI]],
	"controller": [["controller", "controller", 0.0]],
	"marshal": [["marshal", "marshal", 0.0]],
	"cargocrew": [["cargocrew", "cargocrew", 0.0]],
	"engineer": [["engineer", "engineer", 0.0]],
	"manager": [["manager", "manager", 0.0]],
}


class Member:
	extends StaffSystem.Helper
	var job := IDLE
	var flight: AirFlight = null
	var gate: AirportRules.Gate = null
	## Seconds till they do the next thing (handing something over, looking round).
	var wait := 0.0
	## The manager's stop on the round.
	var leg := 0

	## Walks on along their way; true once there's nowhere left to go.
	func go_on(dt: float, speed: float) -> bool:
		var left := speed * dt
		var from := position
		while left > 0.0 and not _path.is_empty():
			var d := _path[0] - position
			var far := d.length()
			if far > 0.01:
				heading = Geo.heading(d)
			if far <= left:
				position = _path.pop_front()
				left -= far
			else:
				position += d / far * left
				left = 0.0
		ground_speed = position.distance_to(from) / dt if dt > 0.0 else 0.0
		return _path.is_empty()

	func set_off(way: Array[Vector2]) -> void:
		_path = way


## By the spot they stand at: "agent", "handler", "dispatcher"...
var members := {}
var _air: AirportRules
var _rules: Dictionary = Data.tuning.airport


func _init(air: AirportRules) -> void:
	_air = air


func member(id: String) -> Member:
	return members.get(id)


func has(id: String) -> bool:
	return members.has(id)


## Whoever a pad hires.
func hire(pad: String) -> void:
	for who: Array in HIRES.get(pad, []):
		var id: String = who[0]
		if members.has(id):
			continue
		var m := Member.new(who[1], _home(id))
		m.heading = who[2]
		var base := {"handler": _rules.bags.handlerCarry, "caterer": _rules.meals.runnerCarry, "cargocrew": _rules.cargo.carry}
		if base.has(id):
			m.carrier = Carrier.new(func() -> Vector2: return m.position, func() -> int: return int(base[id] + Economy.level_step(Data.upgrades.kinds.staffCarry, _air.state.level(id + ".staffCarry")) + Perks.here(_air.state, "staffCarry")))
		if id == "manager":
			m.holding = true
			m.wait = 1.0
		members[id] = m
		_air.staff.helpers.append(m)


func _home(id: String) -> Vector2:
	return _air.layout.staff_spots.get(id, Geo.point(_air.layout.raw.belt.at))


## How fast one walks, with their pad's upgrade, the perks and the boost.
func _pace(upgrade: String) -> float:
	return SPEED * Perks.boost_here(_air.state, "staffWalk") * _air.boost / _air.factor("staffSpeed", upgrade + ".staffSpeed")


## How fast someone at a post works (1: as the hero does), with their upgrade.
func work_rate(id: String, upgrade: String, rate: float) -> float:
	return rate * Perks.boost_here(_air.state, "staffWork") / _air.factor("staffSpeed", upgrade + ".staffSpeed") if members.has(id) else 0.0


func _go(m: Member, to: Vector2) -> void:
	m.set_off(_air.route(m.position, to))


## Home if they've nothing to do, and looking about once they're there.
func _go_home(m: Member, id: String, face: Variant = null) -> void:
	var home := _home(id)
	if m.job != HOME and m.position.distance_to(home) > 0.5:
		m.job = HOME
		_go(m, home)
	elif m.job == HOME:
		m.job = IDLE
		if face != null:
			m.heading = face


## The planes parked at gates and not yet cleared, the least time left first.
func _parked() -> Array[AirportRules.Gate]:
	var out: Array[AirportRules.Gate] = []
	for g in _air.gates:
		var f := _air.airfield.parked_at(g.key)
		if f == null or f.cleared:
			continue
		var i := out.size()
		while i > 0 and _air.airfield.parked_at(out[i - 1].key).clock > f.clock:
			i -= 1
		out.insert(i, g)
	return out


static func _wants_fuel(f: AirFlight) -> bool:
	return f != null and f.phase == AirFlight.PARKED and not f.cleared and f.fuel < 1.0


func update(dt: float) -> void:
	_handler(dt)
	_dispatcher(dt)
	_fueler(dt)
	_runner(dt)


## Whether someone's at a plane's hose.
func fuelling(f: AirFlight) -> bool:
	for id: String in ["handler", "fueler"]:
		var m := member(id)
		if m != null and m.job == FUELLING and m.flight == f:
			return true
	return false


## The ground handler: cases from the cart to whichever plane wants them, then its fuel.
func _handler(dt: float) -> void:
	var h := member("handler")
	if h == null:
		return
	var arrived := h.go_on(dt, _pace("handler"))
	h.carrier.update(dt)
	if not arrived:
		return
	h.wait = maxf(0.0, h.wait - dt)
	if h.wait > 0.0:
		return
	var cases := _air.belt_cases
	match h.job:
		TO_BELT:
			var f := h.flight
			if f == null or f.phase != AirFlight.PARKED or f.cleared or f.cases >= f.needs_cases:
				f = null
				for g in _parked():
					var other := _air.airfield.parked_at(g.key)
					if other.cases < other.needs_cases:
						f = other
						break
			while f != null and not h.carrier.full() and h.carrier.stack.size() < f.needs_cases - f.cases:
				var i := _air.case_for_gate(f.gate)
				if i < 0:
					break
				h.carrier.push(cases.pop_at(i))
			if f != null and not h.carrier.stack.is_empty():
				h.job = TO_HOLD
				h.flight = f
				_go(h, Geo.point(f.spot.hold))
				_air.fx.sound("pick", _air.hearing(h.position))
			else:
				h.job = IDLE
			h.wait = 0.4
			return
		TO_HOLD:
			var f := h.flight
			if f != null and f.phase == AirFlight.PARKED and not f.cleared:
				while not h.carrier.stack.is_empty() and f.cases < f.needs_cases:
					h.carrier.stack.pop_back()
					f.cases += 1
				_air.fx.sound("drop", _air.hearing(h.position))
			# Anything left over goes back on the cart.
			while not h.carrier.stack.is_empty():
				cases.append(h.carrier.stack.pop_back())
			h.job = IDLE
			h.wait = 0.3
			return
		TO_FUEL:
			h.job = FUELLING if _wants_fuel(h.flight) else IDLE
			if h.flight != null:
				h.heading = Geo.heading(Vector2(h.flight.spot.x - 2.4, 0.5) - h.position)
			return
		FUELLING:
			if not _wants_fuel(h.flight):
				h.job = IDLE
			return
	# Idle (or home): what's next? One plane at a time, whichever has least time left: its cases, then its fuel.
	for g in _parked():
		var f := _air.airfield.parked_at(g.key)
		if not _air.sorter and f.cases < f.needs_cases and _air.case_for_gate(f.gate) >= 0:
			h.job = TO_BELT
			h.flight = f
			_go(h, _home("handler"))
			return
		if not members.has("fueler") and f.needs_fuel and f.fuel < 1.0 and not _air.near(_air.hero.position, g.fuel_spot):
			h.job = TO_FUEL
			h.flight = f
			_go(h, g.fuel_spot)
			return
	_go_home(h, "handler", PI)


## A plane that's been ready a moment, with the hero not on their way to its pad.
func _ready_to_go(parked: Array[AirportRules.Gate]) -> AirportRules.Gate:
	for g in parked:
		var f := _air.airfield.parked_at(g.key)
		if f.ready() and f.ready_for >= DISPATCH_WAIT and not _air.near(_air.hero.position, g.marshal, 2.2):
			return g
	return null


## The ramp dispatcher: opens a gate once its plane has parked and people are waiting, and waves a plane off once it's
## been ready a moment (the hero has that moment to make it a perfect take-off). Walks the service road between jobs,
## through the gate's door to its podium. A plane that's ready comes first: the one with least time on its clock, even if
## that means leaving a gate it was on its way to open (or home).
func _dispatcher(dt: float) -> void:
	var d := member("dispatcher")
	if d == null:
		return
	if not d.go_on(dt, _pace("dispatcher")):
		if d.job == TO_PAD:
			return
		var ready := _ready_to_go(_parked())
		if ready != null:
			d.job = TO_PAD
			d.gate = ready
			_go(d, ready.marshal)
		return
	var gate := d.gate
	if d.job == TO_GATE and gate != null:
		var f := _air.airfield.parked_at(gate.key)
		if f != null and not f.cleared and not f.boarding:
			_air.open_boarding(gate, f, _air.hearing(gate.door))
		d.job = IDLE
		_go(d, Vector2(gate.door.x, ROAD_Z))
		return
	if d.job == TO_PAD and gate != null:
		var f := _air.airfield.parked_at(gate.key)
		if f != null and not f.cleared and f.ready():
			_air.clear_flight(f, gate, false, true)
			d.waves += 1
		d.job = IDLE
		_go(d, Vector2(gate.marshal.x + 1.6, ROAD_Z))
		return
	# What's next: a plane that's ready, then a gate to open (each the one with least time left), else home.
	var parked := _parked()
	var ready := _ready_to_go(parked)
	if ready != null:
		d.job = TO_PAD
		d.gate = ready
		_go(d, ready.marshal)
		return
	for g in parked:
		var f := _air.airfield.parked_at(g.key)
		if not f.boarding and f.waiting > 0 and f.parked_for >= DISPATCH_WAIT:
			d.job = TO_GATE
			d.gate = g
			_go(d, g.podium_front)
			return
	_go_home(d, "dispatcher", PI)


## The fuel crew: to whichever parked plane needs fuel with least time left, fuels it there, then the next.
func _fueler(dt: float) -> void:
	var m := member("fueler")
	if m == null or not m.go_on(dt, _pace("fuelcrew")):
		return
	if m.job == TO_FUEL:
		m.job = FUELLING if _wants_fuel(m.flight) else IDLE
		if m.flight != null:
			m.heading = Geo.heading(Vector2(m.flight.x, m.flight.z) - m.position)
		return
	if m.job == FUELLING:
		if _wants_fuel(m.flight):
			return
		m.job = IDLE
	for g in _parked():
		var f := _air.airfield.parked_at(g.key)
		if f.needs_fuel and f.fuel < 1.0 and not _air.near(_air.hero.position, g.fuel_spot):
			m.job = TO_FUEL
			m.flight = f
			_go(m, g.fuel_spot)
			return
	_go_home(m, "fueler")


## The catering runner: trays from the hatch to a jet that wants meals (before anything), else to the café's counter while
## it has room; home between.
func _runner(dt: float) -> void:
	var r := member("caterer")
	if r == null or not _air.kitchen:
		return
	var arrived := r.go_on(dt, _pace("caterer"))
	r.carrier.update(dt)
	if not arrived:
		return
	r.wait = maxf(0.0, r.wait - dt)
	if r.wait > 0.0:
		return
	var shelf := int(_rules.kitchen.cafeShelf)
	var cafe_room := shelf - _air.cafe_trays if _air.built("cafe") else 0
	var trays := r.carrier.count("tray")
	match r.job:
		TO_HATCH:
			var want := maxi(0, (r.flight.needs_meals - r.flight.meals if r.flight != null else cafe_room) - trays)
			while want > 0 and not r.carrier.full() and _air.hatch_trays > 0:
				_air.hatch_trays -= 1
				r.carrier.push("tray")
				want -= 1
			if not r.carrier.stack.is_empty():
				r.job = TO_GALLEY if r.flight != null else TO_CAFE
				_go(r, _galley(r.flight) if r.flight != null else _air.cafe_drop())
				_air.fx.sound("pick", _air.hearing(r.position))
			else:
				r.job = IDLE
			r.wait = 0.4
			return
		TO_GALLEY:
			var f := r.flight
			while f != null and f.phase == AirFlight.PARKED and not f.cleared and f.meals < f.needs_meals and r.carrier.remove("tray"):
				_air.load_meal(f)
			r.flight = null
			r.job = TO_CAFE if r.carrier.count("tray") > 0 and cafe_room > 0 else IDLE
			if r.job == TO_CAFE:
				_go(r, _air.cafe_drop())
			r.wait = 0.3
			return
		TO_CAFE:
			while _air.built("cafe") and _air.cafe_trays < shelf and r.carrier.remove("tray"):
				_air.cafe_trays += 1
			# (What's left goes back to the hatch, or into the next jet.)
			r.job = IDLE
			r.wait = 0.3
			return
	if _air.hatch_trays > 0 or trays > 0:
		for g in _parked():
			var f := _air.airfield.parked_at(g.key)
			if f.meals >= f.needs_meals or _air.near(_air.hero.position, _galley(f), 1.4):
				continue
			r.flight = f
			r.job = TO_GALLEY if trays >= f.needs_meals - f.meals else TO_HATCH
			_go(r, _galley(f) if r.job == TO_GALLEY else Geo.point(_air.layout.raw.kitchen.pick))
			return
		if cafe_room > 0:
			r.flight = null
			r.job = TO_CAFE if trays > 0 else TO_HATCH
			_go(r, _air.cafe_drop() if r.job == TO_CAFE else Geo.point(_air.layout.raw.kitchen.pick))
			return
	_go_home(r, "caterer")


static func _galley(f: AirFlight) -> Vector2:
	return Geo.point(f.spot.get("galley", f.spot.hold))


## The marshal: out to the ramp pad of each plane coming in, guiding it onto its stand.
func marshal(dt: float) -> void:
	var m := member("marshal")
	if m == null:
		return
	var arrived := m.go_on(dt, _pace("marshal"))
	# (The one nearest its stand first.)
	var coming: AirFlight = null
	for f in _air.airfield.flights:
		if _air.layout.raw.gates.has(f.gate) and not f.marshalled and f.phase <= AirFlight.TAXI_IN and (coming == null or f.phase > coming.phase):
			coming = f
	m.acting = 0.0
	if coming != null:
		var gate := _air.gate_of(coming.gate)
		if m.gate != gate:
			m.gate = gate
			_go(m, gate.marshal)
			return
		if arrived and _air.near(m.position, gate.marshal, 0.6):
			m.heading = PI
			if coming.phase == AirFlight.TAXI_IN:
				m.acting = 0.2
				if coming.z > _air.layout.raw.taxiway.z + 4.0:
					coming.marshalled = true
	elif m.gate != null and arrived:
		m.gate = null
		_go(m, _home("marshal"))


## The cargo crew: crates off the dock (as many as they carry, as the freighter wants), out to the loader; home between
## freighters.
func cargo(dt: float) -> void:
	var c := member("cargocrew")
	var dock := _air.cargo
	if c == null or dock == null:
		return
	var arrived := c.go_on(dt, _pace("cargocrew") * _rules.cargo.crewSpeed)
	c.carrier.update(dt)
	if not arrived:
		return
	c.wait = maxf(0.0, c.wait - dt)
	if c.wait > 0.0:
		return
	var f := dock.freighter()
	match c.job:
		TO_DOCK:
			var want := f.needs_cases - f.cases if f != null else 0
			while not c.carrier.full() and c.carrier.stack.size() < want and dock.crates > 0:
				dock.crates -= 1
				c.carrier.push("cargo")
			if not c.carrier.stack.is_empty() and f != null:
				c.job = TO_DROP
				_go(c, dock.drop + Vector2(0.0, 1.1))
				_air.fx.sound("pick", _air.hearing(c.position))
			else:
				c.job = IDLE
			c.wait = 0.4
			return
		TO_DROP:
			if f != null:
				while f.cases < f.needs_cases and c.carrier.remove("cargo"):
					dock.load_crate(f, true)
				c.heading = -PI / 2.0
			c.job = IDLE
			c.wait = 0.4
			return
	if f != null and c.carrier.count("cargo") > 0:
		c.job = TO_DROP
		_go(c, dock.drop + Vector2(0.0, 1.1))
	elif f != null and dock.crates > 0:
		c.job = TO_DOCK
		_go(c, dock.dock + Vector2(1.3, 0.0))
	else:
		_go_home(c, "cargocrew", PI)


## The mechanic: to the plane in the hangar while it wants servicing, back to the bench between.
func mechanic(dt: float) -> void:
	var e := member("engineer")
	var mogul := _air.mogul
	if e == null or mogul == null or not mogul.hangar:
		return
	var arrived := e.go_on(dt, _pace("engineer"))
	var plane := mogul.in_service()
	e.acting = 0.2 if e.job == WORKING else 0.0
	if plane != null and (e.job == IDLE or e.job == HOME):
		e.job = TO_WORK
		# By the plane's engine, beside the hero's pad.
		_go(e, mogul.service_spot + Vector2(0.0, -1.7))
		return
	if not arrived:
		return
	if e.job == TO_WORK:
		e.job = WORKING if plane != null else IDLE
	if e.job == WORKING:
		if plane != null:
			e.heading = Geo.heading(Vector2(plane.x + 2.4, plane.z + 1.0) - e.position)
			return
		e.job = IDLE
	_go_home(e, "engineer", -PI / 2.0)


## The airport manager: rounds of the whole airport with a clipboard, a pause at each stop.
func manager(dt: float, rand: Callable) -> void:
	var m := member("manager")
	if m == null or not m.go_on(dt, STROLL * _air.boost):
		return
	if m.wait <= 0.0:
		m.wait = 2.0 + rand.call() * 2.0
		m.acting = m.wait
		return
	m.wait -= dt
	m.acting = maxf(0.0, m.wait)
	if m.wait <= 0.0:
		var walk: Array = _air.layout.raw.managerWalk
		m.leg = (m.leg + 1) % walk.size()
		_go(m, Geo.point(walk[m.leg]))
