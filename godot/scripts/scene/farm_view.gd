class_name FarmView
extends TownView
## Willowbrook, the farm (the drawing half of the web game's src/core/farmGame.ts): the fields and orchard, the animals in
## their pens, the villagers at the counters, the vans, the tanker, the pickup and the feed truck, the windmill, what's
## always moving (weathervanes, the chapel bell, chimney smoke, ducks on the pond), and what's in store over each place
## that keeps something.

## The model each pad puts up (the fields, the pens' fences and animals, the vehicles and the staff are drawn apart).
const BUILDINGS := {
	"stand": "fm_stand", "well": "fm_well", "barn": "fm_barn", "gate": "fm_gate", "henhouse": "fm_henhouse",
	"feedstore": "fm_feedstore", "cowbarn": "fm_cowbarn", "bakery": "fm_bakery", "market": "fm_market",
}
## Their signs: words, board, how high and how far in front, width and height.
const SIGNS := {
	"stand": ["FRESH PRODUCE", "#3f7a5a", 2.75, 0.0, 2.05, 0.4],
	"gate": ["WILLOWBROOK FARM", "#3f7a5a", 2.9, 0.12, 4.9, 0.62],
	"cowbarn": ["WILLOWBROOK DAIRY", "#3f7a5a", 3.55, 2.33, 3.2, 0.5],
	"bakery": ["FARM BAKERY", "#3f7a5a", 2.75, 1.74, 3.4, 0.45],
	"market": ["FARMERS' MARKET", "#d8432f", 3.45, -1.85, 3.2, 0.5],
}
const CRATE := [
	{"box": Vector3(0.44, 0.16, 0.32), "color": "#c08a55", "at": Vector3(0, 0.08, 0)},
	{"box": Vector3(0.46, 0.04, 0.34), "color": "#8f6036", "at": Vector3(0, 0.15, 0)}]
const TRAY := {"box": Vector3(0.44, 0.08, 0.3), "color": "#c08a55", "at": Vector3(0, 0.04, 0)}

## Labels over the counters stand this high, over the rest a metre more (the market's roof is higher too).
const LABEL_Y := 3.4
const STALL_UP := 0.6
## The windmill's sails: where they turn, how fast (radians a second), and which way it faces.
const HUB := Vector3(0, 6.9, 1.75)
const SAILS_TURN := 0.6
const MILL_TURN := 0.35
## The bell rings for PI / RING_PACE seconds, now and then; the chimneys puff this often.
const RING_PACE := 1.05
const CHIMNEY_EVERY := 0.75
## A cow's moo: heard fully this near, and gone this much further.
const MOO_NEAR := 6.0
const MOO_FADE := 14.0
## Where the pickup's crates stand in its bed: two rows of three, two layers, as big as people carry them.
const BED := Vector3(0, 0.92, -0.85)
## How often the vans look at the brand's colour.
const PAINT_EVERY := 0.5


## A label over somewhere, white, or the colour that asks for something.
class Tag:
	var pin: WorldLabels.Pin
	var pill := UiPill.new(Color.WHITE, 14, 9)
	var asking := false

	func say(text: String, asks := false) -> void:
		pin.shown = text != ""
		if text == "":
			return
		pill.say(text)
		if asks != asking:
			asking = asks
			if asks:
				pill.paint(Color("#fff1d6"), Color("#c9521f"), Color("#b4521f"))
			else:
				pill.paint(Color.WHITE)


var _rules: FarmRules
var _crops: CropsView
var _pens: PensView
var _smoke := FarmSmoke.new()
## Driver -> FarmVehicle.
var _vehicles := {}
## The figures walking about: a visitor's `figure` -> PersonView.
var _villagers := {}
var _vanes: Array[Dictionary] = []
var _bells: Array[Dictionary] = []
var _chimneys: Array[Dictionary] = []
var _ducks: Array[Node3D] = []
var _sails: Node3D = null
var _board: Node3D = null
var _tags := {}
var _time := 0.0
var _hens_made := 0
var _paint := ""
var _paint_in := 0.0
var _hide_people := false
var _hide_vehicles := false


