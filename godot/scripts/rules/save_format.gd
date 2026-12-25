class_name SaveFormat
extends RefCounted
## The game's save as text: the web game's format (src/core/migrate.ts), version 17, field for field, so a save reads
## the same in both (but for `store`, what was bought with money, which only the Android version sells and the web
## game's reader passes over). Reading repairs each field on its own: a broken one goes back to a new game's, the rest are kept.
##
## The Android version started at version 17, so it has no older saves to bring up to date: one from before that can't
## be read, and is never overwritten (see SaveStore). Text with no version isn't a save.

const VERSION := 17

static var _date: RegEx


## The state as saved: the town being played at the top level, the others in `towns`, rating and income rounded.
static func serialize(state: GameState) -> String:
	var towns := {}
	for id in state.towns:
		towns[id] = _town_fields(state.towns[id])
	var out := {
		"version": VERSION,
		"savedAt": state.saved_at,
		"cash": state.cash,
		"gems": state.gems,
		"currentTown": state.current_town,
	}
	out.merge(_town_fields(state.town_fields()))
	out.merge({
		"towns": towns,
		"flags": state.flags,
		"playSeconds": floorf(state.play_seconds),
		"daily": state.daily,
		"boostSeconds": ceilf(state.boost_seconds),
		"contracts": state.contracts,
		"counts": state.counts,
		"franchiseStars": state.franchise_stars,
		"wardrobe": state.wardrobe,
	})
	if state.store.noAds or not state.store.settled.is_empty():
		out.store = state.store
	return JSON.stringify(out, "", false, true)


## Reads a save: {"state": GameState, "status": "new" (no save), "corrupt" (not a save), "failed" (a save this
## version can't read) or "loaded"}. All but "loaded" give a new game.
static func parse(text: String) -> Dictionary:
	if text.is_empty():
		return {"state": GameState.new(), "status": "new"}
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {"state": GameState.new(), "status": "corrupt"}
	var save: Dictionary = json.data
	var version: Variant = save.get("version")
	if not _is_integer(version):
		return {"state": GameState.new(), "status": "corrupt"}
	if version < VERSION:
		return {"state": GameState.new(), "status": "failed"}
	return {"state": _sanitize(save), "status": "loaded"}


static func _town_fields(town: Dictionary) -> Dictionary:
	return {
		"unlocked": town.unlocked,
		"levels": town.levels,
		"staff": town.staff,
		"padPaid": town.padPaid,
		"building": town.building,
		"piles": town.piles,
		"stars": roundf(town.stars * 100.0) / 100.0,
		"autoRate": roundf(town.autoRate * 100.0) / 100.0,
		"supplies": town.supplies,
		"plots": town.plots,
		"deliveries": town.deliveries,
		"goals": town.goals,
	}


static func _sanitize(save: Dictionary) -> GameState:
	var state := GameState.new()
	var current: Variant = save.get("currentTown")
	state.current_town = current if current is String and current != "" else state.current_town
	if save.get("towns") is Dictionary:
		for id in save.towns:
			if id != state.current_town and save.towns[id] is Dictionary:
				state.towns[id] = _town_state(save.towns[id])
	state.cash = _non_negative(save.get("cash"), 0.0)
	state.gems = floorf(_non_negative(save.get("gems"), 0.0))
	state.set_town_fields(_town_state(save))
	state.flags = _string_list(save.get("flags"))
	state.play_seconds = _non_negative(save.get("playSeconds"), 0.0)
	state.daily = _daily(save.get("daily"))
	state.boost_seconds = _non_negative(save.get("boostSeconds"), 0.0)
	state.contracts = _contracts(save.get("contracts"))
	state.counts = _level_map(save.get("counts"))
	state.franchise_stars = floorf(_non_negative(save.get("franchiseStars"), 0.0))
	state.wardrobe = _wardrobe(save.get("wardrobe"))
	if save.get("store") is Dictionary:
		state.store = {"noAds": save.store.get("noAds") is bool and save.store.noAds, "settled": _string_list(save.store.get("settled"))}
	state.saved_at = _non_negative(save.get("savedAt"), 0.0)
	return state


## One town's progress, each field repaired on its own.
static func _town_state(save: Dictionary) -> Dictionary:
	return {
		"unlocked": _string_list(save.get("unlocked")),
		"levels": _level_map(save.get("levels")),
		"staff": _string_list(save.get("staff")),
		"padPaid": _amount_map(save.get("padPaid")),
		"building": _build_map(save.get("building")),
		"piles": _amount_map(save.get("piles")),
		"stars": minf(5.0, maxf(1.0, _non_negative(save.get("stars"), 3.0))),
		"autoRate": _non_negative(save.get("autoRate"), 0.0),
		"supplies": _supply_map(save.get("supplies")),
		"plots": _time_map(save.get("plots")),
		"deliveries": _deliveries(save.get("deliveries")),
		"goals": _goals(save.get("goals")),
	}


