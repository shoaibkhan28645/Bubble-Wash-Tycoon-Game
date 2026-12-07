extends Node3D
## Trial run: the Roadside lot exported from the web game (scripts/export-godot-scene.cjs), lit and framed as the web
## game frames it on a phone, with the hero standing at the start. Drag to look around, double-tap to come back.
## The top line shows the graphics mode, frame rate and frame time; the buttons at the bottom switch the picture
## settings (smoothing, resolution, shadows, texture filtering), to choose them on a real phone.

const VIEW := "res://exported/roadside_start.json"
const LOT := "res://exported/roadside_start.glb"
const HERO := "res://models/people/character-tycoon.glb"
## Where the hero starts (layout.json `playerStart`).
const HERO_START := Vector3(-4.5, 0, 4)
## People are drawn at twice their model's size, as on the web (src/render/models/person.ts PERSON_SCALE).
const PERSON_SCALE := 2.0
## Metres the camera moves per pixel dragged.
const PAN := 0.03
## How far the hemisphere light's colour leans from the sky's towards the ground's, for the one ambient colour Godot
## has: the camera looks down on mostly flat, sky-facing ground.
const GROUND_SHARE := 0.1
## Godot light energy per unit of three.js light intensity, measured by matching renders of the same view (paving,
## asphalt, planters and painted posts within about 3 levels of 255 of the web game's colours).
const SUN_SCALE := 1.0 / 6.0
const SKY_SCALE := 2.0 / 15.0

## The picture settings to try on a phone, each button cycling through its options (the first is the default).
## Smoothing: [label, 3D multisampling]. (Screen-space FXAA does nothing in the Compatibility renderer: left out.)
const SMOOTHING := [["2x", Viewport.MSAA_2X], ["4x", Viewport.MSAA_4X], ["off", Viewport.MSAA_DISABLED]]
## Resolution: the share of the screen's width the 3D view is drawn at, then scaled up (softer, and faster). "auto"
## draws like the web game on a phone: at most 1.5 pixels per screen point (src/render/stage.ts, about 55% on a
## 2.75x phone screen), then a step lower at a time while the game runs under 50 fps (adaptive_resolution.gd).
const RESOLUTION := ["auto", 1.0, 0.85, 0.7, 0.5]
## The web game's cap on pixels per screen point on a phone.
const MAX_PIXEL_RATIO := 1.5
const SHADOWS := ["soft", "hard", "off"]
const TEXTURES := ["smooth", "normal"]

@onready var camera: Camera3D = $Camera3D
@onready var sun: DirectionalLight3D = $Sun
@onready var world: WorldEnvironment = $WorldEnvironment
@onready var stats: Label = $HUD/Stats

var _home := Vector3.ZERO
var _shown := 0.0
var _frames := 0
var _frame_time := 0.0
## Which option of each setting is on.
var _pick := {"smoothing": 0, "resolution": 0, "shadows": 0, "textures": 0}
var _buttons := {}
## Every material with a texture, for the texture filtering switch.
var _textured: Array[BaseMaterial3D] = []
## Screen pixels per point (Android's density: 2.75 on a 440 dpi phone).
var _density := maxf(1.0, DisplayServer.screen_get_dpi() / 160.0)
var _adaptive := AdaptiveResolution.new()
## Look-matching switches, for side-by-side checks with the web game: `godot --path . -- --sun=0.8 --vertex-srgb`.
var _tune := {}


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.trim_prefix("--").split("=")
		_tune[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var view: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VIEW))
	var lot := (load(LOT) as PackedScene).instantiate()
	add_child(lot)
	_vertex_colours(lot)
	var hero := (load(HERO) as PackedScene).instantiate() as Node3D
	hero.position = HERO_START
	hero.scale = Vector3.ONE * PERSON_SCALE
	add_child(hero)
	_vertex_colours(hero)
	_play_idle(hero)
	_frame(view.camera)
	_light(view)
	_adaptive.changed.connect(func(_scale: float) -> void: _apply("resolution"))
	_build_switches()
	# (Renders for look checks can start with any option: `-- --smoothing=off --resolution=0.7 --shadows=hard`.)
	for setting in _pick:
		if _tune.has(setting):
			var options := _options(setting)
			for i in options.size():
				var option = options[i]
				if str(option[0] if option is Array else option) == _tune[setting]:
					_pick[setting] = i
	for setting in _pick:
		_apply(setting)


func _frame(c: Dictionary) -> void:
	camera.position = _vec(c.position)
	var q: Array = c.quaternion
	camera.quaternion = Quaternion(q[0], q[1], q[2], q[3])
	# three.js's field of view is vertical, like Godot's (keep height).
	camera.fov = c.fov
	camera.near = 1.0
	camera.far = 250.0
	_home = camera.position


func _light(view: Dictionary) -> void:
	var s: Dictionary = view.sun
	sun.look_at_from_position(_vec(s.position), _vec(s.target), Vector3.UP)
	sun.light_color = Color(s.color)
	sun.light_energy = float(_tune.get("sun", float(s.intensity) * SUN_SCALE))
	sun.shadow_enabled = true
	# One map over 50 m: the camera sees about 40 m of ground (the shadow switch sets the rest).
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 50.0
	var sky: Dictionary = view.sky
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(view.background)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(sky.color).lerp(Color(sky.ground), GROUND_SHARE)
	e.ambient_light_energy = float(_tune.get("ambient", float(sky.intensity) * SKY_SCALE))
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	if view.fog and not _tune.has("nofog"):
		e.fog_enabled = true
		e.fog_mode = Environment.FOG_MODE_DEPTH
		e.fog_light_color = Color(view.background)
		e.fog_depth_begin = view.fog.near
		e.fog_depth_end = view.fog.far
	world.environment = e


