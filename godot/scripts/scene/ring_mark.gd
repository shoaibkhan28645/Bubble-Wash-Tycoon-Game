class_name RingMark
extends MeshInstance3D
## The ring round a ramp pad when its plane's ready to go (the web game's TimingRing): it closes in on the pad, over and
## over. Step onto the pad as it meets the pad's edge for a perfect take-off.

const SIDES := 48
const INNER := 0.93
const HEIGHT := 0.09

static var _shape: ArrayMesh
static var _paints := {}


func _init(at: Vector2) -> void:
	if _shape == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in SIDES:
			var a := Vector2.from_angle(TAU * i / SIDES)
			var b := Vector2.from_angle(TAU * (i + 1) / SIDES)
			for p: Vector2 in [a * INNER, a, b, a * INNER, b, b * INNER]:
				st.add_vertex(Vector3(p.x, 0, p.y))
		_shape = st.commit()
		for on_target: bool in [false, true]:
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(UiTheme.SUN if on_target else AirSign.PINK, 0.95)
			m.render_priority = 3
			_paints[on_target] = m
	mesh = _shape
	position = Vector3(at.x, HEIGHT, at.y)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## `ring`: {"radius", "on_target"}, or {} for none.
func show_ring(ring: Dictionary) -> void:
	visible = not ring.is_empty()
	if visible:
		scale = Vector3(ring.radius, 1, ring.radius)
		material_override = _paints[ring.on_target]
