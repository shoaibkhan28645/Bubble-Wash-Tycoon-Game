class_name Guide
## Where the pointing hand goes, and what it says (one thing at a time, a few words): wash the first car, collect the
## cash, build each pad once it's affordable; while saving up, the hand stays on the work that pays for it. After the
## tutorial it points at what holds the business up. The web game's src/systems/guide.ts.

## The pad that ends the tutorial: the fuel attendant, the second helper (about minute 3).
const TUTORIAL_ENDS_WITH := "attendant"
## A pile this full of what it holds at most is picked up before anything else.
const PILE_NEARLY_FULL := 0.8
## The hand's few words (src/ui/strings.ts).
const TEXT := {
	"guideWash": "Stand by the car to wash it",
	"guideCash": "Pick up your cash",
	"guideBuild": "Stand here to build it",
	"guideWork": "Stand here to serve this car",
	"guideShelf": "Grab soap from the shelf",
	"guideSoapBay": "Bring the soap to the bay",
	"guideTill": "Serve the shopper at the till",
	"guideSupplyShelf": "Grab supplies from the shelf",
	"guideSupplyDrop": "Bring them to the station",
	"guideFuel": "Fill up this car",
	"guideUpgrade": "Upgrade your wash bay",
	"guideHarvest": "Stand on the ripe crops to pick them",
	"guideStock": "Bring the crates to the farm stand",
	"guideServe": "Stand behind the counter to serve",
	"guideEggs": "Pack the eggs into cartons",
	"guideLoadVan": "Load the van",
	"guideOrders": "Pick a delivery order",
	"guideMilk": "Bottle the milk",
	"guideBakery": "Pick up the baking",
}
## What the hand says over a station kept waiting, by its kind.
const WAITING_TEXT := {"bay": "guideWash", "pump": "guideFuel", "counter": "guideTill"}


## A pad is built, here or in a town left behind.
static func _built_anywhere(state: GameState, id: String) -> bool:
	return state.unlocked.has(id) or state.towns.values().any(func(t: Dictionary) -> bool: return (t.get("unlocked", []) as Array).has(id))


## The first helper (the car wash's washer) is hired, here or in a town left behind: no ads before.
static func first_helper_hired(state: GameState) -> bool:
	return _built_anywhere(state, "washer")


## Whether a side button is out (src/systems/guide.ts sideButtonOpen): opened by a pad built in any town; the ones
## that play an ad not in a new player's first minutes.
static func side_button_open(state: GameState, action: String) -> bool:
	var after: Variant = Data.tuning.onboarding.sideButtons.get(action)
	if after != null and not _built_anywhere(state, after):
		return false
	return action in ["calendar", "missions", "shelf", "shop", "tower", "discard"] or state.play_seconds >= Data.tuning.onboarding.adsAfterSeconds


## The tutorial runs until the fuel attendant is hired (for a hero who's moved on, in the car wash left behind).
static func tutorial_active(state: GameState) -> bool:
	return not _built_anywhere(state, TUTORIAL_ENDS_WITH)


## The tutorial's step. `view`: {"first_car", "pile", "pile_cash", "pile_cap", "pad": {"at", "owed"} or {},
## "shelf", "low_station", "carrying", "low_on_soap", "fuel_car", "next_car", "upgrade",
## "waiting": {"at", "kind"} or {}} (points are Vector2 or null). Returns {"at", "text"} or {}.
static func guide_target(state: GameState, view: Dictionary) -> Dictionary:
	if not tutorial_active(state):
		return {}
	if not state.has_flag("washed"):
		return _step(view.first_car, "guideWash")
	if not state.has_flag("collected"):
		return _step(view.pile, "guideCash")
	if not state.has_flag("supplied") and view.low_station != null:
		return _step(view.low_station, "guideSoapBay") if view.carrying else _step(view.shelf, "guideShelf")
	if not state.has_flag("fueled") and view.fuel_car != null:
		return _step(view.fuel_car, "guideFuel")
	if not view.pad.is_empty() and state.cash >= view.pad.owed:
		return _step(view.pad.at, "guideBuild")
	# Saving up for the next build: the hand stays on the work that pays for it.
	if view.pile != null:
		return _step(view.pile, "guideCash")
	if view.next_car != null:
		return _step(view.next_car, "guideWash")
	return {}


## After the tutorial: what holds the business up when nobody does it.
static func help_target(state: GameState, view: Dictionary) -> Dictionary:
	if not view.pad.is_empty() and state.cash >= view.pad.owed:
		return {}
	var pile := _step(view.pile, "guideCash") if view.pile != null and _pile_worth_picking(state, view) else {}
	if not pile.is_empty() and view.pile_cash >= PILE_NEARLY_FULL * view.pile_cap:
		return pile
	# Once, while saving for something big: the first upgrade.
	if not state.has_flag("upgraded") and view.upgrade != null:
		return {"at": view.upgrade, "text": "guideUpgrade"}
	if not view.waiting.is_empty():
		return {"at": view.waiting.at, "text": WAITING_TEXT.get(view.waiting.kind, "guideWork")}
	# A station running out of its supply, until a runner's hired.
	if not state.unlocked.has("runner") and view.low_station != null:
		if view.carrying:
			return {"at": view.low_station, "text": "guideSoapBay" if view.low_on_soap else "guideSupplyDrop"}
		if view.shelf != null:
			return {"at": view.shelf, "text": "guideShelf" if view.low_on_soap else "guideSupplyShelf"}
	return pile


## A pile is worth the walk when it pays for the next pad (with the cash in hand) or is getting full. Not once a
## cashier minds the money (no cap).
static func _pile_worth_picking(state: GameState, view: Dictionary) -> bool:
	var cash: float = view.pile_cash
	if cash <= 0.0 or is_inf(view.pile_cap):
		return false
	if not view.pad.is_empty() and state.cash + cash >= view.pad.owed:
		return true
	return cash >= view.pile_cap / 2.0


static func _step(at: Variant, text: String) -> Dictionary:
	return {"at": at, "text": text} if at != null else {}
