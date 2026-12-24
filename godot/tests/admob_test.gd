extends SceneTree
## The AdMob connection, against a stand-in for its Android library:
##   godot --headless --script res://tests/admob_test.gd
## Nothing's asked for before consent is settled, each reward is given once and only for an ad watched to the end, an
## ad that won't load is tried again, and the next one is loaded in good time.

var _failures: Array[String] = []
var _errors: Logger
var _main := FakeMain.new()
var _consent := FakeConsent.new()
var _forms := FakeForms.new()
var _rewarded := FakeRewarded.new()
var _full := FakeInterstitial.new()


class FakeMain:
	extends Object
	signal on_initialization_complete(status: Dictionary)
	var started := 0

	func set_request_configuration(_configuration: Dictionary, _devices: PackedStringArray) -> void:
		pass

	func initialize() -> void:
		started += 1
		on_initialization_complete.emit({})


class FakeConsent:
	extends Object
	signal on_consent_info_updated_success
	signal on_consent_info_updated_failure(error: Dictionary)
	var status := 0
	var form := false
	var checks := 0

	func update(_parameters: Dictionary) -> void:
		checks += 1

	func get_consent_status() -> int:
		return status

	func get_is_consent_form_available() -> bool:
		return form


class FakeForms:
	extends Object
	signal on_consent_form_load_success_listener(uid: int)
	signal on_consent_form_load_failure_listener(error: Dictionary)
	signal on_consent_form_dismissed(uid: int, error: Dictionary)
	var shown := 0

	func load_consent_form() -> void:
		on_consent_form_load_success_listener.emit(0)

	func show(_uid: int) -> void:
		shown += 1


class FakeAds:
	extends Object
	var made := 0
	var units: Array[String] = []
	var showing := -1

	func create() -> int:
		made += 1
		return made - 1

	func load(unit: String, request: Dictionary, _keywords: PackedStringArray, _uid: int) -> void:
		assert(request.extras is Dictionary and request.mediation_extras is Dictionary)
		units.append(unit)

	func show(uid: int) -> void:
		showing = uid

	func destroy(_uid: int) -> void:
		pass


class FakeRewarded:
	extends FakeAds
	signal on_rewarded_ad_loaded(uid: int)
	signal on_rewarded_ad_failed_to_load(uid: int, error: Dictionary)
	signal on_rewarded_ad_dismissed_full_screen_content(uid: int)
	signal on_rewarded_ad_failed_to_show_full_screen_content(uid: int, error: Dictionary)
	signal on_rewarded_ad_user_earned_reward(uid: int, reward: Dictionary)


class FakeInterstitial:
	extends FakeAds
	signal on_interstitial_ad_loaded(uid: int)
	signal on_interstitial_ad_failed_to_load(uid: int, error: Dictionary)
	signal on_interstitial_ad_dismissed_full_screen_content(uid: int)
	signal on_interstitial_ad_failed_to_show_full_screen_content(uid: int, error: Dictionary)


func _init() -> void:
	_errors = load("res://tests/script_errors.gd").watch()
	_run.call_deferred()


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failures.append(what)


func _settle() -> void:
	for i in 3:
		await process_frame


