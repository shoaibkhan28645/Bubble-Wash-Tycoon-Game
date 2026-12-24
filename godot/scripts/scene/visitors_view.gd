class_name VisitorsView
extends Node3D
## People on foot: drivers walking over to the Mini-Mart and back with a bag, drivers stretching their legs in the wash
## line, off to the vending machine for a can, and people out for a stroll, some of them sitting on a bench (the web
## game's src/core/shops.ts and src/core/streetLife.ts, and the drawing half of src/systems/waitingDrivers.ts). People
## who've gone are kept and used again.

var _rules: RoadsideRules
var _look: Look
## Who's out (a Mart.Shopper, a WaitingDrivers.Outing or a Pedestrians.Stroller) -> {"view": PersonView, "kind": String, "last": Vector2, "speed"}.
var _out := {}
## What each kind of person may carry; and spare people, and how many have been made, by kind.
const CARRIES := {"shopper": "bag", "driver": "soda", "stroller": "bag"}
var _spare := {"shopper": [], "driver": [], "stroller": []}
var _made := {"shopper": 0, "driver": 0, "stroller": 0}


func _init(rules: RoadsideRules, look: Look) -> void:
	_rules = rules
	_look = look


func update(dt: float) -> void:
	var seen := {}
	for s: Mart.Shopper in _rules.traffic.mart.shoppers:
		_show(dt, s, s.at, s.heading, s.holding, "shopper", seen)
	for o: WaitingDrivers.Outing in _rules.drivers.outings:
		_show(dt, o, o.at, o.heading, o.holding, "driver", seen)
	for p: Pedestrians.Stroller in _rules.strollers.strollers:
		_show(dt, p, p.at, p.heading, p.holding, "stroller", seen, p.sit_left > 0.0)
	for who in _out.keys():
		if not seen.has(who):
			var entry: Dictionary = _out[who]
			(entry.view as PersonView).visible = false
			_spare[entry.kind].append(entry.view)
			_out.erase(who)


func _show(dt: float, who: RefCounted, at: Vector2, heading: float, holding: bool, kind: String, seen: Dictionary, seated := false) -> void:
	seen[who] = true
	var entry: Dictionary = _out.get(who, {})
	if entry.is_empty():
		var view: PersonView = _spare[kind].pop_back()
		if view == null:
			var characters: Array = Data.tuning.streetLife.characters if kind == "stroller" else Data.characters.shoppers
			view = PersonView.new(characters[_made[kind] % characters.size()], _look, CARRIES[kind])
			_made[kind] += 1
			add_child(view)
		view.visible = true
		entry = {"view": view, "kind": kind, "last": at, "speed": 0.0}
		_out[who] = entry
	# How fast they really go, smoothed, picks the walk.
	var now: float = (at - entry.last).length() / dt if dt > 0.0 else 0.0
	entry.speed += (now - entry.speed) * minf(1.0, dt * 12.0)
	entry.last = at
	entry.view.holding = holding
	entry.view.seated = seated
	entry.view.show_at(at, heading, entry.speed)


## Everyone out and about (the phone test hides them).
func views() -> Array:
	return _out.values().map(func(e: Dictionary) -> PersonView: return e.view)


## The `i`-th customer: the shoppers' models in turn.
static func person(i: int, look: Look, tool := "") -> PersonView:
	var characters: Array = Data.characters.shoppers
	return PersonView.new(characters[i % characters.size()], look, tool)
