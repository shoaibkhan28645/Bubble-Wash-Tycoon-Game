class_name FarmModels
## Willowbrook's Blender models (art/blender/farm.py), found by name: the buildings, the crops, the animals and what
## drives there. Several share each file; each stands on its own origin once taken out.

const PATH := "res://models/buildings/%s.glb"
const FILES := ["farm", "farm-village", "farm-props", "farm-poultry", "farm-dairy", "farm-vehicles", "farm-valley"]

static var _files := {}
static var _pieces := {}
static var _meshes := {}


## The model called `piece`, as it lies in its file (kept: copy it before moving anything).
static func original(piece: String) -> Node3D:
	if _pieces.is_empty():
		for file: String in FILES:
			var path := PATH % file
			var asked := ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
			_files[file] = ((ResourceLoader.load_threaded_get(path) if asked else load(path)) as PackedScene).instantiate()
			for child: Node in _files[file].get_children():
				_pieces[String(child.name)] = child
	return _pieces[piece]


## A copy of a model that stands still, in the shared toy paint.
static func piece(name: String) -> Node3D:
	var copy := original(name).duplicate() as Node3D
	copy.transform = Transform3D.IDENTITY
	for m: MeshInstance3D in copy.find_children("*", "MeshInstance3D", true, false):
		m.material_override = Kit.toy
	return copy


## A model's shape, all in one mesh about its own origin (for drawing many of it at once).
static func mesh(name: String) -> ArrayMesh:
	if not _meshes.has(name):
		var joined := Shape.new()
		var root := original(name)
		for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			joined.add(m.mesh, within(root, m), 1.0)
		_meshes[name] = joined.done()
	return _meshes[name]


## Starts reading the files in the background.
static func read_ahead() -> void:
	if _pieces.is_empty():
		for file: String in FILES:
			ResourceLoader.load_threaded_request(PATH % file)


## Lets go of everything read (the hero left the farm).
static func forget() -> void:
	for file: String in _files:
		(_files[file] as Node).free()
	_files.clear()
	_pieces.clear()
	_meshes.clear()


## Where `node` is within `root` (whichever way `root` itself is turned or placed).
static func within(root: Node3D, node: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var at := node
	while at != root:
		xf = at.transform * xf
		at = at.get_parent() as Node3D
	return xf


## Meshes joined into one, coloured per vertex (the colour's alpha is free for the shader's use).
class Shape:
	var _at := PackedVector3Array()
	var _normals := PackedVector3Array()
	var _colours := PackedColorArray()
	var _index := PackedInt32Array()

	func add(from: Mesh, xf: Transform3D, alpha: float) -> void:
		var turned := xf.basis.orthonormalized()
		for surface in from.get_surface_count():
			var arrays := from.surface_get_arrays(surface)
			var first := _at.size()
			var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var colours: Variant = arrays[Mesh.ARRAY_COLOR]
			for i in at.size():
				_at.append(xf * at[i])
				_normals.append((turned * normals[i]).normalized())
				var c: Color = colours[i] if colours != null and not colours.is_empty() else Color.WHITE
				_colours.append(Color(c, alpha))
			var index: Variant = arrays[Mesh.ARRAY_INDEX]
			for i in (index.size() if index != null and not index.is_empty() else at.size()):
				_index.append(first + (index[i] if index != null and not index.is_empty() else i))

	func box() -> AABB:
		var out := AABB(_at[0], Vector3.ZERO)
		for p in _at:
			out = out.expand(p)
		return out

	func done() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _at
		arrays[Mesh.ARRAY_NORMAL] = _normals
		arrays[Mesh.ARRAY_COLOR] = _colours
		arrays[Mesh.ARRAY_INDEX] = _index
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return out
