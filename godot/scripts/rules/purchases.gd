class_name Purchases
extends RefCounted
## What's sold for money (the Android version only; the web game sells nothing): gem packs, and a "no ads" pack that
## stops the full-screen ads and gives every ad's reward without watching (see Ads.skips). What sells them is the
## `backend`: none until one's put in, and then nothing in the game offers a purchase.
##
## A gem pack pays exactly once, whatever goes wrong: its gems and the mark of its payment go into the save together,
## and only once that's written is the store told it's used up. A game closed anywhere in between hears of the payment
## again the next time it asks, and the mark says whether its gems were given. The "no ads" pack is the store's to
## remember: owned on a new phone too, and gone again if the money is given back.

const NO_ADS := "no_ads"
## By the store's product id (one made there can't be renamed or used again), in the order they're shown. The prices
## are the store's own.
const PRODUCTS := {
	"no_ads": {},
	"gems_small": {"gems": 200, "words": "storeSmall"},
	"gems_medium": {"gems": 700, "words": "storeMedium"},
	"gems_large": {"gems": 2000, "words": "storeLarge"},
}
## How many payments are remembered (one is only needed until the store knows it's used up).
const REMEMBERED := 50


## What sells them. It calls `heard(bought, all)` with payments, {"token", "products": ids, "quantity", "paid" (false
## while the money's still on its way), "confirmed"} each: `all` when they're everything the player owns; `ended(why)`
## when a purchase came to nothing: "cancelled", "failed" or "owned" (already); and `priced()` when the prices came.
class Backend:
	extends RefCounted
	var heard: Callable = func(_bought: Array, _all: bool) -> void: pass
	var ended: Callable = func(_why: String) -> void: pass
	var priced: Callable = func() -> void: pass

	## Product id -> its price as the store writes it. Only what can be bought now.
	func prices() -> Dictionary:
		return {}

	func buy(_id: String) -> void:
		ended.call("failed")

	## Asks the store for everything the player owns.
	func look() -> void:
		pass

	## A payment has been dealt with: used up (it can be bought again), or kept for good.
	func finish(_token: String, _use_up: bool) -> void:
		pass


## Stands in for the store, in tests and in the trial version (which no store sells): nothing's paid, and what's
## bought to keep is only owned until the game's closed.
class Pretend:
	extends Backend
	## How the next purchase goes: "paid", "waiting" (for the money), "cancelled", "failed" or "owned".
	var goes := "paid"
	var price := "TEST"
	## Payments the store holds: a used-up one is dropped.
	var held := []
	var _made := 0

	func prices() -> Dictionary:
		var out := {}
		for id: String in PRODUCTS:
			out[id] = price
		return out

	func buy(id: String) -> void:
		if goes != "paid" and goes != "waiting":
			ended.call(goes)
			return
		_made += 1
		var payment := {"token": "pretend-%d-%d" % [Time.get_ticks_usec(), _made], "products": [id], "quantity": 1, "paid": goes == "paid", "confirmed": false}
		held.append(payment)
		heard.call([payment], false)

	func look() -> void:
		heard.call(held.duplicate(), true)

	func finish(token: String, use_up: bool) -> void:
		for payment: Dictionary in held.duplicate():
			if payment.token == token:
				payment.confirmed = true
				if use_up:
					held.erase(payment)


## Prices came, something was bought, or a purchase began or ended.
signal changed

## The product being bought ("": none).
var buying := ""
var _backend := Backend.new()
var _state: GameState
## Writes the save at once: `save() -> bool`, whether it's safely written.
var _save: Callable
## A word to the player (`say(words, good)`: good news or not), and an event for the analytics (`tell(event, data)`).
var _say: Callable
var _tell: Callable


func _init(state: GameState, say: Callable, tell: Callable) -> void:
	_state = state
	_say = say
	_tell = tell


