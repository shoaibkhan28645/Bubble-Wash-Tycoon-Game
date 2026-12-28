class_name ParkView
extends TownView
## Starlight Fun Park (the drawing half of the web game's src/core/parkGame.ts): the rides with their riders, queue ropes
## and levers, the visitors, the stalls, the delivery truck and the buses, litter, the gift shop's plush toys, evenings
## with the park lit up and fireworks over the lake, the storm, the weekend's parade; and what's in stock or how full
## each ride is over each of them.

## The model each pad puts up (the rides are RideViews; staff, the bins and the park's lights are drawn apart).
const BUILDINGS := {
	"sign": "pk_sign", "busstop": "pk_busstop", "booth": "pk_booth", "cart": "pk_cart", "benches": "pk_benches",
	"ringtoss": "pk_ringtoss", "burger": "pk_burger", "shed": "pk_shed", "giftshop": "pk_giftshop", "fireworks": "pk_barge",
}
## Their signs: words, board, how high and how far in front, width and height.
const SIGNS := {
	"booth": ["TICKETS", "#ff5fa8", 3.22, 0.53, 2.25, 0.44],
	"cart": ["CANDY FLOSS", "#ff5fa8", 0.72, 0.49, 1.5, 0.28],
	"ringtoss": ["RING TOSS", "#2f80d1", 3.3, 0.3, 2.2, 0.4],
	"burger": ["BURGERS", "#e8423f", 3.3, 0.32, 2.35, 0.4],
	"sign": ["STARLIGHT\nFUN PARK", "#2f80d1", 5.1, 0.18, 4.1, 1.55],
	"giftshop": ["GIFTS", "#ff5fa8", 3.3, 0.34, 2.2, 0.4],
}
const GATE_SIGN := ["STARLIGHT", "#ff5fa8", 5.35, 0.3, 6.9, 0.92]
## What spins by itself, and how fast (radians a second).
const SPINNERS := {"pk_booth_star": 1.2, "pk_gate_star": 0.7, "pk_cart_bowl": 7.0, "pk_burger_burger": 0.8, "pk_sign_star": 0.9}
## The day's light, the evening's and the storm's (the web game's PARK_LOOK, PARK_EVENING and PARK_STORM).
const DAY := {"sky": Color("#bfe6ff"), "fog_near": 80.0, "fog_far": 190.0, "sky_light": Color("#f7fbff"), "ground_light": Color("#a4cf8c"), "ambient": 1.35, "sun": Color("#fff1d6"), "strength": 2.75}
const EVENING := {"sky": Color("#141c4f"), "fog_near": 70.0, "fog_far": 175.0, "sky_light": Color("#8094e6"), "ground_light": Color("#3a3176"), "ambient": 0.9, "sun": Color("#9aaaf5"), "strength": 0.55}
const STORM := {"sky": Color("#6f7c8c"), "fog_near": 45.0, "fog_far": 130.0, "sky_light": Color("#c9d2de"), "ground_light": Color("#5d6b62"), "ambient": 1.0, "sun": Color("#c6cfdb"), "strength": 0.9}
## The bulbs come on this much in a storm, by day.
const STORM_GLOW := 0.6
const CHILD_SCALE := 0.72
## The camera leans this far from the hero towards the ride whose lever they're at, within this reach.
const LEVER_FOCUS := 0.55
const LEVER_FOCUS_REACH := 1.4
## A ride's lever stands in a dashed square this big.
const LEVER_MARK := 1.1
## How high the labels stand: over a ride, over a stall, and over the shed and the gift shop.
const RIDE_LABEL_Y := 6.4
const STOCK_LABEL_Y := 3.9
const SHED_LABEL_Y := 4.7
## A visitor's wishes float this high over their feet (a grown-up's, a child's).
const WISH_Y := 2.3
const WISH_Y_CHILD := 1.75
const WHEEL_RADIUS := 0.45
## The plush toys on the gift shop's shelves, from the shop's middle: six across, two shelves up.
const SHELF_ACROSS := 6
const SHELF_X := -1.25
const SHELF_STEP := 0.5
const SHELF_Y := [1.515, 2.065]
const SHELF_Z := -1.0
## The music box on the carousel: heard fully this near, and gone this much further.
const MUSIC_NEAR := 4.0
const MUSIC_FADE := 18.0
## A cup, a wrapper, a candy floss stick.
const LITTER := [
	[
		{"disc": [0.07, 0.15, 10], "color": "#ffffff", "at": Vector3(0, 0.07, 0), "turn": Vector3(PI / 2.0 - 0.2, 0, 0)},
		{"disc": [0.072, 0.05, 10], "color": "#ff5c6c", "at": Vector3(0, 0.07, 0.03), "turn": Vector3(PI / 2.0 - 0.2, 0, 0)}],
	[
		{"box": Vector3(0.2, 0.03, 0.13), "color": "#ffd24a", "at": Vector3(0, 0.015, 0), "turn": Vector3(0, 0.4, 0)},
		{"box": Vector3(0.08, 0.04, 0.14), "color": "#ff8fc8", "at": Vector3(0.05, 0.02, 0), "turn": Vector3(0, 0.4, 0)}],
	[
		{"disc": [0.012, 0.26, 5], "color": "#ffffff", "at": Vector3(0, 0.012, 0), "turn": Vector3(0, 0, PI / 2.0)},
		{"ball": [0.05, 6], "color": "#ffb3d9", "at": Vector3(0.13, 0.04, 0)}],
]
const TEDDY := [
	{"ball": [0.12, 10], "color": "#ffffff"},
	{"ball": [0.09, 10], "color": "#ffffff", "at": Vector3(0, 0.17, 0.01)},
	{"ball": [0.035, 6], "color": "#ffffff", "at": Vector3(-0.065, 0.245, 0.01)},
	{"ball": [0.035, 6], "color": "#ffffff", "at": Vector3(0.065, 0.245, 0.01)}]
