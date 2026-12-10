class_name UpgradeSpots
extends Node3D
## The upgrade pads on the lot (the web game's src/systems/upgrades.ts showAvailable, with src/render/models/padModel.ts):
## a smaller dashed square with a sky-blue tint beside each station (and the staff room), pulsing gently, with a
## "⬆" sign over it; brighter while the hero stands on it.

## The upgrade pad's size (metres) and tint.
const SIZE := 1.5
const TINT := Color("#6cc4ff")

var _upgrades: UpgradeSystem
var _labels: WorldLabels
## id -> {"node": Node3D, "outline": MeshInstance3D, "material": StandardMaterial3D}
var _spots := {}
var _time := 0.0
static var _outline_mesh: ArrayMesh
static var _plane_mesh: PlaneMesh


func _init(upgrades: UpgradeSystem, labels: WorldLabels) -> void:
	_upgrades = upgrades
	_labels = labels
	name = "UpgradeSpots"


func update(dt: float) -> void:
	_time += dt
	for id: String in _upgrades.shown:
		if not _spots.has(id):
			_add(id, _upgrades.shown[id])
	var pulse := 1.0 + sin(_time * 4.0) * 0.03
	for id: String in _spots:
		var spot: Dictionary = _spots[id]
		var here := _upgrades.standing_on == id
		var s := 1.06 if here else pulse
		(spot.outline as MeshInstance3D).scale = Vector3(s, 1, s)
		(spot.material as StandardMaterial3D).albedo_color.a = 0.7 if here else 0.45


func _add(id: String, at: Vector2) -> void:
	if _outline_mesh == null:
		_outline_mesh = PadView.dashes()
		_plane_mesh = PadView.plane()
	var node := Node3D.new()
	node.position = Vector3(at.x, 0, at.y)
	node.scale = Vector3.ONE * (SIZE / PadView.SIZE)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(TINT, 0.45)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var base := MeshInstance3D.new()
	base.mesh = _plane_mesh
	base.material_override = material
	base.scale = Vector3(PadView.SIZE, 1, PadView.SIZE)
	base.position.y = PadView.TOP - 0.01
	var outline := MeshInstance3D.new()
	outline.mesh = _outline_mesh
	outline.material_override = Kit.flat
	for m in [base, outline]:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(m)
	add_child(node)
	# The sign: an aqua pill, "⬆" (the staff room's says so).
	var pill := PanelContainer.new()
	var box := UiTheme.panel(UiTheme.AQUA, 999, 2, 2)
	box.content_margin_left = 9 * UiTheme.PX
	box.content_margin_right = 9 * UiTheme.PX
	box.content_margin_top = 2 * UiTheme.PX
	box.content_margin_bottom = 3 * UiTheme.PX
	pill.add_theme_stylebox_override("panel", box)
	pill.add_child(UiTheme.label("⬆ Staff room" if id == "staffRoom" else "⬆", 14, Color.WHITE))
	_labels.add(pill, Vector3(at.x, 0.3, at.y + 1.0))
	_spots[id] = {"node": node, "outline": outline, "material": material}
