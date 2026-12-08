class_name Autopilot
extends RefCounted
## Plays the car wash the way the web game's play-test bot does: follows the tutorial's hand, and when it points
## nowhere, builds the pad on show once it's affordable, else picks up the fullest pile, else washes a waiting car.
## Walks round what's built (a path on the lot's grid). Used by the headless test, and in the game as a debug
## autopilot (`-- --autopilot`).

## Re-plan the way this often (cars move).
const REPLAN := 0.4

var _rules: RoadsideRules
var _path: Array[Vector2] = []
var _goal := Vector2.INF
var _replan := 0.0


func _init(rules: RoadsideRules) -> void:
	_rules = rules


## Where it's heading now.
func goal() -> Vector2:
	var r := _rules
	if not r.hint.is_empty():
		return r.hint.at
	if not r.pads.current.is_empty() and r.state.cash >= r.pads.owed():
		return r.pads.at
	var pile := r.cash.fullest_pile()
	if not pile.is_empty():
		return pile.at
	for bay in r.traffic.bays:
		if bay.customer != null and bay.customer.state == Car.WAITING:
			return bay.customer.position
	return r.layout.player_start


## The joystick this frame.
func move(dt: float) -> Vector2:
	var hero := _rules.hero.position
	var target := goal()
	_replan -= dt
	if _replan <= 0.0 or target.distance_to(_goal) > 0.5:
		_replan = REPLAN
		_goal = target
		var solid: Array[Rect2] = []
		solid.append_array(_rules.solids)
		solid.append_array(Data.fixed_solids(_rules.layout))
		# Round the cars, but not the one it's going to wash.
		for rect in _rules.car_rects:
			if not rect.grow(0.3).has_point(target):
				solid.append(rect)
		_path = NavGrid.new(_rules.walkable, solid, Data.tuning.player.radius).find_path(hero, target)
	while not _path.is_empty() and hero.distance_to(_path[0]) < 0.25:
		_path.pop_front()
	var next: Vector2 = _path[0] if not _path.is_empty() else target
	var d := next - hero
	if d.length() < 0.1:
		return Vector2.ZERO
	# Full speed, easing off for the last half metre.
	return d.normalized() * clampf(d.length() / 0.5, 0.3, 1.0)
