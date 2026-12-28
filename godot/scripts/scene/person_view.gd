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
## Where a tool sits on the right arm's bone: at the end of the arm, a little in front.
const HAND := Vector3(0, -0.21, 0.03)
## What each worker holds while working, by the pad that hires them (src/systems/staff.ts TOOLS).
const STAFF_TOOLS := {"washer": "sponge", "dryerStaff": "towel", "garage": "polisher", "attendant": "nozzle", "manager": "clipboard", "farmhand": "can", "mechanic": "wrench", "janitor": "broom", "engineer": "wrench"}
const TOOLS := {
	"sponge": [{"box": Vector3(0.13, 0.07, 0.09), "color": "#ffd24a"}],
	"towel": [{"box": Vector3(0.16, 0.03, 0.12), "color": "#7ee0c3"}],
	"polisher": [
		{"disc": [0.08, 0.04, 12], "color": "#fff3c4", "at": Vector3(0, -0.03, 0)},
		{"box": Vector3(0.06, 0.07, 0.06), "color": "#3b4a5e", "at": Vector3(0, 0.02, 0)}],
	"nozzle": [
		{"box": Vector3(0.06, 0.12, 0.09), "color": "#3fae5a"},
		{"disc": [0.018, 0.14, 6], "color": "#3b4a5e", "at": Vector3(0, -0.04, 0.09), "turn": Vector3(PI / 2, 0, 0)}],
	# A brown board held flat in front of the hand, paper up, and a silver clip.
	"clipboard": [
		{"box": Vector3(0.2, 0.025, 0.26), "color": "#b07a45", "at": Vector3(0, 0, 0.13)},
		{"box": Vector3(0.16, 0.01, 0.2), "color": "#ffffff", "at": Vector3(0, 0.016, 0.12)},
		{"box": Vector3(0.08, 0.02, 0.03), "color": "#c9ced6", "at": Vector3(0, 0.022, 0.245)}],
	# A shopping bag with a pink label.
	"bag": [
		{"box": Vector3(0.2, 0.24, 0.12), "color": "#d9a866", "at": Vector3(0, -0.06, 0)},
		{"box": Vector3(0.16, 0.04, 0.02), "color": "#ff5fa8", "at": Vector3(0, -0.02, 0.065)}],
	# A green watering can.
	"can": [
		{"disc": [0.095, 0.16, 12], "color": "#4fb06a", "at": Vector3(0, -0.11, 0)},
		{"disc": [0.017, 0.2, 6], "color": "#4fb06a", "at": Vector3(0, -0.08, 0.13), "turn": Vector3(PI / 3, 0, 0)},
		{"box": Vector3(0.025, 0.08, 0.09), "color": "#3b8a52", "at": Vector3(0, -0.01, 0)}],
	# A red soda can.
	"soda": [
		{"disc": [0.035, 0.1, 10], "color": "#e8423f", "at": Vector3(0, -0.02, 0)},
		{"disc": [0.036, 0.015, 10], "color": "#d8dde4", "at": Vector3(0, 0.035, 0)}],
	# Candy floss on its stick.
	"floss": [
		{"disc": [0.01, 0.2, 5], "color": "#ffffff", "at": Vector3(0, 0.02, 0)},
		{"ball": [0.075, 8], "color": "#ff8fc8", "at": Vector3(0, 0.15, 0)},
		{"ball": [0.05, 7], "color": "#ffb0d8", "at": Vector3(0.035, 0.19, 0.02)}],
	# A plush bear won at ring toss.
	"plush": [
		{"ball": [0.085, 8], "color": "#c9a27a", "at": Vector3(0, 0.02, 0)},
		{"ball": [0.065, 8], "color": "#c9a27a", "at": Vector3(0, 0.13, 0)},
		{"ball": [0.025, 5], "color": "#c9a27a", "at": Vector3(-0.05, 0.19, 0)},
		{"ball": [0.025, 5], "color": "#c9a27a", "at": Vector3(0.05, 0.19, 0)},
		{"ball": [0.02, 5], "color": "#ff5fa8", "at": Vector3(0, 0.06, 0.08)}],
	# A passenger's case.
	"case": [
		{"box": Vector3(0.26, 0.32, 0.13), "color": "#22c3c9", "at": Vector3(0, -0.2, 0)},
		{"box": Vector3(0.27, 0.04, 0.14), "color": "#ffffff", "at": Vector3(0, -0.2, 0)},
		{"box": Vector3(0.1, 0.07, 0.03), "color": "#3b3f4a", "at": Vector3(0, -0.02, 0)}],
	# A burger in its white box.
	"burger": [
		{"disc": [0.075, 0.035, 10], "color": "#e0a25a"},
		{"disc": [0.08, 0.025, 10], "color": "#7a3f22", "at": Vector3(0, 0.03, 0)},
		{"ball": [0.075, 8], "color": "#f0b062", "at": Vector3(0, 0.05, 0)},
		{"box": Vector3(0.17, 0.06, 0.17), "color": "#ffffff", "at": Vector3(0, -0.01, 0)}],
	"wrench": [
		{"box": Vector3(0.04, 0.26, 0.02), "color": "#c9d2dc"},
		{"box": Vector3(0.1, 0.05, 0.025), "color": "#c9d2dc", "at": Vector3(0, 0.14, 0)},
		{"box": Vector3(0.05, 0.08, 0.04), "color": "#ff5c6c", "at": Vector3(0, -0.1, 0)}],
	"broom": [
		{"disc": [0.015, 0.8, 6], "color": "#c98a52", "at": Vector3(0, -0.15, 0)},
		{"box": Vector3(0.2, 0.12, 0.08), "color": "#ffd24a", "at": Vector3(0, -0.58, 0)}],
	"balloon": [
		{"disc": [0.006, 0.62, 4], "color": "#ffffff", "at": Vector3(0, 0.3, 0)},
		{"ball": [0.15, 10], "color": "#ff5fa8", "at": Vector3(0, 0.72, 0)},
		{"ball": [0.03, 5], "color": "#ff5fa8", "at": Vector3(0, 0.56, 0)}],
}
## How far below a ride's seat a sitting person's feet are drawn, at their full size.
const SIT_HIP := 0.04