func _init(rules: FarmRules) -> void:
	_rules = rules


func begin() -> void:
	_crops = CropsView.new(_rules.crops)
	_pens = PensView.new(_rules.livestock, _rules.animals)
	_pens.on_moo = _moo
	for node: Node in [_crops, _pens, _smoke]:
		add_child(node)


func _exit_tree() -> void:
	FarmVehicle.let_go()
	JointedModel.forget()
	FarmModels.forget()


func prepare_land(land_model: Node3D) -> void:
	for m: MeshInstance3D in land_model.find_children("*", "MeshInstance3D", true, false):
		# Flat ground and what grows close to it throw no shadow worth drawing. (Godot writes ":" in a name as "_".)
		var name_ := String(m.name)
		if name_ in ["meadows", "road", "tracks"] or name_.contains("flat"):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if name_.contains("swaying"):
			m.material_override = CropsView.sway(CropsView.SWAY.apple)
	for node: Node3D in land_model.find_children("fm_duck*", "Node3D", true, false):
		if not node is MeshInstance3D and not String(node.name).contains("head"):
			_ducks.append(node)
	_watch(land_model)


func track() -> String:
	return "farm"


func reveal_seconds() -> float:
	return 0.6


func items() -> Dictionary:
	var crate := func(colours: Array, cobs := false) -> Array:
		var parts := CRATE.duplicate()
		for i in 3:
			var x := (i - 1) * 0.12
			if cobs:
				parts.append({"disc": [0.045, 0.28, 8], "color": colours[i], "at": Vector3(x, 0.2, 0), "turn": Vector3(PI / 2.0, 0, 0)})
			else:
				parts.append({"ball": [0.08, 8], "color": colours[i], "at": Vector3(x, 0.2, (i - 1) * 0.05)})
		return parts
	var eggs := [{"box": Vector3(0.42, 0.12, 0.28), "color": "#cdd8e4", "at": Vector3(0, 0.06, 0)}]
	for x: float in [-0.13, 0.0, 0.13]:
		for z: float in [-0.06, 0.06]:
			eggs.append({"ball": [0.055, 6], "color": "#fff8ec", "at": Vector3(x, 0.15, z)})
	var milk := [{"box": Vector3(0.42, 0.1, 0.3), "color": "#3a7fb0", "at": Vector3(0, 0.05, 0)}]
	for x: float in [-0.12, 0.12]:
		for z: float in [-0.07, 0.07]:
			milk.append({"disc": [0.055, 0.2, 8], "color": "#ffffff", "at": Vector3(x, 0.2, z)})
			milk.append({"disc": [0.035, 0.04, 8], "color": "#3a7fb0", "at": Vector3(x, 0.32, z)})
	return {
		"veg": crate.call(["#ff8a2a", "#9bd36a", "#ff4d3d"]),
		"corn": crate.call(["#ffd23f", "#ffd23f", "#ffd23f"], true),
		"apple": crate.call(["#e53b30", "#ff6a3d", "#e53b30"]),
		"eggs": eggs,
		"milk": milk,
		"bread": [
			TRAY,
			{"box": Vector3(0.2, 0.12, 0.26), "color": "#d9a35c", "at": Vector3(-0.12, 0.14, 0)},
			{"box": Vector3(0.2, 0.12, 0.26), "color": "#d9a35c", "at": Vector3(0.12, 0.14, 0)}],
		"pie": [
			{"disc": [0.2, 0.06, 14], "color": "#c9873e", "at": Vector3(0, 0.03, 0)},
			{"disc": [0.18, 0.06, 14], "color": "#e9b35c", "at": Vector3(0, 0.09, 0)},
			{"box": Vector3(0.24, 0.02, 0.04), "color": "#c9873e", "at": Vector3(0, 0.13, 0)}],
	}


