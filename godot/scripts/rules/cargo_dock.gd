class_name CargoDock
extends RefCounted
## Skyport's cargo apron (the web game's src/core/skyportGame.ts, Part D): crates come out onto the shed's dock and are
## carried (by the hero, or the cargo crew) to the loader at the freighter's door; once it's full it's off, paying for
## every crate.

const REACH := 1.1

## Crates waiting on the dock.
var crates := 4
var dock: Vector2
var drop: Vector2
## Crates put on the loader so far (the scene sends one up each time it goes up), and whether the shed's door is up.
var loaded := 0
var open := false
## The hero has crates to fetch; the freighter wants them.
var fetch := false
var _restock_in := 0.0
## Seconds the freighter's stood full, and whether the crew put its last crate aboard.
var _full_for := 0.0
var _by_crew := false
var _air: AirportRules
var _rules: Dictionary = Data.tuning.airport.cargo


func _init(air: AirportRules) -> void:
	_air = air
	dock = Geo.point(air.layout.raw.cargo.dock)
	drop = Geo.point(air.layout.raw.cargo.drop)


## The freighter on its stand, while it's still taking crates, or null.
func freighter() -> AirFlight:
	var f := _air.airfield.parked_at("cargo")
	return f if f != null and not f.cleared and f.cases < f.needs_cases else null


## A freighter on its stand: its crates to load.
func parked(flight: AirFlight) -> void:
	flight.needs_cases = int(_rules.crates)
	flight.cases = 0
	_full_for = 0.0
	_by_crew = false


## A crate onto the loader, and aboard.
func load_crate(flight: AirFlight, by_crew: bool) -> void:
	flight.cases += 1
	loaded += 1
	_by_crew = by_crew
	_air.count("crates")
	_air.count_mission("crates")
	_air.fx.sound("drop", _air.hearing(drop))
	if flight.cases >= flight.needs_cases:
		_air.fx.floater("📦 " + Words.t("cargoLoaded"), Vector3(flight.x + 3.0, 5.4, flight.z + 4.0), "star")


## Full: off it goes, paying for every crate.
func _send(flight: AirFlight) -> void:
	flight.cleared = true
	var pay := Geo.js_round(flight.cases * _rules.fare * _air.factor("price", "cargo.price") * _air.pay_bonus())
	_air.cash.add("cargo", pay)
	var at := _air.pile_at("cargo")
	_air.fx.floater("📦 +" + Economy.format_cash(pay), Vector3(at.x, 1.2, at.y), "cash")
	_air.fx.floater("✈️ " + Words.t("cargoPaid", {"n": flight.cases}), Vector3(flight.x, 5.6, flight.z + 3.0), "star")
	_air.fx.sound("ching", _air.hearing(at))
	_air.paid(pay, _by_crew)
	_air.save_asked = true


func update(dt: float) -> void:
	# More crates out onto the dock, while there's room on it.
	_restock_in -= dt * _air.boost
	if _restock_in <= 0.0:
		_restock_in = _rules.restock
		crates = mini(crates + 1, int(_rules.stack))
	var at_stand := _air.airfield.parked_at("cargo")
	var loading := at_stand if at_stand != null and not at_stand.cleared else null
	var wanting := freighter()
	var coming := _air.airfield.at("cargo")
	# The hero: crates off the dock (as many as the freighter, there or on its way, still wants), onto the loader.
	var hero := _air.hero.position
	var bag := _air.hero_carry
	var hand: float = _air.rules.bags.handSeconds
	var want: int = wanting.needs_cases - wanting.cases if wanting != null else int(_rules.crates) if coming != null and coming.phase != AirFlight.PARKED else 0
	want -= bag.count("cargo")
	fetch = want > 0 and crates > 0
	if fetch and not bag.full() and bag.timer <= 0.0 and _air.near(hero, dock, REACH):
		crates -= 1
		bag.push("cargo")
		bag.timer = hand
		_air.fx.sound("pick")
	if wanting != null and bag.count("cargo") > 0 and bag.timer <= 0.0 and _air.near(hero, drop, REACH):
		bag.remove("cargo")
		bag.timer = hand
		load_crate(wanting, false)
	# Full: a moment to close up, then it's off.
	if loading != null and loading.needs_cases > 0 and loading.cases >= loading.needs_cases:
		_full_for += dt
		if _full_for >= _rules.wait:
			_send(loading)
	if (loading != null) != open:
		open = loading != null
		_air.fx.sound("open", _air.hearing(Geo.point(_air.layout.raw.cargo.door)) * 0.8)
