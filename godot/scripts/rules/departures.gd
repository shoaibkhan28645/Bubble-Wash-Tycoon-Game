class_name Departures
extends RefCounted
## Cars on their way out: driving off along their route once they've paid, or (out of patience) honking and
## shrinking away in a puff of bubbles. Either way the car goes back to the pool at the end. The web game's
## src/systems/departures.ts.

const POOF_SECONDS := 0.6
const ANGRY_HEIGHT := 3.2

var _pool: CarPool
var _fx: Fx
## The car's mood bubble goes away with it.
var _hide_mood: Callable
var _cars: Array[Car] = []


func _init(pool: CarPool, fx: Fx, hide_mood: Callable) -> void:
	_pool = pool
	_fx = fx
	_hide_mood = hide_mood


## Already following its route out.
func drive_off(car: Car) -> void:
	car.off_map = true
	if not _cars.has(car):
		_cars.append(car)


func storm_off(car: Car) -> void:
	car.off_map = true
	car.state = Car.ANGRY
	car.timer = 0.0
	# (It drives no more: nothing owed to draw.)
	car.owed = 0.0
	if not _cars.has(car):
		_cars.append(car)
	_fx.sound("honk")
	_fx.floater("angry", Vector3(car.position.x, ANGRY_HEIGHT, car.position.y), "star")


func update(dt: float) -> void:
	for car: Car in _cars.duplicate():
		if car.state == Car.ANGRY:
			car.timer += dt
			var t := car.timer / POOF_SECONDS
			car.scale = maxf(0.01, 1.0 - t * t)
			if car.timer >= POOF_SECONDS:
				_fx.burst("bubble", Vector3(car.position.x, 0.6, car.position.y), 14, 3.0, 2.0)
				_release(car)
			continue
		car.update(dt, Data.tuning.cars.speed)
		if car.is_arrived():
			_release(car)


func _release(car: Car) -> void:
	_cars.erase(car)
	_hide_mood.call(car)
	_pool.release(car)
