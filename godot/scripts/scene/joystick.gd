class_name Joystick
extends Control
## The floating joystick: touch (or drag with the mouse) anywhere the interface isn't, and drag to walk; it appears
## under the finger. Arrow keys and WASD work too. The web game's src/systems/input.ts: the same 56 CSS px reach and
## dead zone. read() gives the move: length 0..1, screen right = +x, screen down = +z.

const RADIUS := 56.0
const DEAD_ZONE := 0.12
const KEYS := {
	KEY_W: Vector2(0, -1), KEY_UP: Vector2(0, -1),
	KEY_S: Vector2(0, 1), KEY_DOWN: Vector2(0, 1),
	KEY_A: Vector2(-1, 0), KEY_LEFT: Vector2(-1, 0),
	KEY_D: Vector2(1, 0), KEY_RIGHT: Vector2(1, 0),
}

## Ignores the finger while false (a menu is open).
var enabled := true
## Whether a touch at this screen point is on the interface (a button), not for walking.
var blocked: Callable = func(_at: Vector2) -> bool: return false
## The finger on it (-1 the mouse, -2 none), where it went down, and how far it's dragged (screen units).
var _pointer := -2
var _origin := Vector2.ZERO
var _drag := Vector2.ZERO
var _held := {}


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func read() -> Vector2:
	var keys := Vector2.ZERO
	for k in _held:
		keys += KEYS[k]
	if keys != Vector2.ZERO:
		return keys.normalized()
	if _pointer == -2:
		return Vector2.ZERO
	var length := _drag.length()
	var strength := minf(1.0, length / (RADIUS * UiTheme.PX))
	if strength < DEAD_ZONE or length == 0.0:
		return Vector2.ZERO
	return _drag / length * strength


## Lets go (a menu opened, the app went to the background).
func reset() -> void:
	_pointer = -2
	_drag = Vector2.ZERO
	_held.clear()
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := (event as InputEventKey).keycode
		if KEYS.has(key):
			if event.pressed and enabled:
				_held[key] = true
			else:
				_held.erase(key)
		return
	var id := -3
	var pos := Vector2.ZERO
	var pressed := false
	var moved := false
	if event is InputEventScreenTouch:
		id = event.index
		pos = event.position
		pressed = event.pressed
	elif event is InputEventScreenDrag:
		id = event.index
		pos = event.position
		moved = true
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT:
		id = -1
		pos = event.position
		pressed = event.pressed
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		id = -1
		pos = event.position
		moved = true
	else:
		return
	if moved:
		if id == _pointer:
			_drag = pos - _origin
			queue_redraw()
		return
	if pressed and _pointer == -2 and enabled and not blocked.call(pos):
		_pointer = id
		_origin = pos
		_drag = Vector2.ZERO
		queue_redraw()
	elif not pressed and id == _pointer:
		reset()


func _draw() -> void:
	if _pointer == -2:
		return
	var px := UiTheme.PX
	var r := RADIUS * px
	draw_circle(_origin, r, Color(1, 1, 1, 0.25))
	draw_arc(_origin, r - 1.5 * px, 0, TAU, 64, Color(1, 1, 1, 0.6), 3 * px, true)
	var knob := _drag.limit_length(r)
	draw_circle(_origin + knob + Vector2(0, 2 * px), 25 * px, Color(0, 0, 0, 0.1))
	draw_circle(_origin + knob, 24 * px, Color(1, 1, 1, 0.9))
