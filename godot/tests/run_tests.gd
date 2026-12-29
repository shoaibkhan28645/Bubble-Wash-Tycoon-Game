extends SceneTree
## The Godot version's tests, headless: `godot --headless --path godot --script res://tests/run_tests.gd`
## (`npm run godot:test` in the web game syncs the data and the golden answers first).
##  - golden: the rules' translations give the web game's own answers.
##  - slice: the autopilot plays the Roadside slice at a fixed clock; every pad is bought, near the web game's
##    target minute, cars get washed by the hero and the washer, and nothing gets stuck.
##  - saves: the slice's game saved and read back carries on where it was; a new, a broken and a too-old save file
##    are handled as they should be; offline earnings are paid once.
##  - drivers: drivers waiting in a wash line get out for a can from the vending machine, and are back in time (the
##    web game's tests/waitingDrivers.test.ts).
##  - shop: the gem boosts do what they cost, a decoration stands in the hero's way, a town's loadout goes on by
##    itself, and what's only earned is handed over.
##  - ads: one at a time and no more often than the rules say, a reward only for one watched to the end, and what each
##    reward gives.
##  - purchases: a payment pays once whatever goes wrong, and "no ads" does what it says.
##  - cases: at the airport, cases the hero walked off with still get to their plane once a ground handler's hired, and
##    go to the bag sorter once there is one (or that plane never leaves, and the hall fills up behind it).
##  - words: every text the scripts name by its key has words (one without would show its key to the player).
##  - passing: traffic along Main Street drives the whole way through, both ways, and only comes on where there's room.

const DT := 1.0 / 30.0
## Minutes the slice may take at most.
const SLICE_MINUTES := 6.0


func _init() -> void:
	var failures: Array[String] = []
	var errors: Logger = load("res://tests/script_errors.gd").watch()
	var golden: RefCounted = load("res://tests/golden.gd").new()
	golden.run()
	print("golden: %d cases, %d failed" % [golden.checked, golden.failures.size()])
	failures.append_array(golden.failures.slice(0, 20))
	failures.append_array(_slice())
	failures.append_array(_saves())
	failures.append_array(_drivers())
	failures.append_array(_shop())
	failures.append_array(_suggestions())
	failures.append_array(_ads())
	failures.append_array(_purchases())
	failures.append_array(_passing())
	failures.append_array(_cases())
	failures.append_array(_words())
	failures.append_array(errors.found())
	for f in failures:
		printerr("FAIL ", f)
	print("RESULT %s" % ("PASS" if failures.is_empty() else "FAIL (%d)" % failures.size()))
	quit(0 if failures.is_empty() else 1)


## The slice's game when it's done (the saves test carries it on).
var _played: GameState


func _slice() -> Array[String]:
	var failures: Array[String] = []
	seed(7)
	var state := GameState.new()
	_played = state
	var rules := RoadsideRules.new(state)
	var kept := Stats.Kept.new()
	rules.stats.backend = kept
	var pilot := Autopilot.new(rules)
	var built := {}
	var angry := 0
	var t := 0.0
	var last_cash_change := 0.0
	var last_total := 0.0
	while t < SLICE_MINUTES * 60.0 and not rules.slice_done:
		var before := state.unlocked.size()
		rules.step(DT, pilot.move(DT))
		t += DT
		for id in state.unlocked.slice(before):
			built[id] = t / 60.0
		for f in rules.fx.floaters:
			if f.style == "star":
				angry += 1
		rules.fx.clear()
		var total := state.cash + _sum(state.piles)
		for v in state.pad_paid.values():
			total += v
		if total != last_total:
			last_total = total
			last_cash_change = t
		if t - last_cash_change > 60.0:
			failures.append("slice: no money made for a minute at %.1f min (stuck?)" % (t / 60.0))
			break
	var report := []
	for id in RoadsideRules.SLICE_PADS:
		var pad: Dictionary = Data.pad_by_id(id)
		if not built.has(id) and not state.unlocked.has(id):
			failures.append("slice: %s never built in %d minutes" % [id, SLICE_MINUTES])
			continue
		var minute: float = built.get(id, 0.0)
		report.append("%s %.2f (web target %.1f)" % [id, minute, pad.targetMinute])
		# Within a minute of the web game's target (the autopilot walks the long way round, cars come at random).
		if minute > pad.targetMinute + 1.0:
			failures.append("slice: %s built at minute %.2f, the web game's target is %.1f" % [id, minute, pad.targetMinute])
	print("slice: built ", ", ".join(report), "; cars washed by hand %d, by the washer %d; stars %.2f; angry cars %d" % [rules.paid_by_hand, rules.paid_by_staff, state.stars, angry])
	if rules.paid_by_staff == 0:
		failures.append("slice: the washer never washed a car")
	if state.stars < Data.tuning.stars.start:
		failures.append("slice: stars fell to %.2f" % state.stars)
	if not state.has_flag("washed") or not state.has_flag("collected"):
		failures.append("slice: the tutorial's first steps never happened")
	var steps := kept.sent.filter(func(e: Array) -> bool: return e[0] == "progression_completed").map(func(e: Array) -> String: return e[1].step_id)
	if steps != ["first_wash", "first_cash", "first_build", "first_helper"]:
		failures.append("slice: the steps told to the analytics were %s" % [steps])
	return failures


