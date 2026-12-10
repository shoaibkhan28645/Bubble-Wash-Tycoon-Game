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

var state: GameState
## The save on the phone (user://save.json): read at start, written as the game goes.
var saves: SaveStore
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
var upgrade_spots: UpgradeSpots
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
var _seen_models := {}
var _stats_in := 5.0
var _scripts_ms := 0.0
var _frame_start := 0
var _cpu_ms := 0.0
var _gpu_ms := 0.0
var _frames := 0
var _slowest := 0.0
var _was_done := false
var _shot_dir := ""
var _shots: Array[float] = []
var _played := 0.0
var _was_on_board := false
## The 3D picture is drawn in here, smaller than the screen and smoothed, then stretched over the whole screen under
## the interface (which is drawn full size). Godot's own way of drawing 3D smaller (its resolution scale) leaked about
## 300 KB a frame together with smoothing on an Adreno 618 phone, until Android closed the game (found with the memory
## test); drawn this way, smoothing takes the path that didn't leak there (full size, smoothed).
var view3d := SubViewport.new()
var _test: PhoneTest = null
## The game's memory as the system counts it, read every few seconds for the log.
var probe := MemoryProbe.new()
var _test_label: Label
## Seconds the phone test's last line stays up once it's done.
var _test_shown := 0.0
## The rules' milliseconds this beat (see `_stats`).
var _rules_ms := 0.0
## The last step's milliseconds.
var _step_ms := 0.0
## What the crew earned while the game was closed, shown once the loading screen lifts ({} for nothing).
var _welcome := {}
## Wall-clock ms the game was put away (0: it's in front).
var _away_since := 0.0


func _ready() -> void:
	_make_view()
	look = Look.new(view3d, sun)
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

	# Runs from the command line that play themselves (render checks, the phone test), and `-- --fresh`, play a new
	# game and save nothing.
	var args := OS.get_cmdline_user_args()
	var test_run := args.has("--autopilot") or args.has("--phone-test") or args.has("--fresh")
	saves = SaveStore.new(not test_run)
	state = saves.state
	# When it was last saved: taken now, before the rules start (starting can save).
	var last_saved := state.saved_at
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
	upgrade_spots = UpgradeSpots.new(rules.upgrades, labels)
	add_child(upgrade_spots)
	marks = Marks.new(labels, rules)
	ui.add_child(joystick)
	hud = Hud.new(state, look)
	ui.add_child(hud)
	joystick.blocked = hud.blocks
	hud.on_autopilot = func(on: bool) -> void:
		_autopilot = Autopilot.new(rules) if on else null
		joystick.reset()
	hud.on_phone_test = _start_phone_test
	hud.on_card_closed = func() -> void: rules.story.close_news()
	hud.on_starter_picked = func(id: String) -> void: rules.pick_starter(id)
	hud.board_view = func() -> Dictionary: return {"slots": rules.state.contracts.slots, "now": WallClock.now_ms()}
	hud.on_claim = func(i: int) -> void: rules.claim_contract(i)
	hud.upgrades.on_buy = func(key: String) -> void: rules.upgrades.buy(key)
	hud.add_daily(DailyView.new(rules, rules.today, hud._safe_top))
	add_child(sounds)

	rig = CameraRig.new(camera)
	get_viewport().size_changed.connect(_refit)
	_refit()
	_show_built()
	rig.set_area(rules.camera_area)
	rig.snap(rules.hero.position)
	_session_start()
	_note("save: %s%s; %d pads built, cash %s, %.0f s played" % [saves.status, "" if saves.enabled else " (not saving)", state.unlocked.size(), Economy.format_cash(state.cash), state.play_seconds])
	# Offline earnings since the last save, banked straight away (and saved, so they're never paid twice).
	_welcome = Offline.collect(state, last_saved, WallClock.now_ms())
	if _welcome.cash > 0.0:
		_note("away %s: the crew made %s" % [Offline.format_away(_welcome.seconds), Economy.format_cash(_welcome.cash)])
		_save("offline earnings")
	probe.ask()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	RenderingServer.viewport_set_measure_render_time(view3d.get_viewport_rid(), true)
	look.adaptive.changed.connect(func() -> void: _note("picture: %s, %s" % [look.label("smoothing"), look.label("resolution")]))
	_warm_up()
	# For render checks: `godot -- --autopilot` plays itself from the start.
	if OS.get_cmdline_user_args().has("--autopilot"):
		_autopilot = Autopilot.new(rules)
	# And `-- --phone-test` runs the phone test from the start.
	if OS.get_cmdline_user_args().has("--phone-test"):
		hud.set_autopilot(true)
		_start_phone_test()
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
	# Closed or put away on purpose: not a crash (the app may be closed from the background without a word). Saved
	# now: Android may close a game in the background without another word.
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if saves != null:
			_away_since = WallClock.now_ms()
			_save("put away")
		_session_mark("closed")
		_note("put away")
	if what == NOTIFICATION_APPLICATION_RESUMED:
		_session_mark("running")
		_note("back")
		# A long time away counts as time away (the game stayed open in the background, so nothing else paid it).
		if _away_since > 0.0 and WallClock.now_ms() - _away_since >= Data.tuning.offline.resumeAwaySeconds * 1000.0:
			var earned := Offline.collect(state, _away_since, WallClock.now_ms())
			if earned.cash > 0.0:
				_note("away %s: the crew made %s" % [Offline.format_away(earned.seconds), Economy.format_cash(earned.cash)])
				_save("offline earnings")
				hud.welcome_back(earned)
		_away_since = 0.0


