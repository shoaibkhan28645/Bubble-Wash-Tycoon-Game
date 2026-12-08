class_name Particles
extends Node3D
## Pooled particles drawn as one MultiMesh per kind: sparkles and confetti flung out when something's built or a car
## is finished, soap bubbles over a car being washed, water drops, exhaust puffs, and notes arcing from a pile to the
## player or from the player into a pad. The web game's src/render/effects/particles.ts.

const GRAVITY := {"sparkle": -9.0, "bubble": 1.2, "bill": -12.0, "water": -14.0, "confetti": -5.0, "smoke": 0.9}
## How fast each kind slows down in the air (bubbles float, confetti flutters).
const DRAG := {"bubble": 2.5, "confetti": 1.8, "smoke": 2.2}
const TINTS := {
	"sparkle": ["#fff6b0", "#ffffff", "#ffd85c", "#bfe9ff"],
	"confetti": ["#ff8fc8", "#5bbcff", "#ffd24a", "#7ee0c3", "#b79cff"],
	"smoke": ["#d9dde2", "#c4c9d0", "#e8ebee", "#b8bec6"],
}
const POOL := 96


class Particle:
	var active := false
	var fly := false
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var age := 0.0
	var life := 1.0
	var size := 1.0
	var spin := 0.0


## Each kind: {"mesh": MultiMeshInstance3D, "items": Array[Particle]}.
var _pools := {}


func _init() -> void:
	_add_kind("sparkle", _octahedron(0.14), _material(Color("#fff6b0"), 1.0, true))
	_add_kind("bubble", _sphere(0.16), _material(Color.WHITE, 0.85, false))
	_add_kind("bill", CashView.note(), Kit.flat)
	_add_kind("water", _octahedron(0.07), _material(Color("#8fd3ff"), 0.85, false))
	var confetti := BoxMesh.new()
	confetti.size = Vector3(0.16, 0.02, 0.1)
	_add_kind("confetti", confetti, _material(Color.WHITE, 1.0, true))
	_add_kind("smoke", _sphere(0.17), _material(Color.WHITE, 0.6, false))


## A soft puff of exhaust from a car's pipe at `at`, blown out along `back` (a car pulling away).
func puff(at: Vector3, back: Vector3, count := 6) -> void:
	for i in count:
		var p := _take("smoke")
		if p == null:
			return
		p.fly = false
		p.pos = Vector3(at.x + (randf() - 0.5) * 0.12, at.y + randf() * 0.06, at.z + (randf() - 0.5) * 0.12)
		# Some blown further than others, so the puff trails out behind the car.
		var out := 0.5 + randf() * 1.6
		p.vel = Vector3(back.x * out + (randf() - 0.5) * 1.1, 0.3 + randf() * 0.7, back.z * out + (randf() - 0.5) * 1.1)
		p.life = 0.9 + randf() * 0.6
		p.size = 0.55 + randf() * 0.7 + i * 0.08
		p.spin *= 0.3


## Particles flung outward from a point.
func burst(kind: String, at: Vector3, count: int, speed := 4.0, spread := 0.4) -> void:
	for i in count:
		var p := _take(kind)
		if p == null:
			return
		p.fly = false
		p.pos = Vector3(at.x + (randf() - 0.5) * spread, at.y, at.z + (randf() - 0.5) * spread)
		var angle := randf() * TAU
		var out := speed * (0.3 + randf() * 0.7)
		p.vel = Vector3(cos(angle) * out, speed * (0.6 + randf() * 0.8), sin(angle) * out)
		match kind:
			"bubble":
				p.life = 0.9 + randf() * 0.6
				p.size = 0.6 + randf() * 0.9
			"confetti":
				p.life = 1.4 + randf() * 0.6
				p.size = 0.7 + randf() * 0.6
			_:
				p.life = 0.6 + randf() * 0.4
				p.size = 0.7 + randf() * 0.6


## One particle arcing from a point to another (notes into a pad, bills to the player).
func fly(kind: String, from: Vector3, to: Vector3, duration := 0.45) -> void:
	var p := _take(kind)
	if p == null:
		return
	p.fly = true
	p.from = from
	p.to = to
	p.pos = from
	p.life = duration
	p.size = 1.0


## How many are in the air.
func live() -> int:
	var n := 0
	for kind in _pools:
		n += _pools[kind].live
	return n


func step(dt: float) -> void:
	for kind: String in _pools:
		var pool: Dictionary = _pools[kind]
		var mm := (pool.mesh as MultiMeshInstance3D).multimesh
		# Nothing of this kind in the air, now or last frame: nothing to do.
		if pool.live == 0 and mm.visible_instance_count == 0:
			continue
		var n := 0
		for p: Particle in pool.items:
			if not p.active:
				continue
			p.age += dt
			if p.age >= p.life:
				p.active = false
				pool.live -= 1
				continue
			var t := p.age / p.life
			if p.fly:
				p.pos = p.from.lerp(p.to, t)
				p.pos.y += sin(t * PI) * 1.2
			else:
				p.vel.y += GRAVITY[kind] * dt
				if DRAG.has(kind):
					p.vel *= maxf(0.0, 1.0 - dt * DRAG[kind])
				p.pos += p.vel * dt
			# Smoke swells as it drifts, then thins away; the rest shrink as they fall.
			var scale := p.size * (1.0 if p.fly else ((0.5 + 1.8 * t) * (1.0 - t * t) if kind == "smoke" else 1.0 - t * t))
			var basis := Basis.from_euler(Vector3(p.spin * p.age, p.spin * p.age * 0.7, 0), EULER_ORDER_XYZ).scaled(Vector3.ONE * maxf(0.001, scale))
			mm.set_instance_transform(n, Transform3D(basis, p.pos))
			n += 1
		if n == 0 and mm.visible_instance_count == 0:
			continue
		mm.visible_instance_count = n
		# Kinds with nothing flying aren't drawn.
		pool.mesh.visible = n > 0


func _add_kind(kind: String, mesh: Mesh, material: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = POOL
	mm.visible_instance_count = 0
	var tints: Array = TINTS.get(kind, ["#ffffff"])
	for i in POOL:
		mm.set_instance_color(i, Color(tints[i % tints.size()]))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	# They fly anywhere: never culled.
	node.custom_aabb = AABB(Vector3(-500, -50, -500), Vector3(1000, 200, 1000))
	add_child(node)
	var items: Array[Particle] = []
	for i in POOL:
		items.append(Particle.new())
	_pools[kind] = {"mesh": node, "items": items, "live": 0}


func _take(kind: String) -> Particle:
	var pool: Dictionary = _pools[kind]
	for p: Particle in pool.items:
		if not p.active:
			pool.live += 1
			p.active = true
			p.age = 0.0
			p.spin = (randf() - 0.5) * 12.0
			return p
	return null


## Unlit, coloured per particle (`base` times its tint); see-through below `alpha` 1.
static func _material(base: Color, alpha: float, depth_write: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(base, alpha)
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY if not depth_write else BaseMaterial3D.DEPTH_DRAW_ALWAYS
	return m


static func _sphere(radius: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 8
	s.rings = 4
	return s


static func _octahedron(radius: float) -> ArrayMesh:
	var r := radius
	var tips := [Vector3(r, 0, 0), Vector3(0, 0, r), Vector3(-r, 0, 0), Vector3(0, 0, -r)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var a: Vector3 = tips[i]
		var b: Vector3 = tips[(i + 1) % 4]
		for v in [Vector3(0, r, 0), a, b, Vector3(0, -r, 0), b, a]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()