## A backend that answers when told to, and may answer twice.
class SlowAds:
	extends Ads.Backend
	var waiting: Callable

	func has_rewarded() -> bool:
		return true

	func show_rewarded(_reward_id: String, done: Callable) -> void:
		waiting = done

	func show_interstitial(done: Callable) -> void:
		waiting = done


## Purchases: a payment pays once whatever goes wrong, "no ads" does what it says and is the store's to remember.
func _purchases() -> Array[String]:
	var failures: Array[String] = []
	var expect := func(ok: bool, what: String) -> void:
		if not ok:
			failures.append("purchases: " + what)
	var state := GameState.new()
	state.gems = 10.0
	var rules := RoadsideRules.new(state, false)
	var kept := Stats.Kept.new()
	rules.stats.backend = kept
	var bought := rules.purchases
	expect.call(bought.on_sale().is_empty(), "nothing's sold without a store")
	bought.buy("gems_small")
	expect.call(bought.buying == "" and state.gems == 10.0, "nor bought")
	# The save as last written, and whether writing works.
	var written := [SaveFormat.serialize(state)]
	var works := [true]
	var store := Purchases.Pretend.new()
	var save := func() -> bool:
		if works[0]:
			written[0] = SaveFormat.serialize(state)
		return works[0]
	bought.start(store, save)
	expect.call(bought.on_sale().map(func(p: Dictionary) -> String: return p.id) == Purchases.PRODUCTS.keys(), "everything's on sale (%s)" % [bought.on_sale()])

	bought.buy("gems_small")
	expect.call(state.gems == 210.0 and store.held.is_empty() and bought.buying == "", "a pack's gems, and it's used up (%s, %s)" % [state.gems, store.held])
	expect.call(SaveFormat.parse(written[0]).state.gems == 210.0, "they're saved at once")
	expect.call(kept.sent == [["purchase", {"product_id": "gems_small", "town": "roadside"}]], "the analytics hear of it once (%s)" % [kept.sent])
	bought.buy("gems_small")
	expect.call(state.gems == 410.0, "it can be bought again (%s)" % state.gems)

	# The save can't be written: the store isn't told, and hears once it can be. The gems come once.
	works[0] = false
	bought.buy("gems_medium")
	expect.call(state.gems == 1110.0 and store.held.size() == 1, "not used up before it's saved (%s, %d held)" % [state.gems, store.held.size()])
	bought.look()
	expect.call(state.gems == 1110.0 and store.held.size() == 1, "asked again: not twice")
	# The game was lost there, and starts from its last save: the gems come now.
	var again := GameState.new()
	var back: GameState = SaveFormat.parse(written[0]).state
	var next := Purchases.new(back, func(_words: String, _good: bool) -> void: pass, func(_event: String, _data: Dictionary) -> void: pass)
	next.start(store, func() -> bool: return false)
	expect.call(back.gems == 1110.0 and store.held.size() == 1, "lost before it was saved: given on the next start (%s)" % back.gems)
	# Saved, but closed before the store heard: used up on the next start, and nothing more given.
	var later: GameState = SaveFormat.parse(SaveFormat.serialize(back)).state
	next = Purchases.new(later, func(_words: String, _good: bool) -> void: pass, func(_event: String, _data: Dictionary) -> void: pass)
	next.start(store, func() -> bool: return true)
	expect.call(later.gems == 1110.0 and store.held.is_empty(), "saved before the store heard: not given twice (%s, %d held)" % [later.gems, store.held.size()])
	# (The store speaks to the game that opened it last.)
	works[0] = true
	bought.start(store, save)
	state.gems = 0.0
	rules.toasts.clear()

	# A payment still on its way, one called off, one refused.
	store.goes = "waiting"
	bought.buy("gems_large")
	expect.call(state.gems == 0.0 and rules.toasts == [Words.t("storeWaiting")] and store.held.size() == 1, "nothing before the money's there (%s)" % [rules.toasts])
	bought.look()
	expect.call(state.gems == 0.0 and rules.toasts.size() == 1, "and it's said only once")
	store.held[0].paid = true
	bought.look()
	expect.call(state.gems == 2000.0 and store.held.is_empty(), "the gems once it's paid (%s)" % state.gems)
	rules.toasts.clear()
	store.goes = "cancelled"
	bought.buy("gems_large")
	expect.call(rules.toasts.is_empty() and bought.buying == "", "called off: nothing said")
	store.goes = "failed"
	bought.buy("gems_large")
	expect.call(rules.toasts == [Words.t("storeFailed")] and state.gems == 2000.0, "refused: said so")
	store.goes = "paid"
	store.heard.call([{"token": "two", "products": ["gems_small"], "quantity": 2, "paid": true, "confirmed": false}, {"token": "odd", "products": ["something_else"], "quantity": 1, "paid": true, "confirmed": false}], false)
	expect.call(state.gems == 2400.0, "two packs in one payment; a product this version doesn't know is left alone (%s)" % state.gems)

	# "No ads": rewards without watching, no full-screen ads, even without an ad service.
	kept.sent.clear()
	expect.call(not rules.ads.has_rewarded() and rules.ads.label("x") == "📺 x", "ads as they were")
	bought.buy(Purchases.NO_ADS)
	expect.call(bought.no_ads() and store.held.size() == 1 and store.held[0].confirmed, "owned, confirmed and not used up")
	expect.call(not bought.on_sale().any(func(p: Dictionary) -> bool: return p.id == Purchases.NO_ADS), "and no longer on sale")
	var ads := Ads.Pretend.new()
	rules.ads.backend = Ads.Backend.new()
	var got := []
	rules.ads.rewarded("gems", func(ok: bool) -> void: got.append(ok))
	expect.call(got == [true] and rules.ads.has_rewarded() and rules.ads.label("x") == "x", "the reward without an ad (%s)" % [got])
	rules.ads.backend = ads
	rules.ads.rewarded("gems", func(ok: bool) -> void: got.append(ok))
	var clock := [1.0e12]
	var quiet := Ads.new(func() -> float: return 5000.0, func() -> float: return clock[0])
	quiet.backend = ads
	quiet.skips = bought.no_ads
	clock[0] += 1.0e7
	quiet.between_screens()
	expect.call(got == [true, true] and ads.asked.is_empty(), "no ad of either kind plays (%s)" % [ads.asked])
	quiet.skips = func() -> bool: return false
	quiet.between_screens()
	expect.call(ads.asked == ["interstitial"], "(one would have)")
	expect.call(kept.sent.map(func(e: Array) -> String: return e[0]) == ["purchase", "ad_skipped", "ad_skipped"], "the analytics hear of both (%s)" % [kept.sent])
	expect.call(SaveFormat.parse(written[0]).state.store.noAds, "it's saved, so it holds without the internet too")
	next = Purchases.new(again, func(_words: String, _good: bool) -> void: failures.append("purchases: found again without a word"), func(_event: String, _data: Dictionary) -> void: failures.append("purchases: found again, not bought again"))
	next.start(store, func() -> bool: return true)
	expect.call(again.store.noAds, "owned on a new phone too")
	store.held.clear()
	bought.start(store, save)
	expect.call(not bought.no_ads(), "the money given back: ads again")
	expect.call(SaveFormat.serialize(GameState.new()).find("store") < 0, "a game that bought nothing is saved as the web's")
	expect.call(Purchases.trial("/data/user/0/com.mainstreettycoon.trial/files") and not Purchases.trial("/data/user/0/com.mainstreettycoon.game/files") and not Purchases.trial("/data/user/0/com.trial.game/files") and not Purchases.trial(OS.get_user_data_dir()), "the pretend store is only the trial version's")
	print("purchases: %d failed" % failures.size())
	return failures