func _run() -> void:
	var notes := []
	var note := func(text: String) -> void: notes.append(text)
	_expect(AdMob.start(self, {}, note) == null, "no ads without the library")
	Engine.register_singleton("PoingGodotAdMob", _main)
	Engine.register_singleton("PoingGodotAdMobConsentInformation", _consent)
	Engine.register_singleton("PoingGodotAdMobUserMessagingPlatform", _forms)
	Engine.register_singleton("PoingGodotAdMobRewardedAd", _rewarded)
	Engine.register_singleton("PoingGodotAdMobInterstitialAd", _full)
	var ads := AdMob.start(self, {}, note)
	var got := []
	var done := func(ok: bool) -> void: got.append(ok)

	# Offline at the first start: consent isn't known, so nothing's asked for, and it's checked again after a while.
	ads._consent_wait = 0.2
	_consent.on_consent_info_updated_failure.emit({"message": "offline"})
	await _settle()
	_expect(_main.started == 0 and not ads.has_rewarded() and _rewarded.made == 0, "no ads while consent isn't known")
	_expect(_consent.checks == 1, "consent isn't checked again at once")
	await create_timer(0.4).timeout
	_expect(_consent.checks == 2 and ads._consent_wait > 0.3, "it's checked again after a while, then later still (%d)" % _consent.checks)

	# A European player: the form first, ads only once it's answered.
	_consent.status = AdMob.Consent.REQUIRED
	_consent.form = true
	_consent.on_consent_info_updated_success.emit()
	await _settle()
	_consent.on_consent_info_updated_success.emit()
	await _settle()
	_expect(_forms.shown == 1 and _main.started == 0, "the form shows before any ad, once (%d)" % _forms.shown)
	_forms.on_consent_form_dismissed.emit(0, {})
	await _settle()
	_expect(_main.started == 0, "closed without an answer: still no ads")
	ads.change_consent()
	await _settle()
	_consent.status = AdMob.Consent.OBTAINED
	_forms.on_consent_form_dismissed.emit(0, {})
	await _settle()
	_expect(_main.started == 1 and ads.has_rewarded(), "answered: ads start")
	_expect(_rewarded.units == [AdMob.TEST_UNITS.rewarded] and _full.units == [AdMob.TEST_UNITS.interstitial], "one of each is loaded, Google's test ads by default")

	# None loaded yet.
	ads.show_rewarded("a", done)
	_expect(got == [false] and _rewarded.made == 1, "none ready: said so, and it isn't asked for twice")
	got.clear()
	_rewarded.on_rewarded_ad_loaded.emit(0)
	await _settle()
	ads.show_rewarded("a", done)
	_expect(_rewarded.showing == 0 and got.is_empty(), "it shows")
	_rewarded.on_rewarded_ad_user_earned_reward.emit(0, {})
	_rewarded.on_rewarded_ad_dismissed_full_screen_content.emit(0)
	await _settle()
	_expect(got == [true] and _rewarded.made == 2, "watched: the reward, and the next is loading (%s)" % [got])
	got.clear()

	# Closed early; then one whose reward is told late.
	_rewarded.on_rewarded_ad_loaded.emit(1)
	await _settle()
	ads.show_rewarded("a", done)
	_rewarded.on_rewarded_ad_dismissed_full_screen_content.emit(1)
	await create_timer(1.0).timeout
	_expect(got == [false], "closed early: no reward (%s)" % [got])
	got.clear()
	_rewarded.on_rewarded_ad_loaded.emit(2)
	await _settle()
	ads.show_rewarded("a", done)
	_rewarded.on_rewarded_ad_dismissed_full_screen_content.emit(2)
	await _settle()
	_rewarded.on_rewarded_ad_user_earned_reward.emit(2, {})
	await create_timer(1.0).timeout
	_expect(got == [true], "a reward told late still counts, once (%s)" % [got])
	got.clear()

	# Won't load, then won't show.
	ads._ads.rewarded.wait = 0.2
	_rewarded.on_rewarded_ad_failed_to_load.emit(3, {"message": "no fill"})
	await _settle()
	_expect(_rewarded.made == 4, "not tried again at once")
	await create_timer(0.4).timeout
	_expect(_rewarded.made == 5 and ads._ads.rewarded.wait > 0.3, "tried again after a while, then later still")
	_rewarded.on_rewarded_ad_loaded.emit(4)
	await _settle()
	ads.show_rewarded("a", done)
	_rewarded.on_rewarded_ad_failed_to_show_full_screen_content.emit(4, {})
	await _settle()
	_expect(got == [false], "couldn't be shown: no reward")
	got.clear()

	# Full-screen: shown or not; and one loaded too long ago isn't used.
	ads.show_interstitial(done)
	_full.on_interstitial_ad_loaded.emit(0)
	await _settle()
	ads.show_interstitial(done)
	_full.on_interstitial_ad_dismissed_full_screen_content.emit(0)
	await _settle()
	_expect(got == [false, true] and _full.made == 2, "a full-screen ad, once there is one (%s)" % [got])
	got.clear()
	_full.on_interstitial_ad_loaded.emit(1)
	await _settle()
	ads._ads.interstitial.ready_at -= AdMob.STALE_SECONDS + 1.0
	ads.show_interstitial(done)
	_expect(got == [false] and _full.made == 3, "one loaded too long ago is replaced")
	_expect(ads.can_change_consent(), "the answer can be changed in the settings")
	ads.change_consent()
	await _settle()
	_expect(_forms.shown == 3 and _main.started == 1, "the form again, and nothing starts twice (%d, %d)" % [_forms.shown, _main.started])

	_failures.append_array(_errors.found())
	for f in _failures:
		printerr("FAIL ", f)
	print("ADMOB ", "PASS" if _failures.is_empty() else "FAIL")
	quit(0 if _failures.is_empty() else 1)
