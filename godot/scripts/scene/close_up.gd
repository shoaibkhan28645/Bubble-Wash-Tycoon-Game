class_name CloseUp
extends Camera3D
## The shop's close-up (the web game's src/render/heroPreview.ts): a camera in front of what's being shown, slowly
## swinging from one side to the other. A person is framed from in front of them; a decoration from the game camera's
## side, all of it.

## How far it stands from a person, how high, and the height it looks at (metres).
const DISTANCE := 5.4
const EYE_HEIGHT := 2.1
const LOOK_HEIGHT := 1.2
## It swings this far either side of its subject's front (radians), once every this many seconds.
const SWING := 0.75
const SWING_SECONDS := 9.0
## The height of a person's chest, what it must be able to see (metres), and the room a person needs to stand in.
const CHEST := 1.0
const ROOM := 0.45
## Which way someone may face to be seen: towards the game's camera first.
const FACINGS := [0.0, 0.8, -0.8, PI / 2.0, -PI / 2.0, PI]

var _time := 0.0
var _spot := Vector3.ZERO
var _facing := 0.0
var _eye := EYE_HEIGHT
var _look := LOOK_HEIGHT
var _distance := DISTANCE
var _swing := SWING


func _init() -> void:
	fov = 30.0
	near = 0.3
	far = 120.0


## In front of a person standing at `at`, facing that way, swinging `swing` either side.
func on_person(at: Vector3, facing: float, swing := SWING) -> void:
	_spot = at
	_facing = facing
	_eye = EYE_HEIGHT
	_look = LOOK_HEIGHT
	_distance = DISTANCE
	_swing = swing
	aim(0.0)


## All of a decoration: a ball `radius` round `centre`; a string of flags (`low`) from lower down, so they face it.
func on_thing(centre: Vector3, radius: float, low := false) -> void:
	var r := maxf(1.2, radius)
	_spot = centre
	_facing = 0.0
	_eye = r * (0.5 if low else 2.2)
	_look = 0.0
	_distance = r * (2.4 if low else 2.0)
	_swing = SWING * 0.8
	aim(0.0)


## Its subject moved.
func follow(at: Vector3) -> void:
	_spot = at


func restart() -> void:
	_time = 0.0


func aim(dt: float) -> void:
	_time += dt
	var angle := _facing + sin(_time / SWING_SECONDS * TAU) * _swing
	look_at_from_position(_spot + Vector3(sin(angle) * _distance, _eye, cos(angle) * _distance), _spot + Vector3(0, _look, 0), Vector3.UP)


## Which way someone at `at` would best face to be in clear view through the whole swing (`first`: the way they face
## now, if that's clear), or null if no way is. `solid`: what stands on the ground there (footprints).
static func clear_facing(at: Vector2, solid: Array[Rect2], first: float) -> Variant:
	for facing: float in [first] + FACINGS:
		if is_clear(at, facing, solid):
			return facing
	return null


## Whether someone at `at`, facing that way, is in clear view through a swing `swing` either side.
static func is_clear(at: Vector2, facing: float, solid: Array[Rect2], swing := SWING) -> bool:
	return [0.0, -swing, swing].all(func(turn: float) -> bool: return _sees(at, facing + turn, solid))


static func _sees(at: Vector2, angle: float, solid: Array[Rect2]) -> bool:
	var to := at + Vector2(sin(angle), cos(angle)) * DISTANCE
	for r in solid:
		# (What the person themselves stands in the edge of doesn't count.)
		if r.has_point(to) or Geo.crosses(at.lerp(to, 0.12), to, r):
			return false
	return true


## Whether there's room for someone to stand at `at`.
static func has_room(at: Vector2, solid: Array[Rect2]) -> bool:
	return not solid.any(func(r: Rect2) -> bool: return r.grow(ROOM).has_point(at))