## Ads: one at a time, a reward only for one watched to the end, full-screen ones as rarely as the rules say, and
## what each reward gives.
func _ads() -> Array[String]:
	var failures: Array[String] = []
	var expect := func(ok: bool, what: String) -> void:
		if not ok:
			failures.append("ads: " + what)
	var clock := [1.0e12]
	var played := [1000.0]
	var ads := Ads.new(func() -> float: return played[0], func() -> float: return clock[0])
	var got := []
	var note := func(ok: bool) -> void: got.append(ok)
	expect.call(not ads.has_rewarded(), "none offered without an ad service")
	ads.rewarded("a", note)
	expect.call(got == [false] and not ads.busy, "no service: no reward")
	var slow := SlowAds.new()
	ads.backend = slow
	got.clear()
	ads.rewarded("a", note)
	ads.rewarded("b", note)
	expect.call(got == [false] and ads.busy, "one ad at a time (%s)" % [got])
	slow.waiting.call(true)
	slow.waiting.call(true)
	expect.call(got == [false, true] and not ads.busy, "the reward comes once (%s)" % [got])
	got.clear()
	ads.rewarded("a", note)
	slow.waiting.call(false)
	expect.call(got == [false], "closed early: no reward")
	var pretend := Ads.Pretend.new()
	ads.backend = pretend
	clock[0] += 100000.0
	ads.between_screens()
	expect.call(pretend.asked.is_empty(), "no full-screen ad so soon after a rewarded one")
	clock[0] += 80000.0
	pretend.works = false
	ads.between_screens()
	pretend.works = true
	ads.between_screens()
	ads.between_screens()
	expect.call(pretend.asked == ["interstitial", "interstitial"], "one that wasn't shown can be asked for again, one that was starts the wait (%s)" % [pretend.asked])

	var state := GameState.new()
	state.unlocked.append("bay1")
	state.play_seconds = 5000.0
	var rules := RoadsideRules.new(state, false)
	rules.double_job(500.0)
	expect.call(state.cash == 500.0, "a golden job's pay again")
	rules.double_offline(120.0)
	expect.call(state.cash == 620.0, "what the crew earned, again")
	for i in 5:
		rules.claim_ad_gems()
	expect.call(state.gems == Data.ads.gemAd.gems * Data.ads.gemAd.perDay, "gems for an ad, %d times a day (%s)" % [Data.ads.gemAd.perDay, state.gems])
	state.contracts.slots = [{"kind": Data.contracts.kinds[0].id, "goal": 5, "progress": 5, "endsAt": 0.0, "cash": 100.0, "gems": 0}]
	state.cash = 0.0
	rules.claim_contract(0, true)
	var kept := Stats.Kept.new()
	rules.stats.backend = kept
	rules.ads.backend = Ads.Pretend.new()
	rules.ads.rewarded("gems", func(_ok: bool) -> void: pass)
	expect.call(kept.sent == [["ad_shown", {"ad_for": "gems", "town": "roadside"}]], "an ad watched is told to the analytics (%s)" % [kept.sent])
	expect.call(state.cash == 200.0 and not Contracts.can_double(state, rules.today()), "a contract twice over, once a day (%s)" % state.cash)
	print("ads: %d failed" % failures.size())
	return failures