## The lightning: how white the sky goes, and when (seconds).
const FLASH := [[0.06, 0.55], [0.15, 0.1], [0.21, 0.4], [0.6, 0.0]]

var _rules: ParkRules
var _night: ParkNight
var _fireworks := Fireworks.new()
var _parade: Parade
## Ride id -> its RideView, SpotMark and sign ({"sign": RideSign, "pin"}).
var _rides := {}
var _levers := {}
var _signs := {}
## The figures walking about: a visitor's `figure` -> PersonView; and each one's place this frame.
var _people := {}
var _litter := {}
var _litter_meshes: Array[ArrayMesh] = []
## ParkVehicle -> JointedModel.
var _vehicles := {}
var _spinning: Array[Array] = []
## The signs that light up after dark.
var _plates: Array[Node3D] = []
var _barge: Node3D = null
var _plush: MultiMeshInstance3D = null
var _plush_shown := -1
var _tags := {}
## Visitor -> their wish bubble's {"pin", "pill"}.
var _wishes := {}
var _flash := ColorRect.new()
var _flash_in := 0.0
var _rocket_in := 0.0
var _confetti_in := 0.0
## The light last shown: how dark, and how much of a storm.
var _light := Vector2(-1, -1)
var _hide_people := false
var _hide_vehicles := false
## What the camera sees this frame: from the world to the camera, and how wide and tall it sees at a metre away.
var _to_camera := Transform3D.IDENTITY
var _wide := Vector2.ONE


func _init(rules: ParkRules) -> void:
	_rules = rules


