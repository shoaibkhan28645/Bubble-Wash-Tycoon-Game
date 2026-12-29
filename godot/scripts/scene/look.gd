class_name Look
extends RefCounted
## The town's light and the picture settings, as chosen on a phone in the look tests: the web game's sun, sky and fog
## (exported beside the lot by scripts/export-godot-scene.cjs), and the settings that matched it there (4x smoothing,
## the web game's resolution with steps down when slow, soft shadows from one 1024 map, smooth textures).

## How far the hemisphere light's colour leans from the sky's towards the ground's, for the one ambient colour Godot
## has: the camera looks down on mostly flat, sky-facing ground.
const GROUND_SHARE := 0.1
## Godot light energy per unit of three.js light intensity, measured by matching renders of the same view.
const SUN_SCALE := 1.0 / 6.0
const SKY_SCALE := 2.0 / 15.0
## The web game mixes its fog into the finished picture; Godot does as light, once for the sky's and once more for the sun's,
## which comes out much thicker. Coming on later makes up for it (worked out from both, and compared in Skyport's fog).
const FOG_CURVE := 2.5
## How dark the sun's shadows are: Godot adds the sunlight on top of the rest in the colours' own scale, so a full shadow
## came out far darker than the web game's (0.46 of the ground's paint against 0.68).
const SHADOW := 0.9
## The web game's cap on pixels per screen point on a phone (src/render/stage.ts).
const MAX_PIXEL_RATIO := 1.5

## The settings, each with its options (the first is the default; the debug panel cycles them). Smoothing "auto" is
## 4x, stepped down to 2x first when the game runs slow; resolution "auto" draws like the web game on a phone, then
## a step lower at a time while it runs slow.
const OPTIONS := {
	"smoothing": ["auto", "4x", "2x", "off"],
	"resolution": ["auto", 1.0, 0.85, 0.7, 0.5],
	"shadows": ["soft", "hard", "off"],
	"textures": ["smooth", "normal"],
}
const MSAA := {"4x": Viewport.MSAA_4X, "2x": Viewport.MSAA_2X, "off": Viewport.MSAA_DISABLED}

## Which option of each setting is on.
var pick := {"smoothing": 0, "resolution": 0, "shadows": 0, "textures": 0}
## The smoothing is off whatever's picked: with it on, the game's memory kept growing on this phone (the scene's leak
## guard), as it did on an Adreno 618 with Godot's own resolution scale.
var smoothing_leaks := false
var adaptive := AdaptiveResolution.new()
## Drawn this many pixels across and down instead of the screen's (the shop's window; zero: the screen).
var window := Vector2i.ZERO
var _viewport: Viewport
var _sun: DirectionalLight3D
var _air: Environment
## The shadow map's size (pixels square).
var shadow_map := 1024
## Every material with a texture, for the texture filtering switch.
var _textured: Array[BaseMaterial3D] = []
## Screen pixels per point (Android's density: 2.75 on a 440 dpi phone).
var _density := _screen_density()


func _init(viewport: Viewport, sun: DirectionalLight3D) -> void:
	_viewport = viewport
	_sun = sun
	adaptive.changed.connect(func() -> void:
		apply("smoothing")
		apply("resolution"))


## The sun, sky and fog from the exported view.
func light(view: Dictionary, world: WorldEnvironment) -> void:
	var s: Dictionary = view.sun
	_sun.look_at_from_position(_vec(s.position), _vec(s.target), Vector3.UP)
	_sun.light_color = Color(s.color)
	_sun.light_energy = float(s.intensity) * SUN_SCALE
	_sun.shadow_opacity = SHADOW
	var sky: Dictionary = view.sky
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(view.background)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(sky.color).lerp(Color(sky.ground), GROUND_SHARE)
	e.ambient_light_energy = float(sky.intensity) * SKY_SCALE
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	if view.fog:
		e.fog_enabled = true
		e.fog_mode = Environment.FOG_MODE_DEPTH
		e.fog_light_color = Color(view.background)
		e.fog_depth_begin = view.fog.near
		e.fog_depth_end = view.fog.far
		e.fog_depth_curve = FOG_CURVE
	world.environment = e
	_air = e
	for setting in pick:
		apply(setting)


## Another light over the town (Starlight's evening, its storm): {"sky" (the background and the fog), "fog_near",
## "fog_far", "sky_light", "ground_light", "ambient", "sun", "strength"}, in the web game's own terms.
func shift(to: Dictionary) -> void:
	_air.background_color = to.sky
	_air.fog_light_color = to.sky
	_air.fog_depth_begin = to.fog_near
	_air.fog_depth_end = to.fog_far
	_air.ambient_light_color = (to.sky_light as Color).lerp(to.ground_light, GROUND_SHARE)
	_air.ambient_light_energy = to.ambient * SKY_SCALE
	_sun.light_color = to.sun
	_sun.light_energy = to.strength * SUN_SCALE


