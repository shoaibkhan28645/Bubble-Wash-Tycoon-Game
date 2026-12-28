class_name TownScene
extends Node3D
## The town being played, whichever it is. Its land exported from the web game (scripts/export-godot-scene.cjs) with
## its sun, sky and fog; the hero walked with the floating joystick, the camera following; the cash piling up to be
## picked up; the pads that build the rest of the town, and everyone who works there. What only one town has (cars and
## hoses, or fields and cows) is its TownView's. The rules (scripts/rules) play the game; this only draws it and plays
## its sounds. When the hero sets off for another town, this scene ends and another begins with that town in it.

const SCENE := "res://scenes/town.tscn"
## The HUD's band at the top of the screen, kept clear of the hero (CSS px).
const TOP_INSET := 56.0

@onready var camera: Camera3D = $Camera3D
@onready var sun: DirectionalLight3D = $Sun
@onready var world: WorldEnvironment = $WorldEnvironment
@onready var ui: CanvasLayer = $UI

var state: GameState
## The save on the phone (user://save.json): read at start, written as the game goes.
var saves: SaveStore
var rules: TownRules
## What this town adds to the scene.
var town: TownView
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
var sites: SitesView
var goods: GoodsView
var job_view: JobView
## The farm's delivery orders (null in towns without).
var orders: OrdersBoard = null
## Skyport's two cards: the control tower's, and Mogul Air's routes.
var tower_card: TowerCard = null
var routes_card: RoutesCard = null
## What the shop's things look like on the hero, the staff and the lot.
var dresser: Dresser
## Points to the tutorial's next step, or a pad the hero can afford, when it's off screen.
var goal_arrow := EdgeArrow.new(UiTheme.SUN)
## Each helper's drawing: Helper -> PersonView.
var _helpers := {}
## The 3D picture over the whole screen (the shop shows it in its window instead).
var _picture := TextureRect.new()
## The buildings still popping in: [{"node": Node3D, "age": float}].
var _growing: Array[Dictionary] = []
var _autopilot: Autopilot = null
var _stats_in := 5.0
var _scripts_ms := 0.0
var _frame_start := 0
var _cpu_ms := 0.0
var _gpu_ms := 0.0
var _frames := 0
var _slowest := 0.0
var _shot_dir := ""
var _shots: Array[float] = []
## Seconds played since the game was opened, in whichever towns.
static var _played := 0.0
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
## What goes along to the next town: the save, the ads and the store (each is only ever started once), and whether the
## game was playing itself; or, back from a look round the finished farm, the phone's own things alone.
static var _carried := {}
## Looking round the finished farm (`_look_round`): a copy of the game, never saved.
var _looking_round := false
## The phone's ads and store, once started.
var _ads: AdMob = null
var _store: Purchases.Backend = null
## Goes to the next town's scene (the tests put their own here).
var go: Callable = func() -> void: get_tree().change_scene_to_file(SCENE)
var _leaving := false
var _chips := EventChips.new()
## A test run's own view (`--eye=x,z,metres`), instead of the hero's.
var _eye := Vector3.ZERO


