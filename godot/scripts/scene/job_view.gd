class_name JobView
extends Node3D
## What a rush job looks like (the web game's src/render/jobView.ts): a glowing ring and beam of light where to go next
## with the job's icon over it, the things to pick up, what's picked up on the hero's back, the person waiting (and
## following once found), someone waiting at the other end, a dusty VIP car to polish; the chip under the cash bar with
## what, how long and what it pays, and an arrow at the screen's edge. A golden job glows brighter.

const THINGS := {
	"spill": [
		{"disc": [0.13, 0.26, 12], "color": "#6cc4ff", "at": Vector3(0, 0.13, 0)},
		{"disc": [0.05, 0.08, 12], "color": "#ffffff", "at": Vector3(0, 0.3, 0)}],
	# A paper bag with a burger on top.
	"snacks": [
		{"box": Vector3(0.3, 0.34, 0.2), "color": "#d9b27c", "at": Vector3(0, 0.17, 0)},
		{"box": Vector3(0.31, 0.04, 0.21), "color": "#ff5a5f", "at": Vector3(0, 0.26, 0)},
		{"disc": [0.13, 0.05, 12], "color": "#e0a050", "at": Vector3(0, 0.37, 0)},
		{"disc": [0.135, 0.03, 12], "color": "#7a4a2a", "at": Vector3(0, 0.41, 0)},
		{"disc": [0.13, 0.05, 12], "color": "#e8b060", "at": Vector3(0, 0.45, 0)}],
	# A wooden box tied with a red ribbon.
	"rush": [
		{"box": Vector3(0.5, 0.32, 0.4), "color": "#c08a55", "at": Vector3(0, 0.16, 0)},
		{"box": Vector3(0.52, 0.05, 0.42), "color": "#8f6036", "at": Vector3(0, 0.3, 0)},
		{"box": Vector3(0.08, 0.33, 0.42), "color": "#ff5a5f", "at": Vector3(0, 0.165, 0)},
		{"ball": [0.08, 6], "color": "#ff5a5f", "at": Vector3(0, 0.36, 0)}],
	# A bucket of water.
	"bucket": [
		{"disc": [0.17, 0.3, 12], "color": "#9aa4b0", "at": Vector3(0, 0.15, 0)},
		{"disc": [0.15, 0.02, 12], "color": "#4fb6f0", "at": Vector3(0, 0.29, 0)},
		{"box": Vector3(0.36, 0.02, 0.02), "color": "#6a7480", "at": Vector3(0, 0.42, 0)}],
	# A box of cuddly prizes.
	"prizes": [
		{"box": Vector3(0.48, 0.28, 0.36), "color": "#ff8fc8", "at": Vector3(0, 0.14, 0)},
		{"ball": [0.11, 8], "color": "#c8915a", "at": Vector3(-0.12, 0.34, 0)},
		{"ball": [0.1, 8], "color": "#7fd0ff", "at": Vector3(0.1, 0.33, 0.04)},
		{"ball": [0.09, 8], "color": "#ffe066", "at": Vector3(0, 0.35, -0.1)}],
	"toolbox": [
		{"box": Vector3(0.5, 0.24, 0.24), "color": "#e8453c", "at": Vector3(0, 0.12, 0)},
		{"box": Vector3(0.52, 0.04, 0.26), "color": "#b8322b", "at": Vector3(0, 0.25, 0)},
		{"box": Vector3(0.24, 0.1, 0.04), "color": "#444a55", "at": Vector3(0, 0.31, 0)},
		{"box": Vector3(0.06, 0.32, 0.06), "color": "#9aa4b0", "at": Vector3(0.34, 0.16, 0)}],
}
## Balloons in all sorts of colours, each on its string; and how high some things float.
const BALLOONS := ["#ff5a5f", "#ffd23a", "#4fc3f7", "#7ed957", "#c77dff"]
const FLOATS := {"balloon": 0.8}
## Things are drawn this much larger than life, on the ground and on the hero's back.
const THING_SCALE := 1.5
const HELD_SCALE := 1.4
## Seconds left that make the chip hurry (red, pulsing); seconds people stay, happy, once it's done.
const HURRY := 10.0
const LINGER := 2.4
const GOLD := Color("#ffc23a")
const BEAM := Color("#ffd24a")

