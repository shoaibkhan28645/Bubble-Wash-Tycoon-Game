class_name AirlineView
extends Node3D
## Skyport away from the terminal (the web game's src/core/skyportGame.ts, Parts C to E): Mogul Air's office, with its
## routes board and its shelf of souvenirs, and its hangar; the VIP lounge, its red carpet and the photographers; the cargo
## shed and its loader; the jet wash; and the Sky Queen's stand, with the cranes while she's built.

## The airline's colour in the models, repainted in Mogul Air's.
const AIRLINE_PAINT := "#7a3fd0"
const SOUVENIR := 1.25
## The routes board: its picture's width, and each tier's ring round home.
const BOARD := Vector2(4.2, 1.95)
const BOARD_PIXELS := 512
const TIER_RINGS := [52.0, 86.0, 116.0]
const RING_WIDE := 1.9
const HOME := Vector2(256, 128)
## The hangar's doors: three leaves a side, across a hall this wide.
const HANGAR_WIDE := 18.0
## How high a freighter's door is over the loader's bed when it's down, and how long a crate takes to ride up.
const LOADER_BED := 1.12
const CARRY_SECONDS := 1.2
const LIFT_TALL := 0.88
## The dock's crates, five across.
const DOCK_ROW := 5
## The cranes over the Sky Queen's stand, while she's built.
const CRANE_STEP := 7.3
## Her fuel hose's end, from her middle (and up from her wing).
const QUEEN_HOSE := Vector3(6.4, 0.4, 1.0)

var _rules: AirportRules
var _raw: Dictionary
var _look: Look
var _particles: Particles
var _time := 0.0
var _paint := ""
var _office: JointedModel = null
var _crew_house: Node3D = null
var _board: AirScreen = null
var _board_mark: SpotMark = null
var _souvenirs := {}
var _changes := -1
var _flying := -2
var _hangar: JointedModel = null
var _hangar_lamps: AirLamps
var _doors := 0.0
var _crane_work := 0.0
var _crane_time := 0.0
var _service_mark: SpotMark = null
var _wash: JointedModel = null
var _wash_mark: SpotMark = null
var _gantry_rest: Vector3
var _brush := 0.0
var _splash_in := 0.0
var _carpet: Node3D = null
var _rolled := 0.0
var _wishes := {}
var _star: PersonView = null
var _star_of: AirCrew.Member = null
var _photographers: Array[PersonView] = []
var _cargo: JointedModel = null
var _loader: JointedModel = null
var _raised := 0.0
var _crate := MeshInstance3D.new()
var _carrying := 0.0
var _loaded := 0
var _dock_mark: SpotMark = null
var _drop_mark: SpotMark = null
var _shutter := 0.0
var _cranes: Array[JointedModel] = []
var _unbuilt: PlaneView = null
var _spark_in := 0.0
var _queen_mark: SpotMark = null
var _queen_ring: RingMark = null
var _queen_truck: FuelTruckView = null


func _init(rules: AirportRules, look: Look, particles: Particles) -> void:
	_rules = rules
	_look = look
	_raw = rules.layout.raw
	_particles = particles


## Mogul Air's colour: the player's brand's (the vans' and the tanker's), else its own purple.
static func colour(state: GameState) -> String:
	var brand: String = Wardrobe.brand_colours(state).get("vehicle", "")
	return brand if brand != "" else AIRLINE_PAINT


static func _family(r: float, g: float, b: float) -> int:
	return 0 if b > 150.0 and r > 90.0 and r < 160.0 and g < 90.0 else -1


func _mover(model: String, at: Vector2, heading := 0.0) -> JointedModel:
	var node := JointedModel.new(model, "real")
	node.position = Vector3(at.x, 0, at.y)
	node.rotation.y = heading
	add_child(node)
	return node


func _put(model: String, at: Vector2, heading := 0.0) -> Node3D:
	var node := TownModels.piece(model, Kit.evening)
	node.position = Vector3(at.x, 0, at.y)
	node.rotation.y = heading
	add_child(node)
	return node


func _mark(at: Vector2, size: float, tint: String) -> SpotMark:
	var mark := SpotMark.at(at, size, Color(tint))
	add_child(mark)
	return mark


