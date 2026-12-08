extends Node3D
## The Roadside car wash, playable: the trial slice. The lot exported from the web game (scripts/export-godot-scene.cjs)
## with its sun, sky and fog; the hero walked with the floating joystick, the camera following; cars driving in to be
## washed, paying at the till, driving off; the cash piling up to be picked up; the pads to build the first bay, the
## cash register, the washer and the second bay. The rules (scripts/rules) play the game; this only draws it and plays
## its sounds.

const VIEW := "res://exported/roadside_start.json"
const LOT := "res://exported/roadside_start.glb"
## A building pops in (easeOutBack) over this long when it's built.
const REVEAL_SECONDS := 0.45
## The HUD's band at the top of the screen, kept clear of the hero (CSS px).
const TOP_INSET := 56.0
## The bays' sign board (art/blender/wash_bay.py, in the game's axes).
const SIGN_SIZE := Vector2(2.1, 0.56)
const SIGN_AT := Vector3(0, 3.55, -2.23)
const SIGN_BLUE := Color("#5bbcff")

@onready var camera: Camera3D = $Camera3D
@onready var sun: DirectionalLight3D = $Sun
@onready var world: WorldEnvironment = $WorldEnvironment
@onready var ui: CanvasLayer = $UI

var state := GameState.new()
var rules: RoadsideRules
var look: Look
var rig: CameraRig
var labels := WorldLabels.new()
var marks: Marks
var hud: Hud
var joystick := Joystick.new()
var sounds := Sounds.new()
var particles := Particles.new()
var pads_view: PadView
var cash_view: CashView
var hero: PersonView
## Each helper's drawing, and each car's: Helper -> PersonView; Car -> {"view": CarView, "serial": int}.
var _helpers := {}
var _cars := {}
## Buildings still popping in: [{"node": Node3D, "age": float}].
var _growing: Array[Dictionary] = []
var _autopilot: Autopilot = null
var _props: Node3D
var _bay: PackedScene = load("res://models/buildings/wash-bay.glb")
var _shot_dir := ""
var _shots: Array[float] = []
var _played := 0.0


func _ready() -> void:
	look = Look.new(get_viewport(), sun)
	var lot := (load(LOT) as PackedScene).instantiate()
	# Buildings are placed by the game as they're built.
	var baked := lot.find_child("building_bay1", true, false)
	if baked != null:
		baked.get_parent().remove_child(baked)
		baked.free()
	add_child(lot)
	look.prepare(lot)
	var view: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VIEW))
	look.light(view, world)
	_props = (load("res://models/buildings/props.glb") as PackedScene).instantiate()

	rules = RoadsideRules.new(state)
	hero = PersonView.new("tycoon", look)
	add_child(hero)
	cash_view = CashView.new(rules.cash)
	add_child(cash_view)
	add_child(particles)
	CarView.exhaust = func(at: Vector3, back: Vector3) -> void: particles.puff(at, back)
	ui.add_child(labels)
	pads_view = PadView.new(rules.pads, labels)
	add_child(pads_view)
	marks = Marks.new(labels, rules)
	ui.add_child(joystick)
	hud = Hud.new(state, look)
	ui.add_child(hud)
	joystick.blocked = hud.blocks
	hud.on_autopilot = func(on: bool) -> void:
		_autopilot = Autopilot.new(rules) if on else null
		joystick.reset()
	add_child(sounds)

	rig = CameraRig.new(camera)
	get_viewport().size_changed.connect(_refit)
	_refit()
	_show_built()
	rig.set_area(rules.camera_area)
	rig.snap(rules.hero.position)
	sounds.music("roadside")
	# For render checks: `godot -- --autopilot` plays itself from the start.
	if OS.get_cmdline_user_args().has("--autopilot"):
		_autopilot = Autopilot.new(rules)
	# And `-- --shots=dir:5,30,90` saves the screen at those seconds of play, then quits after the last.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			var spec := arg.trim_prefix("--shots=").split(":")
			_shot_dir = spec[0]
			for t in spec[1].split(","):
				_shots.append(float(t))


func _notification(what: int) -> void:
	# Back from the background: nobody's finger is down any more.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		joystick.reset()


func _refit() -> void:
	var screen := get_viewport().get_visible_rect().size
	rig.set_insets(0.0, TOP_INSET * UiTheme.PX, screen)
	rig.refit(screen)


func _process(delta: float) -> void:
	# A long stall (the app was in the background) doesn't fast-forward the lot.
	var dt := minf(delta, 0.1)
	look.tick(delta)
	var move := _autopilot.move(dt) if _autopilot != null else joystick.read()
	rules.step(dt, move)
	_show_built()
	_take_fx()
	var h := rules.hero
	hero.show_at(h.position, h.heading, h.ground_speed, h.scrubbing, Vector2(h.lean_forward, h.lean_side))
	_show_helpers()
	_show_cars(dt)
	pads_view.update(dt)
	cash_view.refresh()
	particles.step(dt)
	_grow(dt)
	marks.update(dt)
	rig.set_area(rules.camera_area)
	rig.update(dt, h.position)
	labels.place(camera)
	hud.update(delta, rules.slice_done)
	sounds.wash(dt, h.scrubbing)
	_played += dt
	if not _shots.is_empty() and _played >= _shots[0]:
		var t := _shots.pop_front() as float
		get_viewport().get_texture().get_image().save_png("%s/t%03d.png" % [_shot_dir, roundi(t)])
		if _shots.is_empty():
			get_tree().quit()


