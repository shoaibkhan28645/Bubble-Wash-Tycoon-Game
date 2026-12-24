class_name Suggestions
extends RefCounted
## Suggestions in play (the web game's src/systems/suggestions.ts and src/core/meta.ts updateNudges): when the hero's
## hands stay full, customers keep giving up, something owned is made for this town, or a set is one thing short, a few
## words point to the thing in the Bubble Shop that helps. One of each kind a visit, a couple of minutes apart, never in
## the first moments, the tutorial or over a card.

const AFTER_SECONDS := 45.0
const GAP_SECONDS := 120.0
## The hero's hands full this long, or two customers giving up within this long, bring one.
const FULL_SECONDS := 8.0
const LOST_WINDOW_SECONDS := 90.0
## The rest is looked at this often.
const CHECK_SECONDS := 0.5

var _state: GameState
var _done := {}
var _last := -INF
var _full_for := 0.0
## When customers gave up lately (seconds into the visit).
var _lost: Array[float] = []
var _clock := 0.0
var _check_in := 0.0


func _init(state: GameState) -> void:
	_state = state


func lost_customer() -> void:
	_lost.append(_clock)


## `full`: the hero can't carry more; `free`: nothing's on screen, and the free starter pick isn't still to come.
## A suggestion to show, {"kind", "text", "item" (its id), "tab" (the shop's), "offer" ("owned", "buy" or "save")}, or {}.
func update(dt: float, full: bool, free: bool, today: String) -> Dictionary:
	_clock += dt
	_full_for = _full_for + dt if full else 0.0
	_check_in -= dt
	if _check_in > 0.0:
		return {}
	_check_in = CHECK_SECONDS
	while not _lost.is_empty() and _clock - _lost[0] > LOST_WINDOW_SECONDS:
		_lost.pop_front()
	if not free or _clock < AFTER_SECONDS or _clock - _last < GAP_SECONDS or Guide.tutorial_active(_state):
		return {}
	# The hero's hands have been full a while: something that carries more. Customers keep giving up: something that
	# makes them wait longer.
	for need: Array in [["carry", _full_for > FULL_SECONDS, "carry", "nudgeCarry"], ["lost", _lost.size() >= 2, "patience", "nudgeLost"]]:
		if not need[1] or _done.has(need[0]):
			continue
		_done[need[0]] = true
		var found := item_for(_state, need[2], today)
		if not found.is_empty():
			return _suggest(need[0], _offer_text(Words.t(need[3]), found, today), found.item, found.offer)
	# A minute into a town: something owned that's made for it, not worn.
	if _clock > AFTER_SECONDS + 15.0 and not _done.has("town"):
		_done.town = true
		for item in _wearable():
			if item.get("perk", {}).get("town", "") == _state.current_town and Wardrobe.owns(_state, item.id) and not _worn(_state, item):
				return _suggest("town", Words.t("nudgeTown", {"item": item.name, "perk": Words.perk_short(item.perk), "town": Words.town_name(_state.current_town)}), item)
	# A set one thing short, that the gems buy.
	if not _done.has("set"):
		for of_set: Dictionary in Data.shop.sets:
			var missing: Array = of_set.items.filter(func(id: String) -> bool: return not Wardrobe.owns(_state, id))
			var item: Dictionary = Wardrobe.items.get(missing[0], {}) if missing.size() == 1 else {}
			if not item.is_empty() and Wardrobe.for_sale(item) and Wardrobe.price_of(_state, item.id, today) <= _state.gems:
				_done.set = true
				return _suggest("set", Words.t("nudgeSet", {"set": of_set.name, "item": item.name, "gems": Wardrobe.price_of(_state, item.id, today)}), item, "buy")
	return {}


func _suggest(kind: String, text: String, item: Dictionary, offer := "owned") -> Dictionary:
	_last = _clock
	return {"kind": kind, "text": text, "item": item.id, "tab": item.slot, "offer": offer}


## The best thing to wear for a perk in this town: the strongest owned but not worn ("owned"); else the cheapest, if
## the gems buy it ("buy"); else, if nothing with the perk is worn, the cheapest to save up for ("save"): {"item",
## "offer"}, or {} for nothing to suggest.
static func item_for(state: GameState, kind: String, today: String) -> Dictionary:
	var owned := {}
	var cheapest := {}
	var any_worn := false
	for item in _wearable():
		var perk: Dictionary = item.get("perk", {})
		if perk.get("kind", "") != kind or perk.get("town", state.current_town) != state.current_town:
			continue
		if _worn(state, item):
			any_worn = true
		elif Wardrobe.owns(state, item.id):
			if owned.is_empty() or perk.value > owned.perk.value:
				owned = item
		elif Wardrobe.for_sale(item) and (cheapest.is_empty() or Wardrobe.price_of(state, item.id, today) < Wardrobe.price_of(state, cheapest.id, today)):
			cheapest = item
	if not owned.is_empty():
		return {"item": owned, "offer": "owned"}
	if cheapest.is_empty():
		return {}
	if Wardrobe.price_of(state, cheapest.id, today) <= state.gems:
		return {"item": cheapest, "offer": "buy"}
	# (Something with the perk on already: no nagging to save up for more.)
	return {} if any_worn else {"item": cheapest, "offer": "save"}


## What the hero wears, slot by slot, in shop order.
static func _wearable() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for slot: String in Wardrobe.WORN_SLOTS:
		out.append_array(Wardrobe.slot_items(slot))
	return out


static func _worn(state: GameState, item: Dictionary) -> bool:
	return Wardrobe.equipped(state, item.slot).get("id", "") == item.id


## The lead, then what to wear and what it does (and its price: to buy, or to save up for).
func _offer_text(lead: String, found: Dictionary, today: String) -> String:
	var key: String = {"owned": "nudgeOwned", "buy": "nudgeBuy", "save": "nudgeSave"}[found.offer]
	return Words.t(key, {"lead": lead, "item": found.item.name, "perk": Words.perk_short(found.item.perk), "gems": Wardrobe.price_of(_state, found.item.id, today)})