func _ready() -> void:
	_turn()
	_make_view()
	# The back button closes what's open before it leaves the game.
	get_tree().quit_on_go_back = false
	look = Look.new(view3d, sun)

	# Runs from the command line that play themselves (render checks, the phone test), and `-- --fresh`, play a new
	# game and save nothing.
	var args := OS.get_cmdline_user_args()
	var test_run := args.has("--autopilot") or args.has("--phone-test") or args.has("--fresh")
	var travelled := _carried
	_carried = {}
	saves = travelled.saves if travelled.has("saves") else SaveStore.new(not test_run)
	_looking_round = travelled.get("looking round", false)
	if test_run and travelled.is_empty():
		_start_with(args)
	state = saves.state
	# When it was last saved: taken now, before the rules start (starting can save).
	var last_saved := state.saved_at
	rules = Empire.open_town(state)
	if test_run and args.has("--pretend-ads"):
		rules.ads.backend = Ads.Pretend.new()
	for arg in args:
		if test_run and arg.begins_with("--hero=") and travelled.is_empty():
			var at := arg.trim_prefix("--hero=").split_floats(",")
			rules.hero.position = Vector2(at[0], at[1])
		if test_run and rules is ParkRules:
			_set_park(rules, arg)
		elif test_run and rules is AirportRules:
			_set_airport(rules, arg)
	ui.add_child(labels)
	town = TownView.of(rules, look, labels, particles)
	town.camera = camera
	town.sounds = sounds
	var land := (load(TownView.land(state.current_town) + ".glb") as PackedScene).instantiate() as Node3D
	town.prepare_land(land)
	add_child(land)
	look.prepare(land)
	var view: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TownView.land(state.current_town) + ".json"))
	look.light(view, world)
	# (Between two towns there's nothing to draw for a moment: the sky's colour then, not black.)
	RenderingServer.set_default_clear_color(Color(view.background))
	add_child(town)
	hero = PersonView.new("tycoon", look)
	hero.see_through()
	add_child(hero)
	cash_view = CashView.new(rules.cash)
	add_child(cash_view)
	add_child(particles)
	pads_view = PadView.new(rules.pads, labels)
	add_child(pads_view)
	upgrade_spots = UpgradeSpots.new(rules.upgrades, labels)
	add_child(upgrade_spots)
	marks = Marks.new(labels, rules, town)
	sites = SitesView.new(rules, labels)
	goods = GoodsView.new(town.items())
	job_view = JobView.new(rules, labels, town)
	for view_node: Node in [sites, goods, job_view]:
		add_child(view_node)
	ui.add_child(goal_arrow)
	job_view.add_to(ui)
	ui.add_child(_chips)
	ui.add_child(joystick)
	hud = Hud.new(state, look)
	ui.add_child(hud)
	joystick.blocked = hud.blocks
	hud.on_autopilot = func(on: bool) -> void:
		_autopilot = Autopilot.new(rules) if on else null
		joystick.reset()
	hud.on_phone_test = _start_phone_test
	if Purchases.trial(OS.get_user_data_dir()) or args.has("--look-round"):
		hud.offer_look_round(_look_round, _looking_round)
	hud.on_card_closed = func() -> void:
		rules.story.close_news()
		_pause_between()
	hud.on_paused = _pause_between
	hud.goals.claimed.connect(func(id: String, gems: int) -> void: rules.stats.event("goal_claimed", {"goal_id": id, "town": state.current_town, "gems": gems}))
	hud.empire.on_travel = _travel
	_ads = travelled.get("ads")
	_store = travelled.get("store")
	_open_store(args.has("--pretend-store") if test_run else Purchases.trial(OS.get_user_data_dir()))
	if not test_run:
		rules.purchases.changed.connect(_start_ads)
		_start_ads()
	hud.ads_out = rules.ads.has_rewarded
	hud.ad_label = rules.ads.label
	hud.on_double = func(cash: float) -> void:
		hud.shop.watch("double-offline-cash", func() -> void: rules.double_offline(cash))
	hud.on_starter_picked = func(id: String) -> void: rules.pick_starter(id)
	hud.board_view = func() -> Dictionary: return {"slots": rules.state.contracts.slots, "now": WallClock.now_ms(), "can_double": rules.ads.has_rewarded() and Contracts.can_double(rules.state, rules.today())}
	hud.on_claim = func(i: int, doubled: bool) -> void:
		if doubled:
			hud.shop.watch("double-contract", func() -> void: rules.claim_contract(i, true))
		else:
			rules.claim_contract(i)
	hud.upgrades.on_buy = func(key: String) -> void: rules.upgrades.buy(key)
	hud.add_daily(DailyView.new(rules, rules.today, hud.sheets))
	dresser = Dresser.new(rules, hero, look, particles, labels)
	dresser.game_camera = camera
	add_child(dresser)
	view3d.add_child(dresser.close_up)
	var shop := ShopView.new(rules, dresser, hud.sheets)
	shop.close_up = view3d.get_texture()
	shop.on_view = _show_shop
	hud.add_shop(shop)
	if rules is FarmRules:
		orders = OrdersBoard.new(rules)
		orders.on_send = (rules as FarmRules).send_order
		hud.sheets.add_child(orders)
	if rules is ParkRules:
		var shelf := PrizeShelf.new(state)
		hud.sheets.add_child(shelf)
		hud.daily.on_shelf = func() -> void:
			joystick.reset()
			sounds.play("click")
			shelf.open()
	if rules is AirportRules:
		tower_card = TowerCard.new(rules)
		hud.sheets.add_child(tower_card)
		routes_card = RoutesCard.new(rules)
		hud.sheets.add_child(routes_card)
		hud.daily.on_tower = func() -> void:
			joystick.reset()
			sounds.play("click")
			tower_card.open()
	hud.daily.on_shop = func() -> void:
		joystick.reset()
		sounds.play("click")
		hud.shop.open()
	hud.daily.on_boost = func(kind: String) -> void:
		joystick.reset()
		sounds.play("click")
		hud.shop.offer_boost(kind)
	hud.visible = not (test_run and args.has("--no-hud"))
	for arg in args:
		if test_run and arg.begins_with("--eye="):
			var eye := arg.trim_prefix("--eye=").split_floats(",")
			_eye = Vector3(eye[0], eye[1], eye[2])
	add_child(sounds)

	rig = CameraRig.new(camera)
	get_viewport().size_changed.connect(_refit)
	_refit()
	_show_built()
	rig.set_area(rules.camera_area)
	rig.set_zoom(town.zoom(rules.hero.position, _wide_screen()), true)
	rig.snap(rules.hero.position)
	_session_start()
	note("save: %s%s; %d pads built, cash %s, %.0f s played" % [saves.status, "" if saves.enabled else " (not saving)", state.unlocked.size(), Economy.format_cash(state.cash), state.play_seconds])
	# Offline earnings since the last save, banked straight away (and saved, so they're never paid twice).
	_welcome = Offline.collect(state, last_saved, WallClock.now_ms())
	if _welcome.cash > 0.0:
		note("away %s: the crew made %s" % [Offline.format_away(_welcome.seconds), Economy.format_cash(_welcome.cash)])
		_save("offline earnings")
	probe.ask()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	RenderingServer.viewport_set_measure_render_time(view3d.get_viewport_rid(), true)
	look.adaptive.changed.connect(func() -> void: note("picture: %s, %s" % [look.label("smoothing"), look.label("resolution")]))
	_warm_up()
	# For render checks: `godot -- --autopilot` plays itself from the start.
	if args.has("--autopilot") or travelled.get("autopilot", false):
		hud.set_autopilot(true)
	# And `-- --phone-test` runs the phone test from the start.
	if args.has("--phone-test") and travelled.is_empty():
		hud.set_autopilot(true)
		_start_phone_test()
	# And `-- --shots=dir:5,30,90` saves the screen at those seconds of play, then quits after the last.
	for arg in args:
		if arg.begins_with("--shots="):
			var spec := arg.trim_prefix("--shots=").split(":")
			_shot_dir = spec[0]
			for t in spec[1].split(","):
				if float(t) > _played:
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
		note("put away")
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()
	if what == NOTIFICATION_APPLICATION_RESUMED:
		_session_mark("running")
		note("back")
		if rules != null:
			rules.purchases.look()
		# A long time away counts as time away (the game stayed open in the background, so nothing else paid it).
		if _away_since > 0.0 and WallClock.now_ms() - _away_since >= Data.tuning.offline.resumeAwaySeconds * 1000.0:
			var earned := Offline.collect(state, _away_since, WallClock.now_ms())
			if earned.cash > 0.0:
				note("away %s: the crew made %s" % [Offline.format_away(earned.seconds), Economy.format_cash(earned.cash)])
				_save("offline earnings")
				hud.welcome_back(earned)
		_away_since = 0.0


