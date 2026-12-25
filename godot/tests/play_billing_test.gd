extends SceneTree
## The Google Play connection, against a stand-in for its Android library:
##   godot --headless --script res://tests/play_billing_test.gd
## Its answers come from Android's own threads, in the library's own words (nulls and all): prices are read, a payment
## is given and used up, "no ads" is confirmed and kept, and a store that doesn't answer is asked again.

var _failures: Array[String] = []
var _errors: Logger
var _play := FakePlay.new()


class FakePlay:
	extends Object
	signal connected
	signal disconnected
	signal connect_error(code: int, message: String)
	signal query_product_details_response(result: Dictionary)
	signal query_purchases_response(result: Dictionary)
	signal on_purchase_updated(result: Dictionary)
	signal consume_purchase_response(result: Dictionary)
	signal acknowledge_purchase_response(result: Dictionary)
	var called := []
	var refuses := 0

	func initPlugin() -> void:
		called.append(["init"])

	func startConnection() -> void:
		called.append(["connect"])

	func queryProductDetails(ids: PackedStringArray, type: String) -> void:
		called.append(["products", Array(ids), type])

	func queryPurchases(type: String, _suspended: bool) -> void:
		called.append(["owned", type])

	func purchase(id: String, option: String, offer: String, _personal: bool) -> Dictionary:
		called.append(["buy", id, option, offer])
		return {"response_code": refuses, "debug_message": "?"}

	func consumePurchase(token: String) -> void:
		called.append(["use up", token])

	func acknowledgePurchase(token: String) -> void:
		called.append(["confirm", token])


func _init() -> void:
	_errors = load("res://tests/script_errors.gd").watch()
	_run.call_deferred()


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failures.append(what)


func _settle() -> void:
	for i in 3:
		await process_frame


func _payment(token: String, id: String, state: int, confirmed := false) -> Dictionary:
	return {"order_id": null, "purchase_token": token, "purchase_state": state, "is_acknowledged": confirmed, "quantity": 1, "product_ids": PackedStringArray([id])}


func _offer(price: String, option: Variant, offer: Variant) -> Dictionary:
	return {"formatted_price": price, "purchase_option_id": option, "offer_id": offer, "offer_token": "t"}


