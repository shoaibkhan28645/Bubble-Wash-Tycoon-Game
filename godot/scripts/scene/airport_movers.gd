class_name AirportMovers
extends Node3D
## What moves about Skyport from the start without anyone doing anything (the web game's src/render/skyportScenery.ts):
## the windsock, the radar, the flying club's two light planes, the fire station's engine and its turret, the workshop's
## jet engine and forklift, the operations building's dish and beacon, the fountain, the flags, the little plane over the
## name sign; and the departures board in the hall.

const PLACES := ["PARIS", "ROME", "OSLO", "LISBON", "DUBLIN", "VIENNA", "MADRID", "ATHENS", "PRAGUE", "NICE", "MALTA", "BERGEN"]
const CLUB := Vector2(-130, 8)
const WINDSOCK := Vector2(-133, -14.5)
const RADAR := Vector2(-118.5, -9)
const FIRE_ENGINE := Vector2(-106.1, 21.9)
const NAME := Vector2(-24.4, 29.4)
const BOARD := Vector2(-6.1, 21.8)
const TUG := Vector2(-1.6, 8.6)
const SCREEN := Vector2(2.74, 1.28)
const SCREEN_PIXELS := 512
const FLAGS := [5.4, 3.6, 1.8]
## The forklift's forks go up and down over this long.
const FORKS_SECONDS := 12.0
const NAVY := Color("#1b2531")
const GREY := Color("#9aa4b0")
const MINT := Color("#7ee0c3")

var _rules: AirportRules
var _time := randf() * 10.0
## [model, how far round it shows, what moves it (dt)].
var _all: Array[Array] = []
var _screen: AirScreen
var _shown := ""
var _look_in := 0.0


func _init(rules: AirportRules) -> void:
	_rules = rules
	var raw := rules.layout.raw
	var land: Dictionary = raw.landside
	_put("sp_tug", TUG, PI / 2.0)
	_mover("sp_name", NAME, 0.0, 6.0, func(m: JointedModel, dt: float) -> void: m.turn[m.joint("plane")] *= Basis(Vector3.UP, -0.9 * dt))
	_mover("sp_windsock", WINDSOCK, 0.0, 6.0, _blow)
	var flying := _mover("sp_gaplane", CLUB + Vector2(8.0, 6.5), PI / 2.0 + 0.3, 4.0, func(m: JointedModel, dt: float) -> void: m.turn[m.joint("prop")] *= Basis(Vector3.BACK, 14.0 * dt))
	flying.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_put("sp_gaplane", CLUB + Vector2(7.0, -6.0), PI / 2.0 - 0.2)
	_mover("sp_radar", RADAR, 0.0, 5.0, func(m: JointedModel, dt: float) -> void: m.turn[m.joint("dish")] *= Basis(Vector3.UP, 1.1 * dt))
	var engine := _mover("sp_firetruck", FIRE_ENGINE, 0.0, 5.0, func(m: JointedModel, _dt: float) -> void: m.spin("turret", Vector3(0, sin(0.35 * _time) * 0.6, 0)))
	_blink(engine, [["beacon0", 0.13, "#ff3b30"], ["beacon1", 0.13, "#3b7bff"]], func() -> int: return 1 if fmod(_time, 0.8) < 0.4 else 2)
	_mover("sp_engine", Geo.point(land.engine), 0.0, 3.0, func(m: JointedModel, dt: float) -> void: m.turn[m.joint("fan")] *= Basis(Vector3.BACK, dt * (1.2 + sin(0.4 * _time) * 0.8)))
	_mover("sp_forklift", Geo.point(land.forklift), -PI / 2.0, 3.0, _lift)
	var ops := _mover("sp_ops", Geo.point(land.ops), 0.0, 14.0, func(m: JointedModel, dt: float) -> void: m.turn[m.joint("dish")] *= Basis(Vector3.UP, 0.55 * dt))
	AirSign.on(ops, "sign", AirSign.make("OPERATIONS", 6.0, 0.86, AirSign.NAVY))
	_blink(ops, [["beacon", 0.16, "#ff3b30"]], func() -> int: return 1 if fmod(_time, 1.6) < 0.7 else 0)
	_mover("sp_fountain", Geo.point(land.fountain), 0.0, 5.0, _play)
	for k in FLAGS.size():
		_mover("sp_flag", Vector2(land.forecourt.maxX - FLAGS[k], raw.plaza.minZ + 2.2), 0.0, 6.0, _wave)
	var board := _put("sp_board", BOARD, 0.0)
	_screen = AirScreen.new(SCREEN.x, SCREEN.y, SCREEN_PIXELS, _paint)
	AirSign.on(board, "screen", _screen)


func _put(model: String, at: Vector2, heading: float) -> Node3D:
	var node := TownModels.piece(model, Kit.evening)
	node.position = Vector3(at.x, 0, at.y)
	node.rotation.y = heading
	add_child(node)
	return node


func _mover(model: String, at: Vector2, heading: float, reach: float, move: Callable) -> JointedModel:
	var node := JointedModel.new(model, "real")
	node.position = Vector3(at.x, 0, at.y)
	node.rotation.y = heading
	node.custom_aabb = node.box.grow(1.5)
	add_child(node)
	_all.append([node, reach, move])
	return node