func build(id: String) -> Node3D:
	var layout := _rules.layout
	var effects: Dictionary = Data.pad_by_id(id).get("effects", {})
	if effects.has("field"):
		_crops.add_field(id)
	if effects.has("pen"):
		var pen := _rules.livestock.pen(id)
		if pen != null:
			_pens.add_pen(pen, _place(id))
	if _rules.board_up and _board == null:
		_board = FarmModels.piece("fm_orders")
		var at := Geo.point(layout.raw.board)
		_board.position = Vector3(at.x, 0, at.y)
		add_child(_board)
	if id == "windmill":
		return _windmill(Geo.point(layout.raw.windmill))
	if not BUILDINGS.has(id):
		return null
	var node := FarmModels.piece(BUILDINGS[id])
	var at := _place(id)
	node.position = Vector3(at.x, 0, at.y)
	if SIGNS.has(id):
		var s: Array = SIGNS[id]
		var sign_ := Plate.make(s[0], s[4], s[5], Color(s[1]), false)
		sign_.position = Vector3(0, s[2], s[3])
		node.add_child(sign_)
	add_child(node)
	_watch(node)
	return node


func update(dt: float) -> void:
	_time += dt
	_crops.update(dt, _rules.now)
	_pens.update(dt, _rules.hero.position)
	_show_villagers()
	_show_vehicles(dt)
	_stir(dt)
	_smoke.update(dt)
	_show_stock()


func piles() -> Array:
	var bed := _rules.machines.bed
	var pickup: FarmVehicle = _vehicles.get(_rules.machines.pickup)
	if bed == null or pickup == null or bed.stack.is_empty():
		return []
	var at := pickup.body() * Transform3D(Basis.from_scale(Vector3.ONE * GoodsView.PILE_SCALE), BED)
	return [[bed.stack, at, _in_bed]]


static func _in_bed(i: int) -> Vector3:
	@warning_ignore("integer_division")
	return Vector3(((i % 2) - 0.5) * 0.46, (i / 6) * 0.27, (((i / 2) % 3) - 1) * 0.35)


func rings() -> Array:
	return _rules.walkups.counters


func job_thing(kind: String) -> Node3D:
	match kind:
		"hen":
			_hens_made += 1
			return JointedModel.new("fm_hen" if _hens_made % 2 == 1 else "fm_hen_brown", "round")
		"calf":
			var calf := JointedModel.new("fm_cow", "round")
			calf.scale = Vector3.ONE * 0.55
			return calf
	return null


func job_person(_i: int) -> PersonView:
	var villagers: Array = Data.characters.villagers
	return PersonView.new(villagers[1 + int(_rules.state.counts.get("jobs", 0)) % (villagers.size() - 1)], look)


func warm(stage: Node3D, ahead: Vector3) -> void:
	_crops.warm(stage)
	var hen := JointedModel.new("fm_hen", "round")
	hen.position = Vector3(-2, 0, 0)
	stage.add_child(hen)
	var person := PersonView.new(Data.characters.villagers[0], look, "bag")
	person.holding = true
	stage.add_child(person)
	person.show_at(Vector2(ahead.x, ahead.z), 0.0, 0.0)
	_smoke.puff(ahead, FarmSmoke.CHIMNEY)


func about() -> String:
	return "%d villagers, %d animals" % [_rules.walkups.visitors.size(), _pens.animals()]


func hide_for_test(people: bool, vehicles: bool) -> void:
	_hide_people = people
	_hide_vehicles = vehicles


# --- The parts ------------------------------------------------------------------------------------------------------


func _place(id: String) -> Vector2:
	return _rules.layout.build_at.get(id, _rules.layout.pads.get(id))


## The windmill in the west paddock, its sails turning about the hub at the front of its cap.
func _windmill(at: Vector2) -> Node3D:
	var mill := Node3D.new()
	mill.position = Vector3(at.x, -0.05, at.y)
	mill.rotation.y = MILL_TURN
	mill.add_child(FarmModels.piece("fm_windmill_fixed"))
	_sails = Node3D.new()
	_sails.position = HUB
	var sails := FarmModels.piece("fm_sails")
	sails.position = -HUB
	_sails.add_child(sails)
	mill.add_child(_sails)
	add_child(mill)
	return mill


