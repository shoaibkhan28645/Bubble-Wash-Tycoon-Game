class_name Deliveries
extends RefCounted
## Delivery orders (the web game's src/systems/deliveries.ts). The orders board shows a few orders from around the
## village, each paying more than the stand would. A van takes an order (picked by the hero on the board, or by the
## delivery driver once hired), waits at its bay while crates, cartons or bottles are carried into it, then drives off.
## The trip runs on the clock, also while the game is closed; when the van is back the order pays out at the yard. An
## order nobody takes runs out and is replaced. All of it is kept in state.deliveries, as the web game saves it:
## {orders: [{id, good, qty, pay, buyer, endsAt, van, loaded, special?, gems?}], trips: {van: {order, leftAt, backAt}},
## nextId, refillAt, buyerDay, fairDay}.

var _state: GameState
## () -> Array: the vans built so far (pad ids); () -> Array: the goods the farm makes so far; () -> bool: a driver
## takes orders by himself; (order, van): a van is back, the order is paid.
var _vans: Callable
var _goods: Callable
var _auto: Callable
var _on_done: Callable
var _rand: Callable
## (good) -> float: how many of a good the farm has to hand (in the barn, on the shelves, ripe): the driver takes orders
## he can fill.
var on_hand: Callable = func(_good: String) -> float: return INF
## (order): an order ran out while its van was still loading: what was loaded comes back off the van.
var on_dropped: Callable = func(_order: Dictionary) -> void: pass
## (van) -> float: how much shorter each van's trips are (its upgrade): 1 normally.
var trip_scale: Callable = func(_van: String) -> float: return 1.0


func _init(state: GameState, vans: Callable, goods: Callable, auto: Callable, on_done: Callable, rand: Callable = randf) -> void:
	_state = state
	_vans = vans
	_goods = goods
	_auto = auto
	_on_done = on_done
	_rand = rand


func orders() -> Array:
	return _state.deliveries.orders


## The van is in the yard (not on a trip).
func at_yard(van: String) -> bool:
	return not _state.deliveries.trips.has(van)


## How far along a van's trip is (0..1), or -1 in the yard.
func trip_progress(van: String, now: float) -> float:
	var trip: Dictionary = _state.deliveries.trips.get(van, {})
	return -1.0 if trip.is_empty() else clampf((now - trip.leftAt) / maxf(1.0, trip.backAt - trip.leftAt), 0.0, 1.0)


## When a van on a trip is back (wall-clock ms), or 0 in the yard.
func back_at(van: String) -> float:
	return _state.deliveries.trips.get(van, {}).get("backAt", 0.0)


## The order a van has taken, loading or on the road, or {}.
func order_of(van: String) -> Dictionary:
	for o: Dictionary in orders():
		if o.van == van:
			return o
	return {}


func _order(id: float) -> Dictionary:
	for o: Dictionary in orders():
		if o.id == id:
			return o
	return {}


static func can_carry(van: String, good: String) -> bool:
	return Data.tuning.vans.has(van) and Data.tuning.vans[van].goods.has(good)


## The board may give this order to this van now.
func can_send(order: Dictionary, van: String) -> bool:
	return order.van == null and at_yard(van) and order_of(van).is_empty() and can_carry(van, order.good)


## The hero gives an order to a van (from the board). False if the van is busy or carries other goods.
func assign(order_id: float, van: String) -> bool:
	var order := _order(order_id)
	if order.is_empty() or not _vans.call().has(van) or not can_send(order, van):
		return false
	order.van = van
	return true


## One more of what a waiting van wants goes in, straight from the barn.
func fill(van: String) -> void:
	var order := order_of(van)
	if not order.is_empty() and at_yard(van) and order.loaded < order.qty:
		order.loaded += 1


## Goods a van in the yard is waiting for, and how many more: {"good", "more"} or {}.
func wants(van: String) -> Dictionary:
	if not at_yard(van):
		return {}
	var order := order_of(van)
	if order.is_empty() or order.loaded >= order.qty:
		return {}
	return {"good": order.good, "more": order.qty - order.loaded}


## One frame (or the catch-up on opening the game): vans back from their trips pay out, untaken orders run out, empty
## slots fill, the driver takes the best orders, and loaded vans set off. `now` is wall-clock ms.
func update(now: float) -> void:
	var d := _state.deliveries
	for van: String in d.trips.keys():
		var trip: Dictionary = d.trips[van]
		if trip.backAt > now:
			continue
		d.trips.erase(van)
		var order := _order(trip.order)
		if order.is_empty():
			continue
		_remove(order, now)
		_state.counts["delivery"] = _state.counts.get("delivery", 0) + 1
		_on_done.call(order, van)
	# Orders run out: untaken, or still loading when time's up (the buyer goes elsewhere and the van is free again).
	for order: Dictionary in d.orders.duplicate():
		if order.endsAt > now or d.trips.values().any(func(trip: Dictionary) -> bool: return trip.order == order.id):
			continue
		_remove(order, now)
		if order.van != null and order.loaded > 0:
			on_dropped.call(order)
	var vans: Array = _vans.call()
	if vans.is_empty():
		return
	var slots := slot_count()
	_specials(now)
	var usual := 0
	for o: Dictionary in d.orders:
		if not o.has("special"):
			usual += 1
	# A van in the yard with nothing on the board it could take gets an order even when the board is full.
	if now >= d.refillAt and usual < slots + _idle(vans).size():
		var order := _make(now)
		if not order.is_empty():
			d.orders.append(order)
		# A new board fills at once; afterwards one order at a time.
		d.refillAt = now if usual + 1 < slots and usual + 1 < 2 else now + Data.tuning.deliveries.refillSeconds * 1000.0
	if _auto.call():
		_send(vans)
	for order: Dictionary in d.orders:
		if order.van == null or order.loaded < order.qty or not at_yard(order.van):
			continue
		var trip: float = Data.tuning.vans.get(order.van, {}).get("trip", 60.0)
		d.trips[order.van] = {"order": order.id, "leftAt": now, "backAt": now + trip * 1000.0 * trip_scale.call(order.van)}


