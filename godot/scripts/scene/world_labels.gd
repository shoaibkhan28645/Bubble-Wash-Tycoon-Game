class_name WorldLabels
extends Control
## Flat labels pinned to places in the 3D world (pad cards, progress rings, mood bubbles, the guide's words, floating
## "+15"s): the web game's src/ui/worldLabels.ts. They're drawn as interface, the same size on screen wherever they
## are, and moved each frame to where their spot is on screen.

## How a label sits on its spot: centred on it, or hanging below it (its top edge at the spot).
enum Anchor { CENTER, TOP, BOTTOM }


class Pin:
	extends RefCounted
	var control: Control
	var at: Vector3
	var anchor: int
	var shown := true
	## Moved this far on screen from its spot (screen units).
	var offset := Vector2.ZERO
	## Pushed back inside the screen's edges when its spot is near one; how far it was pushed this frame (across).
	var keep_on_screen := false
	var pushed := 0.0

	func _init(c: Control, spot: Vector3, how: int) -> void:
		control = c
		at = spot
		anchor = how


var _pins: Array[Pin] = []
## Drawn over all the others (the guide's hand and words: they must be readable at a stand with its stock label).
var _front: Array[Control] = []


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Pins a control to a spot in the world; returns its pin (move `at`, set `shown`).
func add(control: Control, at: Vector3, anchor := Anchor.CENTER) -> Pin:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(control)
	for front in _front:
		move_child(front, -1)
	var pin := Pin.new(control, at, anchor)
	_pins.append(pin)
	return pin


## Keeps a label in front of the others, those added later too.
func keep_in_front(pin: Pin) -> void:
	_front.append(pin.control)


## How many labels are pinned.
func count() -> int:
	return _pins.size()


func remove(pin: Pin) -> void:
	_pins.erase(pin)
	_front.erase(pin.control)
	pin.control.queue_free()


## Moves every label to where its spot is on screen (hidden behind the camera). `scale`: screen units per pixel of
## the camera's picture (it's drawn smaller than the screen).
func place(camera: Camera3D, scale := Vector2.ONE) -> void:
	for pin in _pins:
		var c := pin.control
		if not pin.shown or camera.is_position_behind(pin.at):
			c.visible = false
			continue
		c.visible = true
		var p := camera.unproject_position(pin.at) * scale + pin.offset
		var size := c.get_combined_minimum_size()
		c.size = size
		match pin.anchor:
			Anchor.TOP:
				c.position = Vector2(p.x - size.x / 2, p.y)
			Anchor.BOTTOM:
				c.position = Vector2(p.x - size.x / 2, p.y - size.y)
			_:
				c.position = p - size / 2
		if pin.keep_on_screen:
			var edge := 8.0 * UiTheme.PX
			var x := c.position.x
			c.position.x = clampf(x, edge, maxf(edge, self.size.x - size.x - edge))
			pin.pushed = c.position.x - x