## Saves now, noting it in the log (with how long it took, and anything that went wrong).
func _save(why: String) -> void:
	if not saves.enabled:
		saves.save_now()
		return
	if saves.save_now():
		_note("saved (%s): %.1f ms" % [why, saves.last_ms])
	else:
		_note("SAVE FAILED (%s): %s" % [why, saves.error])


## The first frames draw, once, everything the game will show later (each car model muddy and foamy, the helpers,
## every kind of particle, a stack of cash, a bay's sign, the floating texts, rings and mood bubbles, the panels),
## behind the loading screen: on a phone, the first time something is drawn its shaders are compiled and its glyphs
## drawn, which stalls that frame, so it's done here rather than in the middle of play.
const WARM_FRAMES := 15
## Frames (counting down) the camera spends panning over the whole lot during the warm-up, a stop each, so every bit
## of scenery it will later show (the far side opens with the second bay) is drawn once now.
const OVERVIEW_FRAMES := [12, 11, 10, 9, 8, 7, 6, 5, 4]
var _warm_left := 0
var _warm: Node3D
var _warm_pins: Array[WorldLabels.Pin] = []
var _loading: ColorRect


func _warm_up() -> void:
	var models := []
	for def in Data.cars:
		models.append(def.model)
	CarView.prepare(models)
	_loading = ColorRect.new()
	_loading.color = Color(world.environment.background_color)
	_loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	var words := UiTheme.label("Loading...", 22, UiTheme.NAVY)
	words.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading.add_child(words)
	ui.add_child(_loading)
	# Everything goes just in front of the camera, where it's surely drawn.
	var ahead := camera.global_position - camera.global_basis.z * 9.0
	_warm = Node3D.new()
	_warm.position = ahead
	add_child(_warm)
	var x := -4.0
	for def in Data.cars:
		var car := CarView.new()
		car.set_type(def, 0)
		car.set_clean(def.dirt, 0.5)
		car.position = Vector3(x, 0, 0)
		x += 1.2
		_warm.add_child(car)
	# The helpers the slice's pads hire (their models are kept once read).
	for id in RoadsideRules.SLICE_PADS:
		if Data.characters.staff.has(id):
			var person := PersonView.new(Data.characters.staff[id], look)
			person.position = Vector3(0, 0, -2)
			_warm.add_child(person)
	var bay := _wash_bay("BAY 0123456789")
	bay.position = Vector3(0, -1, -4)
	_warm.add_child(bay)
	var register := _prop("prop_register")
	if register != null:
		register.position = Vector3(2, 0, -2)
		_warm.add_child(register)
	var stack := MultiMeshInstance3D.new()
	stack.multimesh = MultiMesh.new()
	stack.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	stack.multimesh.mesh = CashView.bundle()
	stack.multimesh.instance_count = 1
	stack.material_override = Kit.toy
	_warm.add_child(stack)
	var blobs := [BlobShadow.make(1, 1, false), BlobShadow.make(1, 1, true)]
	for b in blobs:
		_warm.add_child(b)
	for kind in Particles.GRAVITY:
		if kind == "bill":
			particles.fly("bill", ahead, ahead + Vector3(1, 0, 0), 0.5)
		else:
			particles.burst(kind, ahead, 1, 0.5, 0.1)
	for style in ["cash", "tip", "star", "combo"]:
		marks.floater("+$0123456789 tip x.", ahead, style)
	var ring := Marks.Ring.new()
	ring.fill = 0.5
	ring.hurry = true
	_warm_pins.append(labels.add(ring, ahead))
	for mood in ["happy", "waiting", "grumpy"]:
		for vip in [false, true]:
			var bubble := Marks.Bubble.new()
			bubble.mood = mood
			bubble.vip = vip
			bubble.left = 0.5
			_warm_pins.append(labels.add(bubble, ahead))
	hud.warm(true)
	_warm_left = WARM_FRAMES