static var _meshes := {}


## An animal following the hero (a calf): it bobs and rocks as it trots, and hops for joy.
class Critter:
	extends Node3D
	var _body: Node3D
	var _time := randf() * 10.0
	var _hop := 0.0

	func _init(body: Node3D) -> void:
		_body = body
		add_child(body)

	func show_at(at: Vector2, heading: float, speed: float) -> void:
		var dt := get_process_delta_time()
		_time += dt
		position = Vector3(at.x, 0, at.y)
		rotation.y = heading
		var trot := 1.0 if speed > 0.3 else 0.0
		_hop = maxf(0.0, _hop - dt)
		var jump := sin(_hop / 0.5 * PI) * 0.35 if _hop > 0.0 else 0.0
		_body.position.y = trot * absf(sin(_time * 10.0)) * 0.08 + jump
		_body.rotation.x = trot * sin(_time * 10.0) * 0.07

	func cheer() -> void:
		_hop = 0.5


var _rules: TownRules
var _town: TownView
var _labels: WorldLabels
var _marker := Node3D.new()
var _ring: MeshInstance3D
var _beam: MeshInstance3D
var _icon: Label
var _icon_pin: WorldLabels.Pin
var _chip := UiPill.new(UiTheme.SUN, 14, 11, 4)
var _arrow := EdgeArrow.new(Color("#ff8a3d"))
var _job: JobBoard.Job = null
## Things on the ground: [{"item" (the rules' dictionary), "node"}]; on the hero's back: [Node3D].
var _things: Array[Dictionary] = []
var _held: Array[Node3D] = []
var _car: CarView
## {"view": PersonView or Critter, "pin", "pill", "at": Vector2} or {}.
var _person := {}
var _waiting := {}
## Those done with, staying a moment: [{"node": Node3D, "pin" or null, "left": float}].
var _leaving: Array[Dictionary] = []
var _people := 0
var _time := 0.0


func _init(rules: TownRules, labels: WorldLabels, town: TownView) -> void:
	_rules = rules
	_labels = labels
	_town = town
	_ring = _glow_mesh(_ring_mesh(), Color(GOLD, 0.85))
	_ring.position.y = 0.12
	_beam = _glow_mesh(_beam_mesh(), Color(BEAM, 0.22))
	_marker.add_child(_ring)
	_marker.add_child(_beam)
	_marker.visible = false
	add_child(_marker)
	_icon = UiTheme.label("", 30, Color.WHITE)
	_icon_pin = labels.add(_icon, Vector3.ZERO)
	_icon_pin.shown = false
	_chip.visible = false


## The chip and the arrow go on the interface.
func add_to(ui: Node) -> void:
	ui.add_child(_arrow)
	ui.add_child(_chip)


## One frame. `hero`: the hero's drawing, `on_back`: metres up their back the job's things go (on top of the supplies);
## `top`: the band at the top taken by the HUD (screen units).
func update(dt: float, hero: PersonView, on_back: float, camera: Camera3D, scale_to_screen: Vector2, top: float) -> void:
	_time += dt
	_let_go(dt)
	var job := _rules.jobs.active()
	if job != _job:
		if _job != null:
			_end(_job.left > 0.0)
		_job = job
		if job != null:
			_begin(job)
	if job == null:
		_marker.visible = false
		_icon_pin.shown = false
		_chip.visible = false
		_arrow.point(dt, camera, scale_to_screen, null, top)
		return
	_pick_up(job, hero)
	var target: Variant = _rules.jobs.target(_rules.hero.position)
	_show_target(job, target)
	_show_things(job, on_back)
	_show_people(dt, job)
	_show_chip(job, top)
	_arrow.point(dt, camera, scale_to_screen, target, top)


