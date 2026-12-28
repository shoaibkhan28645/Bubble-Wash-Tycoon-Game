class_name SpotMark
extends Node3D
## A small dashed square on the ground, tinted, to stand on: an upgrade's, a ride's lever's (the web game's
## src/render/models/padModel.ts). It pulses gently, and is brighter while the hero stands on it; it can fill up as the
## work done there goes on.

static var _outline_mesh: ArrayMesh
static var _plane_mesh: PlaneMesh

## How far the work there has got (0..1).
var progress := 0.0:
	set(share):
		if is_equal_approx(share, progress):
			return
		progress = share
		if _fill == null:
			_fill = MeshInstance3D.new()
			_fill.mesh = _plane_mesh
			_fill.material_override = PadView.filling()
			_fill.position.y = PadView.TOP - 0.005
			_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(_fill)
		var inner := PadView.SIZE - 0.3
		_fill.visible = share > 0.0
		_fill.scale = Vector3(maxf(0.001, inner * share), 1, inner)
		_fill.position.x = -inner / 2.0 + inner * share / 2.0
var _fill: MeshInstance3D = null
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


## One at a place in the town.
static func at(where: Vector2, size: float, tint: Color) -> SpotMark:
	var mark := SpotMark.new(size, tint)
	mark.position = Vector3(where.x, 0, where.y)
	return mark


func update(dt: float, here: bool) -> void:
	_time += dt
	var s := 1.06 if here else 1.0 + sin(_time * 4.0) * 0.03
	_outline.scale = Vector3(s, 1, s)
	_material.albedo_color.a = 0.7 if here else 0.45