func _warm_frame() -> void:
	_warm_left -= 1
	particles.step(0.0)
	marks.update(0.0)
	labels.place(camera, _view_scale())
	if OVERVIEW_FRAMES.has(_warm_left):
		_overview(OVERVIEW_FRAMES.find(_warm_left))
	elif _warm_left == OVERVIEW_FRAMES.min() - 1:
		# Back to following the hero.
		rig.set_area(rules.camera_area)
		rig.snap(rules.hero.position)
	if _warm_left > 0:
		return
	_warm.queue_free()
	for pin in _warm_pins:
		labels.remove(pin)
	_warm_pins.clear()
	hud.warm(false)
	var fade := create_tween()
	fade.tween_property(_loading, "modulate:a", 0.0, 0.25)
	fade.tween_callback(_loading.queue_free)
	sounds.music("roadside")
	_note("ready")
	if not _welcome.is_empty() and _welcome.cash > 0.0:
		hud.welcome_back(_welcome)


## The camera at the `stop`-th of nine spots over the whole lot (three across, three deep), as it would frame them.
func _overview(stop: int) -> void:
	var lot := rules.layout.lot
	rig.set_area(lot.grow(10.0))
	rig.snap(lot.position + lot.size * Vector2((stop % 3) / 2.0, (stop / 3) / 2.0))


## Notes for finding out what happened before a crash, in the game's log file (user://logs): what the phone is, what
## gets built and drawn, how fast it runs.
func _note(text: String) -> void:
	print("[%.1f s] %s" % [_played, text])


## Whether the last session ended without being closed or put away (it crashed), and marks this one as running.
const SESSION := "user://session.txt"
var crashed_before := false


func _session_start() -> void:
	crashed_before = FileAccess.get_file_as_string(SESSION).strip_edges() == "running"
	_session_mark("running")
	hud.crashed_before = crashed_before
	_note("start: %s, %s, %s, screen %s, %.0f dpi%s" % [OS.get_name(), OS.get_model_name(), RenderingServer.get_video_adapter_name(), DisplayServer.screen_get_size(), DisplayServer.screen_get_dpi(), " (the last session crashed)" if crashed_before else ""])


func _exit_tree() -> void:
	if saves != null:
		_save("closing")
	_session_mark("closed")
	probe.finish()


func _session_mark(state_text: String) -> void:
	var f := FileAccess.open(SESSION, FileAccess.WRITE)
	if f != null:
		f.store_string(state_text)
		f.close()


## The 3D picture's viewport (see `view3d`): it shares the lot's world, takes the camera, and is shown stretched over the
## screen, under the interface; the screen's own viewport draws no 3D.
func _make_view() -> void:
	view3d.world_3d = get_viewport().find_world_3d()
	view3d.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view3d.handle_input_locally = false
	add_child(view3d)
	camera.reparent(view3d)
	camera.current = true
	get_viewport().disable_3d = true
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	var picture := TextureRect.new()
	picture.texture = view3d.get_texture()
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(picture)


## Screen units per pixel of the 3D picture.
func _view_scale() -> Vector2:
	return get_viewport().get_visible_rect().size / Vector2(maxi(1, view3d.size.x), maxi(1, view3d.size.y))


func _refit() -> void:
	if look != null:
		look.apply("resolution")
	var screen := get_viewport().get_visible_rect().size
	rig.set_insets(0.0, TOP_INSET * UiTheme.PX, screen)
	rig.refit(screen)


