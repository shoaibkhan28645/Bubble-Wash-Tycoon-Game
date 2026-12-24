class_name PadSystem
extends RefCounted
## Unlock pads, shown one at a time in the town's order. Standing on the pad drains cash into it; partial payments are
## kept. Bigger buildings then go under construction for a while (`buildSeconds`), and the next pad shows meanwhile.
## The web game's src/systems/pads.ts; the scene draws the pad on show from `current` and `standing`. (The locked
## previews of the tunnel and the next town's land come with them.)

const COIN_SECONDS := 0.07
const DRAIN_SOUND_SECONDS := 0.09

## The pad on show: its definition and where it is ({} if none), and whether the hero is standing on it.
var current: Dictionary = {}
var at := Vector2.ZERO
var standing := false
var _layout: TownLayout
var _tuning: Dictionary
var _state: GameState
var _fx: Fx
var _on_built: Callable
var _on_construction: Callable
## Which pads may be offered (the slice stops after its last).
var _offer: Callable
var _wait_timer := 0.0
var _coin_timer := 0.0
var _sound_timer := 0.0


func _init(layout: TownLayout, tuning: Dictionary, state: GameState, fx: Fx, on_built: Callable, on_construction: Callable, offer: Callable = func(_id: String) -> bool: return true) -> void:
	_layout = layout
	_tuning = tuning
	_state = state
	_fx = fx
	_on_built = on_built
	_on_construction = on_construction
	_offer = offer


## The pad on show now, for the camera to keep in view (or an empty Rect2).
func footprint() -> Rect2:
	if current.is_empty():
		return Rect2()
	return Geo.rect(at.x - 1.5, at.x + 1.5, at.y - 1.5, at.y + 1.5)


## What's still owed on the pad on show (-1: none on show).
func owed() -> float:
	if current.is_empty():
		return -1.0
	return current.cost - _state.pad_paid.get(current.id, 0.0)


## Share of the pad on show paid in, 0..1.
func paid_share() -> float:
	if current.is_empty() or current.cost <= 0.0:
		return 0.0
	return _state.pad_paid.get(current.id, 0.0) / current.cost


## The pad on show is out of reach but close: what's paid in plus the player's cash covers at least `fraction` of its
## cost (a rewarded ad or gems cover the rest).
func nearly_affordable(fraction: float) -> bool:
	if current.is_empty():
		return false
	var short := owed() - _state.cash
	return short > 0.0 and short <= current.cost * (1.0 - fraction)


## The player's cash goes in, and the pad is built whatever's still short.
func finish_now() -> void:
	if current.is_empty():
		return
	_state.cash = maxf(0.0, _state.cash - owed())
	_build()


## Next pad in order that isn't built (or being built) and has a place on this lot.
func _next_pad() -> Variant:
	for pad in Data.pads:
		if not _state.unlocked.has(pad.id) and not _state.building.has(pad.id) and _layout.pads.has(pad.id):
			# The land for the next town is for sale once every town goal is reached.
			if (pad.get("afterGoals", false) and not TownGoals.all_done(_state)) or not _offer.call(pad.id):
				return null
			return pad
	return null


## A building's construction is done: it opens, with the usual fanfare.
func finish_construction(id: String) -> void:
	var def = Data.pad_by_id(id)
	var spot: Variant = _layout.build_at.get(id, _layout.pads.get(id))
	if def != null and spot != null and not _state.unlocked.has(id):
		_complete(def, spot, false)


func update(dt: float, player: Vector2) -> void:
	if current.is_empty():
		_wait_timer -= dt
		# The first pad glows only after the first car's cash is collected.
		var first_pad_waits: bool = _state.unlocked.size() == 1 and not _state.has_flag("collected")
		if _wait_timer <= 0.0 and not first_pad_waits:
			_show_next()
		return
	var paid: float = _state.pad_paid.get(current.id, 0.0)
	standing = absf(player.x - at.x) < _tuning.radius and absf(player.y - at.y) < _tuning.radius
	if not standing:
		return
	var amount := Economy.pad_drain(current.cost, paid, _state.cash, dt, _tuning)
	if amount > 0.0:
		_state.cash -= amount
		_state.pad_paid[current.id] = paid + amount
		_feedback(dt, player)
	if paid + amount >= current.cost:
		_build()


func _show_next() -> void:
	var def = _next_pad()
	if def == null:
		return
	var spot: Vector2 = _layout.pads[def.id]
	if def.cost <= 0.0:
		current = {}
		_complete(def, spot)
		return
	current = def
	at = spot
	standing = false


func _feedback(dt: float, player: Vector2) -> void:
	_coin_timer -= dt
	if _coin_timer <= 0.0:
		_fx.fly(Vector3(player.x, 1.2, player.y), Vector3(at.x, 0.1, at.y), 0.3)
		_coin_timer = COIN_SECONDS
	_sound_timer -= dt
	if _sound_timer <= 0.0:
		_fx.sound("chip")
		_sound_timer = DRAIN_SOUND_SECONDS


func _build() -> void:
	var def := current
	var spot := at
	current = {}
	standing = false
	if def.get("buildSeconds", 0.0) > 0.0:
		_state.pad_paid.erase(def.id)
		var seconds: float = def.buildSeconds * (1.0 - Perks.here(_state, "buildTime"))
		_state.building[def.id] = {"endsAt": WallClock.now_ms() + seconds * 1000.0, "halved": false}
		_fx.sound("upgrade")
		_wait_timer = _tuning.revealDelay
		_on_construction.call(def.id)
		return
	_complete(def, spot)


func _complete(def: Dictionary, spot: Vector2, reveal_next := true) -> void:
	_state.unlocked.append(def.id)
	_state.pad_paid.erase(def.id)
	if def.cost > 0.0:
		_fx.burst("sparkle", Vector3(spot.x, 0.5, spot.y), 28, 6.0, 1.5)
		_fx.burst("confetti", Vector3(spot.x, 1.2, spot.y), 40, 7.0, 1.5)
		_fx.sound("build")
	if reveal_next:
		_wait_timer = _tuning.revealDelay
	_on_built.call(def.id)
