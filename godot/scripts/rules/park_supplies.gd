class_name ParkSupplies
extends RefCounted
## The park's supplies: once the supply shed is built, the delivery truck drops sugar, buns and prizes there, and the
## stalls sell from what's been brought to them: candy floss needs sugar, burgers buns, and ring toss and the gift shop
## prizes. The hero (later the snack runner) picks boxes up at the shed's door and hands them over behind the stalls'
## counters, one at a time. A stall with nothing left can't serve; its line waits. (Before the shed, the candy floss cart
## brings its own sugar.) The web game's src/systems/parkSupplies.ts.

const ITEMS: Array[String] = ["sugar", "buns", "prizes"]
## What each kind of stall sells from.
const STALL_SUPPLY := {"cart": "sugar", "burger": "buns", "ringtoss": "prizes", "giftshop": "prizes"}
## The save remembers that the shed's first load came (it, and the stalls, start full).
const OPENED := "shed.opened"

## The shed is built: stalls sell from supplies from now on.
var open := false
var _state: GameState
var _rules: Dictionary = Data.tuning.park.supplies


func _init(state: GameState) -> void:
	_state = state


## Boxes of an item at the shed.
func shed(item: String) -> int:
	return int(_state.supplies.get("shed." + item, 0.0))


## A box the hero's put down: back in the shed, as far as there's room.
func put_back(item: String) -> void:
	_state.supplies["shed." + item] = minf(_rules.shed, shed(item) + 1.0)


## What a stall has left to sell, and the most it holds.
func stock(stall_id: String) -> int:
	return int(_state.supplies.get(stall_id + ".stock", 0.0))


func capacity() -> int:
	return int(_rules.stall)


## The stall can serve: it has stock, or doesn't need any (yet).
func has_stock(stall: WalkUps.Counter) -> bool:
	return not open or not STALL_SUPPLY.has(stall.kind) or stock(stall.id) > 0


## A sale uses one serving.
func use(stall: WalkUps.Counter) -> void:
	if open and STALL_SUPPLY.has(stall.kind):
		_state.supplies[stall.id + ".stock"] = maxf(0.0, stock(stall.id) - 1.0)


## The shed opens: the first time, it and every stall start full.
func open_shed(stalls: Array[WalkUps.Counter]) -> void:
	open = true
	if _state.supplies.get(OPENED, 0.0) > 0.0:
		return
	_state.supplies[OPENED] = 1.0
	for item in ITEMS:
		_state.supplies["shed." + item] = float(_rules.shed)
	for stall in stalls:
		fill_stall(stall)


## A new stall opens full (once the shed is open).
func fill_stall(stall: WalkUps.Counter) -> void:
	if open and STALL_SUPPLY.has(stall.kind) and not _state.supplies.has(stall.id + ".stock"):
		_state.supplies[stall.id + ".stock"] = float(_rules.stall)


## The truck's load: some of each, up to what the shed holds. How many boxes went in.
func deliver() -> int:
	var added := 0
	for item in ITEMS:
		var now := shed(item)
		var next := mini(int(_rules.shed), now + int(_rules.truckLoad))
		_state.supplies["shed." + item] = float(next)
		added += next - now
	return added


## The shed could take another load.
func wants_truck() -> bool:
	return open and ITEMS.any(func(item: String) -> bool: return shed(item) < _rules.shed - _rules.truckLoad / 2.0)


## What to take from the shed: the item the stalls are shortest of (counting what's being carried), if any ("").
func wanted(stalls: Array[WalkUps.Counter], carried: Array[String]) -> String:
	var best := ""
	var most := 0
	for stall in stalls:
		var item: String = STALL_SUPPLY.get(stall.kind, "")
		if item == "":
			continue
		var short := capacity() - stock(stall.id) - carried.count(item)
		if short > most and shed(item) > 0:
			best = item
			most = short
	return best


## The stall that most needs something this carrier has, or null.
func stall_for(stalls: Array[WalkUps.Counter], carrier: Carrier) -> WalkUps.Counter:
	var best: WalkUps.Counter = null
	var most := 0
	for stall in stalls:
		var item: String = STALL_SUPPLY.get(stall.kind, "")
		var room := capacity() - stock(stall.id)
		if item != "" and room > most and carrier.count(item) > 0:
			best = stall
			most = room
	return best


## One frame: anyone standing at the shed's door picks up what the stalls need, one box at a time; anyone standing behind a
## stall's counter hands over what it sells from. `on_pick(carrier)`, `on_hand(carrier, stall)`.
func update(carriers: Array, stalls: Array[WalkUps.Counter], door: Rect2, on_pick: Callable, on_hand: Callable) -> void:
	if not open:
		return
	for carrier: Carrier in carriers:
		if carrier.timer > 0.0:
			continue
		var at := carrier.position()
		if Geo.inside(at, door) and not carrier.full():
			var item := wanted(stalls, carrier.stack)
			if item != "":
				_state.supplies["shed." + item] = shed(item) - 1.0
				carrier.push(item)
				carrier.timer = _rules.pickSeconds
				on_pick.call(carrier)
			continue
		for stall in stalls:
			var item: String = STALL_SUPPLY.get(stall.kind, "")
			if item == "" or not Geo.inside(at, stall.zone) or carrier.count(item) == 0 or stock(stall.id) >= capacity():
				continue
			carrier.remove(item)
			_state.supplies[stall.id + ".stock"] = stock(stall.id) + 1.0
			carrier.timer = _rules.handSeconds
			on_hand.call(carrier, stall)
			break