## The phone's back button: closes what's open; with nothing open, a second press soon after leaves the game (saved in
## _exit_tree).
const LEAVE_SECONDS := 3.0
var _leave_until := 0.0


func _back() -> void:
	if hud == null or _warm_left > 0:
		return
	if hud.back():
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now < _leave_until:
		get_tree().quit()
		return
	_leave_until = now + LEAVE_SECONDS
	hud.toast("Press back again to leave", true)


## Purchases: Google Play's, or a pretend store (tests, and the trial version). None while the game can't be saved:
## what's bought would be lost.
func _open_store(pretend: bool) -> void:
	if _store == null:
		if pretend:
			_store = Purchases.Pretend.new()
			note("store: the pretend one, nothing's paid")
		elif saves.enabled:
			_store = PlayBilling.open(get_tree(), note)
	if _store != null:
		rules.purchases.start(_store, func() -> bool:
			_save("a purchase")
			return saves.error == "")


## Google's ads, unless the player owns the "no ads" pack (then no consent is asked for either). Once.
func _start_ads() -> void:
	if rules.ads.backend is AdMob or rules.purchases.no_ads():
		return
	if _ads == null:
		_ads = AdMob.start(get_tree(), ProjectSettings.get_setting("tycoon/ads/units", {}), note)
	if _ads == null:
		return
	rules.ads.backend = _ads
	hud.on_privacy = _ads.change_consent
	hud.privacy_out = _ads.can_change_consent


