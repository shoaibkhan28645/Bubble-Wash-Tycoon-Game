class_name Litter
extends RefCounted
## Litter in the park: visitors who finish a snack drop the wrapper or the cup where they are, less often once there are
## bins. The hero picks litter up just by walking over it (like cash), and the janitor sweeps it up. A messy park makes
## visitors a little less patient, and a ride or a stall with litter lying about near it takes a little less. It never
## piles up past a few pieces. The web game's src/systems/litter.ts.

## What's lying about: [{"at": Vector2, "kind": 0..2 (a cup, a wrapper or a floss stick), "id": a number of its own}].
var pieces: Array[Dictionary] = []
var _rules: Dictionary = Data.tuning.park.litter
var _rand: Callable
var _made := 0


func _init(rand: Callable = randf) -> void:
	_rand = rand


## Someone finished a snack here: it lands as litter now and then (less often with bins), unless the park is already as
## messy as it gets. The piece, or {}.
func drop(at: Vector2, bins: bool) -> Dictionary:
	if pieces.size() >= _rules.max or _rand.call() >= (_rules.binChance if bins else _rules.chance):
		return {}
	var x: float = at.x + (_rand.call() - 0.5) * 0.5
	var z: float = at.y + (_rand.call() - 0.5) * 0.5
	_made += 1
	var piece := {"at": Vector2(x, z), "kind": floori(_rand.call() * 3.0), "id": _made}
	pieces.append(piece)
	return piece


## Pieces within `radius` of `at`, taken off the ground.
func pick_up(at: Vector2, radius: float) -> Array[Dictionary]:
	var near := pieces.filter(func(p: Dictionary) -> bool: return at.distance_to(p.at) <= radius)
	for piece: Dictionary in near:
		pieces.erase(piece)
	return near


## The piece nearest `at`, or {}.
func nearest(at: Vector2) -> Dictionary:
	var best := {}
	var d := INF
	for piece in pieces:
		var e := at.distance_to(piece.at)
		if e < d:
			best = piece
			d = e
	return best


## What a ride or a stall at `at` loses with litter lying about near it (a share of its takings, 0 when it's clean).
func mess_at(at: Vector2) -> float:
	var near := 0
	for piece in pieces:
		if at.distance_to(piece.at) <= _rules.near:
			near += 1
	return minf(_rules.payCap, near * _rules.payPerPiece)


## Less patience in a messy park: a little per piece.
func patience_penalty() -> float:
	return pieces.size() * _rules.patiencePerPiece