# --- What's bought ----------------------------------------------------------------------------------------------------


func add_office() -> Node3D:
	var office := Geo.rect_of(_raw.mogul.office).get_center()
	_office = _mover("sp_mogul", office)
	AirSign.on(_office, "sign", AirSign.make("MOGUL AIR", 3.4, 0.54, AirSign.NAVY))
	_board = AirScreen.new(BOARD.x, BOARD.y, BOARD_PIXELS, _paint_board)
	_board.position = (_office.spots.board as Vector3) + Vector3(0, 0, 0.03)
	_office.add_child(_board)
	_board_mark = _mark(Geo.point(_raw.mogul.board), 1.8, "#8a4fd8")
	_crew_house = Node3D.new()
	_crew_house.position = Vector3(_raw.landside.crewHouse.x, 0, _raw.landside.crewHouse.z)
	add_child(_crew_house)
	repaint()
	return _office


## Mogul Air in the player's colours.
func repaint() -> void:
	var now := AirlineView.colour(_rules.state)
	if _office == null or now == _paint:
		return
	_paint = now
	_office.mesh = Repaint.painted(JointedModel._model_of("sp_mogul").mesh, AirlineView._family, [AIRLINE_PAINT], [now])
	for child in _crew_house.get_children():
		child.queue_free()
	var house := TownModels.piece("sp_crewhouse", Kit.evening)
	for m: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false):
		m.mesh = Repaint.painted(m.mesh, AirlineView._family, [AIRLINE_PAINT], [now])
	AirSign.on(house, "sign", AirSign.make("CREW", 3.4, 0.6, AirSign.NAVY))
	_crew_house.add_child(house)
	_board.repaint()


## The board: each city a dot on its tier's ring (those flown to lit up), the first plane's route drawn out to where it is.
func _paint_board(page: Control) -> void:
	page.draw_rect(Rect2(Vector2.ZERO, page.size), Color("#17324d"))
	for land: Array in [[120, 90, 80, 46], [300, 70, 90, 40], [380, 170, 70, 50], [150, 190, 60, 36]]:
		page.draw_set_transform(Vector2(land[0], land[1]), 0.3, Vector2(land[2], land[3]))
		page.draw_circle(Vector2.ZERO, 1.0, Color("#21486a"))
	page.draw_set_transform(Vector2.ZERO)
	for r: float in TIER_RINGS:
		var ring := PackedVector2Array()
		for i in 65:
			ring.append(HOME + Vector2(cos(TAU * i / 64.0) * r * RING_WIDE, sin(TAU * i / 64.0) * r))
		page.draw_polyline(ring, Color(1, 1, 1, 0.18), 1.5, true)
	var mogul := _rules.mogul
	if mogul == null:
		return
	var cities := mogul.airline.cities
	var place := func(i: int) -> Vector2:
		var tier := int(cities[i].tier)
		var angle := (i % 4) * PI / 2.0 + tier * 0.55
		return HOME + Vector2(cos(angle) * RING_WIDE, sin(angle)) * TIER_RINGS[tier - 1]
	if _flying >= 0:
		var to: Vector2 = place.call(_flying)
		var bend := Vector2((HOME.x + to.x) / 2.0, minf(HOME.y, to.y) - 40.0)
		for i in range(0, 24, 2):
			var a := HOME.lerp(bend, i / 24.0).lerp(bend.lerp(to, i / 24.0), i / 24.0)
			var b := HOME.lerp(bend, (i + 1) / 24.0).lerp(bend.lerp(to, (i + 1) / 24.0), (i + 1) / 24.0)
			page.draw_line(a, b, Color(_paint), 4.0, true)
	for i in cities.size():
		var at: Vector2 = place.call(i)
		var been: bool = mogul.airline.opened(cities[i].id)
		page.draw_circle(at, 15.0, UiTheme.SUN if been else Color("#9fb4c8", 0.35), true, -1.0, true)
		AirScreen.words(page, cities[i].icon, at, 24, Color(1, 1, 1, 1.0 if been else 0.35))
	page.draw_circle(HOME, 13.0, Color(_paint), true, -1.0, true)
	AirScreen.words(page, "SKYPORT", HOME + Vector2(0, 30), 20, Color.WHITE)


