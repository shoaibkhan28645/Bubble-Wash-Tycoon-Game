class_name Parade
extends Node3D
## The festival weekend's parade (the web game's src/render/parade.ts): Starry the star leads a line of performers with
## balloons once round the park's main paths, then they're gone until the next one. The people are made the first time a
## parade sets off.

## Metres a second the parade walks, and the gap between performers (metres).
const SPEED := 1.5
const GAP := 1.5
const ROUTE := [Vector2(-19.5, -3.5), Vector2(16.5, -3.5), Vector2(16.5, 13.5), Vector2(-19.5, 13.5), Vector2(-19.5, -3.5)]

var _look: Look
var _walkers: Array[PersonView] = []
var _along := PackedFloat32Array([0.0])
## How far along the way the leader is (metres); below zero, there's none on.
var _s := -1.0


func _init(look: Look) -> void:
	_look = look
	for i in range(1, ROUTE.size()):
		_along.append(_along[i - 1] + (ROUTE[i] as Vector2).distance_to(ROUTE[i - 1]))


func on() -> bool:
	return _s >= 0.0


## Where the leader is, while it's on.
func lead() -> Vector2:
	return _at(_s)


func start() -> void:
	if on():
		return
	var visitors: Array = Data.characters.visitors
	while _walkers.size() < int(Data.tuning.park.festival.performers):
		var i := _walkers.size()
		var view := PersonView.new(visitors[i % visitors.size()], _look, "" if i == 0 else "balloon")
		if i == 0:
			dress_as_starry(view)
		view.holding = i > 0
		add_child(view)
		_walkers.append(view)
	_s = 0.0


## One frame. `seen(at)`: whether someone there is on the screen.
func update(dt: float, seen: Callable) -> void:
	if not on():
		return
	_s += SPEED * dt
	var any := false
	for i in _walkers.size():
		var d := _s - i * GAP
		var out := d >= 0.0 and d <= _along[-1]
		any = any or out
		var view := _walkers[i]
		var at := _at(d)
		view.rest(not out or not seen.call(at))
		if out:
			view.show_at(at, Geo.heading(_at(minf(_along[-1], d + 0.3)) - at) if d < _along[-1] - 0.01 else view.rotation.y, SPEED)
	if not any and _s > _along[-1]:
		_s = -1.0


static func _way(along: PackedFloat32Array, d: float) -> Vector2:
	for i in range(1, along.size()):
		if d <= along[i]:
			return (ROUTE[i - 1] as Vector2).lerp(ROUTE[i], (d - along[i - 1]) / maxf(1e-6, along[i] - along[i - 1]))
	return ROUTE[-1]


func _at(d: float) -> Vector2:
	return _way(_along, maxf(0.0, d))


## Puts Starry's star head and suit on someone (the mascot, or the parade's leader).
static func dress_as_starry(view: PersonView) -> void:
	# (The performer's own head is inside the costume's.)
	view.tuck_head()
	for part: Array in [["pk_mascot_head", Vector3(0, 1.42, 0.02), Vector3.ONE * 1.15], ["pk_mascot_suit", Vector3(0, 0.86, 0), Vector3(1.3, 1.35, 1.3)]]:
		var worn := MeshInstance3D.new()
		worn.mesh = TownModels.mesh("pk_mascot", part[0])
		worn.material_override = Kit.toy
		worn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		worn.position = part[1]
		worn.scale = part[2]
		view.add_child(worn)
