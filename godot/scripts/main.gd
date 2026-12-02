extends Node3D
## Trial run: the Roadside lot exported from the web game (scripts/export-godot-scene.cjs), lit and framed as the web
## game frames it on a phone, with the hero standing at the start. Drag to look around, double-tap to come back.
## The top line shows the frame rate, draw calls and memory, for measuring on a real phone.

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

@onready var camera: Camera3D = $Camera3D
@onready var sun: DirectionalLight3D = $Sun
@onready var world: WorldEnvironment = $WorldEnvironment
@onready var stats: Label = $HUD/Stats

var _home := Vector3.ZERO
var _shown := 0.0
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
	sun.directional_shadow_max_distance = 80.0
	var sky: Dictionary = view.sky
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(view.background)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(sky.color).lerp(Color(sky.ground), GROUND_SHARE)
	e.ambient_light_energy = float(_tune.get("ambient", float(sky.intensity) * SKY_SCALE))
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	if view.fog:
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
			if material != null and mesh.surface_get_format(surface) & Mesh.ARRAY_FORMAT_COLOR:
				material.vertex_color_use_as_albedo = true
				material.vertex_color_is_srgb = _tune.has("vertex-srgb")
			if material != null and _tune.has("lambert"):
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


func _process(delta: float) -> void:
	_shown -= delta
	if _shown > 0.0:
		return
	_shown = 0.5
	stats.text = "%d fps  ·  %d draw calls  ·  %d MB" % [
		Performance.get_monitor(Performance.TIME_FPS),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
	]


func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