func _show_villagers() -> void:
	var out := {}
	for v: WalkUps.Visitor in _rules.walkups.visitors:
		out[v.figure] = true
		var view: PersonView = _villagers.get(v.figure)
		if view == null:
			var villagers: Array = Data.characters.villagers
			view = PersonView.new(villagers[v.figure % villagers.size()], look, "bag")
			add_child(view)
			_villagers[v.figure] = view
		view.visible = not _hide_people
		view.holding = v.holding
		view.show_at(v.at, v.heading, v.ground_speed)
	for figure: int in _villagers:
		if not out.has(figure):
			(_villagers[figure] as PersonView).visible = false


func _show_vehicles(dt: float) -> void:
	_paint_in -= dt
	if _paint_in <= 0.0:
		_paint_in = PAINT_EVERY
		var colour: String = Wardrobe.brand_colours(_rules.state).get("vehicle", "")
		if colour != _paint:
			_paint = colour
			for driver: FarmTraffic.Driver in _vehicles:
				(_vehicles[driver] as FarmVehicle).paint(_paint)
	for fleet: VanFleet in [_rules.fleet, _rules.machines.fleet]:
		for v: VanFleet.Vehicle in fleet.vehicles:
			_vehicle(v.model, v.driver, dt)
	if _rules.machines.pickup != null:
		_vehicle("fm_pickup", _rules.machines.pickup, dt)


func _vehicle(model: String, driver: FarmTraffic.Driver, dt: float) -> void:
	var view: FarmVehicle = _vehicles.get(driver)
	if view == null:
		view = FarmVehicle.new(model, driver)
		view.on_puff = func(at: Vector3) -> void: _smoke.puff(at, FarmSmoke.EXHAUST)
		view.paint(_paint)
		add_child(view)
		_vehicles[driver] = view
	view.update(dt)
	if _hide_vehicles:
		view.visible = false


## Picks up what moves by itself in a building or the land: weathervanes, a bell, a chimney.
func _watch(model: Node3D) -> void:
	for node: Node3D in model.find_children("fm_*", "Node3D", true, false):
		var name_ := String(node.name)
		if name_.ends_with("_vane"):
			_vanes.append({"node": node, "phase": randf() * 20.0})
		elif name_.ends_with("_bell"):
			_bells.append({"node": node, "wait": 6.0 + randf() * 12.0, "ring": 0.0})
		elif name_.ends_with("_smoke"):
			_chimneys.append({"node": node, "wait": randf() * CHIMNEY_EVERY})


## What's always moving.
func _stir(dt: float) -> void:
	for vane in _vanes:
		# Swinging slowly round with the breeze, twitching in the gusts.
		(vane.node as Node3D).rotation.y = 0.6 + sin(_time * 0.23 + vane.phase) * 0.9 + sin(_time * 1.7 + vane.phase) * 0.1
	for bell in _bells:
		if bell.ring > 0.0:
			bell.ring = maxf(0.0, bell.ring - dt)
			# A few swings, building up and dying away.
			(bell.node as Node3D).rotation.x = sin(bell.ring * 6.0) * sin(bell.ring * RING_PACE) * 0.6
			if bell.ring == 0.0:
				bell.wait = 25.0 + randf() * 30.0
		else:
			bell.wait -= dt
			if bell.wait <= 0.0:
				bell.ring = PI / RING_PACE
	for chimney in _chimneys:
		chimney.wait -= dt
		if chimney.wait <= 0.0:
			chimney.wait = CHIMNEY_EVERY * (0.8 + randf() * 0.4)
			_smoke.puff((chimney.node as Node3D).global_position, FarmSmoke.CHIMNEY)
	if _sails != null:
		_sails.rotation.z += dt * SAILS_TURN
	# The ducks paddle round the pond, dipping their heads under now and then.
	var pond := Geo.rect_of(_rules.layout.raw.pond)
	for i in _ducks.size():
		var phase := i * 2.1
		var a := _time * 0.18 + phase
		var duck := _ducks[i]
		duck.position = Vector3(pond.get_center().x + cos(a) * pond.size.x * 0.28, 0.02 + sin(_time * 2.0 + i) * 0.02, pond.get_center().y + sin(a) * pond.size.y * 0.22)
		var dip := pow(maxf(0.0, sin(_time * 0.6 + phase * 3.0)), 10.0)
		duck.rotation = Vector3(dip * 0.25, -a + (PI if i % 2 == 1 else 0.0), 0)
		(duck.get_child(0) as Node3D).rotation.x = dip * 1.3


