class_name CameraRig
extends RefCounted
## Follows the hero at a fixed, close zoom, panning smoothly as they walk, and never drifts past the edge of what's
## built, so the lot stays framed. The web game's src/render/cameraRig.ts (and LotView's framing, src/core/view.ts):
## the same angles and zoom, so the hero and the buildings come out the same size on the same phone.

## How much of the town the screen shows, whatever its shape: as much as a square this many metres across.
const VIEW_METRES := 17.5
## Field of view up and down on a tall or square screen, and the widest across a wide one (degrees).
const FOV_TALL := 35.0
const MAX_FOV_ACROSS := 42.0
## How far the camera looks down (degrees): 50 on a tall screen, a little lower on a wide one.
const PITCH_TALL := 50.0
const PITCH_WIDE := 43.0
## From this aspect (width / height) a screen counts as wide.
const WIDE_ASPECT := 1.8
## How quickly the camera catches up with the hero (per second).
const FOLLOW := 4.0
## How quickly it moves in or out (per second).
const ZOOM_EASE := 1.8

var _camera: Camera3D
var _target := Vector3.ZERO
var _goal := Vector3.ZERO
## From the point the camera looks at towards the camera.
var _view_dir := Vector3(0, 1.2, 1).normalized()
var _distance := 30.0
## The angle and distance for the screen's shape (`framing`), and its shape.
var _frame := {"fov": FOV_TALL, "pitch": PITCH_TALL, "distance": 30.0}
var _aspect := 1.0
## How many times that distance it stands back now, and what it's easing to.
var _zoom := 1.0
var _zoom_goal := 1.0
## From the point the hero should be at to where the camera looks (the screen's usable middle).
var _offset := Vector3.ZERO
## How far the screen reaches on the ground from the hero, each way (top and left are negative).
var _reach := {"left": -5.0, "right": 5.0, "top": -6.0, "bottom": 6.0}
var _area := Rect2(-1, -1, 2, 2)
## Screen strips on the right and at the top kept clear for buttons and the HUD (normalised units).
var _inset_right := 0.0
var _inset_top := 0.0


func _init(camera: Camera3D) -> void:
	_camera = camera


## Where the view may go: the lot as built so far.
func set_area(area: Rect2) -> void:
	_area = area


## Keeps `pixels` on the right of a `width`-pixel screen and at the top of a `height`-pixel one clear of the lot.
func set_insets(right: float, top: float, screen: Vector2) -> void:
	_inset_right = 2.0 * right / maxf(1.0, screen.x)
	_inset_top = 2.0 * top / maxf(1.0, screen.y)


## Stands back `zoom` times as far as usual, easing there (or straight away).
func set_zoom(zoom: float, at_once := false) -> void:
	_zoom_goal = zoom
	if at_once and _zoom != zoom:
		_zoom = zoom
		_stand_back()


## The camera's angle and zoom for a screen of this shape (width / height): {"fov", "pitch", "distance"}.
static func framing(aspect: float) -> Dictionary:
	var wide := clampf((aspect - 1.0) / (WIDE_ASPECT - 1.0), 0.0, 1.0)
	var pitch := lerpf(PITCH_TALL, PITCH_WIDE, wide)
	var half_across := tan(deg_to_rad(MAX_FOV_ACROSS) / 2.0)
	var half_tall := tan(deg_to_rad(FOV_TALL) / 2.0)
	var half := minf(half_tall, half_across / aspect)
	var fov := rad_to_deg(2.0 * atan(half))
	# The view at the hero is 2 d tan(fov/2) high and `aspect` times that wide; its area is VIEW_METRES squared.
	var distance := VIEW_METRES / (2.0 * sqrt(aspect) * half)
	return {"fov": fov, "pitch": pitch, "distance": distance}


## After the screen's shape or the insets change: works out the angle and zoom for the screen.
func refit(screen: Vector2) -> void:
	_aspect = screen.x / maxf(1.0, screen.y)
	_frame = framing(_aspect)
	var down := deg_to_rad(_frame.pitch)
	_view_dir = Vector3(0, sin(down), cos(down))
	_camera.fov = _frame.fov
	_stand_back()


func _stand_back() -> void:
	_distance = _frame.distance * _zoom
	_measure(_frame.fov, _aspect)


## Puts the hero in the middle of the screen clear of the HUD and buttons, and works out where the edges of that part
## of the screen meet the ground.
func _measure(fov: float, aspect: float) -> void:
	var origin := _view_dir * _distance
	var forward := -_view_dir
	var right := Vector3.RIGHT
	var up := right.cross(forward)
	var t := tan(deg_to_rad(fov) / 2.0)
	var ground := func(x: float, y: float) -> Vector3:
		var dir := forward + right * x * t * aspect + up * y * t
		return origin + dir * (-origin.y / dir.y) if dir.y < -1e-6 else Vector3.ZERO
	var right_edge := 1.0 - _inset_right
	var top_edge := 1.0 - _inset_top
	var mid_x := (right_edge - 1.0) / 2.0
	var mid_y := (top_edge - 1.0) / 2.0
	var middle: Vector3 = ground.call(mid_x, mid_y)
	_offset = -middle
	_reach = {
		"top": (ground.call(mid_x, top_edge) as Vector3).z - middle.z,
		"bottom": (ground.call(mid_x, -1.0) as Vector3).z - middle.z,
		"left": (ground.call(-1.0, mid_y) as Vector3).x - middle.x,
		"right": (ground.call(right_edge, mid_y) as Vector3).x - middle.x,
	}


## Jumps straight to the hero (at the start, after a resize).
func snap(focus: Vector2) -> void:
	_aim(focus)
	_target = _goal
	_apply()


func update(dt: float, focus: Vector2) -> void:
	if absf(_zoom_goal - _zoom) > 0.003:
		_zoom += (_zoom_goal - _zoom) * (1.0 - exp(-dt * ZOOM_EASE))
		_stand_back()
	_aim(focus)
	_target = _target.lerp(_goal, 1.0 - exp(-dt * FOLLOW))
	_apply()


## A look at a place from `metres` away (test runs), at the usual angle.
func look_from(at: Vector2, metres: float) -> void:
	_camera.position = Vector3(at.x, 0, at.y) + _view_dir * metres
	_camera.far = metres * 3.0 + 50.0
	_camera.look_at(Vector3(at.x, 0, at.y), Vector3.UP)


## The hero in the middle, unless that would show past the built area's edge (an area smaller than the screen is
## centred).
func _aim(focus: Vector2) -> void:
	var clamp_to := func(value: float, low_edge: float, high_edge: float, near: float, far: float) -> float:
		var low := low_edge - near
		var high := high_edge - far
		return (low + high) / 2.0 if low > high else clampf(value, low, high)
	var x: float = clamp_to.call(focus.x, _area.position.x, _area.end.x, _reach.left, _reach.right)
	var z: float = clamp_to.call(focus.y, _area.position.y, _area.end.y, _reach.top, _reach.bottom)
	_goal = Vector3(x, 0, z) + _offset


func _apply() -> void:
	_camera.position = _target + _view_dir * _distance
	_camera.near = maxf(0.5, _distance * 0.3)
	_camera.far = _distance * 3.0 + 50.0
	_camera.look_at(_target, Vector3.UP)
