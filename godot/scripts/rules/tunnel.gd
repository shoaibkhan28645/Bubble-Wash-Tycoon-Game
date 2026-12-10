class_name Tunnel
extends Station
## The automatic brush tunnel (the web game's src/systems/tunnel.ts): it runs itself on a conveyor, three cars in a
## line. Cars drive to the entrance, then the conveyor carries them through; the next car may enter once the one
## ahead is a third of the way in.

## Between the cars waiting for the tunnel, middle to middle.
const SLOT_GAP := 4.6

## Cars on the conveyor at once.
static var capacity: int = int(Data.station_def("tunnel").get("capacity", 1))

## Cars on the conveyor (or waiting at the exit), first in first.
var inside: Array[Car] = []
var entry: Vector2
var exit: Vector2


func _init(spot: Vector2, size_m: Vector2) -> void:
	super("tunnel", "tunnel", spot, size_m, Data.station_def("tunnel").padding)
	var inset := 1.6
	entry = Vector2(spot.x, spot.y - size_m.y / 2.0 + inset)
	exit = Vector2(spot.x, spot.y + size_m.y / 2.0 - inset)


## Room on the conveyor for another car.
func can_accept() -> bool:
	if inside.size() >= capacity:
		return false
	var last: Car = inside.back() if not inside.is_empty() else null
	return last == null or (last.state != Car.ENTERING and last.progress >= 1.0 / capacity)


func is_idle() -> bool:
	return can_accept()


## Never needs a worker.
func needs_work() -> bool:
	return false


## Where a waiting car parks before the entrance (room for a monster truck at the entrance).
func slot(index: int) -> Vector2:
	return Vector2(at.x, entry.y - SLOT_GAP * (index + 1))


## One frame of the conveyor: cars drive in, get a soap each, ride through by themselves and wait at the exit. The
## belt stops while the front car waits for the next station, or a car at the entrance has no soap. `on_*(car)`:
## moving, finished (out of the brushes), waiting (losing patience), done (ready to move on).
func run(dt: float, speed_level: float, supplies: Object, on_moving: Callable, on_finished: Callable, on_waiting: Callable, on_done: Callable) -> void:
	var blocked := not inside.is_empty() and inside[0].state == Car.DONE
	var seconds: float = def.get("seconds", 1.0) * Economy.level_factor(Data.upgrades.kinds.speed, speed_level)
	var stalled := false
	# Nobody rides up into the car ahead (it may be stopped, waiting for soap): they keep their spacing.
	var room := 1.0
	var spacing := 1.0 / capacity
	for car in inside.duplicate():
		if car.state == Car.ENTERING:
			car.update(dt, Data.tuning.cars.speed)
			if car.is_arrived():
				car.state = Car.WAITING
			continue
		if car.state == Car.DONE:
			on_done.call(car)
			continue
		if not car.supplied and not supply.is_empty() and supplies != null:
			car.supplied = supplies.take(self)
		if (not supply.is_empty() and not car.supplied) or blocked or car.progress >= room:
			stalled = stalled or not car.supplied
			on_waiting.call(car)
			room = maxf(0.0, car.progress - spacing)
			continue
		car.progress = minf(room, car.progress + dt / seconds)
		room = maxf(0.0, car.progress - spacing)
		car.clean = car.progress
		car.look_clean = car.clean
		place(car, car.progress)
		on_moving.call(car)
		if car.progress >= 1.0:
			on_finished.call(car)
	var last: Car = inside.back() if not inside.is_empty() else null
	show_progress(last != null, last.progress if last != null else 0.0, stalled)


## Puts a car on the conveyor at a given progress (0 = entrance, 1 = exit).
func place(car: Car, progress: float) -> void:
	car.position = Vector2(at.x, entry.y + (exit.y - entry.y) * progress)