## Everything the rules asked to be seen and heard this frame.
func _take_fx() -> void:
	var fx := rules.fx
	for s in fx.sounds:
		sounds.play(s)
	for b in fx.bursts:
		particles.burst(b.kind, b.at, b.count, b.speed, b.spread)
	for f in fx.floaters:
		marks.floater(f.text, f.at, f.style)
	for f in fx.flights:
		particles.fly("bill", f.from, f.to, f.seconds)
	fx.clear()


func _show_helpers() -> void:
	for helper: StaffSystem.Helper in rules.staff.helpers:
		var view: PersonView = _helpers.get(helper)
		if view == null:
			var character: String = Data.characters.staff.get(helper.role, "male-f-staff")
			view = PersonView.new(character, look)
			add_child(view)
			_helpers[helper] = view
		var scrubbing := helper.working and helper.ground_speed < PersonView.STANDING
		view.show_at(helper.position, helper.heading, helper.ground_speed, scrubbing)


func _show_cars(dt: float) -> void:
	var seen := {}
	for car: Car in rules.pool.active:
		var entry: Dictionary = _cars.get(car, {})
		if entry.is_empty():
			var v := CarView.new()
			add_child(v)
			entry = {"view": v, "serial": -1}
			_cars[car] = entry
		var view: CarView = entry.view
		if entry.serial != car.serial:
			entry.serial = car.serial
			view.set_type(car.def, car.paint)
		view.show_car(car, dt)
		seen[car] = true
	# Cars back in the pool aren't drawn.
	for car in _cars:
		if not seen.has(car):
			(_cars[car].view as CarView).visible = false


## Shows the buildings the rules have built since last frame: popping in if just bought.
func _show_built() -> void:
	while not rules.built_queue.is_empty():
		var b: Dictionary = rules.built_queue.pop_front()
		var node := _building(b.id)
		var layout := rules.layout
		var at: Variant = layout.build_at.get(b.id, layout.pads.get(b.id))
		if node == null or at == null:
			continue
		node.position = Vector3(at.x, 0, at.y)
		add_child(node)
		look.prepare(node)
		if b.animate:
			node.scale = Vector3.ONE * 0.001
			_growing.append({"node": node, "age": 0.0})


func _grow(dt: float) -> void:
	for i in range(_growing.size() - 1, -1, -1):
		var g: Dictionary = _growing[i]
		g.age = minf(REVEAL_SECONDS, g.age + dt)
		(g.node as Node3D).scale = Vector3.ONE * _ease_out_back(g.age / REVEAL_SECONDS)
		if g.age >= REVEAL_SECONDS:
			_growing.remove_at(i)


static func _ease_out_back(t: float) -> float:
	var c := 1.9
	var u := t - 1.0
	return maxf(0.001, 1.0 + (c + 1.0) * u * u * u + c * u * u)


## The model a pad builds (none for staff).
func _building(id: String) -> Node3D:
	if id.begins_with("bay"):
		return _wash_bay("BAY %s" % id.substr(3))
	if id == "register":
		return _prop("prop_register")
	return null


func _prop(name: String) -> Node3D:
	var source := _props.find_child(name, false, false) as Node3D
	if source == null:
		return null
	var copy := source.duplicate() as Node3D
	copy.position = Vector3.ZERO
	return copy


## A hand-wash bay, with its name on the sign board.
func _wash_bay(label: String) -> Node3D:
	var group := Node3D.new()
	group.add_child(_bay.instantiate())
	var board := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = SIGN_SIZE
	board.mesh = quad
	var material := StandardMaterial3D.new()
	material.albedo_texture = _sign_texture()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	board.material_override = material
	board.position = SIGN_AT
	group.add_child(board)
	var text := Label3D.new()
	text.text = label
	text.font = UiTheme.body
	text.font_size = 96
	text.outline_size = 0
	text.modulate = Color.WHITE
	text.shaded = true
	text.pixel_size = SIGN_SIZE.y * 0.62 / 96.0
	text.position = SIGN_AT + Vector3((150.0 - 128.0) / 256.0 * SIGN_SIZE.x, 0.01, 0.01)
	text.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.add_child(text)
	return group


static var _sign: ImageTexture


## The sign board's face (src/render/models/kit.ts plate): a blue rounded board with a soap bubble on its left.
static func _sign_texture() -> ImageTexture:
	if _sign != null:
		return _sign
	var w := 512
	var h := roundi(w * SIGN_SIZE.y / SIGN_SIZE.x)
	var k := w / 256.0
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var radius := minf(22.0, h / k / 4.0) * k
	var bubble := Vector2(46 * k, h / 2.0)
	var ring := minf(22.0, h / k / 4.0) * k
	var dot := Vector2(39 * k, h / 2.0 - 7 * k)
	for y in h:
		for x in w:
			var p := Vector2(x + 0.5, y + 0.5)
			# The board: a rounded rectangle 4 px in from the edge.
			var q := (p - Vector2(w, h) / 2.0).abs() - (Vector2(w, h) / 2.0 - Vector2.ONE * (4 * k + radius))
			var d := Vector2(maxf(q.x, 0), maxf(q.y, 0)).length() + minf(maxf(q.x, q.y), 0.0) - radius
			var a := clampf(0.5 - d, 0.0, 1.0)
			var c := SIGN_BLUE
			# The bubble: a ring 6 px wide and a shine.
			var ring_a := clampf(3 * k + 0.5 - absf(p.distance_to(bubble) - ring), 0.0, 1.0) * 0.85
			var dot_a := clampf(6 * k + 0.5 - p.distance_to(dot), 0.0, 1.0) * 0.85
			c = c.lerp(Color.WHITE, maxf(ring_a, dot_a))
			img.set_pixel(x, y, Color(c, a))
	img.generate_mipmaps()
	_sign = ImageTexture.create_from_image(img)
	return _sign
