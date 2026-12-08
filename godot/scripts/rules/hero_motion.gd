class_name HeroMotion
extends RefCounted
## The hero the player steers, with a little momentum on the flat lot: the web game's src/systems/player.ts, without
## its model (the scene draws the hero from `position`, `heading`, `ground_speed` and the lean).

const TURN_RATE := 14.0
## How quickly the hero gets up to speed, and stops (per second): a little weight, still snappy.
const ACCELERATION := 12.0
const STOPPING := 16.0
## Body lean (radians) per m/s^2 of speeding up, and per (rad/s x m/s) of turning; and the most of each.
const LEAN_ACCEL := 0.012
const LEAN_TURN := 0.016
const MAX_LEAN_FORWARD := 0.12
const MAX_LEAN_SIDE := 0.15
## How quickly the measured ground speed follows the real one (per second), so the stride doesn't jitter.
const SPEED_SMOOTHING := 12.0

var position: Vector2
var heading := 0.0
var moving := false
## Metres a second really covered (after walls and cars), smoothed.
var ground_speed := 0.0
var lean_forward := 0.0
var lean_side := 0.0
## Set by the bays each frame while the hero is washing a car.
var scrubbing := false
var _tuning: Dictionary
var _velocity := Vector2.ZERO
## Walk-speed multiplier (perks; 1 = none).
var _speed_bonus: Callable


func _init(start: Vector2, tuning: Dictionary, speed_bonus: Callable = func() -> float: return 1.0) -> void:
	position = start
	_tuning = tuning
	_speed_bonus = speed_bonus


## Walking flat out (m/s), perks included.
func top_speed() -> float:
	return _tuning.speed * _speed_bonus.call()


## `move`: the joystick, length 0..1 (screen right = +x, screen down = +z).
func update(dt: float, move: Vector2, obstacles: Array[Rect2], bounds: Rect2) -> void:
	var strength := move.length()
	var top := top_speed()
	var k := minf(1.0, dt * (ACCELERATION if strength > 0.0 else STOPPING))
	_velocity += (move * top - _velocity) * k
	var from := position
	position += _velocity * dt
	var turned := 0.0
	if strength > 0.0:
		turned = Geo.turn(heading, Geo.heading(move)) * minf(1.0, dt * TURN_RATE)
		heading += turned
	var r: float = _tuning.radius
	for rect in obstacles:
		position = push_out(position, r, rect)
	position.x = clampf(position.x, bounds.position.x + r, bounds.end.x - r)
	position.y = clampf(position.y, bounds.position.y + r, bounds.end.y - r)
	# Walls and cars stop the hero for real: carry on only with what was actually moved.
	var before := ground_speed
	if dt > 0.0:
		_velocity = (position - from) / dt
		ground_speed += (_velocity.length() - ground_speed) * minf(1.0, dt * SPEED_SMOOTHING)
		var accel := (ground_speed - before) / dt
		lean_forward = clampf(accel * LEAN_ACCEL, -MAX_LEAN_FORWARD, MAX_LEAN_FORWARD)
		lean_side = clampf((-turned / dt) * ground_speed * LEAN_TURN, -MAX_LEAN_SIDE, MAX_LEAN_SIDE)
	moving = strength > 0.0 or ground_speed > 0.2


## Pushes a circle out of a rectangle.
static func push_out(p: Vector2, radius: float, rect: Rect2) -> Vector2:
	var c := Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y))
	var d := p - c
	var dist_sq := d.length_squared()
	if dist_sq >= radius * radius:
		return p
	if dist_sq > 1e-9:
		return c + d / sqrt(dist_sq) * radius
	# Centre is inside the rectangle: leave by the nearest side.
	var exits := [
		[p.x - rect.position.x, Vector2(rect.position.x - radius, p.y)],
		[rect.end.x - p.x, Vector2(rect.end.x + radius, p.y)],
		[p.y - rect.position.y, Vector2(p.x, rect.position.y - radius)],
		[rect.end.y - p.y, Vector2(p.x, rect.end.y + radius)],
	]
	var best: Array = exits[0]
	for e in exits:
		if e[0] < best[0]:
			best = e
	return best[1]
