class_name Story
extends RefCounted
## A town's story (the web game's src/systems/story.ts and src/core/storyline.ts): beats that open as the player gets
## on, each told on a celebration card, some with an effect on play: a rival who takes customers until the player
## answers, a rush of dirty cars, a gift of double-speed washing. Every town's story is data (story.json).
##
## Beats due go in `news` for the scene to show as cards; closing one (`close_news`) runs what it does then (the
## gift's boost, the empire map).

## Beats are looked for this often.
const CHECK_SECONDS := 0.5

## Cards to show, oldest first: {"beat": the beat's data, "close": Callable or null}.
var news: Array[Dictionary] = []
## Seconds of rush left (0: none).
var rush_left := 0.0
var _town: String
var _data: Dictionary
var _state: GameState
## Whoever brings the customers (Arrivals, or a farm's WalkUps): its `rate_factor` and `rush` are set here.
var _arrivals: Variant
## (name) -> void: records a flag and saves.
var _flag: Callable
## (seconds) -> void: the gift's double speed; () -> void: the empire map.
var _boost: Callable
var _map: Callable
## () -> bool: the hero's in the middle of something (a rush job): beats told by the clock alone wait till it's over.
var _busy: Callable
var _timer := 0.0


func _init(town: String, data: Dictionary, state: GameState, arrivals: Variant, flag: Callable, boost: Callable, map: Callable = func() -> void: pass, busy: Callable = func() -> bool: return false) -> void:
	_town = town
	_data = data
	_state = state
	_arrivals = arrivals
	_flag = flag
	_boost = boost
	_map = map
	_busy = busy
	for name in catch_up_flags(town, data, state):
		flag.call(name)


## The flag that records a beat was told (beats are per town, flags are the empire's).
static func beat_flag(town: String, id: String) -> String:
	return "story:%s:%s" % [town, id]


## The flag that records a town's story has started.
static func start_flag(town: String) -> String:
	return "story:" + town


## Whether a beat's conditions all hold now (told or not), with these flags.
static func beat_ready(town: String, beat: Dictionary, state: GameState, flags: Array, rush_active: bool) -> bool:
	var w: Dictionary = beat.when
	if w.has("flag") and not flags.has(w.flag):
		return false
	if w.has("built") and not state.unlocked.has(w.built):
		return false
	if w.has("beat") and not flags.has(beat_flag(town, w.beat)):
		return false
	if w.get("rushOver", false) and rush_active:
		return false
	if w.has("playSeconds") and state.play_seconds < w.playSeconds:
		return false
	if w.has("notBuilt") and state.unlocked.has(w.notBuilt):
		return false
	return true


## Beats ready but not told yet, in story order.
static func due_beats(town: String, data: Dictionary, state: GameState, flags: Array, rush_active: bool) -> Array:
	return data.beats.filter(func(b: Dictionary) -> bool: return not flags.has(beat_flag(town, b.id)) and beat_ready(town, b, state, flags, rush_active))


## The first time a town's story runs. A save from before stories existed (no story told in any town yet) has every
## beat already due marked as told, without cards; anyone else just starts the story. Returns the flags to add.
static func catch_up_flags(town: String, data: Dictionary, state: GameState) -> Array:
	if state.flags.has(start_flag(town)):
		return []
	if state.flags.any(func(f: String) -> bool: return f.begins_with("story:")):
		return [start_flag(town)]
	var skipped := []
	# Beats can depend on each other: keep going until nothing more is due.
	while true:
		var flags: Array = state.flags + skipped
		var due := due_beats(town, data, state, flags, false)
		if due.is_empty():
			break
		for b in due:
			skipped.append(beat_flag(town, b.id))
	return [start_flag(town)] + skipped


## How often customers come because of the story: a rival takes some until the player answers.
static func arrival_factor(town: String, data: Dictionary, state: GameState) -> float:
	var factor := 1.0
	for beat in data.beats:
		var rival: Variant = beat.get("effect", {}).get("rival")
		if rival != null and state.flags.has(beat_flag(town, beat.id)) and not state.unlocked.has(rival.until):
			factor *= rival.arrivalFactor
	return factor


func update(dt: float) -> void:
	if rush_left > 0.0:
		rush_left = maxf(0.0, rush_left - dt)
		if rush_left == 0.0:
			_arrivals.rush = {}
	_timer -= dt
	if _timer > 0.0:
		return
	_timer = CHECK_SECONDS
	_check()


## The oldest card was closed: whatever its beat does then.
func close_news() -> void:
	if news.is_empty():
		return
	var item: Dictionary = news.pop_front()
	if item.close != null:
		item.close.call()


func _check() -> void:
	_arrivals.rate_factor = arrival_factor(_town, _data, _state)
	for beat in due_beats(_town, _data, _state, _state.flags, rush_left > 0.0):
		if beat.when.has("playSeconds") and _busy.call():
			continue
		_flag.call(beat_flag(_town, beat.id))
		var effect: Dictionary = beat.get("effect", {})
		var boost: float = effect.get("boost", 0.0)
		var map: bool = effect.get("map", false)
		var close: Variant = null
		if boost > 0.0 or map:
			close = func() -> void:
				if boost > 0.0:
					_boost.call(boost)
				if map:
					_map.call()
		news.append({"beat": beat, "close": close})
		if effect.has("rush"):
			rush_left = effect.rush.seconds
			_arrivals.rush = {"dirt": effect.rush.dirt, "payMultiplier": effect.rush.payMultiplier}