## The web game's models are coloured per vertex, on white materials; Godot's glTF importer leaves vertex colours off,
## so they're turned on wherever a mesh has them. Textured materials are kept for the texture switch.
func prepare(root: Node) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh as ArrayMesh
		if mesh == null:
			continue
		for surface in mesh.get_surface_count():
			var material := mesh.surface_get_material(surface) as BaseMaterial3D
			if material == null:
				continue
			if material.albedo_texture != null and not _textured.has(material):
				_textured.append(material)
				material.texture_filter = _texture_filter()
			if mesh.surface_get_format(surface) & Mesh.ARRAY_FORMAT_COLOR:
				material.vertex_color_use_as_albedo = true


## The settings' names and the option each is on, for the debug panel ("Smoothing: auto 4x").
func label(setting: String) -> String:
	var option = OPTIONS[setting][pick[setting]]
	match setting:
		"smoothing":
			if smoothing_leaks:
				return "Smoothing: off (memory)"
			return "Smoothing: %s" % ("auto %s" % _auto_smoothing() if option == "auto" else option)
		"resolution":
			var share := _share()
			return "Resolution: %s%d%%" % ["auto " if option is String else "", roundi(share * 100)]
	return "%s: %s" % [setting.capitalize(), option]


func next(setting: String) -> void:
	pick[setting] = (pick[setting] + 1) % OPTIONS[setting].size()
	apply(setting)


## One frame: the automatic steps listen while either setting is on auto.
func tick(dt: float) -> void:
	if OPTIONS.smoothing[pick.smoothing] == "auto" or OPTIONS.resolution[pick.resolution] is String:
		adaptive.smoothing_first = OPTIONS.smoothing[pick.smoothing] == "auto"
		adaptive.tick(dt)


## Puts a setting's picked option on, or `option` instead (for the phone test; for the resolution, 0.0 is one pixel a
## point).
func apply(setting: String, option: Variant = null) -> void:
	if option == null:
		option = OPTIONS[setting][pick[setting]]
	match setting:
		"smoothing":
			_viewport.msaa_3d = Viewport.MSAA_DISABLED if smoothing_leaks else MSAA[_auto_smoothing() if option == "auto" else option]
		"resolution":
			if _viewport is SubViewport:
				# The 3D picture is drawn at this size, then stretched over the screen (see the scene's `view`).
				_viewport.scaling_3d_scale = 1.0
				(_viewport as SubViewport).size = window if window != Vector2i.ZERO else Vector2i((Vector2(DisplayServer.window_get_size()) * _share(option)).round())
			else:
				_viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				_viewport.scaling_3d_scale = _share(option)
		"shadows":
			_sun.shadow_enabled = option != "off"
			var soft: bool = option == "soft"
			_sun.shadow_blur = 1.5 if soft else 0.0
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if soft else RenderingServer.SHADOW_QUALITY_HARD)
			# One map over the 50 m the camera sees (the web game draws one 2048 map over the whole lot): 1024 square
			# looked the same as 2048 at a phone's resolution, a little softer, and a phone's graphics chip writes and
			# reads a quarter as much for it each frame (no shadows ran 8 frames a second faster on an Adreno 618).
			RenderingServer.directional_shadow_atlas_set_size(shadow_map, true)
			_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			_sun.directional_shadow_max_distance = 50.0
		"textures":
			for material in _textured:
				material.texture_filter = _texture_filter()


func _auto_smoothing() -> String:
	return "2x" if adaptive.smoothing_lowered() else "4x"


## The share of the screen's width the 3D view is drawn at: chosen (0.0: one pixel a point), or the web game's (1.5
## pixels per point at most, times the automatic step, never under one pixel per point).
func _share(option: Variant = null) -> float:
	if option == null:
		option = OPTIONS.resolution[pick.resolution]
	if option is float:
		return option if option > 0.0 else 1.0 / _density
	return clampf(minf(1.0, MAX_PIXEL_RATIO / _density) * adaptive.scale(), 1.0 / _density, 1.0)


func _texture_filter() -> BaseMaterial3D.TextureFilter:
	return BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC if OPTIONS.textures[pick.textures] == "smooth" else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## Screen pixels per point; `-- --density=2.75` acts as a phone's (to check its picture on a desktop).
static func _screen_density() -> float:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--density="):
			return maxf(1.0, arg.trim_prefix("--density=").to_float())
	return maxf(1.0, DisplayServer.screen_get_dpi() / 160.0)


static func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
