class_name GameState
extends RefCounted
## The single source of truth for progress: only ids, levels and counts (the web game's src/core/gameState.ts).
## Positions and other moment-to-moment state belong to the systems.
##
## The town being played keeps its progress (TOWN_KEYS) here at the top level, where every system reads it; each other
## town's is in `towns` until the hero travels there. The structures a later system owns (the daily calendar, the
## contracts board, the wardrobe, a farm's deliveries) are kept as the web game saves them, keys and all.

## The fields that belong to one town (the save's names); the rest are the empire's.
const TOWN_KEYS := ["unlocked", "levels", "staff", "padPaid", "building", "piles", "stars", "autoRate", "supplies", "plots", "deliveries", "goals"]

var cash := 0.0
var gems := 0.0
## Id of the town being played.
var current_town := "roadside"
## Every other town the hero owns businesses in, by id: each a town's fields as saved (TOWN_KEYS).
var towns: Dictionary = {}
## Ids of built unlock pads, in build order.
var unlocked: Array = []
## Upgrade levels by id, e.g. "bay1.speed": 3.
var levels: Dictionary = {}
## Ids of hired staff (a farm's; the car wash's staff come with their pads).
var staff: Array = []
## Cash already paid into unlock pads that aren't finished yet, by pad id.
var pad_paid: Dictionary = {}
## Paid-for pads still being built, by pad id: {"endsAt": wall-clock ms, "halved": bool}.
var building: Dictionary = {}
## Uncollected cash in each pile, by pile id.
var piles: Dictionary = {}
## Star rating, 1-5 (sets how often cars arrive).
var stars: float = Data.tuning.stars.start
## Automated income per minute, measured in play (drives offline earnings).
var auto_rate := 0.0
## Supply counts: "shelf.soap", "bay1.soap", "dryer.towel"...
var supplies: Dictionary = {}
## A farm's clocks (wall-clock ms), by plot id.
var plots: Dictionary = {}
## A farm's delivery orders and vans out: {orders, trips, nextId, refillAt, buyerDay, fairDay}.
var deliveries: Dictionary = new_deliveries()
## The town's goals: {done: [], claimed: []}.
var goals: Dictionary = {"done": [], "claimed": []}
## One-off milestones reached (the tutorial's steps: "washed", "collected"...).
var flags: Array = []
## Total seconds played (game clock).
var play_seconds := 0.0
## The login calendar, daily missions and the Car of the Day (see new_daily()).
var daily: Dictionary = new_daily()
## Seconds left of double-speed washing (the ad boost).
var boost_seconds := 0.0
## The contracts board: {slots: [{kind, goal, progress, endsAt, cash, gems}], doubledDate}.
var contracts: Dictionary = {"slots": [], "doubledDate": ""}
## Running counts the goals look at (jobs done, combos...), by name.
var counts: Dictionary = {}
## Earned by town goals.
var franchise_stars := 0.0
## The boutique: what's bought and worn (see new_wardrobe()).
var wardrobe: Dictionary = new_wardrobe()
## Bought with money (Purchases; the Android version only): {noAds, settled: marks of the payments whose gems were given}.
var store: Dictionary = {"noAds": false, "settled": []}
## Wall-clock ms of the last save (0: never saved). Offline earnings count from it.
var saved_at := 0.0


func level(key: String) -> float:
	return levels.get(key, 0.0)


func has_flag(name: String) -> bool:
	return flags.has(name)


static func new_daily() -> Dictionary:
	return {"date": "", "missions": [], "goals": [], "progress": [], "claimed": [], "loginDay": 0, "loginDate": "", "carOfDayDate": ""}


static func new_wardrobe() -> Dictionary:
	return {"owned": [], "equipped": {}, "hidden": [], "title": "", "featured": {"date": "", "ids": [], "sale": ""}, "ad": {"date": "", "count": 0}, "seen": "", "levels": {}, "loadouts": []}


static func new_deliveries() -> Dictionary:
	return {"orders": [], "trips": {}, "nextId": 1, "refillAt": 0, "buyerDay": "", "fairDay": ""}


## A town nobody has built in yet, as saved.
static func new_town() -> Dictionary:
	return {"unlocked": [], "levels": {}, "staff": [], "padPaid": {}, "building": {}, "piles": {}, "stars": 3, "autoRate": 0, "supplies": {}, "plots": {}, "deliveries": new_deliveries(), "goals": {"done": [], "claimed": []}}


## The town being played, as saved (TOWN_KEYS).
func town_fields() -> Dictionary:
	return {"unlocked": unlocked, "levels": levels, "staff": staff, "padPaid": pad_paid, "building": building, "piles": piles, "stars": stars, "autoRate": auto_rate, "supplies": supplies, "plots": plots, "deliveries": deliveries, "goals": goals}


## Makes a town's saved fields the one being played.
func set_town_fields(town: Dictionary) -> void:
	unlocked = town.unlocked
	levels = town.levels
	staff = town.staff
	pad_paid = town.padPaid
	building = town.building
	piles = town.piles
	stars = town.stars
	auto_rate = town.autoRate
	supplies = town.supplies
	plots = town.plots
	deliveries = town.deliveries
	goals = town.goals