func begin() -> void:
	_night = ParkNight.new(_rules.layout)
	_parade = Parade.new(look)
	for node: Node in [_night, _parade, _fireworks]:
		add_child(node)
	var lake := _place("fireworks")
	_fireworks.position = Vector3(lake.x, 0, lake.y)
	_fireworks.on_burst = func(at: Vector3) -> void:
		var heard := _rules.hearing(lake + Geo.flat(at), ParkRules.BANG_NEAR, ParkRules.BANG_FADE)
		_rules.fx.sound("firework", heard)
		if randf() < 0.18:
			_rules.fx.sound("ooh", heard)
	for parts: Array in LITTER:
		_litter_meshes.append(Kit.mesh(parts))
	# The lightning goes over the picture, under the interface.
	var over := CanvasLayer.new()
	over.layer = 0
	_flash.color = Color(1, 1, 1, 0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.visible = false
	over.add_child(_flash)
	add_child(over)


func _exit_tree() -> void:
	_glow(0.0, 0.0)
	JointedModel.forget()
	TownModels.forget()


func prepare_land(land_model: Node3D) -> void:
	for m: MeshInstance3D in land_model.find_children("*", "MeshInstance3D", true, false):
		# Flat ground and what grows close to it throw no shadow worth drawing. (Godot writes ":" in a name as "_".)
		var name_ := String(m.name)
		if name_ in ["lawn", "paving", "lake"] or name_.contains("flat"):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if name_ == "pk_lamp" or name_ == "pk_gate_mesh" or name_ == "pk_gate_star_mesh":
			m.material_override = Kit.evening
	var gate := land_model.find_child("pk_gate", true, false) as Node3D
	if gate == null:
		return
	# (The exported sign is a picture; ours lights up.)
	for child: Node in gate.get_children():
		if child is MeshInstance3D and child.name != &"pk_gate_mesh":
			child.queue_free()
	_put_sign(gate, GATE_SIGN)
	_watch(gate)


func track() -> String:
	return "park"


func reveal_seconds() -> float:
	return 0.6


## The park's supplies: a pink sack of sugar, a tray of buns, a box of prizes with a ribbon.
func items() -> Dictionary:
	var buns := [{"box": Vector3(0.44, 0.08, 0.32), "color": "#c08a55", "at": Vector3(0, 0.04, 0)}]
	for x: float in [-0.12, 0.12]:
		for z: float in [-0.07, 0.07]:
			buns.append({"ball": [0.075, 8], "color": "#e8a85a", "at": Vector3(x, 0.13, z)})
	return {
		"sugar": [
			{"box": Vector3(0.36, 0.22, 0.28), "color": "#ffb3d9", "at": Vector3(0, 0.11, 0)},
			{"box": Vector3(0.2, 0.06, 0.2), "color": "#ff8fc8", "at": Vector3(0, 0.25, 0)},
			{"box": Vector3(0.37, 0.04, 0.12), "color": "#ffffff", "at": Vector3(0, 0.12, 0)}],
		"buns": buns,
		"prizes": [
			{"box": Vector3(0.36, 0.26, 0.3), "color": "#5bbcff", "at": Vector3(0, 0.13, 0)},
			{"box": Vector3(0.38, 0.27, 0.06), "color": "#ffd24a", "at": Vector3(0, 0.13, 0)},
			{"box": Vector3(0.06, 0.27, 0.32), "color": "#ffd24a", "at": Vector3(0, 0.13, 0)},
			{"ball": [0.07, 6], "color": "#ffd24a", "at": Vector3(0, 0.29, 0)}],
	}


func build(id: String) -> Node3D:
	var effects: Dictionary = Data.pad_by_id(id).get("effects", {})
	if effects.get("bins", false):
		return _put_bins()
	var ride := _rules.crowd.ride(id)
	if ride != null:
		return _build_ride(ride)
	if not BUILDINGS.has(id):
		return null
	var node := TownModels.piece(BUILDINGS[id], Kit.evening)
	var at := _place(id)
	node.position = Vector3(at.x, 0, at.y)
	if SIGNS.has(id):
		_put_sign(node, SIGNS[id])
	add_child(node)
	_watch(node)
	if id == "fireworks":
		_barge = node
	if id == "giftshop":
		_plush = _shelves()
		node.add_child(_plush)
	return node


func update(dt: float) -> void:
	_look_through()
	_light_up(dt)
	for id: String in _rides:
		var view: RideView = _rides[id]
		view.update(dt, _on_screen(view))
		(_levers[id] as SpotMark).update(dt, _rules.hero.position.distance_to(view.ride.lever_at) <= ParkRules.LEVER_REACH)
	_show_visitors()
	_show_litter()
	for vehicle: ParkVehicle in [_rules.truck, _rules.bus, _rules.school_bus]:
		_show_vehicle(vehicle)
	for part in _spinning:
		(part[0] as Node3D).rotation.y += part[1] * dt
	if _barge != null:
		# It bobs on the water.
		var t := _rules.state.play_seconds
		_barge.position.y = 0.05 * sin(_rules.day_time * 1.4 + t * 0.9)
		_barge.rotation = Vector3(0.02 * sin(t * 0.8), 0, 0.025 * sin(t * 1.1))
	_night.update(dt, _rules.evening)
	_show_fireworks(dt)
	_show_parade(dt)
	_storm(dt)
	_listen()
	_show_plush()
	_show_signs(dt)
	_show_stock()
	_show_wishes()


func rings() -> Array:
	return _rules.crowd.counters


## A lost child with a balloon, or a grown-up (each job someone else).
func job_person(_i: int, child: bool) -> PersonView:
	var visitors: Array = Data.characters.visitors
	var n := int(_rules.state.counts.get("jobs", 0))
	var person := PersonView.new(visitors[(n if child else n + 3) % visitors.size()], look, "balloon" if child else "")
	if child:
		person.size = CHILD_SCALE
		person.holding = true
	return person


## The mascot's a star.
func dress(role: String, person: PersonView) -> void:
	if role == "mascot":
		Parade.dress_as_starry(person)


func focus(hero_at: Vector2) -> Vector2:
	for ride in _rules.crowd.rides:
		if hero_at.distance_to(ride.lever_at) <= LEVER_FOCUS_REACH:
			return hero_at.lerp(ride.at, LEVER_FOCUS)
	return hero_at


## The first of each sort of thing that comes later: a ride's moving parts, a visitor with a balloon, the park's lights
## and a firework.
func warm(stage: Node3D, ahead: Vector3) -> void:
	var cups := JointedModel.new("pk_teacups", "real")
	cups.position = Vector3(-3, 0, 0)
	stage.add_child(cups)
	var person := PersonView.new(Data.characters.visitors[0], look, "balloon")
	person.holding = true
	stage.add_child(person)
	person.show_at(Vector2(ahead.x, ahead.z), 0.0, 0.0)
	stage.add_child(SpotMark.new(1.0, Color.WHITE))
	_night.warm()
	_fireworks.warm()


func read_ahead() -> void:
	TownModels.read_ahead("pk")


func about() -> String:
	var out := 0
	for figure: int in _people:
		out += 1 if (_people[figure] as PersonView).visible else 0
	return "%d visitors (%d on the screen), %d rides" % [_rules.crowd.visitors.size(), out, _rides.size()]


func hide_for_test(people: bool, vehicles: bool) -> void:
	_hide_people = people
	_hide_vehicles = vehicles


# --- What's built ---------------------------------------------------------------------------------------------------


func _place(id: String) -> Vector2:
	return _rules.layout.build_at.get(id, _rules.layout.pads.get(id))


func _put_sign(on: Node3D, sign_: Array) -> void:
	var plate := Plate.make(sign_[0], sign_[4], sign_[5], Color(sign_[1]), false, true)
	plate.position = Vector3(0, sign_[2], sign_[3])
	on.add_child(plate)
	_plates.append(plate)
	Plate.shine(plate, maxf(0.0, _light.x))


## Picks up what spins by itself in a building.
func _watch(model: Node3D) -> void:
	for node: Node3D in model.find_children("pk_*", "Node3D", true, false):
		if SPINNERS.has(String(node.name)):
			_spinning.append([node, SPINNERS[String(node.name)]])


func _build_ride(ride: ParkRide) -> Node3D:
	var view := RideView.new(ride, _rules)
	add_child(view)
	_rides[ride.id] = view
	if view.sign_board != null:
		_plates.append(view.sign_board)
		Plate.shine(view.sign_board, maxf(0.0, _light.x))
	_night.add_ride(view)
	var mark := SpotMark.new(LEVER_MARK, UiTheme.SUN)
	mark.position = Vector3(ride.lever_at.x, 0, ride.lever_at.y)
	add_child(mark)
	_levers[ride.id] = mark
	var sign_ := RideSign.new()
	_signs[ride.id] = {"sign": sign_, "pin": labels.add(sign_, ParkRules.over_ride(ride, RIDE_LABEL_Y))}
	_put_ropes(ride.id)
	return view


## A ride's queue ropes: posts and a sagging rope from each point to the next.
func _put_ropes(id: String) -> void:
	var places: Array[Transform3D] = []
	for pair: Array in _rules.layout.raw.rides[id].get("ropes", []):
		var a := Geo.point(pair[0])
		var b := Geo.point(pair[1])
		var along := b - a
		var middle := (a + b) / 2.0
		places.append(Transform3D(Basis(Vector3.UP, -atan2(along.y, along.x)) * Basis.from_scale(Vector3(along.length() / 2.0, 1, 1)), Vector3(middle.x, 0, middle.y)))
	if not places.is_empty():
		_put_many("pk_rope", places)


func _put_bins() -> Node3D:
	var places: Array[Transform3D] = []
	for bin: Dictionary in _rules.layout.raw.bins:
		places.append(Transform3D(Basis.IDENTITY, Vector3(bin.x, 0, bin.z)))
	_put_many("pk_bin", places)
	return null


func _put_many(piece: String, places: Array[Transform3D]) -> void:
	var node := MeshInstance3D.new()
	node.mesh = TownModels.copies(piece, places)
	node.material_override = Kit.evening
	add_child(node)


## The gift shop's shelves: every plush toy won at the ring toss, in its own colour, lower shelf first.
func _shelves() -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = Kit.mesh(TEDDY)
	many.instance_count = SHELF_ACROSS * SHELF_Y.size()
	many.visible_instance_count = 0
	for i in many.instance_count:
		# Each one sits a little askew, the way toys do on a shelf.
		var turn := Basis.from_euler(Vector3(0, (i * 37 % 7) * 0.08 - 0.24, (i * 13 % 5) * 0.04 - 0.08), EULER_ORDER_XYZ)
		@warning_ignore("integer_division")
		many.set_instance_transform(i, Transform3D(turn, Vector3(SHELF_X + (i % SHELF_ACROSS) * SHELF_STEP, SHELF_Y[i / SHELF_ACROSS], SHELF_Z)))
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = Kit.toy
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plush_shown = -1
	return node


func _show_plush() -> void:
	if _plush == null:
		return
	var toys := Prizes.shelf(_rules.state)
	if toys.size() == _plush_shown:
		return
	_plush_shown = toys.size()
	for i in mini(toys.size(), _plush.multimesh.instance_count):
		_plush.multimesh.set_instance_color(i, Color(toys[i].color))
	_plush.multimesh.visible_instance_count = mini(toys.size(), _plush.multimesh.instance_count)


# --- What's on the screen -------------------------------------------------------------------------------------------


func _look_through() -> void:
	if camera == null:
		return
	_to_camera = camera.global_transform.affine_inverse()
	var tall := tan(deg_to_rad(camera.fov) / 2.0)
	var size := camera.get_viewport().get_visible_rect().size
	_wide = Vector2(tall * size.x / maxf(1.0, size.y), tall)


## Whether something `reach` metres round about `at` could show on the screen.
func sees(at: Vector3, reach: float) -> bool:
	if camera == null:
		return true
	var p := _to_camera * at
	return -p.z > -reach and absf(p.x) < -p.z * _wide.x + reach and absf(p.y) < -p.z * _wide.y + reach


## (A person's middle; they and their shadow within a metre and a half of it. The camera moves on a little after this.)
func _sees_person(at: Vector2, up := 0.0) -> bool:
	return sees(Vector3(at.x, up + 0.8, at.y), 1.8)


func _on_screen(view: RideView) -> bool:
	var box := view.reach()
	return sees(box.get_center(), box.size.length() / 2.0)


# --- People ---------------------------------------------------------------------------------------------------------


func _show_visitors() -> void:
	var out := {}
	for v: ParkCrowd.Visitor in _rules.crowd.visitors:
		out[v.figure] = true
		var view: PersonView = _people.get(v.figure)
		if view == null:
			var visitors: Array = Data.characters.visitors
			view = PersonView.new(visitors[v.figure % visitors.size()], look, "floss")
			add_child(view)
			view.waved = v.waves
			_people[v.figure] = view
		_show_visitor(v, view)
	for figure: int in _people:
		if not out.has(figure):
			(_people[figure] as PersonView).rest(true)


func _show_visitor(v: ParkCrowd.Visitor, view: PersonView) -> void:
	var ride_view: RideView = _rides.get(v.ride.id) if v.step == ParkCrowd.SEATED and v.ride != null else null
	if _hide_people or (ride_view != null and ride_view.hides_riders()):
		view.rest(true)
		return
	view.size = CHILD_SCALE if v.child else 1.0
	if ride_view != null:
		var seat := ride_view.seat(v.seat)
		if seat.origin.is_finite():
			view.rest(not sees(seat.origin, 1.8))
			view.ride_at(seat, ride_view.holds_on())
			return
	view.rest(not _sees_person(v.at, v.y))
	if v.bought != view.bought:
		view.bought = v.bought
		if ParkRules.STALL_GOODS.has(v.bought):
			view.hold_tool(ParkRules.STALL_GOODS[v.bought].tool)
	view.holding = v.holding
	view.seated = v.step == ParkCrowd.RESTING
	view.up = v.y
	if view.waved != v.waves:
		view.waved = v.waves
		view.cheer()
	view.show_at(v.at, v.heading, v.ground_speed)


func _show_parade(dt: float) -> void:
	if _rules.parade_due:
		_rules.parade_due = false
		_parade.start()
	_parade.update(dt, func(at: Vector2) -> bool: return not _hide_people and _sees_person(at))
	if not _parade.on():
		return
	_confetti_in -= dt
	if _confetti_in <= 0.0:
		_confetti_in = 1.2
		var at := _parade.lead()
		_rules.fx.burst("confetti", Vector3(at.x, 2.6, at.y), 10, 3.0, 0.6)
		if _rules.hearing(at) > 0.5:
			_rules.fx.sound("cheer", _rules.hearing(at) * 0.6)


# --- Things that come and go ----------------------------------------------------------------------------------------


func _show_litter() -> void:
	var out := {}
	for piece in _rules.litter.pieces:
		out[piece.id] = true
		if _litter.has(piece.id):
			continue
		var node := MeshInstance3D.new()
		node.mesh = _litter_meshes[int(piece.kind) % _litter_meshes.size()]
		node.material_override = Kit.toy
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.position = Vector3(piece.at.x, 0.03, piece.at.y)
		node.rotation.y = randf() * TAU
		add_child(node)
		_litter[piece.id] = node
	for id: int in _litter.keys():
		if not out.has(id):
			(_litter[id] as Node).queue_free()
			_litter.erase(id)


func _show_vehicle(vehicle: ParkVehicle) -> void:
	var view: JointedModel = _vehicles.get(vehicle)
	if not vehicle.busy or _hide_vehicles:
		if view != null:
			view.visible = false
		return
	if view == null:
		view = JointedModel.new(vehicle.model, "box")
		add_child(view)
		_vehicles[vehicle] = view
	view.visible = true
	view.position = Vector3(vehicle.at.x, 0, vehicle.at.y)
	view.rotation.y = vehicle.heading
	for i in 4:
		view.turn[view.joint("wheel%d" % i)] = Basis(Vector3.RIGHT, fmod(vehicle.rolled / WHEEL_RADIUS, TAU))
	view.pose()


func _show_fireworks(dt: float) -> void:
	if _rules.show_on:
		_rocket_in -= dt
		if _rocket_in <= 0.0:
			var every: Array = Data.tuning.park.fireworks.rocketSeconds
			_rocket_in = randf_range(every[0], every[1]) / (2.0 if _rules.festival else 1.0)
			_fireworks.launch(Vector3((randf() - 0.5) * 2.4, 1.2, (randf() - 0.5) * 1.6), 9.0 + randf() * 5.0)
	_fireworks.update(dt)


# --- The light ------------------------------------------------------------------------------------------------------


## The day's light turning to evening, and to a storm's.
func _light_up(_dt: float) -> void:
	var now := Vector2(_rules.evening, _rules.storm_mix)
	# (Small steps on the way are passed over; not the last one, to the full light of day or night.)
	var step := maxf(absf(now.x - _light.x), absf(now.y - _light.y))
	if step == 0.0 or (step < 0.002 and now.x > 0.0 and now.x < 1.0 and now.y > 0.0 and now.y < 1.0):
		return
	_light = now
	look.shift(_mixed(_mixed(DAY, EVENING, now.x), STORM, now.y))
	_glow(maxf(now.x, now.y * STORM_GLOW), now.x)
	for plate in _plates:
		Plate.shine(plate, now.x)


## How brightly the bulbs glow, and how dark the evening is, for every shader that lights something up.
static func _glow(night: float, evening: float) -> void:
	RenderingServer.global_shader_parameter_set("night", night)
	RenderingServer.global_shader_parameter_set("evening", evening)


static func _mixed(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	if t <= 0.0:
		return a
	var out := {}
	for key: String in a:
		if a[key] is Color:
			# (As light mixes, the way the web game does.)
			out[key] = (a[key] as Color).srgb_to_linear().lerp((b[key] as Color).srgb_to_linear(), t).linear_to_srgb()
		else:
			out[key] = lerpf(a[key], b[key], t)
	return out


## Rain round the hero, and now and then a flash of lightning.
func _storm(dt: float) -> void:
	if _rules.storm_mix <= 0.05:
		return
	if particles.visible:
		var h := _rules.hero.position
		for i in 3:
			particles.burst("water", Vector3(h.x + (randf() - 0.5) * 22.0, 7, h.y + (randf() - 0.5) * 18.0), 1, 0.4, 0.1)
	_flash_in -= dt
	if _flash_in <= 0.0 and _rules.storm_left > 0.0:
		var every: Array = Data.tuning.park.storm.flashSeconds
		_flash_in = randf_range(every[0], every[1])
		_flash.visible = true
		var flash := create_tween()
		var before := 0.0
		for step: Array in FLASH:
			flash.tween_property(_flash, "color:a", step[1], step[0] - before)
			before = step[0]
		flash.tween_callback(_flash.hide)


## The rain, and the carousel's music box as it turns.
func _listen() -> void:
	if sounds == null:
		return
	sounds.loop("rain", _rules.storm_mix if _rules.storm_mix > 0.05 else 0.0)
	var carousel := _rules.crowd.ride("carousel")
	sounds.loop("musicbox", _rules.hearing(carousel.at, MUSIC_NEAR, MUSIC_FADE) if carousel != null and carousel.phase == ParkRide.RUNNING else 0.0)


# --- The labels -----------------------------------------------------------------------------------------------------


func _show_signs(dt: float) -> void:
	for id: String in _signs:
		var ride: ParkRide = (_rides[id] as RideView).ride
		var pin: WorldLabels.Pin = _signs[id].pin
		pin.shown = sees(pin.at, 2.5)
		if not pin.shown:
			continue
		var full := ride.is_full() and ride.phase == ParkRide.LOADING and not ride.broken
		(_signs[id].sign as RideSign).show_as(_ride_says(ride), full, ride.broken, ride.wear, dt)


func _ride_says(ride: ParkRide) -> String:
	var icon := {"icon": ride.def.icon}
	var fixed := {"percent": roundi(ride.fixing * 100.0)}
	var text := ""
	if ride.paused:
		text = Words.t("rideStorm", icon)
	elif ride.broken:
		text = Words.t("rideFixing", fixed) if ride.fixing > 0.0 else Words.t("rideBroken" if _rules.state.unlocked.has("mechanic") else "rideBrokenFix")
	elif ride.servicing():
		text = Words.t("rideServicing", fixed)
	elif ride.phase == ParkRide.RUNNING:
		text = Words.t("rideRunning", icon)
	elif ride.is_full():
		text = Words.t("rideFull" if _rules.has_operator(ride) else "rideFullPull", icon)
	else:
		text = Words.t("rideLoading", {"icon": ride.def.icon, "seated": ride.seated(), "seats": ride.seats.size()})
	return text + " 🗑️" if _rules.litter.mess_at(ride.at) > 0.0 else text


func _tag(id: String, at: Vector2, up: float) -> StockTag:
	if not _tags.has(id):
		_tags[id] = StockTag.new(labels, Vector3(at.x, up, at.y))
	return _tags[id]


func _show_stock() -> void:
	var stores := _rules.park_supplies
	if stores.open:
		for stall in _rules.stalls():
			var item: String = ParkSupplies.STALL_SUPPLY[stall.kind]
			var left := stores.stock(stall.id)
			var says := "%s %d / %d" % [ParkRules.STALL_GOODS[stall.kind].icon, left, stores.capacity()] if left > 0 else Words.t("stallEmpty", {"icon": ParkRules.SUPPLY_ICONS[item]})
			_tag(stall.id, _place(stall.id), STOCK_LABEL_Y).say(says, left == 0)
		var kept := PackedStringArray()
		for item: String in ParkSupplies.ITEMS:
			kept.append("%s %d" % [ParkRules.SUPPLY_ICONS[item], stores.shed(item)])
		_tag("shed", _place("shed"), SHED_LABEL_Y).say("  ".join(kept))
	if _plush != null:
		_tag("shelf", _place("giftshop"), SHED_LABEL_Y).say(Words.t("prizeShelf", {"found": _plush_shown, "all": Prizes.PLUSH.size()}))


## What visitors want, over their heads for a moment once they've a ticket (the Visitor of the Day's all day).
func _show_wishes() -> void:
	var now := {}
	for bubble in _rules.bubbles:
		var v: ParkCrowd.Visitor = bubble.visitor
		now[v] = true
		if not _wishes.has(v):
			var made := UiPill.new(Color("#fff3c4") if v.vip else Color.WHITE, 15 if v.vip else 14, 6, 2)
			if v.vip:
				made.paint(Color("#fff3c4"), UiTheme.SUN_DEEP)
			_wishes[v] = {"pill": made, "pin": labels.add(made, Vector3.ZERO)}
		var pin: WorldLabels.Pin = _wishes[v].pin
		pin.at = Vector3(v.at.x, v.y + (WISH_Y_CHILD if v.child else WISH_Y), v.at.y)
		pin.shown = not (v.step == ParkCrowd.SEATED and v.ride != null and v.ride.def.get("inside", false)) and _sees_person(v.at, v.y)
		if not pin.shown:
			continue
		var icons := "".join(v.wishes.map(_rules.wish_icon))
		if v.vip:
			icons = "⭐" if v.wished == 0 else "⭐ " + (icons if icons != "" else "❤️")
		(_wishes[v].pill as UiPill).say(icons)
	for v: ParkCrowd.Visitor in _wishes.keys():
		if not now.has(v):
			labels.remove(_wishes[v].pin)
			_wishes.erase(v)
