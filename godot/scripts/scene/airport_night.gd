class_name AirportNight
extends Node3D
## Skyport after dark, once the runway lights are in (the web game's src/render/airportNight.ts): the runway's edge lights
## and the taxiway's blue ones haloed, pools of floodlight over the stands, the terminal's lamps over a warm wash on its
## floor, and a landing light blazing on every plane coming in or going out. As in the park (ParkNight), none of it is a
## real light: it's added on top, in two draw calls.

## The web game's halos are points: their size here is that times the tangent of half its camera's angle.
const HALO := 0.315
const EDGE := [1.5, Color("#fff1c4")]
const TAXI := [1.2, Color("#58c8ff")]
const GREEN := [1.4, Color("#5dff8a")]
const RED := [1.4, Color("#ff5a4a")]
const LANDING := [4.2, Color("#fff7d6")]
const LAMP := [2.4, Color("#ffe0a0")]
const FLOOD := Color("#ffcf8a")
## How strong the pools are (the shader's own pools are a park lamp's, brighter).
const FLOOD_STRENGTH := 0.45
const POOL_HEIGHT := 0.07
const STAND_POOL := 17.0
const HALL_POOL := 22.0
const LAMPS_UP := 2.7
const LAMPS_APART := 4.4
const EVERY := 6.0
const DARK_ENOUGH := 0.02
const MOST_LANDING := 8

var _still := MultiMeshInstance3D.new()
var _planes := MultiMeshInstance3D.new()
var _material := ShaderMaterial.new()
var _lights: Array[Array] = []
var _dirty := true
var _clock := 0.0
var _raw: Dictionary


func _init(raw: Dictionary) -> void:
	_raw = raw
	_material.shader = load("res://shaders/glow.gdshader")
	_material.render_priority = 1
	for node: MultiMeshInstance3D in [_still, _planes]:
		node.multimesh = ParkNight._squares()
		node.material_override = _material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# (All over the airfield: there's always some of it on the screen.)
		node.custom_aabb = AABB(Vector3(-190, 0, -90), Vector3(340, 60, 140))
		node.visible = false
		add_child(node)
	_planes.multimesh.instance_count = MOST_LANDING
	_edges(raw.runway)
	var x: float = raw.runway.minX + 3.0
	while x <= raw.runway.maxX - 3.0:
		_halo(Vector3(x, 0.28, raw.taxiway.z + raw.taxiway.half + 0.4), TAXI)
		x += EVERY
	var hall := Geo.rect_of(raw.hall)
	_pool(Vector2(hall.get_center().x, 8.5), HALL_POOL)
	add_room(hall)


func _halo(at: Vector3, light: Array, kind := ParkNight.BULB) -> void:
	_lights.append([Transform3D(Basis.from_scale(Vector3.ONE * light[0] * HALO), at), light[1], Color(kind, 0, 0, 0)])
	_dirty = true


func _pool(at: Vector2, across: float) -> void:
	_lights.append([Transform3D(Basis.from_scale(Vector3.ONE * across), Vector3(at.x, POOL_HEIGHT, at.y)), Color(FLOOD * FLOOD_STRENGTH, 1), Color(ParkNight.POOL, 0, 0, 0)])
	_dirty = true


## A runway's edge lights, green at its west end and red at its east.
func _edges(runway: Dictionary) -> void:
	var x: float = runway.minX + 3.0
	while x <= runway.maxX - 3.0:
		for side: float in [-1.0, 1.0]:
			_halo(Vector3(x, 0.3, runway.z + side * (runway.half + 0.5)), EDGE)
		x += EVERY
	for i in 7:
		var z: float = runway.z - runway.half + 0.8 + i * (2.0 * runway.half - 1.6) / 6.0
		_halo(Vector3(runway.minX + 1.2, 0.3, z), GREEN)
		_halo(Vector3(runway.maxX - 1.2, 0.3, z), RED)


## The second runway, and the taxiway round to it.
func add_runway() -> void:
	var runway: Dictionary = _raw.runway2
	_edges(runway)
	var taxi: float = _raw.taxiway.z
	var around: float = _raw.links.around
	var x := around
	while x <= _raw.runway.minX:
		_halo(Vector3(x, 0.28, taxi + 3.4), TAXI)
		x += EVERY
	var z: float = runway.z + runway.half + 3.0
	while z <= taxi - 3.0:
		for side: float in [-1.0, 1.0]:
			_halo(Vector3(around + side * 3.4, 0.28, z), TAXI)
		z += EVERY


## Floodlight over a stand.
func add_stand(at: Vector2) -> void:
	_pool(at, STAND_POOL)


## A room's lamps along both its long walls, and a warm wash on its floor.
func add_room(room: Rect2) -> void:
	var n := maxi(1, roundi(room.size.x / LAMPS_APART))
	for i in n + 1:
		for z: float in [room.position.y, room.end.y]:
			_halo(Vector3(room.position.x + i * room.size.x / n, LAMPS_UP, z), LAMP, ParkNight.LAMP)
	_pool(room.get_center(), maxf(room.size.x, room.size.y) * 0.9)


## One frame at `night` (0 by day, 1 at night); `planes`: where the landing lights shine.
func update(dt: float, night: float, planes: Array[Vector3]) -> void:
	_clock += dt
	var on := night > DARK_ENOUGH
	_still.visible = on
	_planes.visible = on and not planes.is_empty()
	if not on:
		return
	if _dirty:
		_fill()
	_material.set_shader_parameter("twinkle", 1.0 + 0.04 * sin(_clock * 6.0))
	var many := _planes.multimesh
	many.visible_instance_count = mini(MOST_LANDING, planes.size())
	for i in many.visible_instance_count:
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * LANDING[0] * HALO), planes[i] + Vector3(0, 0.6, 0)))
		many.set_instance_color(i, LANDING[1])
		many.set_instance_custom_data(i, Color(ParkNight.BULB, 0, 0, 0))


## Draws it all once behind the loading screen.
func warm() -> void:
	_fill()
	_still.visible = true


func _fill() -> void:
	_dirty = false
	var many := _still.multimesh
	many.instance_count = _lights.size()
	for i in _lights.size():
		many.set_instance_transform(i, _lights[i][0])
		many.set_instance_color(i, _lights[i][1])
		many.set_instance_custom_data(i, _lights[i][2])
