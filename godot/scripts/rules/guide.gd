class_name Guide
## Where the pointing hand goes, and what it says (one thing at a time, a few words): wash the first car, collect the
## cash, build each pad once it's affordable; while saving up, the hand stays on the work that pays for it. After the
## tutorial it points at what holds the business up. The web game's src/systems/guide.ts (the soap, fuel and upgrade
## steps come with their pads).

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
}
## What the hand says over a station kept waiting, by its kind.
const WAITING_TEXT := {"bay": "guideWash"}


## The first helper (the car wash's washer) is hired: no ads before.
static func first_helper_hired(state: GameState) -> bool:
	return state.unlocked.has("washer")


## The tutorial runs until the fuel attendant is hired.
static func tutorial_active(state: GameState) -> bool:
	return not state.unlocked.has(TUTORIAL_ENDS_WITH)


## The tutorial's step. `view`: {"first_car", "pile", "pile_cash", "pile_cap", "pad": {"at", "owed"} or {},
## "next_car", "waiting": {"at", "kind"} or {}} (points are Vector2 or null). Returns {"at", "text"} or {}.
static func guide_target(state: GameState, view: Dictionary) -> Dictionary:
	if not tutorial_active(state):
		return {}
	if not state.has_flag("washed"):
		return _step(view.first_car, "guideWash")
	if not state.has_flag("collected"):
		return _step(view.pile, "guideCash")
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
	if not view.waiting.is_empty():
		return {"at": view.waiting.at, "text": WAITING_TEXT.get(view.waiting.kind, "guideWork")}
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