func _process(delta: float) -> void:
	if _warm_left > 0:
		_warm_frame()
		return
	_frame_start = Time.get_ticks_usec()
	# A long stall (the app was in the background) doesn't fast-forward the lot.
	var dt := minf(delta, 0.1)
	_lap_start()
	# (Not while the phone test sets the picture.)
	if _test == null:
		look.tick(delta)
	probe.poll()
	var start := Time.get_ticks_usec()
	rules.step(dt, _autopilot.move(dt) if _autopilot != null else joystick.read())
	_step_ms = (Time.get_ticks_usec() - start) / 1000.0
	if rules.save_asked:
		rules.save_asked = false
		_save("progress")
	elif saves.due(dt):
		_save("every 30 s")
	_rules_ms += _step_ms
	_lap("rules")
	_show_built()
	_show_story()
	_lap("built")
	_take_fx()
	_lap("fx")
	_run_phone_test(delta)
	var h := rules.hero
	hero.show_at(h.position, h.heading, h.ground_speed, h.scrubbing, Vector2(h.lean_forward, h.lean_side))
	_show_helpers()
	_lap("people")
	_show_cars(dt)
	_lap("cars")
	pads_view.update(dt)
	upgrade_spots.update(dt)
	_show_upgrades()
	cash_view.refresh()
	if particles.visible:
		particles.step(dt)
	_grow(dt)
	_lap("props")
	marks.update(dt)
	rig.set_area(rules.camera_area)
	rig.update(dt, h.position)
	labels.place(camera, _view_scale())
	hud.update(delta, rules.slice_done)
	_lap("labels")
	sounds.wash(dt, h.scrubbing)
	_played += dt
	_stats(delta)
	_lap_end(delta)
	if not _shots.is_empty() and _played >= _shots[0]:
		var t := _shots.pop_front() as float
		get_viewport().get_texture().get_image().save_png("%s/t%03d.png" % [_shot_dir, roundi(t)])
		if _shots.is_empty():
			get_tree().quit()
			return


## The phone test (see PhoneTest): started from the settings panel, it plays itself, changing one thing at a time,
## and notes in the log how fast each part ran and how much memory it took.
func _start_phone_test() -> void:
	_test = PhoneTest.new(probe)
	_test_part = -1
	_test_shown = 0.0
	_told_readings = false
	if _test_label == null:
		var layer := CanvasLayer.new()
		layer.layer = 5
		add_child(layer)
		_test_label = UiTheme.label("", 15, UiTheme.WHITE, false, 2.0)
		_test_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_test_label.offset_top = -60.0 * UiTheme.PX
		_test_label.offset_bottom = -30.0 * UiTheme.PX
		_test_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		layer.add_child(_test_label)
	_test_label.visible = true
	_note("phone test started: %s, %s" % [look.label("smoothing"), look.label("resolution")])


## The part the switches were last set for.
var _test_part := -1
var _told_readings := false


func _run_phone_test(delta: float) -> void:
	if _test == null:
		if _test_label != null and _test_label.visible:
			_test_shown -= delta
			_test_label.visible = _test_shown > 0.0
		return
	var line := _test.tick(delta)
	if not _told_readings and not _test.first().is_empty():
		_told_readings = true
		var raw: String = _test.first().raw
		_note("phone test: the system says %s" % (raw if raw != "" else "nothing"))
	if line != "":
		_note(line)
	if _test.part != _test_part:
		_test_part = _test.part
		_apply_phone_test()
	_test_label.text = _test.status()
	if _test.finished():
		_note("phone test done")
		_test_shown = 20.0
		_test = null


## Whether the phone test has `what` switched off right now.
func _off(what: String) -> bool:
	return _test != null and _test.off(what)


func _apply_phone_test() -> void:
	for view: PersonView in [hero] + _helpers.values():
		view.hold(_off("people"))
		view.visible = not _off("people")
	particles.visible = not _off("particles")
	ui.visible = not _off("overlay")
	view3d.disable_3d = _off("world")
	Car.every_frame = _off("cars driving every other frame")
	look.apply("shadows", "hard" if _off("soft shadows") else "off" if _off("shadows") else null)
	look.apply("smoothing", "off" if _off("smoothing") else null)
	look.apply("resolution", 0.0 if _off("resolution") else null)


## Every 5 s, a line in the log: frames a second and the slowest frame; where the time goes (the scripts, the rules
## among them, drawing on the processor, drawing on the graphics chip, each a frame on average); what's out (draw
## calls, cars, labels, particles); the graphics memory in use; the picture settings.
const BEAT := 5.0