func add_hangar() -> Node3D:
	_hangar = _mover("sp_hangar", Vector2.ZERO)
	AirSign.on(_hangar, "sign", AirSign.make("HANGAR 1", 4.4, 0.8, AirSign.NAVY, AirSign.SUN), 0.0, 0.05)
	var lamps := []
	for k in 4:
		lamps.append([_hangar.spots["lamp%d" % k], 0.2, "#fff3a0"])
	_hangar_lamps = AirLamps.new(lamps)
	_hangar.add_child(_hangar_lamps)
	_service_mark = _mark(Geo.point(_raw.hangar.service), 1.6, "#ff9f1c")
	return _hangar


func add_wash() -> Node3D:
	_wash = _mover("sp_jetwash", Vector2.ZERO)
	_gantry_rest = _wash.at[_wash.joint("gantry")]
	AirSign.on(_wash, "sign", AirSign.make("JET WASH", 5.2, 0.9, AirSign.PINK), 0.0, 0.06)
	_wash_mark = _mark(Geo.point(_raw.jetwash.control), 1.6, "#ff5fa8")
	return _wash


func add_vip() -> Node3D:
	var lounge := _put("sp_vip", Vector2.ZERO)
	AirSign.on(lounge, "sign", AirSign.make("VIP LOUNGE", 2.4, 0.62, AirSign.NAVY, AirSign.SUN), 0.52)
	AirSign.on(lounge, "sign2", AirSign.make("VIP", 2.4, 0.62, AirSign.NAVY, AirSign.SUN))
	_carpet = _put("sp_carpet", Geo.point(_raw.vip.door))
	_carpet.position.y = 0.02
	_carpet.visible = false
	for wish: Array in [["carpet", 1.6, "#b0213a"], ["juice", 1.4, "#d9a62e"], ["limo", 1.8, "#22252d"]]:
		_wishes[wish[0]] = _mark(_rules.vip.spots[wish[0]], wish[1], wish[2])
	return lounge


func add_cargo() -> Node3D:
	_cargo = _mover("sp_cargoshed", Vector2.ZERO)
	AirSign.on(_cargo, "sign", AirSign.make("CARGO", 3.0, 0.7, AirSign.NAVY, AirSign.SUN), 0.0, 0.04)
	_loader = _mover("sp_kloader", Geo.point(_raw.cargo.loader), -PI / 2.0)
	_loader.custom_aabb = _loader.box.grow(4.0)
	for at: Dictionary in _raw.landside.trucks:
		_put("sp_boxtruck", Geo.point(at))
	_crate.mesh = Kit.mesh(crate())
	_crate.material_override = Kit.toy
	_crate.scale = Vector3.ONE * GoodsView.PILE_SCALE
	_crate.visible = false
	_loader.add_child(_crate)
	_loaded = _rules.cargo.loaded
	_dock_mark = _mark(_rules.cargo.dock, 1.5, "#2c62d6")
	_drop_mark = _mark(_rules.cargo.drop, 1.5, "#2c62d6")
	return _cargo


## A crate of the freighter's: strapped, with a label on top.
static func crate() -> Array:
	return [
		{"box": Vector3(0.46, 0.3, 0.34), "color": Color("#2c62d6"), "at": Vector3(0, 0.15, 0)},
		{"box": Vector3(0.48, 0.31, 0.06), "color": Color("#ffd24a"), "at": Vector3(0, 0.15, -0.08)},
		{"box": Vector3(0.48, 0.31, 0.06), "color": Color("#ffd24a"), "at": Vector3(0, 0.15, 0.08)},
		{"box": Vector3(0.16, 0.1, 0.02), "color": Color.WHITE, "at": Vector3(0, 0.18, 0.175)}]


## The Sky Queen's begun: the cranes go up over her stand, and she's put together from the nose back.
func begin_queen() -> void:
	if not _cranes.is_empty():
		return
	var stand: Dictionary = _raw.stands.skyqueen
	var mid := SkyQueen.middle().y
	for at: Dictionary in _raw.skyqueen.cranes:
		var crane := _mover("sp_towercrane", Geo.point(at), 0.0)
		crane.custom_aabb = crane.box.grow(12.0)
		crane.set_meta("heading", atan2(stand.x - at.x, mid - at.z))
		_cranes.append(crane)
	_unbuilt = PlaneView.new("queen", {"accent": AirlineView.colour(_rules.state), "accent2": "#ffffff"}, true)
	_unbuilt.position = Vector3(stand.x, 0, mid)
	add_child(_unbuilt)


