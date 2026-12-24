class_name Wardrobe
extends RefCounted
## The boutique's items as far as play needs them (the web game's src/systems/wardrobe.ts): what's owned and worn,
## the sets, buying and raising a level, what's featured today, the loadouts and what's only earned.
## state.wardrobe: {"owned", "equipped": {slot: id}, "hidden": decorations put away, "levels": {id: level}, "title",
## "featured": {"date", "ids", "sale"}, "ad": {"date", "count"}, "loadouts": [{"name", "items", "town", "auto"}]}.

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


# --- The shop -------------------------------------------------------------------------------------------------------

## Items go up to this level: each adds half the perk again (perks.gd). What a free or earned item is priced as for it.
const MAX_LEVEL := 3
const LEVEL_BASE_GEMS := 100
## What a loadout keeps (decorations stay up whatever's worn), and how many are kept.
const WORN_SLOTS := ["outfit", "hat", "trail", "brand"]
const LOADOUT_SLOTS := 3


## What there is in a slot, in shop order (cheapest first).
static func slot_items(slot: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Dictionary in items.values():
		if item.slot == slot:
			out.append(item)
	return out


## What an item costs today: its price, or less if it's today's deal.
static func price_of(state: GameState, id: String, today: String) -> int:
	var item: Dictionary = items.get(id, {})
	if item.is_empty():
		return 0
	var featured: Dictionary = state.wardrobe.featured
	if featured.date != today or featured.sale != id:
		return int(item.gems)
	return maxi(1, roundi(item.gems * (1.0 - Data.shop.featured.discount)))


## Pays the item's gems (today's price) and puts it on (a decoration goes up in its town): "bought", or why not
## ("owned", "earned", "short", "unknown"), and then nothing changes.
static func buy(state: GameState, id: String, today := "") -> String:
	var item: Dictionary = items.get(id, {})
	if item.is_empty():
		return "unknown"
	if owns(state, id):
		return "owned"
	if item.has("earn"):
		return "earned"
	var price := price_of(state, id, today)
	if state.gems < price:
		return "short"
	state.gems -= price
	give(state, id)
	return "bought"


## Gems to raise an owned item with a perk one level (half its price, then its whole price), or -1 if it can't go up.
static func level_up_cost(state: GameState, id: String) -> int:
	var item: Dictionary = items.get(id, {})
	if not item.has("perk") or not owns(state, id):
		return -1
	var level := item_level(state, id)
	if level >= MAX_LEVEL:
		return -1
	var base := int(item.gems) if item.gems > 0 else LEVEL_BASE_GEMS
	return roundi(base / 2.0) if level == 1 else base


## Pays for the next level; false (nothing changes) if it's at the top or the gems are short.
static func level_up(state: GameState, id: String) -> bool:
	var cost := level_up_cost(state, id)
	if cost < 0 or state.gems < cost:
		return false
	state.gems -= cost
	state.wardrobe.levels[id] = item_level(state, id) + 1
	Perks.changed()
	return true


## Takes off the hat, the trail or the brand theme (the hero always wears an outfit).
static func unequip(state: GameState, slot: String) -> void:
	state.wardrobe.equipped.erase(slot)
	Perks.changed()


## Puts an owned decoration away, or back up; returns whether it's up now.
static func toggle_decor(state: GameState, id: String) -> bool:
	if not owns(state, id) or items[id].slot != "decor":
		return false
	if decor_shown(state, id):
		state.wardrobe.hidden.append(id)
		Perks.changed()
		return false
	return equip(state, id)


## A town's decorations that are up (and one being tried on in the shop, bought or not).
static func town_decor(state: GameState, town: String, try_on := "") -> Array:
	return Data.shop.decor.filter(func(d: Dictionary) -> bool: return d.town == town and (d.id == try_on or decor_shown(state, d.id)))


## The hero's look: {"outfit": item, "hat": item or {}, "trail": item or {}}. `try_slot`, `try_id`: one thing tried on
## over it, bought or not ("" takes the slot's off).
static func hero_look(state: GameState, try_slot := "", try_id := "") -> Dictionary:
	var out := {}
	for slot: String in ["outfit", "hat", "trail"]:
		out[slot] = items.get(try_id, {}) if slot == try_slot else equipped(state, slot)
	if out.outfit.is_empty():
		out.outfit = items[Data.shop.outfits[0].id]
	return out


## The business's colours as chosen, or with a theme tried on: {"main", "vehicle"}, or {} (the towns' own colours).
static func brand_colours(state: GameState, try_id := "") -> Dictionary:
	var item: Dictionary = items.get(try_id, {}) if try_id != "" else equipped(state, "brand")
	return {"main": item.main, "vehicle": item.vehicle} if item.has("main") and item.has("vehicle") else {}


## Keeps what's worn now as loadout `i` (a new one past the end), named for `town` (numbered if that name's taken) and
## going on by itself there, unless another loadout already does.
static func save_loadout(state: GameState, i: int, name: String, town: String) -> void:
	var worn := {}
	for slot: String in WORN_SLOTS:
		var item := equipped(state, slot)
		if not item.is_empty():
			worn[slot] = item.id
	var list: Array = state.wardrobe.loadouts
	var at := mini(i, mini(list.size(), LOADOUT_SLOTS - 1))
	var others := range(list.size()).filter(func(j: int) -> bool: return j != at).map(func(j: int) -> Dictionary: return list[j])
	var unique := name
	var n := 2
	while others.any(func(l: Dictionary) -> bool: return l.name == unique):
		unique = "%s %d" % [name, n]
		n += 1
	var auto: bool = list[at].auto if at < list.size() and list[at].town == town else not others.any(func(l: Dictionary) -> bool: return l.auto and l.town == town)
	var loadout := {"name": unique, "items": worn, "town": town, "auto": auto}
	if at < list.size():
		list[at] = loadout
	else:
		list.append(loadout)


## Puts on loadout `i` (anything no longer owned stays as it is); false if there's no such loadout.
static func wear_loadout(state: GameState, i: int) -> bool:
	if i < 0 or i >= state.wardrobe.loadouts.size():
		return false
	var worn: Dictionary = state.wardrobe.loadouts[i].items
	for slot: String in WORN_SLOTS:
		if not worn.has(slot):
			state.wardrobe.equipped.erase(slot)
		elif owns(state, worn[slot]):
			state.wardrobe.equipped[slot] = worn[slot]
	Perks.changed()
	return true


## Whether loadout `i` is what's worn now.
static func loadout_worn(state: GameState, i: int) -> bool:
	if i < 0 or i >= state.wardrobe.loadouts.size():
		return false
	var worn: Dictionary = state.wardrobe.loadouts[i].items
	return WORN_SLOTS.all(func(slot: String) -> bool: return worn.get(slot, "") == equipped(state, slot).get("id", ""))


## The loadout set to go on in a town (its index), or -1.
static func auto_loadout(state: GameState, town: String) -> int:
	var list: Array = state.wardrobe.loadouts
	for i in list.size():
		if list[i].auto and list[i].town == town:
			return i
	return -1


## The collection book: items owned so far (bought or earned) out of all there are to have: {"owned", "total"}.
static func collection(state: GameState) -> Dictionary:
	var all := items.values().filter(func(item: Dictionary) -> bool: return item.gems > 0 or item.has("earn"))
	return {"owned": all.filter(func(item: Dictionary) -> bool: return state.wardrobe.owned.has(item.id)).size(), "total": all.size()}


## A small stable hash (a date always picks the same featured things): FNV-1a on 32 bits, as the web game's.
static func _hash(text: String) -> int:
	var h := 2166136261
	for i in text.length():
		h = ((h ^ text.unicode_at(i)) * 16777619) & 0xffffffff
	return h


## Picks today's featured things, once a day: a few not owned yet (shuffled by the date, so the same all day), and the
## dearest of them is today's deal. Buying one doesn't change the picks.
static func roll_featured(state: GameState, today: String) -> void:
	if state.wardrobe.featured.date == today:
		return
	var pool := items.values().filter(func(item: Dictionary) -> bool: return for_sale(item) and not owns(state, item.id))
	pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _hash("%s:%s" % [today, a.id]) < _hash("%s:%s" % [today, b.id]))
	var picks := pool.slice(0, int(Data.shop.featured.count))
	var deal := {}
	for item: Dictionary in picks:
		if deal.is_empty() or item.gems > deal.gems:
			deal = item
	state.wardrobe.featured = {"date": today, "ids": picks.map(func(item: Dictionary) -> String: return item.id), "sale": deal.get("id", "")}


