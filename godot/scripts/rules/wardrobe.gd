class_name Wardrobe
extends RefCounted
## The boutique's items as far as play needs them (the web game's src/systems/wardrobe.ts): what's owned and worn, and
## the sets. Buying, levelling up and the shop itself come with the shop's screen. state.wardrobe: {"owned",
## "equipped": {slot: id}, "hidden": decorations put away, "levels": {id: level}, ...}.

const SLOTS := {"outfits": "outfit", "hats": "hat", "trails": "trail", "brands": "brand", "decor": "decor"}

## Every item by id, each with its "slot".
static var items: Dictionary = _items()


static func _items() -> Dictionary:
	var out := {}
	for list: String in SLOTS:
		for item: Dictionary in Data.shop[list]:
			var it := item.duplicate()
			it.slot = SLOTS[list]
			out[it.id] = it
	return out


## Free defaults (not earned) are everyone's; the rest once bought or earned.
static func owns(state: GameState, id: String) -> bool:
	var item: Dictionary = items.get(id, {})
	return not item.is_empty() and ((item.gems == 0 and not item.has("earn")) or state.wardrobe.owned.has(id))


## What's worn in a slot (owned, and of that slot), or {}.
static func equipped(state: GameState, slot: String) -> Dictionary:
	var id: Variant = state.wardrobe.equipped.get(slot)
	var item: Dictionary = items.get(id, {}) if id is String else {}
	return item if not item.is_empty() and item.slot == slot and owns(state, item.id) else {}


static func item_level(state: GameState, id: String) -> int:
	return int(state.wardrobe.levels.get(id, 1))


## A decoration owned and not put away.
static func decor_shown(state: GameState, id: String) -> bool:
	return owns(state, id) and not state.wardrobe.hidden.has(id)


## What's working now: the outfit (the first, Classic Navy, if none chosen), hat, trail and brand theme (the first if
## none), and the decorations up.
static func active_items(state: GameState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var outfit := equipped(state, "outfit")
	out.append(outfit if not outfit.is_empty() else items[Data.shop.outfits[0].id])
	for slot in ["hat", "trail"]:
		var it := equipped(state, slot)
		if not it.is_empty():
			out.append(it)
	var brand := equipped(state, "brand")
	out.append(brand if not brand.is_empty() else items[Data.shop.brands[0].id])
	for d: Dictionary in Data.shop.decor:
		if decor_shown(state, d.id):
			out.append(items[d.id])
	return out


## The sets whose every item is worn (or up) right now: their bonuses work.
static func active_sets(state: GameState) -> Array:
	var on := active_items(state).map(func(it: Dictionary) -> String: return it.id)
	return Data.shop.sets.filter(func(s: Dictionary) -> bool: return s.has("bonus") and s.items.all(func(id: String) -> bool: return on.has(id)))


## The free starter pick (src/systems/suggestions.ts, src/ui/starterPick.ts): three items, offered once the tutorial and
## the opening cards are over (270 s of play) with nothing else on screen for 20 s, not in a visit's first 20 s.
const STARTER_PICKS := ["cap", "tan", "charcoal"]
const STARTER_FLAG := "starterPick"
const STARTER_PLAY_SECONDS := 270.0
const STARTER_CALM_SECONDS := 20.0
const STARTER_SESSION_SECONDS := 20.0


## Not picked yet, and none of its items owned already.
static func starter_due(state: GameState) -> bool:
	return not state.flags.has(STARTER_FLAG) and not STARTER_PICKS.any(func(id: String) -> bool: return state.wardrobe.owned.has(id))


static func starter_offer_due(state: GameState, tutorial: bool, calm_seconds: float, session_seconds: float) -> bool:
	return starter_due(state) and not tutorial and state.play_seconds >= STARTER_PLAY_SECONDS \
		and session_seconds >= STARTER_SESSION_SECONDS and calm_seconds >= STARTER_CALM_SECONDS


## Hands over the picked starter item, free, and puts it on.
static func pick_starter(state: GameState, id: String) -> bool:
	if not STARTER_PICKS.has(id) or not starter_due(state):
		return false
	state.flags.append(STARTER_FLAG)
	give(state, id)
	return true


## Adds an item to the wardrobe and puts it on.
static func give(state: GameState, id: String) -> void:
	if not state.wardrobe.owned.has(id):
		state.wardrobe.owned.append(id)
	equip(state, id)


## Puts on an owned item (a decoration: shows it again); false if it isn't owned.
static func equip(state: GameState, id: String) -> bool:
	var item: Dictionary = items.get(id, {})
	if item.is_empty() or not owns(state, id):
		return false
	if item.slot == "decor":
		state.wardrobe.hidden = state.wardrobe.hidden.filter(func(h: String) -> bool: return h != id)
	else:
		state.wardrobe.equipped[item.slot] = id
	Perks.changed()
	return true


## On sale in the shop (not free, not earned).
static func for_sale(item: Dictionary) -> bool:
	return item.get("gems", 0) > 0 and not item.get("earn", false)


## Next week's gift (the calendar's 7th day): the cheapest thing not owned yet, in shop order; {} when everything's
## owned.
static func next_gift(state: GameState) -> Dictionary:
	var best := {}
	for item: Dictionary in items.values():
		if for_sale(item) and not owns(state, item.id) and (best.is_empty() or item.gems < best.gems):
			best = item
	return best


## Hands over the weekly gift (a decoration goes up; anything worn waits to be put on); returns it, or {}.
static func claim_gift(state: GameState) -> Dictionary:
	var gift := next_gift(state)
	if gift.is_empty():
		return {}
	state.wardrobe.owned.append(gift.id)
	if gift.slot == "decor":
		equip(state, gift.id)
	Perks.changed()
	return gift