func add_queen() -> Node3D:
	for crane in _cranes:
		crane.queue_free()
	_cranes.clear()
	if _unbuilt != null:
		_unbuilt.queue_free()
		_unbuilt = null
	var gantry := _put("sp_queensign", Geo.point(_raw.skyqueen.sign))
	AirSign.on(gantry, "sign", AirSign.make("SKY QUEEN", 9.6, 1.25, AirSign.NAVY, AirSign.SUN))
	_put("sp_grandstand", Geo.point(_raw.landside.grandstand))
	var pad := Geo.point(_raw.stands.skyqueen.marshal)
	_queen_mark = _mark(pad, 2.4, "#ffc21a")
	_queen_ring = RingMark.new(pad)
	add_child(_queen_ring)
	_queen_truck = FuelTruckView.new(Geo.point(_raw.skyqueen.fuel))
	add_child(_queen_truck)
	return gantry


# --- Each frame -------------------------------------------------------------------------------------------------------


## `seen(at, reach)`: whether that's on the screen.
func update(dt: float, seen: Callable) -> void:
	_time += dt
	if _office != null:
		_run_office(dt, seen)
	if _hangar != null:
		_run_hangar(dt, seen)
	if _wash != null:
		_run_wash(dt, seen)
	if _carpet != null:
		_run_vip(dt)
	if _cargo != null:
		_run_cargo(dt, seen)
	for i in _cranes.size():
		var crane := _cranes[i]
		if not seen.call(crane.position + Vector3(0, 12, 0), 16.0):
			continue
		var t := _time + i * CRANE_STEP
		var drop := 3.0 + 5.5 * (0.5 + 0.5 * sin(0.37 * t + 2.0))
		crane.spin("jib", Vector3(0, crane.get_meta("heading") + 0.55 * sin(0.13 * t), 0))
		crane.shift("trolley", Vector3(0, 0, -0.5 + 4.5 * sin(0.21 * t + 1.0)))
		crane.turn[crane.joint("cable")] = Basis.from_scale(Vector3(1, drop, 1))
		crane.shift("hook", Vector3(0, 1.0 - drop, 0))
		crane.pose()
	if _unbuilt != null and _rules.state.building.has("skyqueen"):
		_put_together(dt)
	if _queen_mark != null:
		var queen := _rules.queen
		var flight := _rules.airfield.parked_at("skyqueen")
		_queen_ring.show_ring(queen.ring)
		_queen_mark.update(dt, not queen.ring.is_empty() or AirportRules.near(_rules.hero.position, queen.pad, _rules.rules.marshal.reach + 0.3))
		var wing: Variant = null
		if queen.fuelling and flight != null:
			wing = Vector3(flight.x + QUEEN_HOSE.x, Data.airport().planes.queen.wingY + QUEEN_HOSE.y, flight.z + QUEEN_HOSE.z)
		_queen_truck.serve(dt, flight != null and not flight.cleared, wing)


## How much of her is there, and sparks where she's being worked on.
func _put_together(dt: float) -> void:
	var left := maxf(0.0, (_rules.state.building.skyqueen.endsAt - WallClock.now_ms()) / 1000.0)
	var done := clampf(1.0 - left / Data.pad_by_id("skyqueen").buildSeconds, 0.0, 1.0)
	var stand: Dictionary = _raw.stands.skyqueen
	var at: float = stand.noseZ + 0.5 - done * (Data.airport().planes.queen.length + 1.0)
	_unbuilt.reveal(at - _unbuilt.position.z)
	_spark_in -= dt
	if _spark_in <= 0.0:
		_spark_in = randf_range(0.35, 0.85)
		_particles.burst("sparkle", Vector3(stand.x + (randf() - 0.5) * 6.0, 1.5 + randf() * 6.0, at), 4, 2.4, 0.4)
		if _rules.hearing(Vector2(stand.x, at)) > 0.5 and randf() < 0.3:
			_rules.fx.sound("clank", 0.4)


