class_name Kit
## Small models built in code from coloured boxes and discs, merged into one mesh coloured per vertex: the web game's
## src/render/models/build.ts (box, cylinder, mergeParts). Colours go in as their hex values (the Compatibility
## renderer lights in sRGB space, as the imported models' vertex colours are).

## One material for every vertex-coloured mesh made here: lit, matt.
static var toy: StandardMaterial3D = _toy(false)
## The same, unlit (the web game's MeshBasicMaterial: pads, bills and sparks in flight).
static var flat: StandardMaterial3D = _toy(true)


static func _toy(unshaded: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


## A part: {"box": Vector3 size} or {"disc": [radius, height, sides]}, with "color" (hex), "at" (Vector3) and
## optional "turn" (Vector3, radians, in three.js's XYZ order).
static func mesh(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Dictionary in parts:
		var colour := Color(part.color)
		var turn: Vector3 = part.get("turn", Vector3.ZERO)
		var basis := Basis.from_euler(turn, EULER_ORDER_XYZ)
		var xf := Transform3D(basis, part.get("at", Vector3.ZERO))
		if part.has("box"):
			_box(st, part.box, xf, colour)
		else:
			_disc(st, part.disc[0], part.disc[1], int(part.disc[2]), xf, colour)
	st.generate_normals()
	return st.commit()


static func _quad(st: SurfaceTool, xf: Transform3D, colour: Color, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v in [a, b, c, a, c, d]:
		st.set_color(colour)
		st.add_vertex(xf * v)


static func _box(st: SurfaceTool, size: Vector3, xf: Transform3D, colour: Color) -> void:
	var h := size / 2.0
	var x := h.x
	var y := h.y
	var z := h.z
	# Each face wound clockwise seen from outside (Godot's front faces).
	_quad(st, xf, colour, Vector3(-x, y, -z), Vector3(x, y, -z), Vector3(x, y, z), Vector3(-x, y, z))
	_quad(st, xf, colour, Vector3(-x, -y, z), Vector3(x, -y, z), Vector3(x, -y, -z), Vector3(-x, -y, -z))
	_quad(st, xf, colour, Vector3(-x, y, z), Vector3(x, y, z), Vector3(x, -y, z), Vector3(-x, -y, z))
	_quad(st, xf, colour, Vector3(x, y, -z), Vector3(-x, y, -z), Vector3(-x, -y, -z), Vector3(x, -y, -z))
	_quad(st, xf, colour, Vector3(x, y, z), Vector3(x, y, -z), Vector3(x, -y, -z), Vector3(x, -y, z))
	_quad(st, xf, colour, Vector3(-x, y, -z), Vector3(-x, y, z), Vector3(-x, -y, z), Vector3(-x, -y, -z))


static func _disc(st: SurfaceTool, radius: float, height: float, sides: int, xf: Transform3D, colour: Color) -> void:
	var top := height / 2.0
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var p0 := Vector3(sin(a0) * radius, 0, cos(a0) * radius)
		var p1 := Vector3(sin(a1) * radius, 0, cos(a1) * radius)
		var up := Vector3(0, top, 0)
		# Top and bottom fans, and the side.
		for v in [up, p1 + up, p0 + up]:
			st.set_color(colour)
			st.add_vertex(xf * v)
		for v in [-up, p0 - up, p1 - up]:
			st.set_color(colour)
			st.add_vertex(xf * v)
		_quad(st, xf, colour, p0 + up, p1 + up, p1 - up, p0 - up)

