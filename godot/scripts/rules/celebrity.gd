class_name Celebrity
extends RefCounted
## A celebrity's visit (the web game's src/systems/vip.ts): a golden private jet lands at the VIP stand and its star wants
## three things: the red carpet rolled out to the jet, a fresh juice from the lounge's juice bar, and the limousine
## brought round to the kerb. Each granted tips the hero; all three, and the photographers have their picture and the
## tip's doubled. Patience runs out, and the star goes with what they got. Greeting them stays the hero's own job.

const WISHES := ["carpet", "juice", "limo"]

var granted: Array[String] = []
## Seconds of patience left.
var patience: float
## Every wish granted, or out of patience.
var done := false
var _rules: Dictionary
## What a tip's worth here (the VIP lounge's upgrade, the town's pay).
var _pay: float


func _init(rules: Dictionary, pay := 1.0) -> void:
	_rules = rules
	_pay = pay
	patience = rules.patience


func happy() -> bool:
	return granted.size() == WISHES.size()


## Grants a wish: the tip it earns (0 if it was granted already, or they're gone); with the last, the bonus too.
func grant(wish: String) -> float:
	if done or granted.has(wish):
		return 0.0
	granted.append(wish)
	var tip: float = _rules.tip * _pay
	if happy():
		tip += _rules.allBonus * _pay
		done = true
	return Geo.js_round(tip)


## One step: true the moment their patience runs out.
func update(dt: float) -> bool:
	if done:
		return false
	patience = maxf(0.0, patience - dt)
	done = patience <= 0.0
	return done