func _run_office(dt: float, seen: Callable) -> void:
	var mogul := _rules.mogul
	_board_mark.update(dt, mogul.on_board)
	if not seen.call(_office.position, 9.0):
		return
	repaint()
	var flying := -1
	if mogul.airline.away_of(0) > 0.0:
		flying = mogul.airline.cities.find(mogul.airline.route_of(0))
	if mogul.changes != _changes or flying != _flying:
		_changes = mogul.changes
		_flying = flying
		_board.repaint()
		for i in mogul.airline.cities.size():
			if not _souvenirs.has(i) and mogul.airline.has_souvenir(mogul.airline.cities[i].id):
				var souvenir := MeshInstance3D.new()
				souvenir.mesh = TownModels.mesh("sp_souvenirs", "sp_souvenirs_s%d" % i)
				souvenir.material_override = Kit.toy
				souvenir.position = _office.spots["slot%d" % i]
				souvenir.scale = Vector3.ONE * SOUVENIR
				_office.add_child(souvenir)
				_souvenirs[i] = souvenir


func _run_hangar(dt: float, seen: Callable) -> void:
	var mogul := _rules.mogul
	var was := _doors
	_doors += ((1.0 if mogul.doors_open else 0.0) - _doors) * minf(1.0, dt * 0.9)
	_crane_work += ((1.0 if mogul.working else 0.0) - _crane_work) * minf(1.0, dt * 0.8)
	_crane_time += dt
	_service_mark.visible = mogul.in_hangar >= 0 and mogul.progress < 1.0 and _rules.airfield.parked_at("hangar") != null
	_service_mark.update(dt, AirportRules.near(_rules.hero.position, mogul.service_spot, MogulAir.SERVICE_REACH))
	_service_mark.progress = mogul.progress if _service_mark.visible else 0.0
	_hangar_lamps.lit = 15 if _rules.dark > 0.3 or mogul.working else 0
	if not seen.call(Vector3(-78, 3, -2), 14.0) or (absf(_doors - was) < 0.0001 and _crane_work < 0.001):
		return
	for k in 3:
		_hangar.shift("doorl%d" % k, Vector3(-k * HANGAR_WIDE / 6.0 * _doors, 0, 0))
		_hangar.shift("doorr%d" % k, Vector3(k * HANGAR_WIDE / 6.0 * _doors, 0, 0))
	_hangar.shift("crane", Vector3(0, 0, (1.0 - cos(0.35 * _crane_time)) * 4.5 * _crane_work))
	_hangar.shift("hook", Vector3(0, -(0.5 + 0.5 * sin(1.3 * _crane_time)) * 0.9 * _crane_work, 0))
	_hangar.pose()


func _run_wash(dt: float, seen: Callable) -> void:
	var wash := _rules.wash
	var jet := wash.washing()
	_wash_mark.visible = jet != null
	_wash_mark.update(dt, AirportRules.near(_rules.hero.position, wash.control, AirWash.REACH))
	_wash_mark.progress = wash.progress if jet != null else 0.0
	_brush += ((1.0 if jet != null else 0.0) - _brush) * minf(1.0, dt / 0.8)
	if not seen.call(Vector3(_raw.stands.jetwash.x, 4, wash.gantry), 14.0):
		return
	_wash.shift("gantry", Vector3(0, 0, wash.gantry - _gantry_rest.z))
	if _brush > 0.01:
		var turned := dt * _brush
		_wash.turn[_wash.joint("brushl")] *= Basis(Vector3.UP, 7.0 * turned)
		_wash.turn[_wash.joint("brushr")] *= Basis(Vector3.UP, -7.0 * turned)
		_wash.turn[_wash.joint("brusht")] *= Basis(Vector3.RIGHT, 6.0 * turned)
	_wash.pose()
	_splash_in -= dt
	if jet != null and _splash_in <= 0.0:
		_splash_in = 0.14
		var from: Vector3 = _wash.where(_wash.joint("gantry")) * ((_wash.spots["spray%d" % (randi() % 6)] as Vector3) - _gantry_rest)
		_particles.burst("water" if randf() < 0.75 else "bubble", from, 2, 2.2, 0.25)


