class_name Carrier
extends RefCounted
## What someone carries on their back, stacked (the web game's src/systems/carry.ts Carrier, without the drawing):
## the hero's supplies, the runner's. The scene draws `stack`.

## Item types, bottom first ("soap", "towel", "wax"...).
var stack: Array[String] = []
## Seconds until the next item can be picked up or handed over.
var timer := 0.0
## () -> float: how fast they pick and pack (a farm's crops, eggs...).
var hand_speed: Callable = func() -> float: return 1.0
## () -> Vector2: where they are; () -> int: how much they can carry.
var _where: Callable
var _capacity: Callable


func _init(where: Callable, capacity: Callable) -> void:
	_where = where
	_capacity = capacity


func position() -> Vector2:
	return _where.call()


func capacity() -> int:
	return _capacity.call()


func full() -> bool:
	return stack.size() >= capacity()


func count(type: String) -> int:
	return stack.count(type)


func push(type: String) -> void:
	stack.append(type)


## Takes the top-most item of a type off the stack.
func remove(type: String) -> bool:
	var i := stack.rfind(type)
	if i < 0:
		return false
	stack.remove_at(i)
	return true


## Puts everything down at once (what the hero throws away): what there was, bottom first.
func clear() -> Array[String]:
	var gone := stack.duplicate()
	stack.clear()
	return gone


func update(dt: float) -> void:
	timer = maxf(0.0, timer - dt)