func _run() -> void:
	var notes := []
	var note := func(text: String) -> void: notes.append(text)
	_expect(PlayBilling.open(self, note) == null, "no store without the library")
	Engine.register_singleton(PlayBilling.PLUGIN, _play)
	var state := GameState.new()
	var said := []
	var bought := Purchases.new(state, func(words: String, _good: bool) -> void: said.append(words), func(_event: String, _data: Dictionary) -> void: pass)
	var store := PlayBilling.open(self, note)
	bought.start(store, func() -> bool: return true)
	_expect(_play.called == [["init"], ["connect"]], "it connects, and asks nothing before it has (%s)" % [_play.called])

	# No answer (no Google Play, no internet): tried again after a while.
	store._wait = 0.2
	_play.called.clear()
	_play.connect_error.emit(3, "Billing unavailable")
	await _settle()
	_expect(_play.called.is_empty() and bought.on_sale().is_empty(), "not tried again at once")
	await create_timer(0.4).timeout
	_expect(_play.called == [["connect"]] and store._wait > 0.3, "tried again after a while, then later still (%s)" % [_play.called])

	_play.called.clear()
	_play.connected.emit()
	await _settle()
	_expect(_play.called == [["owned", "inapp"], ["products", Purchases.PRODUCTS.keys(), "inapp"]], "connected: what's owned, and the prices (%s)" % [_play.called])
	_play.query_purchases_response.emit({"response_code": 0, "debug_message": "", "purchases": []})
	_play.query_product_details_response.emit({"response_code": 0, "debug_message": "", "unfetched_products": [], "product_details": [
		{"product_id": "gems_small", "one_time_purchase_offer_details_list": [_offer("$0.49", "buy", "sale"), _offer("$0.99", "buy", null)]},
		{"product_id": "no_ads", "one_time_purchase_offer_details_list": [_offer("$3.99", null, null)]},
		{"product_id": "gems_large", "one_time_purchase_offer_details_list": null}]})
	await _settle()
	var sold := bought.on_sale().map(func(p: Dictionary) -> Array: return [p.id, p.price])
	_expect(sold == [["no_ads", "$3.99"], ["gems_small", "$0.99"]], "what Google sells, at its own plain prices (%s)" % [sold])

	# Bought: the price shown is the offer bought, the gems come, and it's used up.
	_play.called.clear()
	bought.buy("gems_small")
	bought.buy("gems_small")
	_expect(_play.called == [["buy", "gems_small", "buy", ""]] and bought.buying == "gems_small", "one purchase at a time (%s)" % [_play.called])
	_play.on_purchase_updated.emit({"response_code": 0, "debug_message": "", "purchases": [_payment("a", "gems_small", 2)]})
	await _settle()
	_expect(state.gems == 0.0 and said == [Words.t("storeWaiting")], "waiting for the money: nothing yet (%s)" % [said])
	_play.query_purchases_response.emit({"response_code": 0, "debug_message": "", "purchases": [_payment("a", "gems_small", 1)]})
	await _settle()
	_expect(state.gems == 200.0 and _play.called.back() == ["use up", "a"], "paid: the gems, and it's used up (%s)" % [_play.called])
	store._wait = 0.2
	_play.called.clear()
	_play.consume_purchase_response.emit({"response_code": 12, "debug_message": "Network error", "token": "a"})
	await _settle()
	await create_timer(0.4).timeout
	_expect(_play.called == [["owned", "inapp"]], "couldn't be used up: asked about again (%s)" % [_play.called])
	_play.query_purchases_response.emit({"response_code": 0, "debug_message": "", "purchases": [_payment("a", "gems_small", 1)]})
	await _settle()
	_expect(state.gems == 200.0 and _play.called.back() == ["use up", "a"], "used up again, given once (%s)" % state.gems)

	# "No ads" is confirmed, not used up; an answer that failed takes nothing away.
	_play.called.clear()
	bought.buy("no_ads")
	_play.on_purchase_updated.emit({"response_code": 0, "debug_message": "", "purchases": [_payment("b", "no_ads", 1)]})
	await _settle()
	_expect(bought.no_ads() and _play.called == [["buy", "no_ads", "", ""], ["confirm", "b"]], "no ads: confirmed (%s)" % [_play.called])
	_play.query_purchases_response.emit({"response_code": 6, "debug_message": "Error"})
	await _settle()
	_expect(bought.no_ads(), "kept when Google can't say")
	_play.called.clear()
	_play.query_purchases_response.emit({"response_code": 0, "debug_message": "", "purchases": [_payment("b", "no_ads", 1, true)]})
	await _settle()
	_expect(bought.no_ads() and _play.called.is_empty(), "and confirmed only once (%s)" % [_play.called])
	_play.query_purchases_response.emit({"response_code": 0, "debug_message": "", "purchases": []})
	await _settle()
	_expect(not bought.no_ads(), "gone once the money's given back")

	# Called off, refused at once, and one owned already.
	said.clear()
	bought.buy("gems_small")
	_play.on_purchase_updated.emit({"response_code": 1, "debug_message": ""})
	await _settle()
	_expect(said.is_empty() and bought.buying == "", "called off: nothing said")
	_play.refuses = 5
	bought.buy("gems_small")
	await _settle()
	_expect(said == [Words.t("storeFailed")] and bought.buying == "", "refused: said so (%s)" % [said])
	_play.refuses = 7
	_play.called.clear()
	bought.buy("no_ads")
	await _settle()
	_expect(_play.called.back() == ["owned", "inapp"] and said.size() == 1, "owned already: what's owned is asked for (%s)" % [_play.called])

	_failures.append_array(_errors.found())
	for f in _failures:
		printerr("FAIL ", f)
	print("STORE ", "PASS" if _failures.is_empty() else "FAIL")
	quit(0 if _failures.is_empty() else 1)