## Opens the store. `save() -> bool` writes the game now: nothing is used up before what it gave is safe.
func start(backend: Backend, save: Callable) -> void:
	_save = save
	_backend = backend
	_backend.heard = _heard
	_backend.ended = _ended
	_backend.priced = func() -> void: changed.emit()
	_backend.look()


## Leaves the store to the next town's game: anything it says from now until that one has started is told to nobody, so
## it's never marked as handed out, and is asked for again there.
func stop() -> void:
	_backend.heard = func(_bought: Array, _all: bool) -> void: pass
	_backend.ended = func(_why: String) -> void: pass
	_backend.priced = func() -> void: pass
	_backend = Backend.new()


## Whether this is the trial version (its package name ends in ".trial"), by where Android keeps its files:
## /data/user/0/<package name>/files. Only that one has the pretend store, so the real one can't give packs away.
static func trial(folder: String) -> bool:
	return folder.trim_suffix("/").trim_suffix("/files").ends_with(".trial")


## Everything on sale now, in order: {"id", "price", "gems" (0 for the "no ads" pack), "words"} each.
func on_sale() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var prices := _backend.prices()
	for id: String in PRODUCTS:
		if prices.has(id) and not (id == NO_ADS and no_ads()):
			out.append({"id": id, "price": prices[id], "gems": PRODUCTS[id].get("gems", 0), "words": PRODUCTS[id].get("words", "")})
	return out


func no_ads() -> bool:
	return _state.store.noAds


func buy(id: String) -> void:
	if buying != "" or not on_sale().any(func(p: Dictionary) -> bool: return p.id == id):
		return
	buying = id
	changed.emit()
	_backend.buy(id)


## Asks the store again what's owned (back from another app: a slow payment may have come through).
func look() -> void:
	buying = ""
	_backend.look()


func _heard(bought: Array, all: bool) -> void:
	var owned := false
	var news := false
	## [token, used up] each.
	var dealt_with := []
	var thanks: Array[String] = []
	for payment: Dictionary in bought:
		if not payment.paid:
			if not all:
				_say.call(Words.t("storeWaiting"), false)
			continue
		var gems := 0
		var keeps := false
		for id: String in payment.products:
			if id == NO_ADS:
				keeps = true
			elif PRODUCTS.has(id):
				gems += int(PRODUCTS[id].gems) * maxi(1, int(payment.quantity))
		if keeps:
			owned = true
			if not _state.store.noAds:
				_state.store.noAds = true
				news = true
				# (Found when asking for everything: bought before, on this phone or another.)
				if not all or not payment.confirmed:
					thanks.append(Words.t("storeNoAdsThanks"))
					_told(NO_ADS)
			if not payment.confirmed:
				dealt_with.append([payment.token, false])
		if gems > 0:
			var mark: String = (payment.token as String).sha256_text()
			if not _state.store.settled.has(mark):
				_state.gems += gems
				_state.store.settled.append(mark)
				while _state.store.settled.size() > REMEMBERED:
					_state.store.settled.pop_front()
				news = true
				thanks.append(Words.t("storeThanks", {"gems": gems}))
				for id: String in payment.products:
					_told(id)
			dealt_with.append([payment.token, true])
	if all and _state.store.noAds and not owned:
		_state.store.noAds = false
		news = true
	if not bought.is_empty() and not all:
		buying = ""
	# Safe first, then the store's told. If it can't be written, the store tells of the payment again next time.
	if news or not dealt_with.is_empty():
		if _save.call():
			for d: Array in dealt_with:
				_backend.finish(d[0], d[1])
	for words in thanks:
		_say.call(words, true)
	changed.emit()


func _ended(why: String) -> void:
	buying = ""
	if why == "owned":
		_backend.look()
	elif why != "cancelled":
		_say.call(Words.t("storeFailed"), false)
	changed.emit()


func _told(id: String) -> void:
	_tell.call("purchase", {"product_id": id, "town": _state.current_town})
