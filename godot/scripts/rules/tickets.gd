class_name Tickets
## Service tickets: what each car comes in for (a wash, fuel, a snack from the Mini-Mart while filling up), and the
## combo bonus for several in one visit. The web game's src/systems/tickets.ts.


## A new car's needs, picked by weight from the tickets the lot can serve now (no fuel before the first pump is
## built). Always at least a wash. `can_serve(need) -> bool`, `rand() -> float` in [0, 1).
static func roll_ticket(can_serve: Callable, rand: Callable, kinds: Array = Data.tuning.tickets.kinds) -> Array:
	var options := []
	var total := 0.0
	for kind in kinds:
		if kind.needs.all(func(need: String) -> bool: return can_serve.call(need)):
			options.append(kind)
			total += kind.weight
	var pick: float = rand.call() * total
	for kind in options:
		pick -= kind.weight
		if pick < 0.0:
			return kind.needs.duplicate()
	return ["wash"]


## Pay multiplier for serving this many needs in one visit (1 for a single need).
static func combo_multiplier(served: int, combo: Array = Data.tuning.tickets.combo) -> float:
	return combo[mini(served, combo.size() - 1)] if combo.size() > 0 else 1.0