## Bought items and what's worn: ids kept as text (one no longer sold is ignored when worn, not dropped).
static func _wardrobe(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return GameState.new_wardrobe()
	var equipped := {}
	if value.get("equipped") is Dictionary:
		for slot in value.equipped:
			var id: Variant = value.equipped[slot]
			if id is String and id != "":
				equipped[slot] = id
	var featured: Dictionary = value.featured if value.get("featured") is Dictionary else {}
	var ad: Dictionary = value.ad if value.get("ad") is Dictionary else {}
	var loadouts := []
	if value.get("loadouts") is Array:
		for l: Variant in value.loadouts:
			if l is Dictionary and loadouts.size() < 3:
				loadouts.append(_loadout(l))
	return {
		"owned": _string_list(value.get("owned")),
		"equipped": equipped,
		"hidden": _string_list(value.get("hidden")),
		"title": value.title if value.get("title") is String else "",
		"featured": {"date": _day(featured.get("date")), "ids": _string_list(featured.get("ids")), "sale": featured.sale if featured.get("sale") is String else ""},
		"ad": {"date": _day(ad.get("date")), "count": floorf(_non_negative(ad.get("count"), 0.0))},
		"seen": _day(value.get("seen")),
		"levels": _item_levels(value.get("levels")),
		"loadouts": loadouts,
	}


## Item levels: 2 or 3 (1 isn't kept).
static func _item_levels(value: Variant) -> Dictionary:
	var out := {}
	if value is Dictionary:
		for id in value:
			if _is_number(value[id]) and (value[id] == 2 or value[id] == 3):
				out[id] = value[id]
	return out


## A saved loadout: its name, the item worn in each slot, and the town it's put on in.
static func _loadout(value: Dictionary) -> Dictionary:
	var items := {}
	if value.get("items") is Dictionary:
		for slot in value.items:
			var id: Variant = value.items[slot]
			if id is String and id != "":
				items[slot] = id
	return {
		"name": (value.name as String).substr(0, 24) if value.get("name") is String else "",
		"items": items,
		"town": value.town if value.get("town") is String else "",
		"auto": value.get("auto") is bool and value.auto,
	}


static func _goals(value: Variant) -> Dictionary:
	var v: Dictionary = value if value is Dictionary else {}
	return {"done": _string_list(v.get("done")), "claimed": _string_list(v.get("claimed"))}


## Today's missions are kept only if all their lists line up; otherwise they're picked again.
## The kinds of town missions are dealt for.
const MISSION_TOWNS := ["carWash", "farm", "park", "airport"]


static func _daily(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return GameState.new_daily()
	var missions := []
	if value.get("missions") is Array:
		missions = value.missions.filter(func(m: Variant) -> bool: return m is String)
	var numbers := func(v: Variant) -> Array: return v.map(func(n: Variant) -> float: return _non_negative(n, 0.0)) if v is Array else []
	var goals: Array = numbers.call(value.get("goals"))
	var progress: Array = numbers.call(value.get("progress"))
	var claimed: Array = value.claimed.map(func(c: Variant) -> bool: return c is bool and c) if value.get("claimed") is Array else []
	var n := missions.size()
	var consistent := goals.size() == n and progress.size() == n and claimed.size() == n
	var out := {
		"date": _day(value.get("date")) if consistent else "",
		"missions": missions if consistent else [],
		"goals": goals if consistent else [],
		"progress": progress if consistent else [],
		"claimed": claimed if consistent else [],
		"loginDay": minf(6.0, floorf(_non_negative(value.get("loginDay"), 0.0))),
		"loginDate": _day(value.get("loginDate")),
		"carOfDayDate": _day(value.get("carOfDayDate")),
	}
	# Which kind of town today's missions are for, and other towns' sets of today kept while away. (The web game's
	# reader drops both, so a reload away from the car wash files that town's missions under the car wash's and
	# loses their progress; kept here.)
	if value.get("town") in MISSION_TOWNS:
		out.town = value.town
	if value.get("stash") is Dictionary:
		var stash := {}
		for town: Variant in value.stash:
			var kept: Variant = value.stash[town]
			if town in MISSION_TOWNS and kept is Dictionary:
				var set := _daily({"date": kept.get("date"), "missions": kept.get("missions"), "goals": kept.get("goals"), "progress": kept.get("progress"), "claimed": kept.get("claimed")})
				if set.date != "":
					stash[town] = {"date": set.date, "missions": set.missions, "goals": set.goals, "progress": set.progress, "claimed": set.claimed}
		if not stash.is_empty():
			out.stash = stash
	return out


## Board slots with readable numbers; anything odd becomes an empty slot that fills straight away.
static func _contracts(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {"slots": [], "doubledDate": ""}
	var slots := []
	for v: Variant in (value.slots if value.get("slots") is Array else []):
		if not v is Dictionary or not v.get("kind") is String:
			slots.append({"kind": "", "goal": 0, "progress": 0, "endsAt": 0, "cash": 0, "gems": 0})
			continue
		slots.append({
			"kind": v.kind,
			"goal": _non_negative(v.get("goal"), 0.0),
			"progress": _non_negative(v.get("progress"), 0.0),
			"endsAt": _non_negative(v.get("endsAt"), 0.0),
			"cash": _non_negative(v.get("cash"), 0.0),
			"gems": floorf(_non_negative(v.get("gems"), 0.0)),
		})
	return {"slots": slots, "doubledDate": _day(value.get("doubledDate"))}


## The board's orders (any broken one dropped) and the vans on the road (any broken trip dropped).
static func _deliveries(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return GameState.new_deliveries()
	var orders := []
	for o: Variant in (value.orders if value.get("orders") is Array else []):
		if not o is Dictionary or not o.get("good") is String or not o.get("buyer") is String or not _is_integer(o.get("id")):
			continue
		var qty := maxf(1.0, floorf(_non_negative(o.get("qty"), 1.0)))
		var order := {
			"id": o.id,
			"good": o.good,
			"qty": qty,
			"pay": _non_negative(o.get("pay"), 0.0),
			"buyer": o.buyer,
			"endsAt": _non_negative(o.get("endsAt"), 0.0),
			"van": o.van if o.get("van") is String else null,
			"loaded": minf(qty, floorf(_non_negative(o.get("loaded"), 0.0))),
		}
		if o.get("special") is String and (o.special == "buyer" or o.special == "fair"):
			order.special = o.special
		if _is_number(o.get("gems")) and o.gems > 0:
			order.gems = floorf(o.gems)
		orders.append(order)
	var trips := {}
	if value.get("trips") is Dictionary:
		for van in value.trips:
			var t: Variant = value.trips[van]
			if t is Dictionary and _is_integer(t.get("order")) and _is_number(t.get("leftAt")) and _is_number(t.get("backAt")):
				trips[van] = {"order": t.order, "leftAt": t.leftAt, "backAt": t.backAt}
	var next_id := maxf(floorf(_non_negative(value.get("nextId"), 1.0)), 1.0)
	for order: Dictionary in orders:
		next_id = maxf(next_id, order.id + 1.0)
	return {"orders": orders, "trips": trips, "nextId": next_id, "refillAt": _non_negative(value.get("refillAt"), 0.0), "buyerDay": _day(value.get("buyerDay")), "fairDay": _day(value.get("fairDay"))}


static func _build_map(value: Variant) -> Dictionary:
	var out := {}
	if value is Dictionary:
		for id in value:
			var b: Variant = value[id]
			if b is Dictionary and _is_finite(b.get("endsAt")):
				out[id] = {"endsAt": b.endsAt, "halved": b.get("halved") is bool and b.halved}
	return out


## Wall-clock times by id (whole ms, from 0).
static func _time_map(value: Variant) -> Dictionary:
	var out := {}
	if value is Dictionary:
		for id in value:
			if _is_finite(value[id]) and value[id] >= 0:
				out[id] = roundf(value[id])
	return out


## A town's supplies: stock counts and timers, every one kept as it was (an empty shelf's 0 too).
static func _supply_map(value: Variant) -> Dictionary:
	var out := {}
	if value is Dictionary:
		for id in value:
			if _is_finite(value[id]) and value[id] >= 0:
				out[id] = value[id]
	return out


static func _amount_map(value: Variant) -> Dictionary:
	var out := {}
	if value is Dictionary:
		for id in value:
			if _is_finite(value[id]) and value[id] > 0:
				out[id] = value[id]
	return out


static func _level_map(value: Variant) -> Dictionary:
	var out := {}
	if value is Dictionary:
		for id in value:
			if _is_integer(value[id]) and value[id] >= 0:
				out[id] = value[id]
	return out


## Text items only, each once, in their order.
static func _string_list(value: Variant) -> Array:
	var out := []
	if value is Array:
		for item: Variant in value:
			if item is String and not out.has(item):
				out.append(item)
	return out


## A local date (YYYY-MM-DD), or "".
static func _day(value: Variant) -> String:
	if _date == null:
		_date = RegEx.create_from_string("^\\d{4}-\\d{2}-\\d{2}$")
	return value if value is String and _date.search(value) != null else ""


static func _non_negative(value: Variant, fallback: float) -> float:
	return float(value) if _is_finite(value) and value >= 0 else fallback


static func _is_number(value: Variant) -> bool:
	return value is float or value is int


static func _is_finite(value: Variant) -> bool:
	return _is_number(value) and is_finite(float(value))


static func _is_integer(value: Variant) -> bool:
	return _is_finite(value) and float(value) == floorf(float(value))
