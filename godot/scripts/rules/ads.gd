class_name Ads
extends RefCounted
## Ads (the web game's src/systems/ads.ts): rewarded ones only when the player taps a clearly labelled button, never
## needed to get on; full-screen ones only between two screens, and rarely. What shows them is the `backend`: none
## until one's put in, and then nothing in the game offers an ad.


## What shows the ads. `done` runs once, when the ad's over.
class Backend:
	extends RefCounted

	## Whether ads for a reward can be offered at all.
	func has_rewarded() -> bool:
		return false

	## `done(watched: bool)`: watched to the end.
	func show_rewarded(_reward_id: String, done: Callable) -> void:
		done.call(false)

	## `done(shown: bool)`: false when there was none to show.
	func show_interstitial(done: Callable) -> void:
		done.call(false)


## Stands in for real ads in tests: every ad is over at once.
class Pretend:
	extends Backend
	var works := true
	## What was asked for: reward ids, and "interstitial".
	var asked: Array[String] = []

	func has_rewarded() -> bool:
		return true

	func show_rewarded(reward_id: String, done: Callable) -> void:
		asked.append(reward_id)
		done.call(works)

	func show_interstitial(done: Callable) -> void:
		asked.append("interstitial")
		done.call(works)


var backend := Backend.new()
## Told of each ad once it's over: what for (a reward id, or "between_screens"), and how it went: "shown" (and watched),
## "missed", or "skipped" (its reward came without it).
var told: Callable = func(_what: String, _how: String) -> void: pass
## Whether the player owns the "no ads" pack (Purchases): rewards come without watching, and no full-screen ad plays.
var skips: Callable = func() -> bool: return false
## An ad is playing (one at a time).
var busy := false
var _play_seconds: Callable
var _now: Callable
var _session_start: float
var _last_ad := -INF


## `play_seconds() -> float`: how long this player has played, all told; `now() -> float`: wall-clock ms.
func _init(play_seconds: Callable, now: Callable = WallClock.now_ms) -> void:
	_play_seconds = play_seconds
	_now = now
	_session_start = now.call()


## May a full-screen ad play now? Never in a new player's first five minutes, nor in a session's first one, and at
## least three minutes after any other ad (rewarded ones too).
static func interstitial_allowed(now: float, last_ad: float, session_start: float, play_seconds: float) -> bool:
	var rules: Dictionary = Data.ads.interstitial
	if play_seconds < rules.newPlayerSeconds or now - session_start < rules.sessionGraceSeconds * 1000.0:
		return false
	return now - last_ad >= rules.minGapSeconds * 1000.0


## Whether to offer ads for rewards.
func has_rewarded() -> bool:
	return skips.call() or backend.has_rewarded()


## The words of a button that pays with an ad: marked as one, unless ads are skipped.
func label(words: String) -> String:
	return words if skips.call() else "📺 " + words


## Plays an ad for a reward, then `done(watched)`: true only if it was watched to the end (or ads are skipped).
func rewarded(reward_id: String, done: Callable) -> void:
	if busy or not has_rewarded():
		done.call(false)
		return
	if skips.call():
		told.call(reward_id, "skipped")
		done.call(true)
		return
	busy = true
	backend.show_rewarded(reward_id, _once(func(watched: bool) -> void:
		_last_ad = _now.call()
		told.call(reward_id, "shown" if watched else "missed")
		done.call(watched)))


## Between two screens (a natural pause): a full-screen ad, if the limits allow one. One that wasn't shown doesn't
## start the wait for the next.
func between_screens() -> void:
	if busy or skips.call() or not interstitial_allowed(_now.call(), _last_ad, _session_start, _play_seconds.call()):
		return
	busy = true
	backend.show_interstitial(_once(func(shown: bool) -> void:
		if shown:
			_last_ad = _now.call()
		told.call("between_screens", "shown" if shown else "missed")))


## What a backend calls when an ad's over: `over` runs the first time only.
func _once(over: Callable) -> Callable:
	var ended := [false]
	return func(ok: bool) -> void:
		if ended[0]:
			return
		ended[0] = true
		busy = false
		over.call(ok)
