class_name UpgradeSystem
extends RefCounted
## The small upgrade pads beside each station (and the staff room), without the drawing: which are out, which one the
## hero stands on, what each offers at what price, and buying (the web game's src/systems/upgrades.ts). Standing on
## one opens its upgrade panel (the scene's); a bought level is in state.levels, where the systems read it.

const TITLES := {
	"bay1": "Hand wash bay 1",
	"bay2": "Hand wash bay 2",
	"pump1": "Fuel pumps",
	"dryer": "Dryer station",
	"wax": "Waxing station",
	"soap": "Supply shelf",
	"staffRoom": "Staff room",
	"tunnel": "Brush tunnel",
	"garage": "Detailing garage",
	"mart": "Mini-Mart",
	"stand": "Farm stand",
	"field1": "Fields",
	"well": "Farm crew",
	"henhouse": "Hen house",
	"cowbarn": "Cow barn",
	"van": "Delivery yard",
	"bakery": "Bakery and market",
	"checkin": "Check-in desk",
	"gate1": "Gate 1",
	"gate2": "Gate 2",
	"bags": "Baggage",
	"cafe": "Sky Café and duty-free",
	"gate3": "Gate 3",
	"kitchen": "Catering kitchen",
	"gate4": "Gate 4",
	"mogul": "Mogul Air",
	"vip": "VIP lounge",
	"cargo": "Cargo apron",
	"hangar": "Maintenance hangar",
	"jetwash": "Jet wash",
	"skyqueen": "Sky Queen",
}
## Staff targets get their role in front of the upgrade name; the pumps (one panel for both) their number.
const STAFF_NAMES := {
	"washer": "Washer",
	"runner": "Runner",
	"dryerStaff": "Dryer",
	"attendant": "Attendant",
	"pump1": "Pump 1",
	"pump2": "Pump 2",
	"clerk": "Shop clerk",
	"cashier": "Cashier",
	"valet": "Valet",
	"standhand": "Stand helper",
	"farmhand": "Farmhand",
	"eggcollector": "Egg collector",
	"milker": "Milker",
	"van": "Farm van",
	"tanker": "Milk tanker",
	"baker": "Baker",
	"market": "Market",
	"marketstaff": "Market staff",
	"field1": "Vegetables",
	"field2": "Corn",
	"operator": "Ride operator",
	"seller": "Ticket seller",
	"vendor": "Midway vendor",
	"mechanic": "Mechanic",
	"snackrunner": "Snack runner",
	"janitor": "Janitor",
	"mascot": "Mascot",
	"crew": "Coaster crew",
	"agent": "Check-in agent",
	"handler": "Ground handler",
	"dispatcher": "Ramp dispatcher",
	"fuelcrew": "Fuel crew",
	"caterer": "Catering runner",
	"shops": "Shop assistants",
	"marshal": "Marshal",
	"controller": "Tower controller",
	"cargocrew": "Cargo crew",
	"engineer": "Mechanic",
}
## Upgrade pads (and targets) that go by another name than the pad that brings them: the staff room opens once the
## register is built (minute 2); Mogul Air's come with its office. (The web game waits for a pad called "mogul", which
## there isn't: Mogul Air's upgrades never come out there.)
const COMES_WITH := {"staffRoom": "register", "mogul": "mogulair"}

## Upgrade pads out, in the order they came out: id -> where (Vector2).
var shown := {}
## The pad the hero stands on ("" for none), and whether they stepped on it this frame (the panel opens once each
## time: it reopens only after stepping off).
var standing_on := ""
var stepped_on := false
var _layout: TownLayout
var _state: GameState
var _fx: Fx
var _on_bought: Callable
## Upgrade pads come out once this pad is built (one thing at a time); each town says which.
var _after: String


func _init(layout: TownLayout, state: GameState, fx: Fx, on_bought: Callable, after: String = Data.tuning.onboarding.upgradesAfter) -> void:
	_layout = layout
	_state = state
	_fx = fx
	_on_bought = on_bought
	_after = after


## Cost of the next level of an upgrade key like "bay1.speed", in `town` (the town being played by default).
static func cost_of(key: String, level: int, town: String = Data.town_id) -> float:
	var parts := key.split(".")
	return Economy.upgrade_cost(Data.upgrades.kinds[parts[1]], scale_of(parts[0], town), level, Data.upgrades.growth)


## A target's price scale: its own, and for the hero's own upgrades ("player.*") the town's too.
static func scale_of(target: String, town: String) -> float:
	var hero: float = Data.upgrades.heroScale.get(town, 1.0) if target == "player" else 1.0
	return Data.upgrades.costScale.get(target, 1.0) * hero


## How many levels an upgrade has: its kind's, or less for this one (upgrades.json `maxLevels`).
static func max_level(key: String) -> int:
	var kind := key.get_slice(".", 1)
	if Data.upgrades.maxLevels.has(key):
		return int(Data.upgrades.maxLevels[key])
	return int(Data.upgrades.kinds.get(kind, {}).get("max", 0))


## Footprints of the upgrade pads out, for the camera.
func footprints() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for id in shown:
		out.append(Geo.rect(shown[id].x - 1.0, shown[id].x + 1.0, shown[id].y - 1.0, shown[id].y + 1.0))
	return out


## One frame: brings out pads whose station is built, and finds the one the hero is on.
func update(hero: Vector2) -> void:
	_show_available()
	var on := ""
	var r: float = Data.tuning.pads.upgradeRadius
	for id in shown:
		var at: Vector2 = shown[id]
		if absf(hero.x - at.x) < r and absf(hero.y - at.y) < r:
			on = id
	stepped_on = on != "" and on != standing_on
	standing_on = on


## What a pad offers: [{"key", "title", "effect", "level", "max", "cost"}], for targets that exist.
func rows(pad_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key: String in Data.upgrades.panels.get(pad_id, []):
		var target := key.get_slice(".", 0)
		if target != "player" and not _state.unlocked.has(COMES_WITH.get(target, target)):
			continue
		var def: Dictionary = Data.upgrades.kinds[key.get_slice(".", 1)]
		var level := int(_state.level(key))
		out.append({
			"key": key,
			"title": "%s: %s" % [STAFF_NAMES[target], def.name] if STAFF_NAMES.has(target) else def.name,
			"effect": def.effect,
			"level": level,
			"max": max_level(key),
			"cost": cost_of(key, level),
		})
	return out


## Buys the next level if there is one and it's affordable. True if bought.
func buy(key: String) -> bool:
	var target := key.get_slice(".", 0)
	var kind := key.get_slice(".", 1)
	var level := int(_state.level(key))
	if not Data.upgrades.kinds.has(kind) or level >= max_level(key):
		return false
	var cost := cost_of(key, level)
	if _state.cash < cost:
		return false
	_state.cash -= cost
	_state.levels[key] = level + 1
	_fx.sound("upgrade")
	var at: Variant = shown.get(standing_on, _layout.pads.get(target))
	if at != null:
		_fx.burst("sparkle", Vector3(at.x, 0.6, at.y), 16, 4.0, 1.0)
	_on_bought.call()
	return true


## Brings out a pad once its station is built (the staff room after the register), none until `_after` is built.
func _show_available() -> void:
	if not _state.unlocked.has(_after):
		return
	for id: String in _layout.upgrade_pads:
		if shown.has(id):
			continue
		var needs: String = COMES_WITH.get(id, id)
		if not _state.unlocked.has(needs) or Data.pad_by_id(needs) == null:
			continue
		shown[id] = _layout.upgrade_pads[id]