# --- The trip to another town --------------------------------------------------------------------------------------


## Sets off for another town: behind the loading screen, the town being left is saved, the other's progress comes out
## of the same save, and the scene starts again with it.
func _travel(id: String) -> void:
	if _leaving or id == state.current_town or not Empire.TOWNS.has(id):
		return
	_leaving = true
	joystick.reset()
	note("off to %s" % id)
	_show_loading()
	set_process(false)
	# (Two frames, so the loading screen's on the screen before the work begins.)
	await get_tree().process_frame
	await get_tree().process_frame
	rules.purchases.stop()
	Empire.switch_town(state, id)
	_save("the trip")
	# The next town reads what was saved, as if the game had been closed and opened there.
	saves.state = SaveFormat.parse(SaveFormat.serialize(state)).state
	_carried = {"saves": saves, "ads": _ads, "store": _store, "autopilot": _autopilot != null, "looking round": _looking_round}
	# This scene has nothing more to save.
	saves = null
	go.call()


## Enough on a look round to try the upgrades and a builder or two.
const LOOK_ROUND_CASH := {"willowbrook": 250000.0, "starlight": 5000000.0, "skyport": 500000000.0}


## The trial version's look round `id` with everything built (hours of play away), for checking it on a phone: a copy of
## the game that's never saved. From there, back to the game as it was.
func _look_round(id: String) -> void:
	if _leaving:
		return
	_leaving = true
	joystick.reset()
	_save("before a look round" if not _looking_round else "after a look round")
	note("back to the saved game" if _looking_round else "a look round %s, finished (nothing's saved there)" % id)
	_show_loading()
	set_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	rules.purchases.stop()
	_carried = {"ads": _ads, "store": _store}
	if not _looking_round:
		var copy := SaveStore.new(false)
		copy.state = SaveFormat.parse(SaveFormat.serialize(state)).state
		Empire.switch_town(copy.state, id)
		_build_there(copy.state, "all")
		copy.state.cash = maxf(copy.state.cash, LOOK_ROUND_CASH.get(id, 0.0))
		_carried.merge({"saves": copy, "looking round": true})
	saves = null
	go.call()


## Saves now, noting it in the log (with how long it took, and anything that went wrong).
func _save(why: String) -> void:
	if saves == null:
		return
	if not saves.enabled:
		saves.save_now()
		return
	if saves.save_now():
		note("saved (%s): %.1f ms" % [why, saves.last_ms])
	else:
		note("SAVE FAILED (%s): %s" % [why, saves.error])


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


func _show_loading() -> void:
	_loading = ColorRect.new()
	_loading.color = Color(world.environment.background_color)
	_loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	var words := UiTheme.label("Loading...", 22, UiTheme.NAVY)
	words.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading.add_child(words)
	ui.add_child(_loading)


