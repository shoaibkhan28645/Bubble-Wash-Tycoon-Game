class_name AirTower
extends RefCounted
## Skyport's control tower (the web game's src/systems/tower.ts): the next flights wait as cards, and whoever's in the
## tower picks which comes in next: a holiday charter that pays well but brings more cases and takes longer, an ordinary
## flight, or one of Rex Goldsby's cut-price hops (quick, no cases, a smaller fare). Nobody choosing, the card at the
## front comes in.

## The cards waiting, front first: {"kind", "fare", "cases", "clock", "livery", "from" (which of the tower's cities),
## "waited" (how many others have landed ahead of it)}.
var cards: Array[Dictionary] = []
## The card chosen to come in next (its place in `cards`), or -1.
var chosen := -1
var _rules: Dictionary
var _liveries: int
var _rand: Callable
## Whether Goldsby Air still flies its cut-price hops in (not once the second runway's open).
var _hops := true


func _init(rules: Dictionary, liveries: int, rand: Callable = randf) -> void:
	_rules = rules
	_liveries = liveries
	_rand = rand
	_fill()


func _deal() -> Dictionary:
	var kinds: Array = _rules.cards.filter(func(c: Dictionary) -> bool: return _hops or c.id != "hopper")
	var total := 0.0
	for c: Dictionary in kinds:
		total += c.weight
	var roll: float = _rand.call() * total
	var def: Dictionary = kinds[0]
	for c: Dictionary in kinds:
		roll -= c.weight
		if roll < 0.0:
			def = c
			break
	return {"kind": def.id, "fare": def.fare, "cases": def.cases, "clock": def.clock, "livery": int(_rand.call() * _liveries), "from": int(_rand.call() * _rules.cities.size()), "waited": 0}


## Keeps the queue full; never three of one kind (there's always a choice to make).
func _fill() -> void:
	while cards.size() < _rules.queue:
		var card := _deal()
		for tries in 6:
			if cards.is_empty() or not cards.all(func(c: Dictionary) -> bool: return c.kind == card.kind):
				break
			card = _deal()
		cards.append(card)


## Goldsby Air closes (the second runway's open and the airlines are back): its hops leave the queue for good.
func close_hops() -> void:
	if not _hops:
		return
	_hops = false
	cards = cards.filter(func(c: Dictionary) -> bool: return c.kind != "hopper")
	chosen = -1
	_fill()


## Chooses a card to come in next (choosing it again un-chooses it).
func choose(i: int) -> void:
	if i >= 0 and i < cards.size():
		chosen = -1 if chosen == i else i


## The card that pays best (the tower controller's pick): the highest fare.
func best() -> int:
	var at := 0
	for i in cards.size():
		if cards[i].fare > cards[at].fare:
			at = i
	return at


## The next flight in: the chosen card, else (with `auto`, the controller's pick, else) the front one; the queue's topped
## up.
func take(auto: bool) -> Dictionary:
	var card: Dictionary = cards.pop_at(chosen if chosen >= 0 else best() if auto else 0)
	chosen = -1
	# The others wait on; one that's waited through too many landings diverts to another airport.
	for c in cards:
		c.waited += 1
	cards = cards.filter(func(c: Dictionary) -> bool: return c.waited < _rules.divert)
	_fill()
	return card


## Fog: it rolls in now and then and holds every landing until it lifts.
class Fog:
	extends RefCounted
	## Seconds until the next fog (counting down while it's clear), or of fog left (while it's down).
	var timer: float
	var down := false
	## How thick it looks (0 clear, 1 thick), easing towards whether it's down.
	var level := 0.0
	var _rules: Dictionary
	var _rand: Callable

	func _init(rules: Dictionary, rand: Callable = randf) -> void:
		_rules = rules
		_rand = rand
		timer = rules.first

	## One step: true the moment it rolls in or lifts (see `down`).
	func update(dt: float) -> bool:
		level += ((1.0 if down else 0.0) - level) * (1.0 - exp(-dt / _rules.fade))
		timer -= dt
		if timer > 0.0:
			return false
		down = not down
		timer = _rules.seconds if down else _rules.every[0] + _rand.call() * (_rules.every[1] - _rules.every[0])
		return true
