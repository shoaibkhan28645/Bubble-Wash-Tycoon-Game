class_name FuelTruckView
extends JointedModel
## A fuel truck by a stand (the web game's FuelTruck): the amber light on its cab goes round while a plane wants fuel; the
## reel turns, and the hose runs up to the wing, while it's fuelling.

const HOSE_RADIUS := 0.07
const HOSE_COLOUR := "#2b2f38"

static var _hose_mesh: ArrayMesh

var _hose := MeshInstance3D.new()


func _init(at_: Vector2) -> void:
	super("sp_fuel", "real")
	position = Vector3(at_.x, 0, at_.y)
	if _hose_mesh == null:
		_hose_mesh = Kit.mesh([{"disc": [HOSE_RADIUS, 1.0, 8], "color": HOSE_COLOUR, "turn": Vector3(PI / 2.0, 0, 0)}])
	_hose.mesh = _hose_mesh
	_hose.material_override = Kit.toy
	_hose.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hose.visible = false
	add_child(_hose)


## One frame: a plane wants fuel from it; and its hose's end on the wing while it's fuelling (or null).
func serve(dt: float, wanted: bool, wing: Variant) -> void:
	_hose.visible = wing != null
	if not wanted and wing == null:
		return
	turn[joint("beacon")] *= Basis(Vector3.UP, dt * 7.0)
	if wing != null:
		turn[joint("reel")] *= Basis(Vector3.RIGHT, -dt * 2.4)
		var from: Vector3 = spots.nozzle
		var to: Vector3 = wing - position
		_hose.transform = Transform3D(Basis.looking_at(to - from, Vector3.UP) * Basis.from_scale(Vector3(1, 1, from.distance_to(to))), (from + to) / 2.0)
	pose()