## Suggestions in play: only once the game's calm and past its first moments, one of each kind, two minutes apart.
func _suggestions() -> Array[String]:
	var failures: Array[String] = []
	var expect := func(ok: bool, what: String) -> void:
		if not ok:
			failures.append("suggestions: " + what)
	var state := GameState.new()
	for pad in Data.pads.slice(0, 9):
		state.unlocked.append(pad.id)
	state.gems = 0
	var tips := Suggestions.new(state)
	# Plays on for `seconds`: [when (s from here), kind] of each one that comes.
	var play := func(seconds: float, full: bool, free := true) -> Array:
		var came := []
		for i in roundi(seconds * 10.0):
			var tip := tips.update(0.1, full, free, "2026-12-09")
			if not tip.is_empty():
				came.append([snappedf(i / 10.0, 1.0), tip.kind])
		return came
	expect.call(play.call(44.0, true) == [], "none in the first moments")
	expect.call(play.call(20.0, true, false) == [], "none over a card")
	var first: Array = play.call(5.0, true)
	expect.call(first.size() == 1 and first[0][1] == "carry", "hands full: something that carries more (%s)" % [first])
	tips.lost_customer()
	tips.lost_customer()
	expect.call(play.call(85.0, true) == [], "not two within two minutes")
	tips.lost_customer()
	tips.lost_customer()
	var second: Array = play.call(60.0, true)
	expect.call(second.size() == 1 and second[0][1] == "lost" and second[0][0] >= 30.0, "customers leaving: something that makes them wait (%s)" % [second])
	# A set one thing short that the gems buy.
	var crew: Dictionary = Data.shop.sets[0]
	for id: String in crew.items.slice(0, -1):
		state.wardrobe.owned.append(id)
	for id: String in crew.items:
		if Wardrobe.for_sale(Wardrobe.items[id]):
			state.wardrobe.owned.erase(id)
			state.wardrobe.owned.append_array(crew.items.filter(func(other: String) -> bool: return other != id and not state.wardrobe.owned.has(other)))
			break
	state.gems = 5000
	var rest: Array = play.call(400.0, false)
	expect.call(rest.map(func(r: Array) -> String: return r[1]).has("set"), "a set one thing short (%s)" % [rest])
	expect.call(play.call(400.0, true) == [], "each kind once a visit")
	print("suggestions: %d failed" % failures.size())
	return failures


