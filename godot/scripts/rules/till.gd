class_name Till
extends RefCounted
## Takes cars' money: into the forecourt's pile, the register once there is one, or the bay's own pile; with the
## floating "+$" texts, and the star rating that follows from how each visit went. The web game's
## src/systems/till.ts. `on_paid(paid)` hears of every payment: {"amount", "tip", "automated", "at", "car", "bonus"}.

var _layout: TownLayout
var _state: GameState
var _cash: CashSystem
var _fx: Fx
var _on_paid: Callable
## A customer left unhappy (the boutique's suggestions hear of it).
var on_angry: Callable = func() -> void: pass


func _init(layout: TownLayout, state: GameState, cash: CashSystem, fx: Fx, on_paid: Callable) -> void:
	_layout = layout
	_state = state
	_cash = cash
	_fx = fx
	_on_paid = on_paid


## What a car pays at checkout: everything on its ticket it got, its quality, the combo bonus, and a tip if it didn't
## wait long. {"pay", "tip"}.
static func bill_of(car: Car, snack_boost := 1.0) -> Dictionary:
	var pay := Economy.ticket_pay(car.pay_def, car.stages, car.served, car.quality, snack_boost)
	return {"pay": pay, "tip": Economy.tip_for(pay, car.patience / car.patience_max, Data.tuning.customers)}


## Pays for everything on the ticket the car got (a combo for several), plus a tip if it didn't wait long.
func checkout(car: Car, last: Station) -> void:
	var b := _bill(car)
	var pay: float = b.pay
	var tip: float = b.tip
	var pile_id := "fuel" if last.def.flow == "forecourt" else ("register" if _state.unlocked.has("register") else last.id)
	var at := _pay(pile_id, pay + tip, last.at)
	_fx.floater("+" + Economy.format_cash(pay), Vector3(at.x, 1.2, at.y), "tip" if car.vip else "cash")
	if tip > 0.0:
		_fx.floater("+%s tip" % Economy.format_cash(tip), Vector3(at.x + 0.6, 1.9, at.y), "tip")
	if car.served.size() > 1:
		_fx.floater("COMBO x%s" % str(Tickets.combo_multiplier(car.served.size())), Vector3(at.x - 0.4, 2.6, at.y), "combo")
	rate("happy" if tip > 0.0 else "okay")
	_fx.sound("ching")
	_on_paid.call({"amount": pay + tip, "tip": tip, "automated": not car.manual, "at": at, "car": car, "bonus": car.vip or car.special})


## A car that ran out of patience still pays for what it got (its fuel), at the forecourt.
func pay_served(car: Car) -> void:
	if car.served.is_empty():
		return
	var pay: float = _bill(car).pay
	var at := _pay("fuel", pay, car.position)
	_fx.floater("+" + Economy.format_cash(pay), Vector3(at.x, 1.2, at.y), "cash")
	_on_paid.call({"amount": pay, "tip": 0.0, "automated": not car.manual, "at": at, "car": car, "bonus": car.vip or car.special})


## The bill, with the lot's bonus on every bill (the landmark), and the boutique's perks: VIPs and monster trucks
## paying more, and bigger tips from customers the hero (or the staff) served.
func _bill(car: Car) -> Dictionary:
	var b := bill_of(car, Perks.boost_here(_state, "martSpend"))
	var pay: float = b.pay
	var tip: float = b.tip
	var bonus := 0.0
	for pad in Data.pads:
		if _state.unlocked.has(pad.id):
			bonus += pad.effects.get("payBonus", 0.0)
	if car.vip:
		bonus += Perks.here(_state, "vipPay")
	if car.def.id == "monster":
		bonus += Perks.here(_state, "monster")
	if car.special:
		bonus += Perks.here(_state, "carOfDay")
	if bonus > 0.0:
		pay = Geo.js_round(pay * (1.0 + bonus))
	var tips := Perks.here(_state, "tips" if car.manual else "staffTips") + Perks.here(_state, "tipsAll")
	if tip > 0.0 and tips > 0.0:
		tip = Geo.js_round(tip * (1.0 + tips))
	return {"pay": pay, "tip": tip}


## A driver bought a can at the vending machine.
func sell_snack(at: Vector2) -> void:
	var pay: float = Data.tuning.vending.pay
	_cash.add("vending", pay)
	_fx.floater("+%s 🥤" % Economy.format_cash(pay), Vector3(at.x, 2.2, at.y), "tip")
	_on_paid.call({"amount": pay, "tip": 0.0, "automated": true, "at": at, "car": null, "bonus": false, "snack": true})


## How a visit went ("happy", "okay", "angry") moves the star rating.
func rate(outcome: String) -> void:
	if outcome == "angry":
		on_angry.call()
	_state.stars = Economy.next_stars(_state.stars, outcome, Data.tuning.stars)


## Adds to a cash pile; returns where the pile is.
func _pay(pile_id: String, amount: float, fallback: Vector2) -> Vector2:
	_cash.add(pile_id, amount)
	return _layout.piles.get(pile_id, fallback)