func _blink(on: JointedModel, lamps: Array, lit: Callable) -> void:
	var made := AirLamps.new(lamps.map(func(lamp: Array) -> Array: return [on.spots[lamp[0]], lamp[1], lamp[2]]))
	on.add_child(made)
	_all.append([on, 14.0, func(_m: JointedModel, _dt: float) -> void: made.lit = lit.call()])


## One frame: only what's on the screen moves. `seen(at, reach)`: whether that is.
func update(dt: float, seen: Callable) -> void:
	_time += dt
	for one: Array in _all:
		var model: JointedModel = one[0]
		if seen.call(model.position + Vector3(0, model.box.size.y / 2.0, 0), one[1]):
			one[2].call(model, dt)
			model.pose()
	_look_in -= dt
	if _look_in <= 0.0:
		_look_in = 1.0
		var now := "|".join(_flights().map(func(f: AirFlight) -> String: return "%d%s" % [f.id, _status(f)[0]]))
		if now != _shown:
			_shown = now
			_screen.repaint()


func _blow(m: JointedModel, _dt: float) -> void:
	var t := _time
	m.spin("sock", Vector3(0, 0.5 + sin(0.35 * t) * 0.35 + sin(1.9 * t) * 0.06, 0))
	for k in 4:
		m.spin("ring%d" % k, Vector3(0, sin(3.1 * t - 0.9 * k) * 0.07, -0.05 - 0.025 * k + sin(2.6 * t - 0.8 * k) * 0.05))


func _wave(m: JointedModel, _dt: float) -> void:
	for k in 4:
		m.spin("s%d" % k, Vector3(0, sin(3.4 * _time - 1.1 * k + m.position.x) * (0.18 + 0.05 * k), 0))


func _lift(m: JointedModel, _dt: float) -> void:
	var u := fmod(_time, FORKS_SECONDS) / FORKS_SECONDS
	var up := u / 0.17 if u < 0.17 else 1.0 if u < 0.5 else 1.0 - (u - 0.5) / 0.17 if u < 0.67 else 0.0
	m.shift("forks", Vector3(0, 1.3 * smoothstep(0.0, 1.0, up), 0))


func _play(m: JointedModel, _dt: float) -> void:
	var t := _time
	var leap := sin(4.6 * t) * 0.5 + 0.5
	var thin := 1.0 - 0.08 * leap
	m.turn[m.joint("jet")] = Basis.from_scale(Vector3(thin, 0.85 + 0.3 * leap + 0.04 * sin(13.0 * t), thin))
	var spill := 1.0 + 0.02 * sin(9.0 * t)
	m.turn[m.joint("spill")] = Basis.from_scale(Vector3(spill, 1, spill))
	m.turn[m.joint("arcs")] = Basis.from_scale(Vector3(1, 0.88 + 0.14 * (sin(2.3 * t) * 0.5 + 0.5), 1))
	for k in 2:
		var s := (0.55 + 0.9 * fmod(0.42 * t + 0.5 * k, 1.0)) / (1.12 if k == 1 else 1.0)
		m.turn[m.joint("ripple%d" % k)] = Basis.from_scale(Vector3(s, 1, s))


# --- The departures board ---------------------------------------------------------------------------------------------


## The gates' flights, in the order they came.
func _flights() -> Array:
	return _rules.airfield.flights.filter(func(f: AirFlight) -> bool: return f.gate.begins_with("gate")).slice(0, 4)


static func _status(f: AirFlight) -> Array:
	match f.phase:
		AirFlight.APPROACH, AirFlight.ROLLOUT:
			return ["LANDING", MINT]
		AirFlight.TAXI_IN:
			return ["ARRIVED", MINT]
		AirFlight.CLIMB, AirFlight.TAKEOFF:
			return ["DEPARTED", GREY]
		AirFlight.PARKED:
			if not f.cleared:
				if f.late:
					return ["DELAYED", AirSign.PINK]
				if f.ready():
					return ["CLOSING", AirSign.SUN]
				if f.boarding:
					return ["BOARDING", AirSign.SUN]
				return ["CHECK-IN", Color.WHITE]
	return ["TAXIING", Color.WHITE]


func _paint(page: Control) -> void:
	var w := page.size.x
	var h := page.size.y
	page.draw_rect(Rect2(Vector2.ZERO, page.size), NAVY)
	AirScreen.words(page, "DEPARTURES", Vector2(14, h * 0.12), roundi(h * 0.13), AirSign.SUN, HORIZONTAL_ALIGNMENT_LEFT)
	page.draw_rect(Rect2(10, h * 0.22, w - 20, 2), Color("#5b6b7d"))
	var size := roundi(h * 0.115)
	var flights := _flights()
	if flights.is_empty():
		AirScreen.words(page, "Welcome to Skyport!", Vector2(14, h * 0.45), size, GREY, HORIZONTAL_ALIGNMENT_LEFT)
	for i in flights.size():
		var f: AirFlight = flights[i]
		var y := h * (0.33 + 0.18 * i)
		var says := _status(f)
		for part: Array in [["SK %d" % (100 + f.id % 900), 14.0, Color.WHITE], [PLACES[f.id % PLACES.size()], w * 0.27, Color.WHITE], [f.gate.trim_prefix("gate"), w * 0.62, Color.WHITE], [says[0], w * 0.7, says[1]]]:
			AirScreen.words(page, part[0], Vector2(part[1], y), size, part[2], HORIZONTAL_ALIGNMENT_LEFT)