static var _scenes := {}
static var _tool_meshes := {}

## Shows the tool all the time (a shopping bag being carried), not only while working.
var holding := false
## Sitting down (on a bench), whatever the speed says.
var seated := false
## Up on something (a ride's platform): how high (metres).
var up := 0.0
## How big they're drawn next to a grown-up (a child's smaller).
var size := 1.0
## What they last bought (the scene puts it in their hand).
var bought := ""
## How many of their waves have been shown (the rules count them: a goodbye, the mascot's).
var waved := 0

var _model: Node3D
var _player: AnimationPlayer
var _gait := ""
var _pose := ""
var _lean := Vector2.ZERO
var _held := false
var _tool: MeshInstance3D
## The model they're drawn with (a key of characters.json), the hat on their head, and the glowing shape that shows
## them through what's in front (the hero's only).
var character: String
var _hat: MeshInstance3D
var _shape: ShaderMaterial
var _shadow: Node3D
var _riding := false
var _resting := false


## `who`: a key of characters.json ("tycoon", "male-f-staff"...): models/people/character-<key>.glb. `tool`: what
## they hold (TOOLS), or "".
func _init(who: String, look: Look, tool := "") -> void:
	character = who
	var path := "res://models/people/character-%s.glb" % character
	if not _scenes.has(path):
		_scenes[path] = load(path)
	_model = (_scenes[path] as PackedScene).instantiate()
	_model.scale = Vector3.ONE * PERSON_SCALE
	add_child(_model)
	look.prepare(_model)
	for m in _model.find_children("*", "GeometryInstance3D", true, false):
		(m as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow = BlobShadow.make(1.2, 1.2)
	add_child(_shadow)
	_player = _model.find_child("AnimationPlayer", true, false)
	for name in ["idle", "walk", "sprint", "interact-right", "sit", "drive"]:
		if _player and _player.has_animation(name):
			_player.get_animation(name).loop_mode = Animation.LOOP_LINEAR
	_play("idle", 1.0)
	if TOOLS.has(tool):
		hold_tool(tool)


## The model for a helper hired by a pad, and what they work with.
static func staff(pad: String, look: Look) -> PersonView:
	return PersonView.new(Data.characters.staff.get(StaffSystem.ROLES.get(pad, pad), "male-f-staff"), look, STAFF_TOOLS.get(pad, ""))


## Puts a tool in the right hand, shown while working or while `holding`.
func hold_tool(tool: String) -> void:
	var skeleton := _model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null or skeleton.find_bone("arm-right") < 0:
		return
	if not _tool_meshes.has(tool):
		_tool_meshes[tool] = Kit.mesh(TOOLS[tool])
	if _tool == null:
		var hand := BoneAttachment3D.new()
		skeleton.add_child(hand)
		hand.bone_name = "arm-right"
		_tool = MeshInstance3D.new()
		_tool.material_override = Kit.toy
		_tool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tool.position = HAND
		_tool.visible = false
		hand.add_child(_tool)
	_tool.mesh = _tool_meshes[tool]


## Makes this the hero: where something stands in front of them, a glowing shape shows through it.
func see_through() -> void:
	_shape = ShaderMaterial.new()
	_shape.shader = load("res://shaders/see_through.gdshader")
	_shape.render_priority = 110
	for m: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		for surface in m.mesh.get_surface_count():
			# (Changed in place: nobody else wears the hero's model.)
			Kit.in_front(m.mesh.surface_get_material(surface) as BaseMaterial3D)
		m.material_overlay = _shape


## Whether they show through what's in front of them (not in the shop's close-up).
func glow(on: bool) -> void:
	for m: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if m.material_overlay != null or on:
			m.material_overlay = _shape if on else null


## Their clothes: the model's painted body.
func body() -> MeshInstance3D:
	return _model.find_child("body-mesh", true, false) as MeshInstance3D


## Wears a hat (its model, in the head bone's own space), or takes it off (null).
func wear(hat: Mesh) -> void:
	if _hat == null:
		var skeleton := _model.find_child("Skeleton3D", true, false) as Skeleton3D
		if hat == null or skeleton == null or skeleton.find_bone("head") < 0:
			return
		var head := BoneAttachment3D.new()
		skeleton.add_child(head)
		head.bone_name = "head"
		_hat = MeshInstance3D.new()
		_hat.material_override = Kit.toy_in_front if _shape != null else Kit.toy
		_hat.material_overlay = _shape
		_hat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		head.add_child(_hat)
	_hat.mesh = hat
	_hat.visible = hat != null


## A big happy nod (someone helped); walking cancels it.
func cheer() -> void:
	if _player != null and _player.has_animation("emote-yes"):
		_pose = "emote-yes"
		_cheering = _player.get_animation("emote-yes").length
		_player.play("emote-yes", 0.1)
		_player.speed_scale = 1.0


var _cheering := 0.0


## Puts the person where the rules say, facing that way, moving at `ground_speed` (m/s), scrubbing or not.
func show_at(at: Vector2, heading: float, ground_speed: float, scrubbing := false, lean := Vector2.ZERO) -> void:
	if _riding:
		_riding = false
		_shadow.visible = true
	basis = Basis(Vector3.UP, heading).scaled(Vector3.ONE * size)
	position = Vector3(at.x, up, at.y)
	_lean = _lean.lerp(lean, 0.3)
	_model.rotation = Vector3(_lean.x, 0, -_lean.y)
	var moving := ground_speed > STANDING and not seated
	if _tool != null:
		_tool.visible = holding or (scrubbing and not moving)
	if moving:
		_cheering = 0.0
		var g := _pick_gait(ground_speed)
		_gait = g.pose
		_play(g.pose, g.rate)
		return
	_gait = ""
	if seated:
		_play("sit", 1.0)
	elif _cheering > 0.0:
		_cheering -= get_process_delta_time()
	else:
		_play("interact-right" if scrubbing else "idle", 1.0)


## On a ride's seat: `seat` is where it is and which way they face. `holding_on`: hands forward (to a horse's pole, a
## wheel, the coaster's bar), or else in their lap.
func ride_at(seat: Transform3D, holding_on: bool) -> void:
	_riding = true
	_shadow.visible = false
	transform = seat * Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3(0, -SIT_HIP * size, 0))
	_model.rotation = Vector3.ZERO
	if _tool != null:
		_tool.visible = false
	_gait = ""
	_cheering = 0.0
	_play("drive" if holding_on else "sit", 1.0)


## Out of sight (off the screen, inside the haunted house): not drawn, and not animated either.
func rest(on: bool) -> void:
	if on == _resting:
		return
	_resting = on
	visible = not on
	if _player != null and not _held:
		_player.active = not on


## Pulls their own head in, under a costume's.
func tuck_head() -> void:
	var skeleton := _model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null or skeleton.find_bone("head") < 0:
		return
	var tuck := HeadTuck.new()
	tuck.bone = skeleton.find_bone("head")
	skeleton.add_child(tuck)


## Keeps a head next to nothing, whatever the animation does to it.
class HeadTuck:
	extends SkeletonModifier3D
	var bone := 0

	func _process_modification_with_delta(_delta: float) -> void:
		get_skeleton().set_bone_pose_scale(bone, Vector3.ONE * 0.001)


## Freezes the person mid-pose (for the phone test), or lets them move again.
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
