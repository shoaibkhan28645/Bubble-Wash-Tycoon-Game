class_name RoutesCard
extends AirCard
## Mogul Air's routes, tier by tier: choosing one sends the plane that's home (the web game's showRoutes,
## src/ui/airportPanels.ts).

var _rules: AirportRules


func _init(rules: AirportRules) -> void:
	super._init("✈️ " + Words.t("routesTitle"), Words.t("routesBody"))
	_rules = rules


func fill() -> void:
	_clear()
	var mogul := _rules.mogul
	var airline := mogul.airline
	var says := mogul.status_of(0)
	if mogul.fleet > 1:
		says = "\n".join([0, 1].map(func(k: int) -> String: return "%s: %s" % [Words.t("mogulPlane", {"n": k + 1}), mogul.status_of(k)]))
	var bonus := airline.fare_bonus()
	if bonus > 0.0:
		says += "  ·  " + Words.t("routeSet", {"n": roundi(bonus * 100.0)})
	_say(says, 14)
	var can := range(mogul.fleet).any(mogul.can_send)
	for tier: int in [1, 2, 3]:
		_say(Words.t("tier%d" % tier))
		if not airline.unlocked(tier):
			var been := airline.tier_of(tier - 1).filter(func(c: Dictionary) -> bool: return airline.opened(c.id)).size()
			_say("🔒 " + Words.t("tierLocked", {"n": maxi(0, int(_rules.rules.airline.unlock) - been)}), 14)
			continue
		for city: Dictionary in airline.tier_of(tier):
			var marks := ("✅" if airline.opened(city.id) else "🆕") + (" 🎁" if airline.has_souvenir(city.id) else "")
			var takings := Words.t("routeTakings", {"cash": Economy.format_cash(city.takings * mogul.pay()), "time": Words.clock(city.seconds * mogul.time())})
			_row(city.icon, marks, MogulAir.city_name(city.id), takings, Words.t("routeFly"), not can, func() -> void:
				close()
				mogul.fly(city.id))