## The web game's code-built models and the hero are coloured per vertex, on white materials. Godot's glTF importer
## leaves vertex colours off, so they're turned on wherever a mesh has them (glTF vertex colours are linear, as
## Godot expects by default).
func _vertex_colours(root: Node) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh as ArrayMesh
		if mesh == null:
			continue
		for surface in mesh.get_surface_count():
			var material := mesh.surface_get_material(surface) as BaseMaterial3D
			if material != null and material.albedo_texture != null and not _textured.has(material):
				_textured.append(material)
			if material != null and mesh.surface_get_format(surface) & Mesh.ARRAY_FORMAT_COLOR:
				material.vertex_color_use_as_albedo = true
				material.vertex_color_is_srgb = _tune.has("vertex-srgb")
			if material != null and (_tune.has("lambert") or _tune.get("lighting", "") == "simple"):
				material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
				material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED


func _play_idle(model: Node) -> void:
	var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null:
		return
	for anim in player.get_animation_list():
		if String(anim).to_lower().contains("idle"):
			player.get_animation(anim).loop_mode = Animation.LOOP_LINEAR
			player.play(anim)
			return


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag:
		camera.position.x -= event.relative.x * PAN
		camera.position.z -= event.relative.y * PAN
	elif event is InputEventScreenTouch and event.double_tap:
		camera.position = _home


## Benchmark runs (`-- --bench=120`): average frame time over that many frames after a warm-up, printed, then quit.
var _bench_frames := 0
var _bench_time := 0.0


func _bench(delta: float) -> void:
	_bench_frames += 1
	if _bench_frames <= 30:
		return
	_bench_time += delta
	if _bench_frames - 30 >= int(_tune.bench):
		print("BENCH %.2f ms" % (1000.0 * _bench_time / (_bench_frames - 30)))
		get_tree().quit()


func _process(delta: float) -> void:
	if _tune.has("bench"):
		_bench(delta)
	if RESOLUTION[_pick.resolution] is String:
		_adaptive.tick(delta)
	_frames += 1
	_frame_time += delta
	_shown -= delta
	if _shown > 0.0:
		return
	_shown = 1.0
	var mode := "Vulkan" if RenderingServer.get_current_rendering_method() == "mobile" else "Compatibility"
	stats.text = "%s  ·  %d fps  ·  %.1f ms" % [mode, roundi(_frames / _frame_time), 1000.0 * _frame_time / _frames]
	_frames = 0
	_frame_time = 0.0


## A button per picture setting at the bottom of the screen; each tap moves it to its next option.
func _build_switches() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.1, 0.15, 0.7)
	box.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", box)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	panel.add_child(grid)
	for setting in _pick:
		var button := Button.new()
		button.custom_minimum_size = Vector2(0, 72)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 24)
		button.pressed.connect(func() -> void:
			_pick[setting] = (_pick[setting] + 1) % _options(setting).size()
			_apply(setting))
		grid.add_child(button)
		_buttons[setting] = button
	$HUD.add_child(panel)
	# Grow upwards from the bottom edge, whatever its contents.
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN


## The web game's resolution on this screen: 1.5 pixels per point at most, times the adaptive step, never under one
## pixel per point.
func _auto_share() -> float:
	return clampf(minf(1.0, MAX_PIXEL_RATIO / _density) * _adaptive.scale, 1.0 / _density, 1.0)


func _options(setting: String) -> Array:
	match setting:
		"smoothing":
			return SMOOTHING
		"resolution":
			return RESOLUTION
		"shadows":
			return SHADOWS
	return TEXTURES


func _apply(setting: String) -> void:
	var option = _options(setting)[_pick[setting]]
	var viewport := get_viewport()
	var label := ""
	match setting:
		"smoothing":
			viewport.msaa_3d = option[1]
			label = "Smoothing: %s" % option[0]
		"resolution":
			viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			var share: float = option if option is float else _auto_share()
			viewport.scaling_3d_scale = share
			label = "Resolution: %s%d%%" % ["auto " if option is String else "", roundi(share * 100)]
		"shadows":
			sun.shadow_enabled = option != "off"
			var soft: bool = option == "soft"
			sun.shadow_blur = float(_tune.get("shadow-blur", 1.5 if soft else 0.0))
			var quality := {"hard": RenderingServer.SHADOW_QUALITY_HARD, "low": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "medium": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM}
			RenderingServer.directional_soft_shadow_filter_set_quality(quality[_tune.get("shadow-quality", "medium" if soft else "hard")])
			# One 2048 map over the 50 m the camera sees, as the web game draws one 2048 map over the lot: a 4096 map in
			# two splits looked no better and cost three times as much (measured).
			RenderingServer.directional_shadow_atlas_set_size(int(_tune.get("shadow-atlas", 2048)), true)
			if _tune.get("shadow-splits", "1") == "1":
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
				sun.directional_shadow_max_distance = float(_tune.get("shadow-distance", 50))
			label = "Shadows: %s" % option
		"textures":
			var filter := BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC if option == "smooth" else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			for material in _textured:
				material.texture_filter = filter
			label = "Textures: %s" % option
	(_buttons[setting] as Button).text = label


func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
