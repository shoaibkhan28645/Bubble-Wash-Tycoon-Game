class_name AirVip
extends RefCounted
## Skyport's VIP lounge (the web game's src/core/skyportGame.ts, Part C): now and then a star flies in on a private jet
## and stands at the foot of its steps with three wishes: the red carpet (the hero on its pad a moment), a fresh juice
## (from the lounge's bar), the limousine (the hero at the kerb a moment). Every wish granted, they walk through the
## lounge to the limousine, past the photographers; out of patience, back aboard.

enum { WAITING, WALKING, BOARDING }
const ICONS := {"carpet": "🧣", "juice": "🧃", "limo": "🚗"}
const WALK := 2.6

## The star's visit: null while there's none.
var star: Celebrity = null
var member: AirCrew.Member = null
var stage := WAITING
## How long the hero's stood where a wish is granted (seconds), and which of them they're at ("" for none).
var held := 0.0
var at_wish := ""
## Seconds till the next star.
var timer: float
## Where each wish is granted.
var spots := {}
## How far the red carpet's rolled out (metres).
var carpet := 0.0
var _flight: AirFlight = null
var _flashed := false
var _air: AirportRules
var _rules: Dictionary = Data.tuning.airport.vip
var _map: Dictionary


func _init(air: AirportRules) -> void:
	_air = air
	_map = air.layout.raw.vip
	timer = _rules.first
	spots = {
		"carpet": Geo.point(_map.carpet),
		"juice": Geo.point(_map.bar) + Vector2(1.05, 0.0),
		"limo": Vector2(_map.kerb.x - 2.2, air.vehicles.lane_z - 2.9),
	}


## What a tip's worth here.
func pay() -> float:
	return _air.factor("price", "vip.price") * _air.pay_bonus() * Perks.boost_here(_air.state, "vipPay")


## The jet's in: the star comes down its steps.
func meet(flight: AirFlight) -> void:
	var foot := Geo.point(flight.spot.planeDoor) + Vector2(1.5, 0.0)
	member = AirCrew.Member.new("celebrity", foot)
	member.heading = PI / 2.0
	star = Celebrity.new(_rules, pay())
	_flight = flight
	stage = WAITING
	held = 0.0
	_flashed = false
	_air.flag("celebrity:skyport")
	_air.fx.sound("reward")


func grant(wish: String) -> void:
	if star == null:
		return
	var tip := star.grant(wish)
	if tip <= 0.0:
		return
	_air.cash.add("vip", tip)
	var from := Vector3(member.position.x, 2.8, member.position.y)
	_air.fx.floater("%s %s +%s" % [ICONS[wish], Words.t("wish_" + wish), Economy.format_cash(tip)], from, "tip")
	_air.fx.burst("sparkle", from, 14, 3.0, 0.9)
	_air.fx.sound("ching")
	_air.paid(tip, false)
	if wish == "carpet":
		carpet = _map.door.z - _flight.spot.planeDoor.z - 0.6
	if wish == "limo":
		_air.vehicles.call_limo()
	if not star.happy():
		return
	# Every wish granted: along the carpet, through the lounge, out to the limousine (and the cameras).
	_air.count("privateJets")
	_air.count_mission("privateJets")
	_air.fx.floater("🌟 " + Words.t("vipHappy"), from + Vector3(0.0, 1.0, 0.0), "star")
	_air.fx.burst("confetti", from, 30, 5.0, 1.3)
	stage = WALKING
	var door := Vector2(_map.door.x, _map.door.z - 1.2)
	var out := Vector2(_map.south.x, _map.south.z + 1.0)
	var way: Array[Vector2] = [door]
	way.append_array(_air.route(door, out))
	way.append_array(_air.route(out, Vector2(_map.kerb.x - 0.6, _air.vehicles.bay_z - 1.0)))
	member.set_off(way)


## The photographers are out: a star's here.
func watched() -> bool:
	return star != null


func update(dt: float, rand: Callable) -> void:
	at_wish = ""
	if star == null:
		if _air.airfield.at("vip") == null and not _air.airfield.calling("vip"):
			timer -= dt * Perks.boost_here(_air.state, "vipChance")
			if timer <= 0.0:
				_air.airfield.call_plane("vip")
				var stand: Dictionary = _air.layout.raw.stands.vip
				_air.fx.floater("🌟 " + Words.t("vipLanding"), Vector3(stand.x, 6.0, stand.noseZ), "star")
		return
	if stage == WAITING:
		_wait(dt)
	if star != null and stage != WAITING:
		_walk(dt, rand)


## The red carpet: the hero on its pad a moment. Juice: a glass from the juice bar, carried to the star. The limousine: the
## hero at the kerb a moment.
func _wait(dt: float) -> void:
	var hero := _air.hero.position
	var bag := _air.hero_carry
	if not star.granted.has("carpet") and _air.near(hero, spots.carpet, 1.0):
		at_wish = "carpet"
	elif not star.granted.has("limo") and _air.near(hero, spots.limo, 1.1):
		at_wish = "limo"
	held = held + dt if at_wish != "" else 0.0
	if at_wish != "" and held >= _rules[at_wish + "Seconds"]:
		grant(at_wish)
	if not star.granted.has("juice") and _air.near(hero, spots.juice, 1.0):
		at_wish = "juice"
		if bag.count("juice") == 0 and not bag.full():
			bag.push("juice")
			_air.fx.sound("pick")
	if bag.count("juice") > 0 and _air.near(hero, member.position, 1.6):
		bag.remove("juice")
		grant("juice")
	# Out of patience: back aboard, and away.
	if stage == WAITING and star.update(dt):
		stage = BOARDING
		_air.fx.floater("😤 " + Words.t("vipGone"), Vector3(member.position.x, 2.8, member.position.y), "star")
		_air.fx.sound("pop")
		var way: Array[Vector2] = [Geo.point(_flight.spot.planeDoor)]
		member.set_off(way)


func _walk(dt: float, rand: Callable) -> void:
	var arrived := member.go_on(dt, WALK)
	# The cameras flash as the star comes out of the south door.
	if not _flashed and stage == WALKING and member.position.y > _map.south.z - 0.5:
		_flashed = true
		for p: Dictionary in _map.photo:
			_air.fx.burst("sparkle", Vector3(p.x, 1.8, p.z), 10, 2.5, 0.5)
		_air.fx.sound("flash")
	if not arrived:
		return
	# Into the limousine (or back aboard): gone, the jet's cleared to go, the limousine drives off.
	_flight.cleared = true
	carpet = 0.0
	star = null
	member = null
	timer = _rules.every[0] + rand.call() * (_rules.every[1] - _rules.every[0])
