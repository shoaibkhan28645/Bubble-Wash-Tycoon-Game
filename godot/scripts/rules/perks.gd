class_name Perks
## The boutique's perks (the web game's src/systems/perks.ts): what the hero wears and the rank reached make things
## faster or pay more. The slice has no boutique and no ranks yet, so every perk is at its neutral value; the rules
## already ask for them where the web game does, so the boutique only has to fill these in.


## A perk's total in the town being played (0: none).
static func here(_state: GameState, _kind: String) -> float:
	return 0.0


## A multiplier from a perk in the town being played: 1 + its total.
static func boost_here(state: GameState, kind: String) -> float:
	return 1.0 + here(state, kind)