func _moo(at: Vector2) -> void:
	var away := at.distance_to(_rules.hero.position)
	var level := clampf(1.0 - (away - MOO_NEAR) / MOO_FADE, 0.0, 1.0)
	if level <= 0.0:
		return
	_rules.fx.floater("Moo!", Vector3(at.x, 2.4, at.y), "star")
	_rules.fx.sound("moo", level)


# --- What's in store ------------------------------------------------------------------------------------------------


func _tag(id: String, at: Vector2, up: float) -> Tag:
	if not _tags.has(id):
		var tag := Tag.new()
		tag.pin = labels.add(tag.pill, Vector3(at.x, up, at.y))
		_tags[id] = tag
	return _tags[id]


func _show_stock() -> void:
	var rules := _rules
	var layout := rules.layout
	for stand: WalkUps.Counter in rules.walkups.counters:
		var tag := _tag(stand.id, layout.pads[stand.id], LABEL_Y + (STALL_UP if stand.kind == "stall" else 0.0))
		if rules.stock.total(stand.id) == 0:
			tag.say("🧺 " + Words.t("standEmpty"), true)
			continue
		var words := PackedStringArray()
		for good: String in Data.good_ids:
			var n := rules.stock.stock(stand.id, good)
			if n > 0 or rules.made_goods().has(good):
				words.append("%s %d" % [Data.goods[good].icon, n])
		tag.say("%s  / %d" % [" ".join(words), rules.stock.capacity()])
	var up := LABEL_Y + 1.0
	var stored := rules.barn.total()
	if stored > 0 or _tags.has("barn"):
		_tag("barn", _place("barn"), up).say("🏚️ " + Words.t("barnStore", {"n": stored}) if stored > 0 else "")
	if rules.bakery.open:
		_tag("bakery", rules.bakery.table, up).say("🍞 %d  🥧 %d" % [rules.bakery.made("bread"), rules.bakery.made("pie")])
	var hens := rules.livestock.first("hens")
	if hens != null:
		_tag("eggs", layout.pads.henhouse, up).say("🥚 %d / %d" % [int(rules.livestock.made(hens)), int(Livestock.def("hens").cap)])
	var cows := rules.livestock.first("cows")
	if cows != null:
		_tag("milk", cows.table, up).say("🥛 %d / %d" % [int(rules.livestock.made(cows)), int(Livestock.def("cows").cap)])
	if rules.livestock.has_feeder():
		var fed := rules.livestock.fed()
		_tag("feed", layout.pads.feedstore, up).say("🌽 %d / %d" % [int(rules.livestock.feed()), int(Data.tuning.feed.cap)] if fed else "🐮 " + Words.t("feedEmpty"), not fed)
	# Over each van in the yard: what it's waiting for, or a nudge to pick an order.
	for van in rules.van_ids:
		var tag := _tag("van:" + van, Geo.point(layout.raw.vans[van].route[0]), up)
		var order := rules.deliveries.order_of(van)
		if not rules.deliveries.at_yard(van):
			tag.say("")
		elif not order.is_empty():
			tag.say("%s %d / %d" % [Data.goods[order.good].icon, int(order.loaded), int(order.qty)])
		else:
			tag.say("" if rules.auto_vans else "📋 " + Words.t("vanPick"), true)
