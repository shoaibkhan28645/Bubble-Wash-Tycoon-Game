class_name PlayBilling
extends Purchases.Backend
## Google Play's purchases, through Godot's own Android library for them (its singleton; `npm run godot:plugins`
## builds it). It only works in a copy that came from Google Play, with the products made in the Play Console: anywhere
## else no prices come, and the game offers nothing to buy.

const PLUGIN := "GodotGooglePlayBilling"
const TYPE := "inapp"
## Google's answers (BillingResponseCode).
const OK_CODE := 0
const CANCELLED := 1
const ALREADY_OWNED := 7
const NOT_OWNED := 8
## A payment's state: paid (the other two are "not said" and "waiting for the money").
const PAID := 1
## Tried again after this long when Google Play doesn't answer, twice as long each time.
const RETRY_SECONDS := 15.0
const RETRY_MOST := 480.0

var _tree: SceneTree
var _note: Callable
var _play: Object
var _connected := false
## Product id -> {"price", "option", "offer"}: what it costs, and which of Google's offers that is.
var _offers := {}
var _wait := RETRY_SECONDS
var _retrying := false


## Google Play's store, or null where there's none (not on Android, or built without the library).
static func open(tree: SceneTree, note: Callable) -> PlayBilling:
	if not Engine.has_singleton(PLUGIN):
		return null
	var store := PlayBilling.new()
	store._begin(tree, note)
	return store


func _begin(tree: SceneTree, note: Callable) -> void:
	_tree = tree
	_note = note
	_play = Engine.get_singleton(PLUGIN)
	# (The library answers from Android's own threads: everything's done on the game's next frame.)
	_play.connect("connected", func() -> void: _on_connected.call_deferred())
	_play.connect("connect_error", func(code: int, message: String) -> void: _again.call_deferred("not connected", code, message))
	_play.connect("query_product_details_response", func(result: Dictionary) -> void: _on_products.call_deferred(result))
	_play.connect("query_purchases_response", func(result: Dictionary) -> void: _on_owned.call_deferred(result))
	_play.connect("on_purchase_updated", func(result: Dictionary) -> void: _on_bought.call_deferred(result))
	for answer in ["consume_purchase_response", "acknowledge_purchase_response"]:
		_play.connect(answer, func(result: Dictionary) -> void: _on_finished.call_deferred(result))
	_play.call("initPlugin")
	_play.call("startConnection")


func prices() -> Dictionary:
	var out := {}
	for id: String in _offers:
		out[id] = _offers[id].price
	return out


func buy(id: String) -> void:
	var offer: Dictionary = _offers[id]
	var result: Dictionary = _play.call("purchase", id, offer.option, offer.offer, false)
	if result.response_code != OK_CODE:
		_refused.call_deferred(result)


func look() -> void:
	if not _connected:
		return
	_play.call("queryPurchases", TYPE, false)
	if _offers.is_empty():
		_play.call("queryProductDetails", PackedStringArray(Purchases.PRODUCTS.keys()), TYPE)


func finish(token: String, use_up: bool) -> void:
	_play.call("consumePurchase" if use_up else "acknowledgePurchase", token)


func _on_connected() -> void:
	_connected = true
	look()


## Google Play didn't answer: tried again after a while.
func _again(what: String, code: int, message: String) -> void:
	_note.call("store: %s (%d %s)" % [what, code, message])
	if _retrying:
		return
	_retrying = true
	_tree.create_timer(_wait).timeout.connect(func() -> void:
		_retrying = false
		if _connected:
			look()
		else:
			_play.call("startConnection"))
	_wait = minf(_wait * 2.0, RETRY_MOST)


func _on_products(result: Dictionary) -> void:
	if result.response_code != OK_CODE:
		_again("no prices", result.response_code, result.debug_message)
		return
	_wait = RETRY_SECONDS
	for product: Dictionary in result.get("product_details", []):
		var offers: Variant = product.get("one_time_purchase_offer_details_list")
		if not offers is Array or offers.is_empty():
			continue
		# The plain price; a discount (an offer with an id) only if there's nothing else.
		var plain: Array = offers.filter(func(o: Dictionary) -> bool: return _text(o.get("offer_id")) == "")
		var offer: Dictionary = offers[0] if plain.is_empty() else plain[0]
		_offers[product.product_id] = {"price": offer.formatted_price, "option": _text(offer.get("purchase_option_id")), "offer": _text(offer.get("offer_id"))}
	_note.call("store: %d of %d products on sale" % [_offers.size(), Purchases.PRODUCTS.size()])
	priced.call()


func _on_owned(result: Dictionary) -> void:
	if result.response_code != OK_CODE:
		_again("purchases not checked", result.response_code, result.debug_message)
		return
	heard.call(_payments(result), true)


func _on_bought(result: Dictionary) -> void:
	if result.response_code == OK_CODE:
		heard.call(_payments(result), false)
	else:
		_refused(result)


func _refused(result: Dictionary) -> void:
	if result.response_code != CANCELLED:
		_note.call("store: not bought (%d %s)" % [result.response_code, result.debug_message])
	ended.call("cancelled" if result.response_code == CANCELLED else "owned" if result.response_code == ALREADY_OWNED else "failed")


## One that couldn't be confirmed comes back the next time everything owned is asked for (which gives nothing twice).
func _on_finished(result: Dictionary) -> void:
	if result.response_code != OK_CODE and result.response_code != NOT_OWNED:
		_again("payment not confirmed", result.response_code, result.debug_message)


static func _payments(result: Dictionary) -> Array:
	return (result.get("purchases", []) as Array).map(func(p: Dictionary) -> Dictionary: return {
		"token": p.purchase_token, "products": Array(p.product_ids), "quantity": p.get("quantity", 1),
		"paid": p.purchase_state == PAID, "confirmed": p.is_acknowledged})


## (What Google leaves out arrives as null.)
static func _text(value: Variant) -> String:
	return value if value is String else ""
