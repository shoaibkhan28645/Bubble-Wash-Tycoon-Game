class_name AdMob
extends Ads.Backend
## Google's ads (AdMob), through Poing Studios' Android library (its singletons; `npm run godot:plugins` builds
## it). Asks for consent first where the law wants it (Google's own form, in Europe and elsewhere): no ad is asked
## for until that's settled. Then it keeps one rewarded and one full-screen ad loaded, ready to show.

const PREFIX := "PoingGodotAdMob"
## Google's test ads, for every build that isn't for the store: tapping real ones while testing gets an account closed.
const TEST_UNITS := {"rewarded": "ca-app-pub-3940256099942544/5224354917", "interstitial": "ca-app-pub-3940256099942544/1033173712"}
## Where a player stands: not known yet, no form needed, the form is to be answered, answered.
enum Consent { UNKNOWN, NOT_REQUIRED, REQUIRED, OBTAINED }
## An ad that couldn't be loaded is tried again after this long, twice as long each time.
const RETRY_SECONDS := 15.0
const RETRY_MOST := 480.0
## An ad loaded longer ago than this is no longer good (Google's limit is an hour).
const STALE_SECONDS := 3000.0
## Some networks report the reward just after the ad closes: this long is allowed for it.
const LATE_REWARD_SECONDS := 0.6

var _tree: SceneTree
var _units: Dictionary
var _note: Callable
var _consent: Object
var _forms: Object
var _main: Object
## Google's side has started, once consent allowed it.
var _started := false
## "rewarded" and "interstitial" -> an `_Ad`.
var _ads := {}
## Asked for by the settings' button: the form opens even if it was answered before.
var _form_wanted := false
## The form is loading or on the screen.
var _form_open := false
## Until consent is checked again, if it couldn't be (no internet, say).
var _consent_wait := RETRY_SECONDS


## One kind of ad: the one that's loaded or loading, and the one showing.
class _Ad:
	var plugin: Object
	var unit := ""
	var loading := -1
	var ready := -1
	var ready_at := 0.0
	var showing := -1
	var earned := false
	var done := Callable()
	var wait := RETRY_SECONDS


## The ads, or null where there are none (not on Android, or built without the library). `note(text)` writes to the
## game's log.
static func start(tree: SceneTree, units: Dictionary, note: Callable) -> AdMob:
	for part in ["", "ConsentInformation", "UserMessagingPlatform", "RewardedAd", "InterstitialAd"]:
		if not Engine.has_singleton(PREFIX + part):
			return null
	var ads := AdMob.new()
	ads._begin(tree, units, note)
	return ads


func _begin(tree: SceneTree, units: Dictionary, note: Callable) -> void:
	_tree = tree
	_units = units
	_note = note
	_main = Engine.get_singleton(PREFIX)
	_consent = Engine.get_singleton(PREFIX + "ConsentInformation")
	_forms = Engine.get_singleton(PREFIX + "UserMessagingPlatform")
	_main.connect("on_initialization_complete", func(_status: Dictionary) -> void: _load_all.call_deferred())
	_consent.connect("on_consent_info_updated_success", func() -> void: _consent_known.call_deferred())
	_consent.connect("on_consent_info_updated_failure", func(error: Dictionary) -> void:
		_note.call("ads: consent not checked: %s" % error.get("message", "?"))
		_consent_not_known.call_deferred())
	_forms.connect("on_consent_form_load_success_listener", func(uid: int) -> void: _forms.call("show", uid))
	_forms.connect("on_consent_form_load_failure_listener", func(error: Dictionary) -> void:
		_note.call("ads: no consent form: %s" % error.get("message", "?"))
		_form_over.call_deferred())
	_forms.connect("on_consent_form_dismissed", func(_uid: int, _error: Dictionary) -> void: _form_over.call_deferred())
	for kind: String in ["rewarded", "interstitial"]:
		_ads[kind] = _listen(kind, Engine.get_singleton(PREFIX + ("RewardedAd" if kind == "rewarded" else "InterstitialAd")))
	_check_consent()


func _check_consent() -> void:
	if not _started and not _form_open:
		_consent.call("update", {"tag_for_under_age_of_consent": false})


## Couldn't be checked: an answer from an earlier session still counts; without one, it's checked again after a while.
func _consent_not_known() -> void:
	_consent_known()
	if not _started:
		_tree.create_timer(_consent_wait).timeout.connect(_check_consent)
		_consent_wait = minf(_consent_wait * 2.0, RETRY_MOST)


## The settings show a button to change the answer, wherever Google has a form for the player.
func can_change_consent() -> bool:
	return _consent.call("get_is_consent_form_available")


func change_consent() -> void:
	_form_wanted = true
	_consent_known()


