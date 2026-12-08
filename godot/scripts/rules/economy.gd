class_name Economy
## Prices, pay and timings: the web game's src/systems/economy.ts, function for function (checked against it by
## tests/golden.gd).


## Price of one wash: base pay x (1 + stage bonuses) x quality.
static func car_pay(car: Dictionary, stages: Array, quality := 1.0) -> float:
	return ticket_pay(car, stages, ["wash"], quality)


## What a customer's ticket comes to: each need served (needs.json), times quality, times the combo bonus for several
## needs served in one visit. The wash pays base pay with its stage bonuses; fuel and a snack each pay a share of it.
static func ticket_pay(payer: Dictionary, stages: Array, served: Array, quality := 1.0, snack_boost := 1.0) -> float:
	var base: float = payer.basePay * payer.get("payMultiplier", 1.0)
	var bonus := 0.0
	for stage in stages:
		bonus += stage.payBonus
	var total := 0.0
	# In needs.json order, so a bill always adds up the same way.
	for id in Data.needs:
		if not served.has(id):
			continue
		var need: Dictionary = Data.needs[id]
		if need.get("stagePay", false):
			total += base * (1.0 + bonus)
		else:
			total += base * need.get("payFactor", 0.0) * (snack_boost if id == "snack" else 1.0)
	return Geo.js_round(total * quality * Tickets.combo_multiplier(served.size()))


## Seconds of hand scrubbing a car needs.
static func wash_seconds(dirt: String, stages: Array, wash: Dictionary) -> float:
	var reduction := 0.0
	for stage in stages:
		reduction += stage.timeReduction
	var seconds: float = wash.baseSeconds * wash.dirtMultiplier[dirt] * maxf(0.0, 1.0 - reduction)
	return maxf(wash.minSeconds, seconds)


## Cash moved into an unlock pad this frame: at a rate that fills any pad in about `fillSeconds`, never faster than
## the player can pay.
static func pad_drain(cost: float, paid: float, cash: float, dt: float, pads: Dictionary) -> float:
	var rate := maxf(cost / pads.fillSeconds, pads.minDrainPerSecond)
	return maxf(0.0, minf(minf(cost - paid, cash), rate * dt))


## Built stages, optionally only those done at one kind of station.
static func built_stages(unlocked: Array, station := "") -> Array:
	var out := []
	for pad in Data.pads:
		var id: String = pad.effects.get("stage", "")
		if id.is_empty() or not unlocked.has(pad.id):
			continue
		var stage = Data.stage_by_id(id)
		if stage != null and (station.is_empty() or stage.station == station):
			out.append(stage)
	return out


const UNITS := [[1e12, "T"], [1e9, "B"], [1e6, "M"], [1e3, "K"]]


## 999, 1.2K, 15K, 3.4M, 2.5B, 1.1T. Rounds down so the player never sees more than they have.
static func format_cash(amount: float) -> String:
	var value := floorf(maxf(0.0, amount))
	for unit in UNITS:
		if value >= unit[0]:
			var scaled: float = value / unit[0]
			if scaled < 10.0:
				var shown := floorf(scaled * 10.0) / 10.0
				return ("%.1f" % shown).trim_suffix(".0") + unit[1]
			return "%d%s" % [int(floorf(scaled)), unit[1]]
	return "%d" % int(value)


## Cost of buying the next level: base x target scale x growth^level.
static func upgrade_cost(kind: Dictionary, scale: float, level: int, growth: float) -> float:
	return Geo.js_round(kind.base * scale * pow(growth, level))


## Multiplier from an upgrade at a level: a pay upgrade (`bonus`) 1 + bonus x L, a speed upgrade (`faster`)
## 1 / (1 + faster x L), others their factor to the power L.
static func level_factor(kind: Variant, level: float) -> float:
	if kind == null:
		return 1.0
	if kind.has("bonus"):
		return 1.0 + kind.bonus * level
	if kind.has("faster"):
		return 1.0 / (1.0 + kind.faster * level)
	return pow(kind.factor, level) if kind.has("factor") else 1.0


## Amount added by a "step" upgrade at a level, e.g. carry +1 per level.
static func level_step(kind: Variant, level: float) -> float:
	return (kind.get("step", 0.0) if kind != null else 0.0) * level


## Waiting spots in a bay's line: the base plus one every N queue levels.
static func queue_spots(base: float, kind: Variant, level: float) -> float:
	var every: float = kind.get("every", 0.0) if kind != null else 0.0
	return base + (floorf(level / every) if every > 0.0 else 0.0)


## Cars served with more than half their patience left tip 20%.
static func tip_for(pay: float, patience_left: float, rules: Dictionary) -> float:
	return Geo.js_round(pay * rules.tipBonus) if patience_left > rules.tipThreshold else 0.0


## Star rating (1-5) moves up with happy customers ("happy", "okay") and down with angry ones ("angry").
static func next_stars(stars: float, outcome: String, rules: Dictionary) -> float:
	return minf(rules.max, maxf(rules.min, stars + rules[outcome]))


## Seconds between new cars: faster with more stars (and the roadside sign later).
static func spawn_seconds(base: float, stars: float, per_star: float, arrival_bonus := 0.0) -> float:
	var rate := maxf(0.2, 1.0 + (stars - 3.0) * per_star) * (1.0 + arrival_bonus)
	return base / rate


## Seconds a station needs for one customer at full work rate, with speed (and, for a wash by hand, scrub) upgrades.
static func job_seconds(station_id: String, kind: String, dirt: String, unlocked: Array, levels: Dictionary, by_player: bool) -> float:
	var speed := level_factor(Data.upgrades.kinds.get("speed"), levels.get(station_id + ".speed", 0.0))
	var seconds = Data.station_def(kind).seconds
	if seconds != null:
		return seconds * speed
	var scrub := level_factor(Data.upgrades.kinds.get("scrub"), levels.get("player.scrub", 0.0)) if by_player else 1.0
	return wash_seconds(dirt, built_stages(unlocked, "bay"), Data.tuning.wash) * speed * scrub


## A random number in a [low, high] range from the tuning data.
static func between(range: Array, rand: Callable) -> float:
	var low: float = range[0] if range.size() > 0 else 0.0
	var high: float = range[1] if range.size() > 1 else low
	return low + rand.call() * (high - low)