func _shop() -> Array[String]:
	var failures: Array[String] = []
	var expect := func(ok: bool, what: String) -> void:
		if not ok:
			failures.append("shop: " + what)
	WallClock.fake = 1765000000000.0
	var state := GameState.new()
	for pad in Data.pads.slice(0, 9):
		state.unlocked.append(pad.id)
	state.flags.append_array(["washed", "collected", "supplied", "upgraded", "fueled"])
	state.gems = 100
	Wardrobe.save_loadout(state, 0, "Plain", "roadside")
	state.wardrobe.owned.append_array(["cap", "tubeman"])
	Wardrobe.equip(state, "cap")
	var rules := RoadsideRules.new(state, false)
	var stand := func(seconds: float) -> void:
		for i in roundi(seconds / DT):
			rules.step(DT, Vector2.ZERO)
			rules.fx.clear()
	stand.call(1.0)
	expect.call(not Wardrobe.equipped(state, "hat").is_empty(), "the hat is still on a second in")
	stand.call(1.0)
	expect.call(Wardrobe.equipped(state, "hat").is_empty() and rules.toasts.any(func(t: String) -> bool: return t.contains("Plain")), "the town's own loadout goes on by itself")
	# Boosts: each costs its gems once, and only when it can be used.
	var boosts := rules.boosts
	expect.call(boosts.use("speed") and state.gems == 85 and state.boost_seconds == 180.0, "the speed boost costs 15 gems for 3 minutes")
	expect.call(not boosts.use("speed") and state.gems == 85, "it can't be bought twice")
	state.supplies["bay1.soap"] = 0.0
	expect.call(boosts.use("refill") and state.gems == 80 and state.supplies["bay1.soap"] == rules.supplies.max_uses(), "the refill fills the soap up")
	expect.call(not boosts.use("build") and state.gems == 80 and boosts.gems("build") == 0, "nothing being built: nothing to pay for")
	state.building["dryer"] = {"endsAt": WallClock.now_ms() + 250000.0, "halved": false}
	expect.call(boosts.gems("build") == 3 and boosts.use("build", true) and absf(boosts.left("build") - 125.0) < 0.01 and state.gems == 80, "an ad halves the building time")
	expect.call(not boosts.use("build", true) and boosts.use("build") and state.gems == 78 and boosts.left("build") == 0.0, "gems finish it")
	stand.call(1.0)
	expect.call(state.unlocked.has("dryer"), "and it opens")
	expect.call(boosts.use("convoy") and state.gems == 53 and not boosts.ready("convoy") and absf(boosts.left("convoy") - 600.0) < 0.01, "the convoy comes, then waits ten minutes")
	# The last fifth of a pad.
	var pad := rules.pads.current
	state.cash = pad.cost * 0.79
	expect.call(not boosts.use("finish"), "too far off to finish the pad")
	state.cash = pad.cost * 0.81
	expect.call(boosts.use("finish") and state.gems == 43 and state.cash == 0.0 and (state.unlocked.has(pad.id) or state.building.has(pad.id)), "gems pay the last bit of the pad")
	# The Tube Dancer is solid, until it's put away.
	expect.call(rules.decor_solids.size() == 1 and rules.decor_solids[0].has_point(Vector2(16.2, -11.2)), "a decoration takes its ground")
	Wardrobe.toggle_decor(state, "tubeman")
	stand.call(DT)
	expect.call(rules.decor_solids.is_empty(), "put away, it doesn't")
	# A set finished: its reward and title.
	var s: Dictionary = Data.shop.sets[0]
	state.wardrobe.owned.append_array(s.items)
	rules.toasts.clear()
	stand.call(2.1)
	expect.call(Wardrobe.owns(state, s.reward) and Wardrobe.shown_title(state) == s.title and rules.toasts.any(func(t: String) -> bool: return t.contains(s.title)), "a finished set brings its reward and title")
	print("shop: boosts, decorations, loadouts and sets, %d failed" % failures.size())
	return failures


