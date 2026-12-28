class_name Prizes
## The prize shelf (Starlight Fun Park): twelve plush toys to collect, shown in the gift shop. A ring-toss win now and then
## puts a new one on the shelf (the golden star is rare); every full set of four makes every ride ticket worth a little
## more, for good. Prizes come only from the visitors' play. The web game's src/systems/prizes.ts.

## The shelf, in order: a duck from the car wash, a cow from the farm, and the park's own; each with its picture and its
## colour on the gift shop's shelf.
const PLUSH: Array[Dictionary] = [
	{"id": "duck", "icon": "🦆", "color": "#ffd84a"},
	{"id": "cow", "icon": "🐮", "color": "#f4f1ea"},
	{"id": "star", "icon": "⭐", "color": "#ffb52e"},
	{"id": "rocket", "icon": "🚀", "color": "#ff5c5c"},
	{"id": "bear", "icon": "🧸", "color": "#b9824f"},
	{"id": "bunny", "icon": "🐰", "color": "#ffb3d1"},
	{"id": "cat", "icon": "🐱", "color": "#ff9a45"},
	{"id": "dog", "icon": "🐶", "color": "#d9b48a"},
	{"id": "unicorn", "icon": "🦄", "color": "#c9a7ff"},
	{"id": "frog", "icon": "🐸", "color": "#6fd36a"},
	{"id": "panda", "icon": "🐼", "color": "#3a3a44"},
	{"id": "golden", "icon": "🌟", "color": "#ffe066", "golden": true},
]


## The plush toys on the shelf so far.
static func shelf(state: GameState) -> Array[Dictionary]:
	return PLUSH.filter(func(p: Dictionary) -> bool: return state.flags.has("plush:" + p.id))


## The lasting bonus on ride tickets from the shelf: a share for every full set (0.05 a set of four).
static func shelf_bonus(found: int) -> float:
	var rules: Dictionary = Data.tuning.park.prizes
	return floorf(found / rules.setSize) * rules.setBonus


## A ring-toss win: now and then a plush for the shelf (the golden one only rarely). The plush if it's new to the shelf
## (and puts it there), or {}.
static func win(state: GameState, rand: Callable = randf) -> Dictionary:
	var rules: Dictionary = Data.tuning.park.prizes
	if rand.call() >= rules.chance:
		return {}
	var plain := PLUSH.size() - 1
	var plush: Dictionary = PLUSH[plain] if rand.call() < rules.goldenChance else PLUSH[floori(rand.call() * plain)]
	var flag: String = "plush:" + plush.id
	if state.flags.has(flag):
		return {}
	state.flags.append(flag)
	return plush