## Today's featured things (none until rolled for today).
static func featured_today(state: GameState, today: String) -> Array:
	var featured: Dictionary = state.wardrobe.featured
	if featured.date != today:
		return []
	return featured.ids.filter(func(id: String) -> bool: return items.has(id)).map(func(id: String) -> Dictionary: return items[id])


## A featured thing not owned yet that the gems would pay for today (the shop button's dot).
static func featured_affordable(state: GameState, today: String) -> bool:
	return featured_today(state, today).any(func(item: Dictionary) -> bool: return not owns(state, item.id) and price_of(state, item.id, today) <= state.gems)


## How much of a set is owned: {"owned", "total", "done"}.
static func set_progress(state: GameState, set_def: Dictionary) -> Dictionary:
	var owned: int = set_def.items.filter(func(id: String) -> bool: return owns(state, id)).size()
	return {"owned": owned, "total": set_def.items.size(), "done": owned == set_def.items.size()}


static func _set_by_id(id: String) -> Dictionary:
	for s: Dictionary in Data.shop.sets:
		if s.id == id:
			return s
	return {}


## Whether an earned item's rule is met (whether or not it's been handed over yet).
static func earn_met(state: GameState, rule: Dictionary) -> bool:
	if rule.has("flag"):
		return state.has_flag(rule.flag)
	if rule.has("count"):
		return state.counts.get(rule.count, 0.0) >= rule.get("at", 1)
	if rule.has("rank"):
		return Data.ranks.any(func(r: Dictionary) -> bool: return r.id == rule.rank and Career.best_net_worth(state) >= r.netWorth)
	if rule.has("set"):
		var s := _set_by_id(rule.set)
		return not s.is_empty() and set_progress(state, s).done
	return false


