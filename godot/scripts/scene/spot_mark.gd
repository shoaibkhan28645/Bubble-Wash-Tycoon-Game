class_name SpotMark
extends Node3D
## A small dashed square on the ground, tinted, to stand on: an upgrade's, a ride's lever's (the web game's
## src/render/models/padModel.ts). It pulses gently, and is brighter while the hero stands on it.

static var _outline_mesh: ArrayMesh
static var _plane_mesh: PlaneMesh

var _outline := MeshInstance3D.new()
var _material := StandardMaterial3D.new()
var _time := 0.0


func _init(size: float, tint: Color) -> void:
	if _outline_mesh == null:
		_outline_mesh = PadView.dashes()
		_plane_mesh = PadView.plane()
	scale = Vector3.ONE * (size / PadView.SIZE)
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.albedo_color = Color(tint, 0.45)
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var base := MeshInstance3D.new()
	base.mesh = _plane_mesh
	base.material_override = _material
	base.scale = Vector3(PadView.SIZE, 1, PadView.SIZE)
	base.position.y = PadView.TOP - 0.01
	_outline.mesh = _outline_mesh
	_outline.material_override = Kit.flat
	for m: MeshInstance3D in [base, _outline]:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)


func update(dt: float, here: bool) -> void:
	_time += dt
	var s := 1.06 if here else 1.0 + sin(_time * 4.0) * 0.03
	_outline.scale = Vector3(s, 1, s)
	_material.albedo_color.a = 0.7 if here else 0.45