func _sum(d: Dictionary) -> float:
	var s := 0.0
	for v in d.values():
		s += v
	return s


const TEST_SAVE := "user://tests/save.json"


func _saves() -> Array[String]:
	var failures: Array[String] = []
	DirAccess.make_dir_recursive_absolute(TEST_SAVE.get_base_dir())
	for f in [TEST_SAVE, TEST_SAVE + ".part", TEST_SAVE.get_basename() + ".unreadable.json"]:
		DirAccess.remove_absolute(f)
	var store := SaveStore.new(true, TEST_SAVE)
	if store.status != "new" or not store.enabled:
		failures.append("saves: no file read as %s (saving %s)" % [store.status, store.enabled])
	# The slice's game, saved and read back: everything as it was.
	store.state = _played
	if not store.save_now():
		failures.append("saves: writing failed: %s" % store.error)
	var text := FileAccess.get_file_as_string(TEST_SAVE)
	var back := SaveStore.new(true, TEST_SAVE)
	if back.status != "loaded":
		failures.append("saves: the slice's save read as %s" % back.status)
	# (Compared as read: a new game's whole numbers come back from JSON as decimals, the same values.)
	elif JSON.stringify(JSON.parse_string(SaveFormat.serialize(back.state))) != JSON.stringify(JSON.parse_string(text)):
		failures.append("saves: read back differently:\n%s\n%s" % [text, SaveFormat.serialize(back.state)])
	if absf(back.state.saved_at - WallClock.now_ms()) > 5000.0:
		failures.append("saves: saved at %.0f, not now" % back.state.saved_at)
	# ...and carries on: the same pads standing (none built again), the cash kept, cars still coming and paying.
	var state := back.state
	var rules := RoadsideRules.new(state)
	var shown := rules.built_queue.map(func(b: Dictionary) -> String: return b.id)
	if shown != _played.unlocked or rules.built_queue.any(func(b: Dictionary) -> bool: return b.animate):
		failures.append("saves: read back, the pads standing are %s (want %s, none popping in)" % [shown, _played.unlocked])
	if rules.traffic.bays.size() != 2:
		failures.append("saves: read back, %d bays work" % rules.traffic.bays.size())
	var pilot := Autopilot.new(rules)
	var cash_before := state.cash + _sum(state.piles)
	var paid := 0
	for i in int(60.0 / DT):
		rules.step(DT, pilot.move(DT))
	paid = rules.paid_by_hand + rules.paid_by_staff
	if paid == 0 or state.cash + _sum(state.piles) <= cash_before:
		failures.append("saves: read back, a minute's play paid %d cars, cash %.0f -> %.0f" % [paid, cash_before, state.cash + _sum(state.piles)])
	if state.unlocked != _played.unlocked:
		failures.append("saves: read back, pads changed to %s" % [state.unlocked])
	# The staff's takings were measured, and are saved for offline earnings.
	var measured := state.auto_rate
	if not measured > 0.0:
		failures.append("saves: no staff income measured (auto rate %.2f)" % measured)
	# Offline earnings: half the staff's rate for the time away, at most 20 minutes, only once.
	var now := WallClock.now_ms()
	var cash := state.cash
	state.auto_rate = 120.0
	var earned := Offline.collect(state, now - 10 * 60000.0, now)
	if earned.cash != 600.0 or state.cash != cash + 600.0:
		failures.append("saves: 10 minutes away at $120 a minute paid %s (want 600)" % earned.cash)
	earned = Offline.collect(state, now - 5 * 3600000.0, now)
	if earned.cash != 1200.0 or earned.seconds != 1200.0:
		failures.append("saves: 5 hours away paid %s for %s s (want 1200 for 1200 s)" % [earned.cash, earned.seconds])
	if Offline.collect(state, now + 3600000.0, now).cash != 0.0:
		failures.append("saves: a clock wound back paid something")
	# A file that isn't a save: set aside, a new game, saving on.
	_write(TEST_SAVE, "{\"version\": 17, \"cash\": 5")
	var broken := SaveStore.new(true, TEST_SAVE)
	if broken.status != "corrupt" or not broken.enabled or FileAccess.file_exists(TEST_SAVE) or not FileAccess.file_exists(TEST_SAVE.get_basename() + ".unreadable.json"):
		failures.append("saves: a broken file read as %s (saving %s), not set aside" % [broken.status, broken.enabled])
	# One too old to read: left as it is, nothing saved over it.
	_write(TEST_SAVE, "{\"version\": 12, \"cash\": 5000}")
	var old := SaveStore.new(true, TEST_SAVE)
	old.state.cash = 1.0
	old.save_now()
	if old.status != "failed" or old.enabled or FileAccess.get_file_as_string(TEST_SAVE) != "{\"version\": 12, \"cash\": 5000}":
		failures.append("saves: a too-old save read as %s (saving %s), or was written over" % [old.status, old.enabled])
	# A test run saves nothing.
	DirAccess.remove_absolute(TEST_SAVE)
	var off := SaveStore.new(false, TEST_SAVE)
	off.save_now()
	if FileAccess.file_exists(TEST_SAVE):
		failures.append("saves: a test run saved")
	print("saves: the slice's game is %d bytes, read back in place; staff income measured at %.0f a minute" % [text.length(), measured])
	return failures


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


