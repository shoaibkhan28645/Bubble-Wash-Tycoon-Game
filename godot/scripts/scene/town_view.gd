class_name TownView
extends Node3D
## What one town adds to the scene every town shares (scripts/town_scene.gd): its buildings, who comes and goes there
## and what they drive, what people carry, its music. RoadsideView is the car wash, FarmView is Willowbrook, ParkView is
## Starlight; each fills in the functions below.

var look: Look
var labels: WorldLabels
var particles: Particles
## What the town's seen through, and what plays its sounds (set by the scene once they're there).
var camera: Camera3D = null
var sounds: Sounds = null


## The drawing of the town these rules play.
static func of(rules: TownRules, its_look: Look, its_labels: WorldLabels, its_particles: Particles) -> TownView:
	var view: TownView = FarmView.new(rules) if rules is FarmRules else ParkView.new(rules) if rules is ParkRules else RoadsideView.new(rules)
	view.look = its_look
	view.labels = its_labels
	view.particles = its_particles
	view.begin()
	return view


## Its ground and scenery, exported from the web game (scripts/export-godot-scene.cjs): the model, and beside it its
## sun, sky and fog.
static func land(town: String) -> String:
	return "res://exported/%s_start" % town


# --- The town's own ------------------------------------------------------------------------------------------------


## Makes what's there from the start (the look, labels and particles are set).
func begin() -> void:
	pass


## The land as it was exported, before it goes into the scene.
func prepare_land(_land: Node3D) -> void:
	pass


## The town's music (a track of data/audio.json).
func track() -> String:
	return ""


## Seconds a building takes to pop in when it's bought.
func reveal_seconds() -> float:
	return 0.45


## What people carry on their backs here: kind -> its parts (Kit.mesh).
func items() -> Dictionary:
	return {}


## Puts up what a pad builds. Returns the building, to pop in, or null if there's nothing to pop (staff, a field).
func build(_id: String) -> Node3D:
	return null


## One frame of everything of the town's own.
func update(_dt: float) -> void:
	pass


## Stacks that aren't on anyone's back: [[Array[String] of kinds, Transform3D, (i: int) -> Vector3]].
func piles() -> Array:
	return []


## The stations with a progress ring over them.
func rings() -> Array:
	return []


## Customers with a mood bubble: [{"who", "left" (their patience, 0..1), "vip", "at": Vector3}].
func moods() -> Array:
	return []


## The model of one of a rush job's things (a hen, a calf), or null to draw it from its parts.
func job_thing(_kind: String) -> Node3D:
	return null


## The `i`-th person a rush job is about: someone lost (a `child`, where there are children), or someone waiting.
func job_person(i: int, _child: bool) -> PersonView:
	return VisitorsView.person(i, look)


## Dresses up someone who works here (the park's mascot).
func dress(_role: String, _person: PersonView) -> void:
	pass


## Where the camera looks, for a hero at `hero_at`.
func focus(hero_at: Vector2) -> Vector2:
	return hero_at


## Draws what the town will show later once behind the loading screen, around `ahead` (on `stage`).
func warm(_stage: Node3D, _ahead: Vector3) -> void:
	pass


## Reads the models not used yet, in the background.
func read_ahead() -> void:
	pass


## Who's about, for the log ("5 cars").
func about() -> String:
	return ""


## The phone test hides people, or whatever drives here.
func hide_for_test(_people: bool, _vehicles: bool) -> void:
	pass
