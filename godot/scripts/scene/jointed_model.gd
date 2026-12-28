class_name JointedModel
extends MeshInstance3D
## A model with moving parts (an animal, a van, a fairground ride), drawn in one go: its parts are joined into one mesh and moved in
## the vertex shader (shaders/jointed.gdshader). Turn its joints with `turn` (and `at`), then call pose() once a frame.
## The model's parts hang from joints named <model>_<joint> (art/blender/farm.py); joint 0 is the body ("mesh").

const MOST_JOINTS := 18

static var _shader: Shader = load("res://shaders/jointed.gdshader")
## Model -> {"mesh", "box" (at rest), "ids" (joint -> its number), "parents", "at", "heights", "spots" (empty ones: the
## exhaust)}.
static var _made := {}

## Each joint's turn about its middle, and where its middle is (from its parent joint's).
var turn: Array[Basis] = []
var at: PackedVector3Array
## Its box at rest, and where nothing's drawn but something comes from (the exhaust's smoke).
var box: AABB
var spots: Dictionary
var ids: Dictionary
## How tall each joint's part is (a wheel's height gives its radius).
var heights: PackedFloat32Array
var _rest: PackedVector3Array
var _parents: PackedInt32Array
var _rows := PackedVector4Array()
var _now: Array[Transform3D] = []
var _material := ShaderMaterial.new()
var _shadow: MeshInstance3D = null
var _shadow_up := 0.0


## `shadow`: "round" (people and animals), "box" (vehicles), "real" (a building: cast by the sun) or "".
func _init(model: String, shadow := "") -> void:
	var made := _model_of(model)
	mesh = made.mesh
	box = made.box
	ids = made.ids
	spots = made.spots
	_rest = made.at
	at = _rest.duplicate()
	heights = made.heights
	_parents = made.parents
	turn.resize(at.size())
	turn.fill(Basis.IDENTITY)
	_now.resize(at.size())
	_rows.resize(MOST_JOINTS * 3)
	_material.shader = _shader
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow == "real" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (The mesh itself is written about each joint's middle: this is where it's really drawn.)
	custom_aabb = box.grow(0.6)
	if shadow == "round":
		_shadow = BlobShadow.make(box.size.x * 1.2, box.size.z * 1.15)
	elif shadow == "box":
		_shadow = BlobShadow.make(box.size.x + box.size.y * 0.35, box.size.z + box.size.y * 0.2, true)
	if _shadow != null:
		_shadow_up = _shadow.position.y
		add_child(_shadow)
	pose()


## The joint's number (-1: this model hasn't got it).
func joint(id: String) -> int:
	return ids.get(id, -1)


## Turns a joint by name (radians about its own x, y and z), and moves one this far from where it rests.
func spin(id: String, angles: Vector3) -> void:
	turn[ids[id]] = Basis.from_euler(angles, EULER_ORDER_XYZ)


func shift(id: String, by: Vector3) -> void:
	at[ids[id]] = _rest[ids[id]] + by


## Draws the joints where they've been turned.
func pose() -> void:
	for i in at.size():
		var t := Transform3D(turn[i], at[i])
		var parent := _parents[i]
		if parent >= 0:
			t = _now[parent] * t
		_now[i] = t
		var b := t.basis
		var o := t.origin
		_rows[i * 3] = Vector4(b.x.x, b.y.x, b.z.x, o.x)
		_rows[i * 3 + 1] = Vector4(b.x.y, b.y.y, b.z.y, o.y)
		_rows[i * 3 + 2] = Vector4(b.x.z, b.y.z, b.z.z, o.z)
	_material.set_shader_parameter("joints", _rows)


## Keeps its shadow flat on the ground when the model's been tipped, dropped or lifted (a cow lying down); it still
## turns the way the model faces, `heading`.
func shadow_flat(heading: float) -> void:
	_shadow.transform = transform.affine_inverse() * Transform3D(Basis(Vector3.UP, heading), Vector3(position.x, _shadow_up, position.z))


## Where a joint is now, in the model.
func where(i: int) -> Transform3D:
	return _now[i]


static func forget() -> void:
	_made.clear()


static func _model_of(model: String) -> Dictionary:
	if _made.has(model):
		return _made[model]
	var root := TownModels.original(model)
	var ids_ := {"mesh": 0}
	var parents := PackedInt32Array([-1])
	var middles := PackedVector3Array([Vector3.ZERO])
	var tall := PackedFloat32Array([0.0])
	var empty := {}
	var shape := TownModels.Shape.new()
	var rest := TownModels.Shape.new()
	# (The body: a model may have it in two meshes, "<model>_mesh" and "<model>_mesh_001".)
	for part: Node in root.get_children():
		if part is MeshInstance3D:
			var body := part as MeshInstance3D
			shape.add(body.mesh, body.transform, 0.0)
			rest.add(body.mesh, body.transform, 0.0)
	var walk := func(node: Node3D, parent: int, middle: Vector3, again: Callable) -> void:
		for child: Node3D in node.get_children():
			if child is MeshInstance3D:
				continue
			var id := String(child.name).trim_prefix(model + "_")
			var here := middle + child.position
			if child.get_child_count() == 0:
				empty[id] = here
				continue
			var number := parents.size()
			ids_[id] = number
			parents.append(parent)
			middles.append(child.position)
			tall.append(0.0)
			for part: Node in child.get_children():
				if part is MeshInstance3D:
					var m := part as MeshInstance3D
					shape.add(m.mesh, m.transform, number / 255.0)
					rest.add(m.mesh, Transform3D(Basis.IDENTITY, here) * m.transform, 0.0)
					tall[number] = (m.transform * m.mesh.get_aabb()).size.y
			again.call(child, number, here, again)
	walk.call(root, -1, Vector3.ZERO, walk)
	assert(parents.size() <= MOST_JOINTS)
	_made[model] = {"mesh": shape.done(), "box": rest.box(), "ids": ids_, "parents": parents, "at": middles, "heights": tall, "spots": empty}
	return _made[model]