## How far down the screen its chip reaches (screen units), or `top` when there's none.
func chip_bottom(top: float) -> float:
	return _chip.position.y + _chip.size.y if _chip.visible else top


## Puts the ring, the light and one of each thing under `node`, to be drawn once behind the loading screen.
func warm(node: Node3D) -> void:
	for mesh in [_ring_mesh(), _beam_mesh()]:
		node.add_child(_glow_mesh(mesh, Color(GOLD, 0.5)))
	for kind in THINGS:
		var thing := _thing(kind, Vector2.ZERO)
		thing.reparent(node, false)


func _begin(job: JobBoard.Job) -> void:
	var def := job.def
	var kind: String = def.get("thing", def.id)
	match def.pattern:
		"collect":
			for i in job.items.size():
				_things.append({"item": job.items[i], "node": _thing(kind, job.items[i].at, i)})
		"deliver":
			_things.append({"item": job.from, "node": _thing(kind, job.from.at)})
		"work":
			_things.append({"item": job.from, "node": _thing(kind, job.from.at) if THINGS.has(kind) else _vip(job.from)})
		"escort":
			var calf: bool = def.get("who", "") == "calf"
			_person = _someone(job.from.at, "🐮❓" if calf else "🤔", _town.job_thing("calf") if calf else null, def.get("who", "child") == "child")
	if not job.to.is_empty() and (def.pattern == "deliver" or def.pattern == "escort") and def.get("waiting", "adult") != "none":
		_waiting = _someone(job.to.at, "😟" if def.pattern == "escort" else "%s❓" % def.icon)
	_paint(_ring, Color(Color("#fff09a") if job.golden else GOLD, 0.85))
	_paint(_beam, Color(Color("#ffe680") if job.golden else BEAM, 0.34 if job.golden else 0.22))
	_chip.paint(Color("#ffe680") if job.golden else UiTheme.SUN, UiTheme.SUN_DEEP if job.golden else UiTheme.INK)


## What the hero has picked up goes from the ground onto their back.
func _pick_up(job: JobBoard.Job, hero: PersonView) -> void:
	if job.def.pattern == "work":
		return
	for i in range(_things.size() - 1, -1, -1):
		var item: Dictionary = _things[i].item
		var there: bool = job.carried == 0 if job.def.pattern == "deliver" else job.items.any(func(q: Dictionary) -> bool: return is_same(q, item))
		if there:
			continue
		var node: Node3D = _things[i].node
		_things.remove_at(i)
		remove_child(node)
		hero.add_child(node)
		node.scale = Vector3.ONE * HELD_SCALE
		node.rotation = Vector3(0, (_held.size() % 2) * 0.4, 0)
		if node is MeshInstance3D:
			(node as MeshInstance3D).material_override = Kit.toy_in_front
		_held.append(node)


func _show_target(job: JobBoard.Job, target: Variant) -> void:
	_marker.visible = target != null
	_icon_pin.shown = target != null
	if target == null:
		return
	_marker.position = Vector3(target.x, 0, target.y)
	# Somewhere to work: the ring goes round all of it (a car).
	var around := maxf(1.0, job.def.get("reach", 1.0)) if job.def.pattern == "work" else 1.0
	var pulse := around * (1.0 + sin(_time * 5.0) * 0.08)
	_ring.scale = Vector3(pulse, 1, pulse)
	_ring.rotation.y = _time * 0.8
	_beam.scale = Vector3(around, 1, around)
	_icon_pin.at = Vector3(target.x, 2.6 + sin(_time * 3.0) * 0.12, target.y)
	var words: String = "%s %d%%" % [job.def.icon, int(job.progress * 100.0)] if job.def.pattern == "work" and job.held > 0.0 else ("🌟" if job.golden else "") + String(job.def.icon)
	if _icon.text != words:
		_icon.text = words