func _warm_up() -> void:
	_show_loading()
	# Everything goes just in front of the camera, where it's surely drawn.
	var ahead := camera.global_position - camera.global_basis.z * 9.0
	_warm = Node3D.new()
	_warm.position = ahead
	add_child(_warm)
	town.warm(_warm, ahead)
	_warm.add_child(Plate.make("ABCDEFGHIKLMNRSTUWY 0123456789", 4.0, 0.5, Color.WHITE))
	job_view.warm(_warm)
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
	sounds.music(town.track())
	note("ready")
	var engine := Time.get_ticks_msec() / 1000.0
	var since := MemoryProbe.seconds_running()
	print("playable %s after the tap (%.1f s of it since Godot started)" % ["%.1f s" % since if since >= 0.0 else "an unknown time", engine])
	# The rest of the town's models are read in the background while the first pads are built.
	town.read_ahead()
	dresser.read_ahead()
	if not _welcome.is_empty() and _welcome.cash > 0.0:
		hud.welcome_back(_welcome)


## The camera at the `stop`-th of nine spots over the whole lot (three across, three deep), as it would frame them.
func _overview(stop: int) -> void:
	var lot := rules.layout.lot
	rig.set_area(lot.grow(10.0))
	rig.snap(lot.position + lot.size * Vector2((stop % 3) / 2.0, (stop / 3) / 2.0))


## Notes for finding out what happened before a crash, in the game's log file (user://logs): what the phone is, what
## gets built and drawn, how fast it runs.
static func note(text: String) -> void:
	print("[%.1f s] %s" % [_played, text])


## Whether the last session ended without being closed or put away (it crashed), and marks this one as running.
const SESSION := "user://session.txt"
var crashed_before := false


func _session_start() -> void:
	crashed_before = FileAccess.get_file_as_string(SESSION).strip_edges() == "running"
	_session_mark("running")
	hud.crashed_before = crashed_before
	note("start: %s, %s, %s, screen %s, %.0f dpi%s" % [OS.get_name(), OS.get_model_name(), RenderingServer.get_video_adapter_name(), DisplayServer.screen_get_size(), DisplayServer.screen_get_dpi(), " (the last session crashed)" if crashed_before else ""])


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
	_picture.texture = view3d.get_texture()
	_picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_SCALE
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_picture)


## The shop opened, closed or turned to something else: the 3D picture is drawn for its window (`part` screen units;
## zero: nothing's shown in it, so nothing's drawn), by its close-up camera, or for the whole screen again.
func _show_shop(open: bool, part: Vector2) -> void:
	_picture.visible = not open
	labels.visible = not open
	goal_arrow.visible = not open
	var to_pixels := Vector2(DisplayServer.window_get_size()) / get_viewport().get_visible_rect().size
	look.window = Vector2i((part * to_pixels).round()) if open and part != Vector2.ZERO else Vector2i.ZERO
	view3d.render_target_update_mode = SubViewport.UPDATE_DISABLED if open and part == Vector2.ZERO else SubViewport.UPDATE_ALWAYS
	if part != Vector2.ZERO or not open:
		look.apply("resolution")
	(dresser.close_up if open else camera).make_current()


## Screen units per pixel of the 3D picture.
func _view_scale() -> Vector2:
	return get_viewport().get_visible_rect().size / Vector2(maxi(1, view3d.size.x), maxi(1, view3d.size.y))


## Whether the screen's a good deal wider than it is tall.
func _wide_screen() -> bool:
	var screen := get_viewport().get_visible_rect().size
	return screen.x > screen.y * 1.2


## The interface is drawn on a screen this big (units), the way round the phone's held: its parts come out the same size.
const SCREEN := Vector2i(720, 1280)


func _turn() -> void:
	var window := get_window()
	var wanted := SCREEN if window.size.y >= window.size.x else Vector2i(SCREEN.y, SCREEN.x)
	if window.content_scale_size != wanted:
		window.content_scale_size = wanted


func _refit() -> void:
	_turn()
	if look != null:
		look.apply("resolution")
	var screen := get_viewport().get_visible_rect().size
	rig.set_insets(0.0, TOP_INSET * UiTheme.PX, screen)
	rig.refit(screen)