func _stats(delta: float) -> void:
	_frames += 1
	_slowest = maxf(_slowest, delta)
	_stats_in -= delta
	var scripts := (Time.get_ticks_usec() - _frame_start) / 1000.0
	var drawing := RenderingServer.get_frame_setup_time_cpu()
	for rid in [get_viewport().get_viewport_rid(), view3d.get_viewport_rid()]:
		drawing += RenderingServer.viewport_get_measured_render_time_cpu(rid)
		_gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	_scripts_ms += scripts
	_cpu_ms += drawing
	if _test != null:
		_test.measure(delta, scripts, _step_ms, drawing, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	if rules.slice_done and not _was_done:
		_was_done = true
		_note("trial built")
	if _stats_in > 0.0:
		return
	var n := maxi(1, _frames)
	var memory := probe.latest
	probe.ask()
	_guard_memory(memory)
	_note("%.0f fps (slowest %.0f ms): scripts %.1f ms (rules %.1f ms of them), drawing %.1f ms + chip %.1f ms; %d draws (%s), %d cars, %d labels, %d sparks; memory: app %s MB, graphics %s MB (Godot's count %.0f MB), phone free %s MB; %s, %s" % [
		_frames / (BEAT - _stats_in), _slowest * 1000.0, _scripts_ms / n, _rules_ms / n, _cpu_ms / n, _gpu_ms / n,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), _draws(), rules.pool.active.size(), labels.count(), particles.live(),
		MemoryProbe.mb(memory, "app"), MemoryProbe.mb(memory, "graphics"), Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, MemoryProbe.mb(memory, "free"),
		look.label("smoothing").trim_prefix("Smoothing: "), look.label("resolution").trim_prefix("Resolution: ")])
	_stats_in = BEAT
	_frames = 0
	_slowest = 0.0
	_scripts_ms = 0.0
	_rules_ms = 0.0
	_cpu_ms = 0.0
	_gpu_ms = 0.0


## Last frame's draw calls by kind: the 3D picture's, the interface's.
func _draws() -> String:
	var info := RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
	var canvas := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS
	return "3D %d, interface %d" % [
		RenderingServer.viewport_get_render_info(view3d.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, info),
		RenderingServer.viewport_get_render_info(get_viewport().get_viewport_rid(), canvas, info) + RenderingServer.viewport_get_render_info(view3d.get_viewport_rid(), canvas, info)]


## The leak guard: if the game's memory keeps growing fast in play (as it did with smoothing on an Adreno phone's
## driver), the smoothing goes off, before Android closes the game.
const LEAK_MB := 150.0
const LEAK_BEATS := 3
var _memory_seen: Array[float] = []


func _guard_memory(reading: Dictionary) -> void:
	var app: float = reading.get("app", -1.0)
	if app < 0.0 or _test != null:
		_memory_seen.clear()
		return
	_memory_seen.append(app)
	if _memory_seen.size() <= LEAK_BEATS:
		return
	_memory_seen.pop_front()
	if _memory_seen.back() - _memory_seen.front() < LEAK_MB or look.smoothing_leaks:
		return
	look.smoothing_leaks = true
	look.apply("smoothing")
	_note("memory grew %.0f MB in %.0f s: smoothing off" % [_memory_seen.back() - _memory_seen.front(), LEAK_BEATS * BEAT])
	_memory_seen.clear()


## `-- --profile`: logs each frame whose script work took over 8 ms (by part), and every 10 s what's in memory.
var _profile := OS.get_cmdline_user_args().has("--profile")
var _lap_at := 0
var _laps := {}
var _report_in := 10.0
## Script time per part over the last report, and frames counted.
var _sums := {}
var _counted := 0


func _lap_start() -> void:
	if _profile:
		_lap_at = Time.get_ticks_usec()
		_laps.clear()


func _lap(part: String) -> void:
	if _profile:
		var now := Time.get_ticks_usec()
		_laps[part] = (now - _lap_at) / 1000.0
		_lap_at = now


