class_name SkyQueen
extends RefCounted
## Skyport's landmark (the web game's src/core/skyportGame.ts, Part E): the biggest plane there is, on her own stand. Got
## ready once she's home, she's off on a world tour now and then: the hero waves her off from the pad at her nose (on the
## beat of the ring, a perfect send-off), or she goes by herself after a while; and she comes home with the takings.

## Standing on her pad this long without catching the beat sends her off all the same.
const STAND_SECONDS := 0.8

## Seconds she's stood on her stand since she came in, and has been ready to go.
var ground := 0.0
var ready_for := 0.0
## Her pad's ring while she's ready ({} else), and whether she's being fuelled.
var ring := {}
var fuelling := false
var pad: Vector2
var _on_pad := false
var _stood := 0.0
var _air: AirportRules
var _rules: Dictionary = Data.tuning.airport.skyqueen


func _init(air: AirportRules, new: bool) -> void:
	_air = air
	pad = Geo.point(air.layout.raw.stands.skyqueen.marshal)
	air.airfield.open_gate("skyqueen", 0.0, true)
	var now := air.state.supplies
	# Home (or brand new): on her stand. Away on a tour: back when it's done. (Her tour over but not yet home when the
	# game was saved: she lands and taxis in, and her takings come as she parks.)
	if now.get("queen.away", 0.0) <= 0.0:
		if now.get("queen.trip", 0.0) > 0.0:
			air.airfield.call_plane("skyqueen")
		else:
			air.airfield.park("skyqueen")
	if new:
		var mid := middle()
		air.fx.floater("👑 " + Words.t("queenRollout"), Vector3(mid.x, 9.0, mid.y + 4.0), "star")
		for i in 5:
			air.fx.burst("confetti", Vector3(mid.x + (i - 2) * 4.0, 7.0, mid.y + (4.0 if i % 2 else -4.0)), 30, 5.0, 1.4)
		air.fx.sound("cheer")
		air.fx.sound("reward")


## Her middle, parked (her nose to +z on its stop bar).
static func middle() -> Vector2:
	var stand: Dictionary = Data.layout.raw.stands.skyqueen
	return Vector2(stand.x, stand.noseZ - Data.airport().planes.queen.length / 2.0)


func pay() -> float:
	return _rules.fare * _air.factor("price", "skyqueen.price") * _air.pay_bonus()


func tour() -> float:
	return _rules.tour * _air.factor("speed", "skyqueen.speed")


## Seconds till she's home (0: she is).
func away() -> float:
	return _air.state.supplies.get("queen.away", 0.0)


func parked(flight: AirFlight) -> void:
	ground = 0.0
	ready_for = 0.0
	if _air.state.supplies.get("queen.trip", 0.0) > 0.0:
		_air.state.supplies["queen.trip"] = 0.0
		_home(flight)


func gone() -> void:
	_air.state.supplies["queen.away"] = tour()
	_air.state.supplies["queen.trip"] = 1.0


## Home from a world tour: the takings on the pile by her stand.
func _home(flight: AirFlight) -> void:
	var amount := Geo.js_round(pay())
	var at := _air.pile_at("skyqueen")
	_air.cash.add("skyqueen", amount)
	_air.fx.floater("+%s 👑" % Economy.format_cash(amount), Vector3(at.x, 1.2, at.y), "cash")
	_air.fx.floater("🌍 " + Words.t("queenHome"), Vector3(flight.x, 9.0, flight.z + 4.0), "star")
	_air.fx.burst("confetti", Vector3(flight.x, 6.0, flight.z + 4.0), 24, 4.0, 1.2)
	_air.fx.sound("ching", _air.hearing(at))
	_air.count("tours")
	_air.paid(amount, true)
	_air.save_asked = true


## Off she goes: on the ring's beat a perfect send-off, a tip on the spot.
func _send(flight: AirFlight, perfect: bool) -> void:
	flight.cleared = true
	_air.fx.floater("👑 " + Words.t("queenOff"), Vector3(flight.x, 9.0, flight.z + 4.0), "star")
	if perfect:
		var tip := Geo.js_round(pay() * _rules.perfectTip * Perks.boost_here(_air.state, "takeoff"))
		_air.cash.add("skyqueen", tip)
		_air.fx.floater("⭐ %s +%s" % [Words.t("queenPerfect"), Economy.format_cash(tip)], Vector3(pad.x, 3.0, pad.y), "tip")
		_air.fx.burst("sparkle", Vector3(pad.x, 1.2, pad.y), 24, 4.0, 1.0)
		_air.fx.sound("reward")
		_air.count("perfectTakeoff")
		_air.paid(tip, false)
	else:
		_air.fx.sound("chime", _air.hearing(Vector2(flight.x, flight.z)))
	_air.save_asked = true


func update(dt: float) -> void:
	# Away on a tour: home when it's done.
	var left := away()
	if left > 0.0:
		left = maxf(0.0, left - dt * _air.boost)
		_air.state.supplies["queen.away"] = left
		if left == 0.0:
			_air.airfield.call_plane("skyqueen")
			var mid := middle()
			_air.fx.floater("👑 " + Words.t("queenComing"), Vector3(mid.x, 9.0, mid.y), "star")
	var flight := _air.airfield.parked_at("skyqueen")
	var on := _air.near(_air.hero.position, pad, _air.rules.marshal.reach + 0.3)
	ring = {}
	fuelling = false
	if flight != null and not flight.cleared:
		ground += dt * _air.boost
		fuelling = ground < _rules.ground
		if not fuelling:
			ready_for += dt
			ring = AirFlight.ring_at(ready_for, _air.rules.ring)
			if on and not _on_pad:
				_send(flight, ring.on_target)
			elif on:
				_stood += dt
				if _stood >= STAND_SECONDS:
					_send(flight, false)
			elif ready_for >= _rules.sendoff:
				_send(flight, false)
	if ring.is_empty():
		_stood = 0.0
	_on_pad = on