func _process(delta: float) -> void:
	if _warm_left > 0:
		_warm_frame()
		return
	if rules.travel_to != "":
		_travel(rules.travel_to)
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
	hero.show_at(h.position, dresser.facing if dresser.posing else h.heading, h.ground_speed, h.scrubbing, Vector2(h.lean_forward, h.lean_side))
	dresser.update(dt)
	_show_helpers()
	_lap("people")
	town.update(dt)
	_lap("town")
	_show_goods(dt)
	job_view.update(dt, hero, rules.hero_carry.stack.size() * GoodsView.ITEM_HEIGHT * GoodsView.PILE_SCALE, camera, _view_scale(), hud.top_band())
	var under := job_view.chip_bottom(hud.top_band())
	_chips.show_all(rules.chips(), under, hud.daily.clear_to())
	hud.chips_down = _chips.bottom(under)
	_lap("goods")
	pads_view.update(dt)
	upgrade_spots.update(dt)
	_show_upgrades()
	_show_goal(dt)
	cash_view.refresh()
	if particles.visible:
		particles.step(dt)
	_grow(dt)
	sites.update()
	_lap("props")
	marks.update(dt)
	rig.set_area(rules.camera_area)
	rig.set_zoom(town.zoom(h.position, _wide_screen()))
	rig.update(dt, town.focus(h.position))
	if _eye != Vector3.ZERO:
		rig.look_from(Vector2(_eye.x, _eye.y), _eye.z)
	labels.place(camera, _view_scale())
	hud.update(delta)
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
	note("phone test started: %s, %s" % [look.label("smoothing"), look.label("resolution")])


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
		note("phone test: the system says %s" % (raw if raw != "" else "nothing"))
	if line != "":
		note(line)
	if _test.part != _test_part:
		_test_part = _test.part
		_apply_phone_test()
	_test_label.text = _test.status()
	if _test.finished():
		note("phone test done")
		_test_shown = 20.0
		_test = null


## Whether the phone test has `what` switched off right now.
func _off(what: String) -> bool:
	return _test != null and _test.off(what)


func _apply_phone_test() -> void:
	town.hide_for_test(_off("people"), _off("cars"))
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
	if _stats_in > 0.0:
		return
	var n := maxi(1, _frames)
	var memory := probe.latest
	probe.ask()
	_guard_memory(memory)
	note("%.0f fps (slowest %.0f ms): scripts %.1f ms (rules %.1f ms of them), drawing %.1f ms + chip %.1f ms; %d draws (%s), %s, %d labels, %d sparks; memory: app %s MB, graphics %s MB (Godot's count %.0f MB), phone free %s MB; %s, %s" % [
		_frames / (BEAT - _stats_in), _slowest * 1000.0, _scripts_ms / n, _rules_ms / n, _cpu_ms / n, _gpu_ms / n,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), _draws(), town.about(), labels.count(), particles.live(),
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
	note("memory grew %.0f MB in %.0f s: smoothing off" % [_memory_seen.back() - _memory_seen.front(), LEAK_BEATS * BEAT])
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
		print("at %.0f s: %.1f MB, %d objects, %d nodes, %s, built %s; ms a frame: %s" % [_played, OS.get_static_memory_usage() / 1048576.0, Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), town.about(), state.unlocked.size(), ", ".join(avg)])
		_sums.clear()
		_counted = 0


## Everything the rules asked to be seen and heard this frame.
func _take_fx() -> void:
	var fx := rules.fx
	for i in fx.sounds.size():
		sounds.play(fx.sounds[i], fx.levels[i])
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
			view = PersonView.staff(helper.role, look)
			town.dress(helper.role, view)
			view.waved = helper.waves
			add_child(view)
			dresser.add_staff(view)
			view.hold(_off("people"))
			view.visible = not _off("people")
			_helpers[helper] = view
		var scrubbing := (helper.working != null or helper.acting > 0.0) and helper.ground_speed < PersonView.STANDING
		view.holding = helper.holding
		if view.waved != helper.waves:
			view.waved = helper.waves
			view.cheer()
		view.show_at(helper.position, helper.heading, helper.ground_speed, scrubbing)
		_show_bubble(helper)


## The little bubble over a helper's head: a coffee on a break; the manager's note, or a look at the golden VIP.
var _bubbles := {}


