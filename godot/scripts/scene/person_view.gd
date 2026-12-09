class_name PersonView
extends Node3D
## A person with their model's animations (the web game's src/render/models/person.ts): picks walk or sprint from the
## ground really covered and plays it at the matching rate, so the feet don't skid (src/render/models/gait.ts);
## standing, it idles, or scrubs while washing.

## People are drawn at twice their model's size, as on the web.
const PERSON_SCALE := 2.0
## Slower than this (m/s) counts as standing.
const STANDING := 0.15
## A gait plays at most this much slower or faster than it was made for; change gait only this far past the speed
## between two, so it doesn't flicker.
const MIN_RATE := 0.55
const MAX_RATE := 1.7
const HYSTERESIS := 0.12
const BLEND := 0.15

static var _scenes := {}

var _model: Node3D
var _player: AnimationPlayer
var _gait := ""
var _pose := ""
var _lean := Vector2.ZERO
var _held := false


## `character`: a key of characters.json ("tycoon", "male-f-staff"...): models/people/character-<key>.glb.
func _init(character: String, look: Look) -> void:
	var path := "res://models/people/character-%s.glb" % character
	if not _scenes.has(path):
		_scenes[path] = load(path)
	_model = (_scenes[path] as PackedScene).instantiate()
	_model.scale = Vector3.ONE * PERSON_SCALE
	add_child(_model)
	look.prepare(_model)
	for m in _model.find_children("*", "GeometryInstance3D", true, false):
		(m as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(BlobShadow.make(1.2, 1.2))
	_player = _model.find_child("AnimationPlayer", true, false)
	for name in ["idle", "walk", "sprint", "interact-right"]:
		if _player and _player.has_animation(name):
			_player.get_animation(name).loop_mode = Animation.LOOP_LINEAR
	_play("idle", 1.0)


## Puts the person where the rules say, facing that way, moving at `ground_speed` (m/s), scrubbing or not.
func show_at(at: Vector2, heading: float, ground_speed: float, scrubbing := false, lean := Vector2.ZERO) -> void:
	position = Vector3(at.x, 0, at.y)
	rotation.y = heading
	_lean = _lean.lerp(lean, 0.3)
	_model.rotation = Vector3(_lean.x, 0, -_lean.y)
	if ground_speed > STANDING:
		var g := _pick_gait(ground_speed)
		_gait = g.pose
		_play(g.pose, g.rate)
	else:
		_gait = ""
		_play("interact-right" if scrubbing else "idle", 1.0)


## Freezes the person mid-pose (for the memory test), or lets them move again.
func hold(on: bool) -> void:
	if _player == null or on == _held:
		return
	_held = on
	if on:
		_player.pause()
	else:
		_player.play()


func _play(pose: String, rate: float) -> void:
	if _player == null or _held:
		return
	if pose != _pose and _player.has_animation(pose):
		_pose = pose
		_player.play(pose, BLEND)
	_player.speed_scale = rate


## The gait for a ground speed, and how fast to play it so the feet match the ground: {"pose", "rate"}.
func _pick_gait(speed: float) -> Dictionary:
	var gaits: Dictionary = Data.characters.gaits
	var pose := "walk"
	if gaits.has("sprint"):
		var edge := sqrt(gaits.walk * gaits.sprint)
		if _gait == "sprint":
			edge *= 1.0 - HYSTERESIS
		elif _gait == "walk":
			edge *= 1.0 + HYSTERESIS
		if speed >= edge:
			pose = "sprint"
	var made: float = gaits.get(pose, speed)
	return {"pose": pose, "rate": clampf(speed / made, MIN_RATE, MAX_RATE) if made > 0.0 else 1.0}
