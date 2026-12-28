class_name Boosts
extends RefCounted
## The boosts the shop sells for gems, or for a rewarded ad (the web game's src/core/meta.ts, `rewards` and `boosts`):
## everyone washing twice as fast for a while, a convoy of golden VIPs, every supply filled up, a building finished at
## once, the last bit of a pad nearly paid for, and (in the park) every broken-down ride fixed.

const KINDS := ["speed", "convoy", "refill", "fix", "build", "finish"]

var _state: GameState
## Null in a town without cars (no convoy) or station supplies (no refill).
var _arrivals: Arrivals
var _supplies: Supplies
var _pads: PadSystem
## The park's rides: how many have broken down, and fixing them all (none anywhere else).
var broken := Callable()
var fix_all := Callable()
## Seconds into the visit, and when the convoy may be called again.
var _clock := 0.0
var _convoy_at := 0.0
## The refill's button stays up this long after a station runs dry, so it doesn't vanish under a finger.
const REFILL_LINGER_SECONDS := 4.0
const REFILL_CHECK_SECONDS := 0.25
var _refill_until := 0.0
var _refill_check := 0.0


func _init(state: GameState, arrivals: Arrivals, supplies: Supplies, pads: PadSystem) -> void:
	_state = state
	_arrivals = arrivals
	_supplies = supplies
	_pads = pads


func update(dt: float) -> void:
	_clock += dt
	_refill_check -= dt
	if _refill_check <= 0.0:
		_refill_check = REFILL_CHECK_SECONDS
		if _supplies != null and _supplies.any_empty():
			_refill_until = _clock + REFILL_LINGER_SECONDS


## Whether its button shows beside the game (src/ui/sideBar.ts): the speed boost and the convoy always, the others
## only when there's something for them to do.
func wanted(kind: String) -> bool:
	if kind == "speed" and _state.boost_seconds > 0.0:
		return true
	if not out(kind):
		return false
	match kind:
		"refill":
			return _clock < _refill_until
		"build", "finish", "fix":
			return ready(kind)
	return true


## Whether the shop lists it yet (and this town has something for it to do).
func out(kind: String) -> bool:
	if (kind == "convoy" and _arrivals == null) or (kind == "refill" and _supplies == null) or (kind == "fix" and not fix_all.is_valid()):
		return false
	return Guide.side_button_open(_state, kind)


## What it costs in gems now (0: nothing to pay for yet).
func gems(kind: String) -> int:
	match kind:
		"speed":
			return int(Data.ads.speedBoost.gems)
		"convoy":
			return int(Data.ads.convoy.gems)
		"refill":
			return int(Data.ads.refill.gems)
		"fix":
			return int(Data.ads.fixRides.gems)
		"finish":
			return int(Data.ads.finishPad.gems)
	return Construction.finish_gems(left(kind)) if building() != "" else 0


## Seconds to show with it: the speed boost left, the wait for the next convoy, the building time left.
func left(kind: String) -> float:
	match kind:
		"speed":
			return _state.boost_seconds
		"convoy":
			return maxf(0.0, _convoy_at - _clock)
		"build":
			return Construction.seconds_left(_state.building[building()], WallClock.now_ms()) if building() != "" else 0.0
	return 0.0


## Whether it can be used right now: it isn't running or waiting, and there's something for it to do.
func ready(kind: String) -> bool:
	match kind:
		"speed":
			return left(kind) <= 0.0
		"convoy":
			return _arrivals != null and left(kind) <= 0.0
		"refill":
			return _supplies != null and _supplies.any_short()
		"fix":
			return fix_all.is_valid() and broken.call() > 0
		"build":
			return building() != ""
	return _pads.nearly_affordable(Data.ads.finishPad.fraction)


## What's being built that finishes soonest: a pad's id, or "".
func building() -> String:
	return Construction.soonest(_state)


## Whether an ad already halved its time.
func halved() -> bool:
	return building() != "" and _state.building[building()].halved


## Pays the gems (unless an ad paid for it) and does it. False, and nothing's paid, if it can't be used.
func use(kind: String, by_ad := false) -> bool:
	if not ready(kind) or (by_ad and kind == "build" and halved()):
		return false
	if not by_ad:
		var cost := gems(kind)
		if _state.gems < cost:
			return false
		_state.gems -= cost
	match kind:
		"speed":
			_state.boost_seconds = Data.ads.speedBoost.seconds * Perks.boost_here(_state, "boost")
		"convoy":
			_arrivals.call_convoy(int(Data.ads.convoy.cars))
			_convoy_at = _clock + Data.ads.convoy.cooldownSeconds
		"refill":
			_supplies.fill_all()
		"fix":
			fix_all.call()
		"build":
			var build: Dictionary = _state.building[building()]
			# The ad halves what's left; gems finish it.
			if by_ad:
				Construction.halve(build, WallClock.now_ms())
			else:
				build.endsAt = WallClock.now_ms()
		"finish":
			_pads.finish_now()
	return true
