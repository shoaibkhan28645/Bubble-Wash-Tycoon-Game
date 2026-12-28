class_name FarmSmoke
extends MultiMeshInstance3D
## Smoke curling from the farm's chimneys, and the feed truck's exhaust (the web game's src/render/farmMotion.ts): soft
## puffs that rise and swell, drift on the breeze and thin away, all drawn in one go.

const MOST := 56
const CHIMNEY := {"colour": Color("#f4f1ea"), "life": 3.2, "size": 1.1, "rise": 0.7}
const EXHAUST := {"colour": Color("#6b6f78"), "life": 1.1, "size": 0.55, "rise": 0.9}
## The breeze carries smoke this way (m/s).
const DRIFT := Vector3(0.35, 0, -0.12)


class Puff:
	var at: Vector3
	var turn: Basis
	var colour: Color
	var age := 0.0
	var life: float
	var size: float
	var rise: float


var _puffs: Array[Puff] = []


func _init() -> void:
	var ball := SphereMesh.new()
	ball.radius = 0.22
	ball.height = 0.44
	ball.radial_segments = 7
	ball.rings = 3
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = ball
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-500, -50, -500), Vector3(1000, 200, 1000))
	visible = false


func puff(at: Vector3, kind: Dictionary) -> void:
	if _puffs.size() >= MOST:
		return
	var p := Puff.new()
	p.at = at
	p.colour = kind.colour
	p.life = kind.life * (0.85 + randf() * 0.3)
	p.size = kind.size * (0.8 + randf() * 0.4)
	p.rise = kind.rise
	p.turn = Basis.from_euler(Vector3(randf() * 3.0, randf() * 3.0, 0))
	_puffs.append(p)


func update(dt: float) -> void:
	for i in range(_puffs.size() - 1, -1, -1):
		var p := _puffs[i]
		p.age += dt
		if p.age >= p.life:
			_puffs.remove_at(i)
	visible = not _puffs.is_empty()
	multimesh.visible_instance_count = _puffs.size()
	for i in _puffs.size():
		var p := _puffs[i]
		var k := p.age / p.life
		p.at += DRIFT * dt * (0.4 + k) + Vector3.UP * p.rise * dt * (1.0 - k * 0.5)
		multimesh.set_instance_transform(i, Transform3D(p.turn.scaled(Vector3.ONE * p.size * (0.5 + k * 1.3)), p.at))
		multimesh.set_instance_color(i, Color(p.colour, minf(1.0, k * 8.0) * (1.0 - k) * 0.75))
