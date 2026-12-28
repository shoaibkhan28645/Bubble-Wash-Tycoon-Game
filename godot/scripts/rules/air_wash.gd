class_name AirWash
extends RefCounted
## Skyport's jet wash (the web game's src/core/skyportGame.ts, Part D): now and then an airline books a jet in; the gantry
## rolls the length of the bay and back, brushes spinning (quicker with the hero at the controls), and the fee's paid.

const REACH := 1.1
## Where the gantry waits: this far in from the bay's front; and how quickly it follows the wash (per second).
const PARKED_AT := 1.2
const GANTRY_EASE := 4.0

## The jet being washed (null: none), and how far it's got (0..1).
var flight: AirFlight = null
var progress := 0.0
var control: Vector2
## Where the gantry is along the bay (z): out along the jet and back, over the wash. (Its legs are solid.)
var gantry: float
## Seconds till the next booking.
var timer: float
var _splash_in := 0.0
var _run: float
var _front: float
var _air: AirportRules
var _rules: Dictionary = Data.tuning.airport.jetwash


func _init(air: AirportRules) -> void:
	_air = air
	timer = _rules.first
	control = Geo.point(air.layout.raw.jetwash.control)
	_front = air.layout.raw.jetwash.hall.minZ + PARKED_AT
	gantry = _front
	# (From its place at the front of the bay to the jet's nose.)
	_run = air.layout.raw.stands.jetwash.noseZ + 0.5 - _front


func _middle() -> Vector2:
	var stand: Dictionary = _air.layout.raw.stands.jetwash
	return Vector2(stand.x, stand.noseZ - 5.0)


## The jet being washed now, or null.
func washing() -> AirFlight:
	return flight if flight != null and flight.phase == AirFlight.PARKED and not flight.cleared else null


func parked(jet: AirFlight) -> void:
	flight = jet
	progress = 0.0
	_air.fx.sound("splash", _air.hearing(_middle()) * 0.9)


func gone(jet: AirFlight) -> void:
	if flight == jet:
		flight = null


func _finish(jet: AirFlight) -> void:
	jet.cleared = true
	flight = null
	var pay := Geo.js_round(_rules.fee * _air.factor("price", "jetwash.price") * _air.pay_bonus())
	_air.cash.add("jetwash", pay)
	var at := _air.pile_at("jetwash")
	_air.fx.floater("💦 +" + Economy.format_cash(pay), Vector3(at.x, 1.2, at.y), "cash")
	_air.fx.floater("✨ " + Words.t("washDone"), Vector3(jet.x, 6.0, jet.z + 3.0), "star")
	_air.fx.burst("sparkle", Vector3(jet.x, 3.0, jet.z), 30, 5.0, 2.5)
	_air.fx.sound("sparkle", _air.hearing(Vector2(jet.x, jet.z)))
	_air.fx.sound("ching", _air.hearing(at))
	_air.count("washes")
	_air.count_mission("washes")
	_air.paid(pay, true)
	_air.save_asked = true


func update(dt: float, rand: Callable) -> void:
	# A booking now and then, while the bay's empty.
	if flight == null and _air.airfield.at("jetwash") == null and not _air.airfield.calling("jetwash"):
		timer -= dt * _air.boost
		if timer <= 0.0:
			timer = _rules.every[0] + rand.call() * (_rules.every[1] - _rules.every[0])
			_air.airfield.call_plane("jetwash")
			var stand: Dictionary = _air.layout.raw.stands.jetwash
			_air.fx.floater("💦 " + Words.t("washBooked"), Vector3(stand.x, 6.0, stand.noseZ - 4.0), "star")
	var jet := washing()
	var along := 1.0 - absf(progress * 2.0 - 1.0) if jet != null else 0.0
	gantry += (_front + _run * along * along * (3.0 - 2.0 * along) - gantry) * minf(1.0, dt * GANTRY_EASE)
	if jet == null:
		return
	var by_hero := _air.near(_air.hero.position, control, REACH)
	var speed: float = (_rules.heroSpeed * Perks.boost_here(_air.state, "handWork") if by_hero else 1.0) * _air.boost / (_rules.seconds * _air.factor("speed", "jetwash.speed"))
	progress = minf(1.0, progress + dt * speed)
	_splash_in -= dt
	if _splash_in <= 0.0:
		_splash_in = 1.4
		_air.fx.sound("spray", _air.hearing(_middle()) * 0.7)
	if progress >= 1.0:
		_air.fx.sound("splash", _air.hearing(_middle()) * 0.9)
		_finish(jet)