## A car of the first kind at (x, z), wanting a wash.
func _car_at(x: float, z: float) -> Car:
	var c := Car.new()
	c.def = Data.cars[0]
	c.needs = ["wash"]
	c.position = Vector2(x, z)
	return c


## Bay 1 washing one car, with another waiting in line on the lot: [bay, washing, waiting].
func _bay_with_line(progress := 0.1) -> Array:
	var layout := Data.layout
	var bay := Station.new("bay1", "bay", layout.pads.bay1, layout.sizes.bay, 0.9)
	var washing := _car_at(bay.at.x, bay.at.y)
	washing.state = Car.WAITING
	washing.progress = progress
	bay.customer = washing
	var waiting := _car_at(bay.at.x, bay.at.y - layout.queue_gap)
	waiting.state = Car.QUEUED
	bay.queue.append(waiting)
	return [bay, washing, waiting]


func _passing() -> Array[String]:
	var failures: Array[String] = []
	var never := func() -> float: return 0.0
	var pool := CarPool.new()
	var before := Car.rules
	Car.rules = null
	var passing := PassingTraffic.new(pool, Data.layout, never)
	passing.update(3.0)
	var ends := {}
	for car in passing.passers:
		ends[car] = car.position
	if passing.passers.size() != 2 or ends.values()[0].y == ends.values()[1].y:
		failures.append("passing: %d cars came on at %s (want one each way)" % [passing.passers.size(), ends.values()])
	var last := {}
	for i in int(20.0 / DT):
		passing.update(DT)
		for car in passing.passers:
			if ends.has(car) and not last.get(car, [INF, false])[1]:
				last[car] = [car.position.x, false]
		for car in ends:
			if not passing.passers.has(car) and last.has(car):
				last[car][1] = true
	for car: Car in ends:
		var want := -signf(ends[car].x) * float(Data.tuning.streetLife.roadEnd)
		if not last[car][1] or absf(last[car][0] - want) > 1.0:
			failures.append("passing: a car from %s went off at x %s (want %.0f)" % [ends[car], last[car], want])
	# Someone or something where they'd come on: they wait.
	var end: float = Data.tuning.streetLife.roadEnd
	var crowded := PassingTraffic.new(CarPool.new(), Data.layout, never)
	crowded.update(3.0, [Vector2(-end, Data.layout.road_z + Data.layout.road_lane), Vector2(end, Data.layout.road_z - Data.layout.road_lane)])
	if not crowded.passers.is_empty():
		failures.append("passing: %d cars came on onto a taken stretch of road" % crowded.passers.size())
	Car.rules = before
	return failures


func _waiting_drivers(built: Array, snacks: Array = []) -> WaitingDrivers:
	return WaitingDrivers.new(Data.layout, func(id: String) -> bool: return built.has(id), func(_from: Vector2, to: Vector2) -> Array[Vector2]: return [to], func(at: Vector2) -> void: snacks.append(at), func() -> float: return 0.0)