func _show_bubble(helper: StaffSystem.Helper) -> void:
	var says := ""
	if helper.on_break > 0.0:
		says = "☕"
	elif helper.role == "manager" and helper.acting > 0.0:
		says = "⭐" if helper.watching else "📋"
	var pin: WorldLabels.Pin = _bubbles.get(helper)
	if pin == null:
		if says == "":
			return
		pin = labels.add(UiPill.new(Color.WHITE, 18, 4, 1), Vector3.ZERO)
		_bubbles[helper] = pin
	pin.shown = says != ""
	if says != "":
		(pin.control as UiPill).say(says)
		pin.at = Vector3(helper.position.x, 2.4, helper.position.y)


## Seconds until the next story card may open.
const CARD_GAP_SECONDS := 1.5
var _card_wait := 0.0


## A natural pause between two screens: a full-screen ad may play (not while the game plays itself).
func _pause_between() -> void:
	if _autopilot == null:
		rules.ads.between_screens()


## The town's story on cards, the rules' toasts, and whether a card or panel is open (rush jobs wait meanwhile).
func _show_story() -> void:
	for text in rules.toasts:
		hud.toast(text)
	rules.toasts.clear()
	if rules.job_intro:
		rules.job_intro = false
		var mentor: Dictionary = Data.story.mentor
		hud.toast("%s %s: Someone needs a hand! Follow the glowing ring: quick jobs like this pay extra cash." % [mentor.icon, mentor.name])
	if rules.map_asked:
		rules.map_asked = false
		# (Playing itself, nobody's looking at it.)
		if _autopilot == null:
			hud.empire.open()
	if not rules.nudge.is_empty():
		var nudge := rules.nudge
		rules.nudge = {}
		var about := {"kind": nudge.kind, "item_id": nudge.item, "offer": nudge.offer, "town": state.current_town}
		rules.stats.event("nudge_shown", about)
		hud.suggest(nudge.text, func() -> void:
			rules.stats.event("nudge_tapped", about)
			joystick.reset()
			sounds.play("click")
			hud.shop.open(nudge.tab, nudge.item))
	if rules.double_offer > 0.0 and not hud.panel_open():
		var pay := rules.double_offer
		rules.double_offer = 0.0
		if _autopilot == null:
			hud.shop.offer_double(pay)
	if rules.content_ended:
		rules.content_ended = false
		town.celebrate()
		hud.end_card()
	var news := rules.story.news
	var front: Dictionary = news[0] if not news.is_empty() else {}
	# (Never over the shop or another card, and a moment after the last one closed: src/core/press.ts.)
	if hud.panel_open():
		_card_wait = CARD_GAP_SECONDS if not hud.card_item.is_empty() else maxf(_card_wait, 0.0)
	else:
		_card_wait = maxf(0.0, _card_wait - get_process_delta_time())
	if not is_same(front, hud.card_item):
		if front.is_empty():
			hud.hide_card()
		elif not hud.panel_open() and _card_wait <= 0.0:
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
	if orders != null:
		orders.update(get_process_delta_time())
		var farm := rules as FarmRules
		if farm.orders_asked:
			farm.orders_asked = false
			# (The autopilot sends the vans itself.)
			if _autopilot == null and not hud.panel_open():
				joystick.reset()
				sounds.play("click")
				orders.open()
	if tower_card != null:
		tower_card.update()
		var airport := rules as AirportRules
		if airport.routes_asked and _autopilot == null:
			airport.routes_asked = false
			if not hud.panel_open():
				joystick.reset()
				sounds.play("click")
				routes_card.open()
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


## Shows the buildings the rules have built since last frame: popping in if just bought.
func _show_built() -> void:
	while not rules.built_queue.is_empty():
		var b: Dictionary = rules.built_queue.pop_front()
		note("built %s" % b.id)
		var node := town.build(b.id)
		if node != null and b.animate:
			node.scale = Vector3.ONE * 0.001
			_growing.append({"node": node, "age": 0.0})


func _grow(dt: float) -> void:
	var whole := town.reveal_seconds()
	for i in range(_growing.size() - 1, -1, -1):
		var g: Dictionary = _growing[i]
		g.age = minf(whole, g.age + dt)
		(g.node as Node3D).scale = Vector3.ONE * _ease_out_back(g.age / whole)
		if g.age >= whole:
			_growing.remove_at(i)


