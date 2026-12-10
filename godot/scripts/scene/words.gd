class_name Words
## The game's words for things the rules hold as ids (the web game's src/ui/strings.ts, English): a perk in a few
## words ("Walk +5%"), a contract's task ("Wash 8 SUVs"), a time left ("12:05").

const TEXT := {
	"task_wash": "Wash {n} cars",
	"task_wash:hatchback": "Wash {n} hatchbacks",
	"task_wash:sedan": "Wash {n} sedans",
	"task_wash:pickup": "Wash {n} pickups",
	"task_wash:suv": "Wash {n} SUVs",
	"task_wash:minivan": "Wash {n} minivans",
	"task_wash:sports": "Wash {n} sports cars",
	"task_wash:monster": "Wash {n} monster trucks",
	"task_fuel": "Fill up {n} cars",
	"task_snack": "Sell {n} snacks",
	"task_combo": "Serve {n} combos",
	"task_wax": "Wax {n} cars",
	"task_detail": "Detail {n} cars",
	"ps_walk": "Walk +{n}%",
	"ps_walkLoaded": "Loaded +{n}%",
	"ps_handWork": "Work +{n}%",
	"ps_carry": "Carry +{n}",
	"ps_reach": "Reach +{n} m",
	"ps_magnet": "Cash magnet",
	"ps_pickupValue": "Cash +{n}%",
	"ps_tenthDouble": "Lucky {n}th",
	"ps_tips": "Tips +{n}%",
	"ps_vipChance": "VIPs +{n}%",
	"ps_vipPay": "VIP pay +{n}%",
	"ps_rushTime": "Rush time +{n}%",
	"ps_rushPay": "Rush pay +{n}%",
	"ps_buildTime": "Builds {n}% sooner",
	"ps_boost": "Boosts +{n}%",
	"ps_patience": "Patience +{n}%",
	"ps_contracts": "Contracts +{n}%",
	"ps_monster": "Monsters +{n}%",
	"ps_livestock": "Eggs, milk +{n}%",
	"ps_rideTickets": "Tickets +{n}%",
	"ps_perfectLaunch": "Perfect +{n}%",
	"ps_rideFill": "Ride fill +{n}%",
	"ps_litter": "Sweep {n} m",
	"ps_onTime": "On time +{n}%",
	"ps_takeoff": "Take-off +{n}%",
	"ps_staffWalk": "Staff walk +{n}%",
	"ps_breaks": "Breaks {n}% shorter",
	"ps_staffCarry": "Staff carry +{n}",
	"ps_staffTips": "Staff tips +{n}%",
	"ps_staffWork": "Staff work +{n}%",
	"ps_offline": "Away pay +{n}%",
	"ps_arrivals": "Customers +{n}%",
	"ps_eveningArrivals": "Evenings +{n}%",
	"ps_martSpend": "Mini-Mart +{n}%",
	"ps_tipsAll": "All tips +{n}%",
	"ps_carOfDay": "Car of Day +{n}%",
	"ps_grow": "Regrow +{n}%",
	"ps_fruit": "Apples +{n}%",
	"ps_buyerOfDay": "Buyer +{n}%",
	"ps_milk": "Milk +{n}%",
	"ps_litterDrop": "Litter −{n}%",
	"ps_perfectDay": "Perfect day +{n}%",
	"ps_shopSpend": "Shops +{n}%",
	"ps_flightSlack": "Flight time +{n}%",
	"ps_onTimePay": "On time +{n}%",
	"ps_setPay": "Set: pay +{n}%",}

## Perks shown as they are (a count or a distance), not as a percentage.
const PLAIN_PERKS := ["carry", "staffCarry", "reach", "magnet", "litter"]


static func _fill(key: String, n: float) -> String:
	var text: String = TEXT.get(key, key)
	return text.replace("{n}", str(int(n)) if n == floorf(n) else str(n))


## A perk's number as it's shown: a percentage, or a count or a distance as it is.
static func perk_number(perk: Dictionary) -> float:
	# The lucky double's "every 10th".
	if perk.kind == "tenthDouble":
		return roundf(1.0 / perk.value)
	return float(perk.value) if PLAIN_PERKS.has(perk.kind) else roundf(perk.value * 100.0)


## A perk in a few words, for a tile ("Walk +5%").
static func perk_short(perk: Dictionary) -> String:
	return _fill("ps_" + perk.kind, perk_number(perk))


## A contract's task ("Wash 8 SUVs", "Fill up 12 cars").
static func task_text(task: String, goal: int) -> String:
	return _fill("task_" + task, goal)


## Seconds as the web's clock shows them: "m:ss", or "h:mm:ss" from an hour.
static func clock(seconds: float) -> String:
	var s := maxi(0, ceili(seconds))
	if s >= 3600:
		return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
	return "%d:%02d" % [s / 60, s % 60]