func _lap_end(delta: float) -> void:
	if not _profile:
		return
	_lap("rest")
	var total := 0.0
	for part in _laps:
		total += _laps[part]
		_sums[part] = _sums.get(part, 0.0) + _laps[part]
	_counted += 1
	if total > 8.0:
		var parts := []
		for part in _laps:
			if _laps[part] >= 1.0:
				parts.append("%s %.1f" % [part, _laps[part]])
		print("slow frame at %.1f s: %.1f ms (%s)" % [_played, total, ", ".join(parts)])
	_report_in -= delta
	if _report_in <= 0.0:
		_report_in = 10.0
		var avg := []
		for part in _sums:
			avg.append("%s %.2f" % [part, _sums[part] / maxi(1, _counted)])
		print("  draw calls %d, objects drawn %d, primitives %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
		print("at %.0f s: %.1f MB, %d objects, %d nodes, %d cars, built %s; ms a frame: %s" % [_played, OS.get_static_memory_usage() / 1048576.0, Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), rules.pool.active.size(), state.unlocked.size(), ", ".join(avg)])
		_sums.clear()
		_counted = 0


## Everything the rules asked to be seen and heard this frame.
func _take_fx() -> void:
	var fx := rules.fx
	for s in fx.sounds:
		sounds.play(s)
	for b in fx.bursts:
		if particles.visible:
			particles.burst(b.kind, b.at, b.count, b.speed, b.spread)
	for f in fx.floaters:
		marks.floater(f.text, f.at, f.style)
	for f in fx.flights:
		if particles.visible:
			particles.fly("bill", f.from, f.to, f.seconds)
	fx.clear()


func _show_helpers() -> void:
	for helper: StaffSystem.Helper in rules.staff.helpers:
		var view: PersonView = _helpers.get(helper)
		if view == null:
			var character: String = Data.characters.staff.get(helper.role, "male-f-staff")
			view = PersonView.new(character, look)
			add_child(view)
			view.hold(_off("people"))
			view.visible = not _off("people")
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
			if not _seen_models.has(car.def.model):
				_seen_models[car.def.model] = true
				_note("first %s" % car.def.model)
			view.set_type(car.def, car.paint)
		view.show_car(car, dt)
		if _off("cars"):
			view.visible = false
		seen[car] = true
	# Cars back in the pool aren't drawn.
	for car in _cars:
		if not seen.has(car):
			(_cars[car].view as CarView).visible = false


## Shows the buildings the rules have built since last frame: popping in if just bought.
## The town's story on cards, the rules' toasts, and whether a card or panel is open (rush jobs wait meanwhile).
func _show_story() -> void:
	for text in rules.toasts:
		hud.toast(text)
	rules.toasts.clear()
	if rules.job_intro:
		rules.job_intro = false
		var mentor: Dictionary = Data.story.mentor
		hud.toast("%s %s: Someone needs a hand! Follow the glowing ring: quick jobs like this pay extra cash." % [mentor.icon, mentor.name])
	var news := rules.story.news
	var front: Dictionary = news[0] if not news.is_empty() else {}
	if not is_same(front, hud.card_item):
		if front.is_empty():
			hud.hide_card()
		else:
			hud.story_card(front, Data.story)
	# The free starter pick, after a story card (the autopilot may pick it itself).
	if not rules.starter_offer.is_empty() and hud.starter_offer.is_empty() and front.is_empty():
		hud.starter_card(rules.starter_offer)
	elif rules.starter_offer.is_empty() and not hud.starter_offer.is_empty():
		hud.hide_starter()
	# The contracts board opens on stepping onto its spot (not again until stepping off), and closes on stepping off.
	if rules.on_board and not _was_on_board:
		hud.open_board()
	elif not rules.on_board and hud.board_open():
		hud.close_board()
	_was_on_board = rules.on_board
	rules.panel_open = hud.panel_open()


## The upgrade panel opens on stepping onto an upgrade pad (not again until stepping off and on: ✕ keeps it shut
## meanwhile), closes on stepping off, and redraws as cash comes in.
func _show_upgrades() -> void:
	var up := rules.upgrades
	var panel := hud.upgrades
	if up.stepped_on:
		var id := up.standing_on
		panel.open(id, UpgradeSystem.TITLES.get(id, id), func() -> Array[Dictionary]: return up.rows(id), func() -> float: return rules.state.cash)
	elif up.standing_on == "" and panel.open_id != "":
		panel.close()
	panel.refresh()


func _show_built() -> void:
	while not rules.built_queue.is_empty():
		var b: Dictionary = rules.built_queue.pop_front()
		var node := _building(b.id)
		var layout := rules.layout
		var at: Variant = layout.build_at.get(b.id, layout.pads.get(b.id))
		if node == null or at == null:
			continue
		node.position = Vector3(at.x, 0, at.y)
		_note("built %s" % b.id)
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