func _consent_known() -> void:
	if _form_open:
		return
	var status: int = _consent.call("get_consent_status")
	if (status == Consent.REQUIRED or _form_wanted) and _consent.call("get_is_consent_form_available"):
		_form_wanted = false
		_form_open = true
		_forms.call("load_consent_form")
		return
	_form_wanted = false
	_go()


func _form_over() -> void:
	_form_open = false
	_go()


## Starts Google's side, if the player's answer (or where they are) allows ads. The answer itself, with or without
## personalised ads, Google's library keeps and follows.
func _go() -> void:
	var status: int = _consent.call("get_consent_status")
	if _started or not status in [Consent.NOT_REQUIRED, Consent.OBTAINED]:
		return
	_started = true
	_note.call("ads: starting")
	_main.call("set_request_configuration", {"max_ad_content_rating": "PG", "tag_for_child_directed_treatment": -1, "tag_for_under_age_of_consent": -1}, PackedStringArray())
	_main.call("initialize")


func _listen(kind: String, plugin: Object) -> _Ad:
	var ad := _Ad.new()
	ad.plugin = plugin
	ad.unit = _units.get(kind, TEST_UNITS[kind])
	var on := "on_%s_ad_" % kind
	# (The library may answer from Android's own thread: everything's done on the game's next frame.)
	plugin.connect(on + "loaded", func(uid: int) -> void: _loaded.call_deferred(kind, ad, uid))
	plugin.connect(on + "failed_to_load", func(uid: int, error: Dictionary) -> void: _not_loaded.call_deferred(kind, ad, uid, error))
	plugin.connect(on + "dismissed_full_screen_content", func(uid: int) -> void: _over.call_deferred(ad, uid, true))
	plugin.connect(on + "failed_to_show_full_screen_content", func(uid: int, _error: Dictionary) -> void: _over.call_deferred(ad, uid, false))
	if kind == "rewarded":
		plugin.connect(on + "user_earned_reward", func(uid: int, _reward: Dictionary) -> void: _earned.call_deferred(ad, uid))
	return ad


func _load_all() -> void:
	for kind: String in _ads:
		_load(_ads[kind])


func _load(ad: _Ad) -> void:
	if not _started or ad.loading >= 0 or ad.ready >= 0:
		return
	ad.loading = ad.plugin.call("create")
	ad.plugin.call("load", ad.unit, {"google_request_agent": "", "mediation_extras": {}, "extras": {}}, PackedStringArray(), ad.loading)


func _loaded(kind: String, ad: _Ad, uid: int) -> void:
	if uid != ad.loading:
		return
	_note.call("ads: a %s ad is ready" % kind)
	ad.loading = -1
	ad.ready = uid
	ad.ready_at = _seconds()
	ad.wait = RETRY_SECONDS


func _not_loaded(kind: String, ad: _Ad, uid: int, error: Dictionary) -> void:
	if uid != ad.loading:
		return
	ad.loading = -1
	_note.call("ads: no %s ad: %s" % [kind, error.get("message", "?")])
	_tree.create_timer(ad.wait).timeout.connect(func() -> void: _load(ad))
	ad.wait = minf(ad.wait * 2.0, RETRY_MOST)


func _earned(ad: _Ad, uid: int) -> void:
	if uid == ad.showing:
		ad.earned = true


## An ad has closed, or couldn't be shown: says so, and loads the next.
func _over(ad: _Ad, uid: int, shown: bool) -> void:
	if uid != ad.showing:
		return
	if ad == _ads.rewarded and shown and not ad.earned:
		await _tree.create_timer(LATE_REWARD_SECONDS).timeout
	ad.plugin.call("destroy", uid)
	ad.showing = -1
	var done := ad.done
	ad.done = Callable()
	done.call(ad.earned if ad == _ads.rewarded else shown)
	_load(ad)


## Shows the one that's ready; `done(false)` if there's none (and loads one for next time).
func _show(ad: _Ad, done: Callable) -> void:
	if ad.ready >= 0 and _seconds() - ad.ready_at > STALE_SECONDS:
		ad.plugin.call("destroy", ad.ready)
		ad.ready = -1
	if ad.ready < 0:
		_load(ad)
		done.call(false)
		return
	ad.showing = ad.ready
	ad.ready = -1
	ad.earned = false
	ad.done = done
	ad.plugin.call("show", ad.showing)


static func _seconds() -> float:
	return Time.get_ticks_msec() / 1000.0


# --- For the game's rules (`Ads`) ---------------------------------------------------------------------------------------

func has_rewarded() -> bool:
	return _started


func show_rewarded(_reward_id: String, done: Callable) -> void:
	_show(_ads.rewarded, done)


func show_interstitial(done: Callable) -> void:
	_show(_ads.interstitial, done)
