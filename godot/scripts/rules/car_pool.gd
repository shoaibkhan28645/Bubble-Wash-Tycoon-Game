class_name CarPool
extends RefCounted
## Reuses car objects instead of making new ones (the web game's CarPool, src/systems/cars.ts). The scene gives each
## active car a model and takes it back when the car returns to the pool.

var _free: Array[Car] = []
## Every car out on the lot or the road now.
var active: Array[Car] = []


func acquire() -> Car:
	var car: Car = _free.pop_back() if not _free.is_empty() else Car.new()
	active.append(car)
	return car


func release(car: Car) -> void:
	car.visible = false
	active.erase(car)
	_free.append(car)
	if Car.rules != null:
		Car.rules.forget(car)