func _run_drivers(d: WaitingDrivers, lanes: Array[Station], seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		d.update(0.05, lanes)
		t += 0.05


func _drivers() -> Array[String]:
	var failures: Array[String] = []
	var lanes: Array[Station] = []
	# Out for a can while the bay ahead is busy; the car waits for them.
	var a := _bay_with_line()
	var d := _waiting_drivers(["vending"])
	d.ready = true
	lanes.assign([a[0]])
	_run_drivers(d, lanes, 1.0)
	if not a[2].away:
		failures.append("drivers: the driver didn't get out while the bay ahead was busy")
	# Back once the car ahead is nearly done, and in.
	a[1].progress = 0.9
	_run_drivers(d, lanes, 8.0)
	if a[2].away or d.count() != 0:
		failures.append("drivers: the driver didn't hurry back as the car ahead was nearly done")
	# A can at the vending machine (sold there), then straight back.
	var snacks: Array = []
	a = _bay_with_line()
	d = _waiting_drivers(["vending"], snacks)
	d.ready = true
	lanes.assign([a[0]])
	_run_drivers(d, lanes, 20.0)
	if snacks.size() != 1 or snacks[0] != Data.layout.pads.vending or not a[2].snacked or a[2].away:
		failures.append("drivers: no can sold at the machine, or the driver didn't come back (%s)" % [snacks])
	# Out of patience, the driver comes straight back.
	a = _bay_with_line()
	d = _waiting_drivers(["vending"])
	d.ready = true
	lanes.assign([a[0]])
	_run_drivers(d, lanes, 1.0)
	a[2].recall = true
	_run_drivers(d, lanes, 8.0)
	if a[2].away:
		failures.append("drivers: a recalled driver didn't come back")
	# Nobody gets out with nothing built, or while the car is still on the road.
	a = _bay_with_line()
	lanes.assign([a[0]])
	_run_drivers(_waiting_drivers([]), lanes, 5.0)
	var road := _bay_with_line()
	road[2].position.y = Data.layout.lot.position.y - 3.0
	d = _waiting_drivers(["vending"])
	d.ready = true
	var road_lanes: Array[Station] = [road[0]]
	_run_drivers(d, road_lanes, 5.0)
	if a[2].away or road[2].away:
		failures.append("drivers: a driver got out with nothing built, or on the road")
	print("drivers: %s" % ("PASS" if failures.is_empty() else "FAIL"))
	return failures


## Plays the airport on until a parked plane wants cases that are on the cart, and hands the hero one of them.
func _hero_with_a_case() -> AirportRules:
	var state: GameState = SaveFormat.parse(FileAccess.get_file_as_string("res://tests/skyport_arrival.json")).state
	for id: String in ["fuel", "seats", "gate2", "agent", "bags", "handler", "dispatcher"]:
		state.unlocked.append(id)
	var air: AirportRules = Empire.open_town(state)
	var hall := air.layout.player_start
	for i in roundi(120.0 / DT):
		air.hero.position = hall
		air.step(DT, Vector2.ZERO)
		for g in air.gates:
			var k := air.case_for_gate(g.key)
			if g.wants_cases and k >= 0:
				air.hero_carry.push(air.belt_cases.pop_at(k))
				return air
	return null


func _cases() -> Array[String]:
	var out: Array[String] = []
	seed(3)
	var air := _hero_with_a_case()
	if air == null:
		Data.use_town("roadside")
		return ["cases: no plane wanted any in two minutes"]
	air.step(DT, Vector2.ZERO)
	if air.hint.get("text", "") != "guideHold":
		out.append("cases: carrying one past the ground handler, the hand says %s" % air.hint.get("text", "nothing"))
	var on_cart := air.belt_cases.size()
	air.state.unlocked.append("sorter")
	air._add_built("sorter", true)
	if not air.hero_carry.stack.is_empty() or air.belt_cases.size() != on_cart + 1:
		out.append("cases: the hero still has %s once the sorter's in" % [air.hero_carry.stack])
	Data.use_town("roadside")
	print("cases: carried ones get to their plane, or to the sorter")
	return out


func _words() -> Array[String]:
	var out: Array[String] = []
	# What's asked for by its whole key (one built from two parts ends in "_"), and what the pointing hand says.
	var named := RegEx.create_from_string("Words\\.t\\(\"(\\w+)\"|\"(guide[A-Z]\\w*)\"")
	var found := {}
	for path in _scripts("res://scripts"):
		for m in named.search_all(FileAccess.get_file_as_string(path)):
			found[m.get_string(1) + m.get_string(2)] = path
	for key: String in found:
		if not key.ends_with("_") and Words.t(key) == key:
			out.append("words: %s has none (%s)" % [key, found[key]])
	if found.size() < 100:
		out.append("words: only %d keys found in the scripts" % found.size())
	print("words: %d texts" % found.size())
	return out


func _scripts(folder: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for name in DirAccess.get_files_at(folder):
		if name.ends_with(".gd"):
			out.append(folder.path_join(name))
	for name in DirAccess.get_directories_at(folder):
		out.append_array(_scripts(folder.path_join(name)))
	return out