## Things on the ground bob and turn so they catch the eye; a car being polished comes clean.
func _show_things(job: JobBoard.Job, on_back: float) -> void:
	if job.def.pattern == "work":
		if _car != null:
			_car.set_clean(_car_def.dirt, job.progress)
	else:
		for i in _things.size():
			var node: Node3D = _things[i].node
			var at: Vector2 = _things[i].item.at
			node.position = Vector3(at.x, FLOATS.get(job.def.get("thing", ""), 0.05) + absf(sin(_time * 3.0 + i)) * 0.12, at.y)
			node.rotation.y = _time * 1.5 + i
	for i in _held.size():
		_held[i].position = GoodsView.BACK + Vector3(0, on_back + i * 0.3 * HELD_SCALE, 0)


func _show_people(dt: float, job: JobBoard.Job) -> void:
	var hero := _rules.hero.position
	if not _person.is_empty() and job.person != null:
		var at: Vector2 = job.person
		var last: Vector2 = _person.at
		var way := at - last
		if way.length() > 1e-3:
			_person.heading = atan2(way.x, way.y)
		elif not job.following:
			_person.heading = atan2(hero.x - at.x, hero.y - at.y)
		_person.speed += ((way.length() / dt if dt > 0.0 else 0.0) - _person.speed) * minf(1.0, dt * 12.0)
		_person.at = at
		_person.view.show_at(at, _person.heading, _person.speed)
		_person.pin.at = Vector3(at.x, 2.1, at.y)
		if job.following:
			_person.pill.say("🐮" if job.def.get("who", "") == "calf" else "🙂")
	if not _waiting.is_empty():
		var look: Vector2 = job.person if job.person != null else hero
		var at: Vector2 = _waiting.at
		_waiting.view.show_at(at, atan2(look.x - at.x, look.y - at.y), 0.0)


## What, how long's left, what it pays; the streak, how many picked up, how far the work's got.
func _show_chip(job: JobBoard.Job, top: float) -> void:
	var count := ""
	if job.def.pattern == "collect":
		count = " %d/%d" % [job.carried, int(job.def.get("count", 1))]
	elif job.def.pattern == "work" and job.held > 0.0:
		count = " %d%%" % int(job.progress * 100.0)
	var bonus := " 🔥×%s" % str(job.multiplier) if _rules.jobs.streak > 0 and job.multiplier > 1.0 else ""
	_chip.say("%s %s%s · %s · +%s%s" % ["🌟" if job.golden else "⚡", Words.TEXT.get(job.def.title, job.def.title), count, Words.clock(job.left), Economy.format_cash(job.pay), bonus])
	var hurry := job.left <= HURRY
	if hurry:
		_chip.paint(Color("#ffd9d4"), Color("#d8362b"))
	_chip.visible = true
	_chip.size = _chip.get_combined_minimum_size()
	_chip.pivot_offset = _chip.size / 2.0
	_chip.scale = Vector2.ONE * (1.0 + 0.03 * (1.0 - cos(_time * TAU / 0.6)) if hurry else 1.0)
	# Under the goals bar: on the left with the phone upright (clear of the side buttons), in the middle on its side.
	var screen := _chip.get_parent_area_size()
	_chip.position = Vector2(UiTheme.clear_area(screen).position.x + 10.0 * UiTheme.PX if screen.y > screen.x else (screen.x - _chip.size.x) / 2.0, top + 6.0 * UiTheme.PX)


## It's done (everyone's happy, the car gleams, and they go after a moment), or it ran out (it all goes at once).
func _end(done: bool) -> void:
	for who in [_person, _waiting]:
		if who.is_empty():
			continue
		if done:
			who.pill.say("😊❤️")
			who.view.cheer()
		_leaving.append({"node": who.view, "pin": who.pin, "left": LINGER if done else 0.0, "at": who.at, "heading": who.view.rotation.y})
	_person = {}
	_waiting = {}
	for t in _things:
		if done and _car != null and t.node == _car:
			_car.set_clean(_car_def.dirt, 1.0)
			_leaving.append({"node": t.node, "pin": null, "left": LINGER})
		else:
			(t.node as Node3D).queue_free()
	_things.clear()
	_car = null
	for node in _held:
		node.queue_free()
	_held.clear()


