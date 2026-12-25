class_name Words
## The game's words for things the rules hold as ids (the web game's src/ui/strings.ts, English): a perk in a few
## words ("Walk +5%"), a contract's task ("Wash 8 SUVs"), a time left ("12:05").

## Every string by its key: the web game's English table (scripts/sync-godot.mjs copies it).
static var TEXT: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/strings.json"))

## What only the Android version says: its purchases, and what the "no ads" pack changes.
const OWN := {
	"storeTitle": "💎 Get more gems",
	"storeGems": "{gems} gems",
	"storeSmall": "A pouch for your next find",
	"storeMedium": "A jar for a whole new look",
	"storeLarge": "A chest for the big spender",
	"storeNoAds": "No more ads",
	"storeNoAdsWords": "Every ad reward comes free!",
	"storeNoAdsOwned": "It's yours: every ad reward comes free.",
	"storeThanks": "💎 +{gems} gems. Thank you!",
	"storeNoAdsThanks": "No more ads. Thank you!",
	"storeWaiting": "Waiting for your payment. It arrives as soon as it goes through!",
	"storeFailed": "The purchase didn't go through.",
	"free": "Free",
	"freeGemsTitle": "{gems} free gems",
	"freeBoosts": "Boosts are free with No more ads.",
	"freeBuildBody": "{time} to go. Halve the wait for free, or finish it now with gems.",
	"freeDoubleBody": "Get another {cash}, free with No more ads.",
}

## Perks shown as they are (a count or a distance), not as a percentage.
const PLAIN_PERKS := ["carry", "staffCarry", "reach", "magnet", "litter"]


## A string with its {placeholders} filled in: Words.t("shopNeed", {"gems": 12}). A key with no words shows as itself.
static func t(key: String, values := {}) -> String:
	var text: String = TEXT.get(key, OWN.get(key, key))
	for name: String in values:
		var value: Variant = values[name]
		text = text.replace("{%s}" % name, str(int(value)) if value is float and value == floorf(value) else str(value))
	return text


static func _fill(key: String, n: float) -> String:
	return t(key, {"n": n})


## A town's name as players know it.
static func town_name(id: String) -> String:
	for stop: Dictionary in Data.journey:
		if stop.id == id:
			return stop.name
	return id


## A perk's number as it's shown: a percentage, or a count or a distance as it is.
static func perk_number(perk: Dictionary) -> float:
	# The lucky double's "every 10th".
	if perk.kind == "tenthDouble":
		return roundf(1.0 / perk.value)
	return float(perk.value) if PLAIN_PERKS.has(perk.kind) else roundf(perk.value * 100.0)


## A perk in a few words, for a tile ("Walk +5%").
static func perk_short(perk: Dictionary) -> String:
	return _fill("ps_" + perk.kind, perk_number(perk))


## A perk in a sentence, and the one town it works in, if just one ("Carry 2 more bags · Skyport only").
static func perk_long(perk: Dictionary, says_town := true) -> String:
	var town: String = perk.get("town", "")
	var own := "p_%s_%s" % [perk.kind, town]
	var text := _fill(own if town != "" and TEXT.has(own) else "p_" + perk.kind, perk_number(perk))
	return "%s · %s" % [text, t("perkOnly", {"town": town_name(town)})] if town != "" and says_town else text


## How something only earned is earned, in words (src/ui/shopPanel.ts earnText).
static func earn_text(rule: Dictionary) -> String:
	if rule.has("flag"):
		return t("earnFinish", {"town": town_name(rule.get("town", ""))})
	if rule.get("count", "") == "ribbon":
		return t("earnRibbon")
	for list: Array in [[Data.ranks, "rank", "earnRank"], [Data.shop.sets, "set", "earnSet"]]:
		if rule.has(list[1]):
			for it: Dictionary in list[0]:
				if it.id == rule[list[1]]:
					return t(list[2], {list[1]: it.name})
	return ""


## A contract's task ("Wash 8 SUVs", "Fill up 12 cars").
static func task_text(task: String, goal: int) -> String:
	return _fill("task_" + task, goal)


## Seconds as the web's clock shows them: "m:ss", or "h:mm:ss" from an hour.
static func clock(seconds: float) -> String:
	var s := maxi(0, ceili(seconds))
	if s >= 3600:
		return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
	return "%d:%02d" % [s / 60, s % 60]


## The same, short enough for a badge ("1h05" from an hour).
static func short_clock(seconds: float) -> String:
	var s := maxi(0, ceili(seconds))
	return "%dh%02d" % [s / 3600, (s / 60) % 60] if s >= 3600 else "%d:%02d" % [s / 60, s % 60]


## A daily mission ("Wash 30 cars", "Earn $5.2K").
static func mission_text(id: String, goal: float) -> String:
	return str(TEXT.get("m_" + id, id)).replace("{n}", str(int(goal))).replace("{cash}", Economy.format_cash(goal))
