class_name Fireworks
extends MultiMeshInstance3D
## Fireworks over Starlight Lake (the web game's src/render/effects/fireworks.ts): rockets climb from the barge trailing
## sparks, then burst into a ball of coloured stars that drift down and fade. One pooled MultiMesh, unlit so it's bright
## against the evening.

const POOL := 420
const COLOURS: Array[Color] = [Color("#ff5fa8"), Color("#ffd24a"), Color("#5bbcff"), Color("#7ee0c3"), Color("#c9a7ff"), Color("#ffffff"), Color("#ff8a5c")]
const TRAIL := Color("#ffe9a8")
## How hard the stars fall, and how fast the air slows them.
const FALL := 2.6
const DRAG := 1.3


class Spark:
	var at: Vector3
	var going: Vector3
	var age := 0.0
	var life := 1.0
	var size := 1.0
	var colour := TRAIL
	## A rocket on its way up bursts when its fuse runs out, in this colour.
	var rocket := false
	var fuse := 0.0
	var burst := TRAIL


## A rocket burst: `on_burst(at)`, for a bang.
var on_burst: Callable = func(_at: Vector3) -> void: pass
var _stars: int = Data.tuning.park.fireworks.sparks
var _live: Array[Spark] = []
var _spare: Array[Spark] = []


func _init() -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _star()
	multimesh.instance_count = POOL
	multimesh.visible_instance_count = 0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.disable_fog = true
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-15, -2, -15), Vector3(30, 40, 30))
	visible = false


## A small gem with eight faces.
static func _star() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := 0.22
	for side in 4:
		var a := Vector3(cos(side * PI / 2.0), 0, sin(side * PI / 2.0)) * r
		var b := Vector3(cos((side + 1) * PI / 2.0), 0, sin((side + 1) * PI / 2.0)) * r
		for v: Vector3 in [Vector3(0, r, 0), a, b, Vector3(0, -r, 0), b, a]:
			st.set_color(Color.WHITE)
			st.add_vertex(v)
	return st.commit()


## A rocket from `from` (about this node), bursting about `height` metres up.
func launch(from: Vector3, height: float) -> void:
	var s := _take()
	if s == null:
		return
	var climb := 13.0 + randf() * 3.0
	s.rocket = true
	s.at = from
	s.going = Vector3((randf() - 0.5) * 2.4, climb, (randf() - 0.5) * 1.6)
	s.fuse = height / climb
	s.size = 1.2
	s.colour = TRAIL
	s.burst = COLOURS.pick_random()


## Shows a spark, to be drawn once behind the loading screen; `update` hides it again.
func warm() -> void:
	multimesh.set_instance_transform(0, Transform3D.IDENTITY)
	multimesh.set_instance_color(0, Color.WHITE)
	multimesh.visible_instance_count = 1
	visible = true


func update(dt: float) -> void:
	if _live.is_empty():
		visible = false
		return
	# (Those lit while going through them join in next frame.)
	var now := _live
	_live = []
	var n := 0
	for s in now:
		s.age += dt
		if s.rocket:
			s.at += s.going * dt
			# A spark or two left behind on the way up.
			if randf() < 0.6:
				_spark(s.at, Vector3((randf() - 0.5) * 0.6, -1, (randf() - 0.5) * 0.6), TRAIL, 0.35, 0.45, now.size())
			if s.age >= s.fuse:
				_burst(s.at, s.burst, now.size())
				_spare.append(s)
				continue
		else:
			if s.age >= s.life:
				_spare.append(s)
				continue
			s.going.y -= FALL * dt
			s.going *= maxf(0.0, 1.0 - DRAG * dt)
			s.at += s.going * dt
		_live.append(s)
		var t := s.age / s.life
		# The stars twinkle as they fade.
		var big := s.size if s.rocket else s.size * (1.0 - t * t) * (0.75 + 0.25 * sin(s.age * 30.0 + s.at.x))
		multimesh.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3.ONE * maxf(0.001, big)), s.at))
		multimesh.set_instance_color(n, s.colour)
		n += 1
	multimesh.visible_instance_count = n
	visible = n > 0


## A ball of stars, each flying out its own way, a third of them in a second colour now and then.
func _burst(at: Vector3, colour: Color, busy: int) -> void:
	var second: Color = COLOURS.pick_random() if randf() < 0.4 else colour
	# A bright flash at the middle as it goes off.
	_spark(at, Vector3.ZERO, colour, 0.22, 5.0, busy)
	for i in _stars:
		var u := randf() * 2.0 - 1.0
		var a := randf() * TAU
		var r := sqrt(1.0 - u * u)
		var speed := 5.5 + randf() * 1.5
		_spark(at, Vector3(r * cos(a) * speed, u * speed + 1.0, r * sin(a) * speed), second if i % 3 == 0 else colour, 1.3 + randf() * 0.7, 1.25, busy)
	on_burst.call(at)


func _spark(at: Vector3, going: Vector3, colour: Color, life: float, size: float, busy: int) -> void:
	var s := _take(busy)
	if s == null:
		return
	s.rocket = false
	s.at = at
	s.going = going
	s.life = life
	s.size = size
	s.colour = colour


## One more spark, or null when they're all in the air (`busy`: those still being gone through).
func _take(busy := 0) -> Spark:
	if _live.size() + busy >= POOL:
		return null
	var s: Spark = _spare.pop_back() if not _spare.is_empty() else Spark.new()
	s.age = 0.0
	_live.append(s)
	return s