func _let_go(dt: float) -> void:
	for i in range(_leaving.size() - 1, -1, -1):
		var gone := _leaving[i]
		gone.left -= dt
		if gone.left > 0.0:
			if gone.has("at"):
				gone.node.show_at(gone.at, gone.heading, 0.0)
			continue
		(gone.node as Node3D).queue_free()
		if gone.pin != null:
			_labels.remove(gone.pin)
		_leaving.remove_at(i)


func _thing(kind: String, at: Vector2, i := 0) -> Node3D:
	var model := _town.job_thing(kind)
	if model != null:
		model.position = Vector3(at.x, 0.05, at.y)
		add_child(model)
		return model
	var key := kind + str(i % BALLOONS.size()) if kind == "balloon" else kind
	if not _meshes.has(key):
		_meshes[key] = Kit.mesh(_balloon(BALLOONS[i % BALLOONS.size()]) if kind == "balloon" else THINGS.get(kind, THINGS.spill))
	var node := MeshInstance3D.new()
	node.mesh = _meshes[key]
	node.material_override = Kit.toy
	node.scale = Vector3.ONE * THING_SCALE
	node.position = Vector3(at.x, FLOATS.get(kind, 0.05), at.y)
	add_child(node)
	return node


static func _balloon(colour: String) -> Array:
	return [
		{"ball": [0.2, 10], "color": colour, "at": Vector3(0, 0.62, 0)},
		{"disc": [0.04, 0.06, 6], "color": colour, "at": Vector3(0, 0.41, 0)},
		{"disc": [0.006, 0.4, 3], "color": "#ffffff", "at": Vector3(0, 0.2, 0)}]


var _car_def := {}


## A dusty golden VIP car, parked, that comes clean as the hero polishes it.
func _vip(spot: Dictionary) -> Node3D:
	for def in Data.cars:
		if def.id == "vip":
			_car_def = def
	_car = CarView.new()
	_car.set_type(_car_def, 0)
	_car.set_clean(_car_def.dirt, 0.0)
	_car.position = Vector3(spot.at.x, 0, spot.at.y)
	_car.rotation.y = spot.get("face", 0.0)
	add_child(_car)
	return _car


func _someone(at: Vector2, mood: String, animal: Node3D = null, lost := false) -> Dictionary:
	var view: Node3D = Critter.new(animal) if animal != null else _town.job_person(_people, lost)
	_people += 1
	add_child(view)
	view.call("show_at", at, 0.0, 0.0)
	var pill := UiPill.new(Color.WHITE, 16, 7, 2)
	pill.say(mood)
	return {"view": view, "pill": pill, "pin": _labels.add(pill, Vector3(at.x, 2.1, at.y)), "at": at, "heading": 0.0, "speed": 0.0}


func _glow_mesh(mesh: Mesh, colour: Color) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	m.albedo_color = colour
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _paint(node: MeshInstance3D, colour: Color) -> void:
	(node.material_override as StandardMaterial3D).albedo_color = colour


## A flat ring, 0.75 to 1 m out.
static func _ring_mesh() -> ArrayMesh:
	return _band(40, func(a: Vector2, out: bool) -> Vector3: return Vector3(a.x, 0, a.y) * (1.0 if out else 0.75))


## An open cone of light, wider at the foot.
static func _beam_mesh() -> ArrayMesh:
	return _band(20, func(a: Vector2, up: bool) -> Vector3: return Vector3(a.x * 0.55, 3.2, a.y * 0.55) if up else Vector3(a.x * 0.75, 0, a.y * 0.75))


static func _band(sides: int, at: Callable) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in sides:
		var a := Vector2.from_angle(TAU * i / sides)
		var b := Vector2.from_angle(TAU * (i + 1) / sides)
		for v: Vector3 in [at.call(a, false), at.call(a, true), at.call(b, true), at.call(a, false), at.call(b, true), at.call(b, false)]:
			st.add_vertex(v)
	return st.commit()