## Hands over everything newly earned (a set's reward also brings its title, worn straight away if there isn't one yet).
## Returns what was earned, and the sets just completed: {"items", "sets"}.
static func collect_earned(state: GameState) -> Dictionary:
	var got: Array[Dictionary] = []
	var sets: Array[Dictionary] = []
	# Twice: a set's reward is earned once its last item is, which may itself have just been earned.
	for pass_ in 2:
		for item: Dictionary in items.values():
			if not item.has("earn") or owns(state, item.id) or not earn_met(state, item.earn):
				continue
			state.wardrobe.owned.append(item.id)
			# A decoration goes up; anything worn waits to be put on in the shop.
			if item.slot == "decor":
				equip(state, item.id)
			got.append(item)
			var s := _set_by_id(item.earn.get("set", ""))
			if not s.is_empty():
				sets.append(s)
				if state.wardrobe.title == "":
					state.wardrobe.title = s.id
	if not got.is_empty():
		Perks.changed()
	return {"items": got, "sets": sets}


## The titles earned so far (each finished set's).
static func titles(state: GameState) -> Array:
	return Data.shop.sets.filter(func(s: Dictionary) -> bool: return owns(state, s.reward))


## The title shown on the rank chip, or "".
static func shown_title(state: GameState) -> String:
	for s: Dictionary in titles(state):
		if s.id == state.wardrobe.title:
			return s.title
	return ""


## Wears an earned title (by its set's id), or none ("").
static func choose_title(state: GameState, set_id: String) -> bool:
	if set_id != "" and not titles(state).any(func(s: Dictionary) -> bool: return s.id == set_id):
		return false
	state.wardrobe.title = set_id
	return true


## Rewarded ads for gems still allowed today.
static func ad_gems_left(state: GameState, today: String) -> int:
	var used: int = state.wardrobe.ad.count if state.wardrobe.ad.date == today else 0
	return maxi(0, int(Data.ads.gemAd.perDay) - used)


## An ad was watched for gems: pays them (none once today's are used up).
static func claim_ad_gems(state: GameState, today: String) -> int:
	if ad_gems_left(state, today) <= 0:
		return 0
	var ad: Dictionary = state.wardrobe.ad
	state.wardrobe.ad = {"date": today, "count": (ad.count if ad.date == today else 0) + 1}
	state.gems += Data.ads.gemAd.gems
	return int(Data.ads.gemAd.gems)
