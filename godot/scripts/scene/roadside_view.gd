class_name RoadsideView
extends TownView
## Roadside, the car wash: its buildings, the cars driving in to be washed, the fuel hoses, the drivers and strollers on
## foot, the soap, towels and wax people carry and what's left of them on the shelf.

const ITEMS := {
	"soap": [
		{"disc": [0.13, 0.26, 12], "color": "#6cc4ff", "at": Vector3(0, 0.13, 0)},
		{"disc": [0.05, 0.08, 12], "color": "#ffffff", "at": Vector3(0, 0.3, 0)}],
	"towel": [
		{"box": Vector3(0.42, 0.12, 0.3), "color": "#ff8fc8", "at": Vector3(0, 0.06, 0)},
		{"box": Vector3(0.42, 0.04, 0.3), "color": "#ffffff", "at": Vector3(0, 0.13, 0)}],
	"wax": [
		{"disc": [0.17, 0.14, 14], "color": "#ffc94d", "at": Vector3(0, 0.07, 0)},
		{"disc": [0.12, 0.04, 14], "color": "#ffffff", "at": Vector3(0, 0.16, 0)}],
}
const ICONS := {"soap": "🧴", "towel": "🧺", "wax": "✨"}

var _rules: RoadsideRules
var _hoses: HosesView
var _visitors: VisitorsView
## Pad id -> BuildingView.
var _buildings := {}
## Each car's drawing: Car -> {"view": CarView, "serial": int}.
var _cars := {}
var _seen_models := {}
var _hidden := false
var _shelf_pin: WorldLabels.Pin
var _shelf: UiPill


func _init(rules: RoadsideRules) -> void:
	_rules = rules


func begin() -> void:
	CarView.exhaust = func(at: Vector3, back: Vector3) -> void: particles.puff(at, back)
	_hoses = HosesView.new(_rules.layout)
	_visitors = VisitorsView.new(_rules, look)
	add_child(_hoses)
	add_child(_visitors)


func _exit_tree() -> void:
	# Functions of this game kept by other scripts are let go: at the end of the program the scripts are freed in any
	# order, and one freed before a function of its own made Godot crash on closing.
	CarView.exhaust = Callable()
	Car.rules = null
	BuildingView.forget()


func prepare_land(land_model: Node3D) -> void:
	# Buildings are placed by the game as they're built.
	var baked := land_model.find_child("building_bay1", true, false)
	if baked != null:
		baked.get_parent().remove_child(baked)
		baked.free()


func track() -> String:
	return "roadside"


func items() -> Dictionary:
	return ITEMS


func build(id: String) -> Node3D:
	var layout := _rules.layout
	var at: Variant = layout.build_at.get(id, layout.pads.get(id))
	var node := BuildingView.make(id, layout)
	if node == null or at == null:
		return null
	node.position = Vector3(at.x, 0, at.y)
	add_child(node)
	_buildings[id] = node
	return node


func update(dt: float) -> void:
	_visitors.update(dt)
	_show_cars(dt)
	for id: String in _buildings:
		(_buildings[id] as BuildingView).update(dt, _busy(id))
	_hoses.update(_rules.traffic.forecourt.pumps)
	_show_shelf()


func rings() -> Array:
	return _rules.traffic.all()


func moods() -> Array:
	return _rules.traffic.moods.map(func(m: Dictionary) -> Dictionary:
		var car: Car = m.car
		var x: float = car.position.x + car.def.size[0] / 2.0 + 0.9 if m.beside else car.position.x
		return {"who": car, "left": car.patience / car.patience_max, "vip": car.vip, "at": Vector3(x, Marks.BUBBLE_HEIGHT, car.position.y)})


func warm(stage: Node3D, ahead: Vector3) -> void:
	CarView.prepare(Data.cars.map(func(def: Dictionary) -> String: return def.model))
	var x := -4.0
	for def in Data.cars:
		var car := CarView.new()
		car.set_type(def, 0)
		car.set_clean(def.dirt, 0.5)
		car.position = Vector3(x, 0, 0)
		x += 1.2
		stage.add_child(car)
	# A helper with a tool, and a building with everything a building can have: toy paint, glass, a sign.
	var person := PersonView.staff("washer", look)
	person.holding = true
	person.position = Vector3(0, 0, -2)
	stage.add_child(person)
	person.show_at(Vector2(ahead.x, ahead.z), 0.0, 0.0)
	var glass := BuildingView.make("garage", _rules.layout)
	glass.position = Vector3(0, -1, -4)
	stage.add_child(glass)


func read_ahead() -> void:
	BuildingView.read_ahead()


func about() -> String:
	return "%d cars" % _rules.pool.active.size()


func hide_for_test(people: bool, vehicles: bool) -> void:
	_visitors.visible = not people
	_hidden = vehicles


func _show_cars(dt: float) -> void:
	var seen := {}
	for car: Car in _rules.pool.active:
		var entry: Dictionary = _cars.get(car, {})
		if entry.is_empty():
			var v := CarView.new()
			add_child(v)
			entry = {"view": v, "serial": -1}
			_cars[car] = entry
		var view: CarView = entry.view
		if entry.serial != car.serial:
			entry.serial = car.serial
			if not _seen_models.has(car.def.model):
				_seen_models[car.def.model] = true
				TownScene.note("first %s" % car.def.model)
			view.set_type(car.def, car.paint)
		view.show_car(car, dt)
		if _hidden:
			view.visible = false
		seen[car] = true
	# Cars back in the pool aren't drawn.
	for car in _cars:
		if not seen.has(car):
			(_cars[car].view as CarView).visible = false


## Whether a car's being worked on at a building whose parts move (the dryer's fan, the wax pads, the tunnel's brushes).
func _busy(id: String) -> bool:
	match id:
		"tunnel":
			return _rules.traffic.tunnel_busy()
		"dryer", "wax":
			return _rules.traffic.busy(id)
	return false


## What's left on the shelf, over it.
func _show_shelf() -> void:
	var at: Variant = _rules.layout.pads.get("soap")
	if at == null or not _rules.state.unlocked.has("soap"):
		return
	if _shelf == null:
		_shelf = UiPill.new(Color.WHITE, 14, 9)
		_shelf_pin = labels.add(_shelf, Vector3(at.x, 2.5, at.y))
	var words := PackedStringArray()
	for kind in _rules.supplies.types():
		words.append("%s %d" % [ICONS[kind], int(_rules.supplies.on_shelf(kind))])
	_shelf_pin.shown = not words.is_empty()
	_shelf.say("  ".join(words))
