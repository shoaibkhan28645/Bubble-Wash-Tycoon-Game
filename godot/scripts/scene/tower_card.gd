class_name TowerCard
extends AirCard
## The control tower's flights waiting to land: choosing one brings it in next (the web game's showTower,
## src/ui/airportPanels.ts).

const ICONS := {"regular": "✈️", "charter": "🏖️", "hopper": "💸"}

var _rules: AirportRules
var _shown := ""


func _init(rules: AirportRules) -> void:
	super._init("🗼 " + Words.t("towerTitle"), Words.t("towerBody"))
	_rules = rules


func fill() -> void:
	_shown = _now()
	_clear()
	var tower := _rules.tower
	var kinds: Array[String] = []
	for i in tower.cards.size():
		var card: Dictionary = tower.cards[i]
		var city: String = _rules.rules.tower.cities[card.from]
		_row(ICONS[card.kind], Words.t("cardFrom", {"city": city}), Words.t("card_" + card.kind), "💵 ×" + str(card.fare).trim_suffix(".0"), Words.t("landingNext" if tower.chosen == i else "landNext"), false, func() -> void:
			_rules.choose_card(i)
			fill())
		if not kinds.has(card.kind):
			kinds.append(card.kind)
	for kind in kinds:
		_say("%s %s: %s" % [ICONS[kind], Words.t("card_" + kind), Words.t("cardInfo_" + kind)])


## The cards change as flights come in.
func update() -> void:
	if visible and _shown != _now():
		fill()


func _now() -> String:
	return str([_rules.tower.cards, _rules.tower.chosen])