## The driver takes the best order he can fill soonest (its pay, less for what isn't to hand yet), and none the farm
## has nothing towards: then the van waits in the yard.
func _send(vans: Array) -> void:
	for van: String in vans:
		if not at_yard(van) or not order_of(van).is_empty():
			continue
		var best := {}
		var most := 0.0
		for o: Dictionary in orders():
			if o.van != null or not can_carry(van, o.good):
				continue
			var hand: float = on_hand.call(o.good)
			if hand <= 0.0:
				continue
			var worth: float = o.pay * (0.1 + 0.9 * minf(1.0, hand / maxf(1.0, o.qty - o.loaded)))
			if best.is_empty() or worth > most:
				best = o
				most = worth
		if not best.is_empty():
			best.van = van


## Carriers at a waiting van's bay hand over what it's waiting for, one item each `handSeconds`; `on_loaded(carrier)`.
func load_van(van: String, bay: Rect2, carriers: Array, on_loaded: Callable) -> void:
	if not at_yard(van):
		return
	var order := order_of(van)
	if order.is_empty():
		return
	for carrier: Carrier in carriers:
		if order.loaded >= order.qty:
			return
		if carrier.timer > 0.0 or carrier.stack.is_empty() or not Geo.inside(carrier.position(), bay) or carrier.count(order.good) == 0:
			continue
		carrier.remove(order.good)
		order.loaded += 1
		carrier.timer = Data.tuning.supplies.handSeconds
		on_loaded.call(carrier)


## Orders the board shows: one more for each van after the first, so every van has something to take.
func slot_count() -> int:
	return int(Data.tuning.deliveries.slots) + maxi(0, _vans.call().size() - 1)


## Once a day the Buyer of the Day comes with one big order at three times the price; on Saturdays and Sundays the
## county fair wants a prize-winning few, paying double and gems. Neither takes up a usual slot.
func _specials(now: float) -> void:
	var d := _state.deliveries
	var today := Daily.local_date(now)
	if d.buyerDay != today:
		var order := _make(now, "buyer")
		if not order.is_empty():
			d.buyerDay = today
			d.orders.append(order)
	if d.fairDay != today and Time.get_datetime_dict_from_datetime_string(today + "T00:00:00", true).weekday in [Time.WEEKDAY_SATURDAY, Time.WEEKDAY_SUNDAY]:
		var order := _make(now, "fair")
		if not order.is_empty():
			d.fairDay = today
			order["gems"] = Data.tuning.deliveries.fairGems
			d.orders.append(order)


func _remove(order: Dictionary, now: float) -> void:
	var d := _state.deliveries
	for i in d.orders.size():
		if d.orders[i].id == order.id:
			d.orders.remove_at(i)
			break
	d.refillAt = maxf(d.refillAt, now + Data.tuning.deliveries.refillSeconds * 1000.0)


## The vans in the yard with nothing on the board they could take.
func _idle(vans: Array) -> Array:
	return vans.filter(func(v: String) -> bool:
		return at_yard(v) and order_of(v).is_empty() and not orders().any(func(o: Dictionary) -> bool: return o.van == null and can_carry(v, o.good)))


func _pick(from: Array) -> Variant:
	return from[floori(_rand.call() * from.size())]


## A new order for something the farm makes and a van can carry, from someone in the village (or a special visitor:
## "buyer", "fair"), or {}.
func _make(now: float, special := "") -> Dictionary:
	var vans: Array = _vans.call()
	var made: Array = _goods.call().filter(func(g: String) -> bool: return vans.any(func(v: String) -> bool: return can_carry(v, g)))
	if made.is_empty():
		return {}
	# A van in the yard with nothing on the board it could take comes first; then goods with no order yet.
	var idle := _idle(vans)
	var pool := made.filter(func(g: String) -> bool: return idle.any(func(v: String) -> bool: return can_carry(v, g)))
	if pool.is_empty():
		pool = made.filter(func(g: String) -> bool: return not orders().any(func(o: Dictionary) -> bool: return o.good == g))
	if pool.is_empty():
		pool = made
	var good: String = _pick(pool)
	var load_range: Array = []
	for v: String in vans:
		if can_carry(v, good):
			load_range = Data.tuning.vans[v].load
			break
	var low: float = load_range[0]
	var high: float = load_range[1]
	var t: Dictionary = Data.tuning.deliveries
	# The Buyer of the Day wants a big load; the fair, a few of the best.
	var qty := Geo.js_round(high * 1.5) if special == "buyer" else low if special == "fair" else low + floorf(_rand.call() * (high - low + 1.0))
	var buyer: String = _pick(t.buyersOfDay if special == "buyer" else ["the county fair"] if special == "fair" else t.buyers)
	var premium: float = t.buyerPremium if special == "buyer" else t.fairPremium if special == "fair" else t.premium
	var pay := Geo.js_round((qty * Data.goods[good].price * premium) / 10.0) * 10.0
	var minutes: float = t.specialMinutes if special != "" else t.minutes[0] + _rand.call() * (t.minutes[1] - t.minutes[0])
	var id: float = _state.deliveries.nextId
	_state.deliveries.nextId = id + 1
	var order := {"id": id, "good": good, "qty": qty, "pay": pay, "buyer": buyer, "endsAt": now + minutes * 60000.0, "van": null, "loaded": 0}
	if special != "":
		order["special"] = special
	return order