func _run_vip(dt: float) -> void:
	var vip := _rules.vip
	_rolled += (vip.carpet - _rolled) * minf(1.0, dt * 2.4)
	_carpet.visible = _rolled > 0.05
	_carpet.scale.z = maxf(0.05, _rolled)
	var tuning: Dictionary = _rules.rules.vip
	for wish: String in _wishes:
		var mark: SpotMark = _wishes[wish]
		mark.visible = vip.star != null and vip.stage == AirVip.WAITING and not vip.star.granted.has(wish)
		if not mark.visible:
			continue
		mark.update(dt, vip.at_wish == wish)
		mark.progress = minf(1.0, vip.held / tuning[wish + "Seconds"]) if vip.at_wish == wish and wish != "juice" else 0.0
	if vip.star == null:
		if _star != null:
			_star.queue_free()
			_star = null
			_star_of = null
		for p in _photographers:
			p.visible = false
		return
	if _star_of != vip.member:
		if _star != null:
			_star.queue_free()
		_star_of = vip.member
		_star = PersonView.new(Data.characters.staff.celebrity, _look)
		add_child(_star)
	_star.show_at(vip.member.position, vip.member.heading, vip.member.ground_speed)
	while _photographers.size() < _raw.vip.photo.size():
		var who := PersonView.new(Data.characters.visitors[1] if _photographers.size() % 2 else Data.characters.staff.photographer, _look)
		add_child(who)
		_photographers.append(who)
	for i in _photographers.size():
		var at := Geo.point(_raw.vip.photo[i])
		_photographers[i].visible = true
		_photographers[i].show_at(at, Geo.heading(Geo.point(_raw.vip.south) - at), 0.0)


func _run_cargo(dt: float, seen: Callable) -> void:
	var cargo := _rules.cargo
	var freighter := _rules.airfield.parked_at("cargo")
	_dock_mark.visible = cargo.fetch
	_dock_mark.update(dt, AirportRules.near(_rules.hero.position, cargo.dock, CargoDock.REACH))
	_drop_mark.visible = cargo.freighter() != null
	_drop_mark.update(dt, AirportRules.near(_rules.hero.position, cargo.drop, CargoDock.REACH))
	if _drop_mark.visible:
		_drop_mark.progress = freighter.cases / maxf(1.0, freighter.needs_cases)
	if cargo.loaded > _loaded:
		_carrying = CARRY_SECONDS
	_loaded = cargo.loaded
	_shutter += ((1.0 if cargo.open else 0.0) - _shutter) * minf(1.0, dt * 2.2)
	var height: float = Data.airport().planes.freighter.sill - LOADER_BED
	_raised += ((height if freighter != null and not freighter.cleared else 0.0) - _raised) * minf(1.0, dt * 1.6)
	_carrying = maxf(0.0, _carrying - dt)
	_crate.visible = _carrying > 0.0
	if not seen.call(Vector3(61, 2, 6), 14.0):
		return
	_cargo.turn[_cargo.joint("shutter")] = Basis.from_scale(Vector3(1, 1.0 - 0.94 * _shutter, 1))
	_cargo.pose()
	_loader.shift("platform", Vector3(0, _raised, 0))
	_loader.shift("lift", Vector3(0, _raised, 0))
	_loader.turn[_loader.joint("lift")] = Basis.from_scale(Vector3(1, (LIFT_TALL + _raised) / LIFT_TALL, 1))
	_loader.pose()
	_crate.position = _loader.where(_loader.joint("platform")).origin + Vector3(0, 0.15, -0.4 - (1.0 - _carrying / CARRY_SECONDS))


## The crates waiting on the cargo dock.
func piles() -> Array:
	if _cargo == null or _rules.cargo.crates == 0:
		return []
	var all: Array[String] = []
	all.resize(_rules.cargo.crates)
	all.fill("cargo")
	var at := Geo.point(_raw.cargo.stack)
	return [[all, Transform3D(Basis.from_scale(Vector3.ONE * GoodsView.PILE_SCALE), Vector3(at.x, 0.36, at.y + 0.35)), func(i: int) -> Vector3:
		@warning_ignore("integer_division")
		return Vector3(((i % DOCK_ROW) - 2) * 0.8, (i / DOCK_ROW) * 0.49, 0) / GoodsView.PILE_SCALE]]