static func _ease_out_back(t: float) -> float:
	var c := 1.9
	var u := t - 1.0
	return maxf(0.001, 1.0 + (c + 1.0) * u * u * u + c * u * u)


## The supplies on the hero's back, and the runner's.
func _show_goods(dt: float) -> void:
	var carriers := [[rules.hero_carry, hero, rules.hero.ground_speed > PersonView.STANDING]]
	for helper: StaffSystem.Helper in rules.staff.helpers:
		if helper.carrier != null and _helpers.has(helper):
			carriers.append([helper.carrier, _helpers[helper], helper.ground_speed > PersonView.STANDING])
	goods.update(dt, carriers, town.piles())


## Off screen, the tutorial's next step or a pad the hero can now afford gets an arrow at the screen's edge.
func _show_goal(dt: float) -> void:
	var goal: Variant = null
	if not rules.hint.is_empty():
		goal = rules.hint.at
	elif not rules.pads.current.is_empty() and state.cash >= rules.pads.owed():
		goal = rules.pads.at
	goal_arrow.point(dt, camera, _view_scale(), goal, hud.top_band())


## Test runs can start further on: `--save=file.json` from a save (which isn't written to), `--town=willowbrook` in
## another town, `--built=all` (or a comma-separated list of pads) with them built already, and `--cash=5000` with that
## much to spend; `--hero=x,z` stands the hero there, `--eye=x,z,metres` looks at a place from that far off, and
## `--no-hud` hides the interface; `--decorated` puts up every decoration.
func _start_with(args: PackedStringArray) -> void:
	for arg in args:
		if arg.begins_with("--save="):
			saves.state = SaveFormat.parse(FileAccess.get_file_as_string(arg.trim_prefix("--save="))).state
			saves.state.saved_at = WallClock.now_ms()
	state = saves.state
	for arg in args:
		if arg.begins_with("--town="):
			Empire.switch_town(state, arg.trim_prefix("--town="))
	for arg in args:
		if arg.begins_with("--built="):
			_build_there(state, arg.trim_prefix("--built="))
		elif arg == "--decorated":
			for def: Dictionary in Data.shop.decor:
				if not state.wardrobe.owned.has(def.id):
					state.wardrobe.owned.append(def.id)
		elif arg.begins_with("--cash="):
			state.cash = arg.trim_prefix("--cash=").to_float()


## In the park, `--day=245` starts at that many seconds into its day (night is 220 to 270 of 280), `--storm` in a
## storm, `--festival` on a festival weekend with the parade due, `--trip` with the school bus on its way,
## `--fill` with every seat taken.
static func _set_park(park: ParkRules, arg: String) -> void:
	if arg.begins_with("--day="):
		park.day_time = arg.trim_prefix("--day=").to_float()
	match arg:
		"--storm":
			park.storm_left = Data.tuning.park.storm.seconds
		"--festival":
			park.festival_forced = true
			park.parade_due = true
		"--trip":
			park.school_bus.send()
		"--fill":
			for ride in park.crowd.rides:
				park.crowd.seat_everyone(ride)


## At the airport, `--day=185` starts at that many seconds into its day (once the runway lights are in, night is 150 to
## 220), `--fog` with the fog coming down, `--vip` with a star on the way in.
static func _set_airport(airport: AirportRules, arg: String) -> void:
	if arg.begins_with("--day="):
		airport.night_time = arg.trim_prefix("--day=").to_float()
	match arg:
		"--fog":
			airport.fog.timer = 0.0
		"--vip":
			airport.vip.timer = 0.0


## Has pads of the town `there` is in built already ("all", or a comma-separated list), and its first steps learnt.
static func _build_there(there: GameState, ids: String) -> void:
	Data.use_town(there.current_town)
	for pad in Data.pads:
		if (ids == "all" or ids.split(",").has(pad.id)) and not there.unlocked.has(pad.id):
			there.unlocked.append(pad.id)
	for name in ["washed", "collected", "supplied", "upgraded", "fueled"]:
		there.flags.append(name)
	for name in ["served", "stocked", "packed", "bottled", "baked", "sent", "launched", "fullhouse", "storm"]:
		there.flags.append("%s:%s" % [name, there.current_town])
