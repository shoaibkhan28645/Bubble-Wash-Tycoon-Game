class_name Kit
## Small models built in code from coloured boxes and discs, merged into one mesh coloured per vertex: the web game's
## src/render/models/build.ts (box, cylinder, mergeParts). Colours go in as their hex values (the Compatibility
## renderer lights in sRGB space, as the imported models' vertex colours are).

## One material for every vertex-coloured mesh made here: lit, matt.
static var toy: StandardMaterial3D = _toy(false)
## The same, unlit (the web game's MeshBasicMaterial: pads, bills and sparks in flight).
static var flat: StandardMaterial3D = _toy(true)
## The first, for Starlight Fun Park: its bulbs and signs light up after dark (shaders/evening.gdshader).
static var evening: ShaderMaterial = _shaded("res://shaders/evening.gdshader")
## The first, for what the hero holds and carries (see in_front).
static var toy_in_front: StandardMaterial3D = in_front(_toy(false))


static func _toy(unshaded: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


static func _shaded(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	return m


## The hero's own things: drawn last of all that's solid, marking the pixels they show in, so the shape that shows
## where the hero is hidden (shaders/see_through.gdshader) never goes over them.
static func in_front(m: BaseMaterial3D) -> BaseMaterial3D:
	m.render_priority = 100
	m.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
	m.stencil_flags = BaseMaterial3D.STENCIL_FLAG_WRITE
	m.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_ALWAYS
	m.stencil_reference = 1
	return m


## A part: {"box": Vector3 size}, {"disc": [radius, height, sides]}, {"ball": [radius, sides]} or {"flat": Rect2 on the
## ground, x and z}, with "color" (hex), "at" (Vector3) and optional "turn" (Vector3, radians, in three.js's XYZ order).
static func mesh(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add(st, parts)
	st.generate_normals()
	return st.commit()


## A mesh made elsewhere with more parts added, all one surface.
static func join(to: ArrayMesh, parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.append_from(to, 0, Transform3D.IDENTITY)
	st.append_from(mesh(parts), 0, Transform3D.IDENTITY)
	return st.commit()


static func _add(st: SurfaceTool, parts: Array) -> void:
	for part: Dictionary in parts:
		var colour := Color(part.color)
		var turn: Vector3 = part.get("turn", Vector3.ZERO)
		var basis := Basis.from_euler(turn, EULER_ORDER_XYZ)
		var xf := Transform3D(basis, part.get("at", Vector3.ZERO))
		if part.has("box"):
			_box(st, part.box, xf, colour)
		elif part.has("ball"):
			_ball(st, part.ball[0], int(part.ball[1]), xf, colour)
		elif part.has("flat"):
			var r: Rect2 = part.flat
			_quad(st, xf, colour, Vector3(r.position.x, 0, r.position.y), Vector3(r.end.x, 0, r.position.y), Vector3(r.end.x, 0, r.end.y), Vector3(r.position.x, 0, r.end.y))
		else:
			_disc(st, part.disc[0], part.disc[1], int(part.disc[2]), xf, colour)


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


## A ball: rings from pole to pole.
static func _ball(st: SurfaceTool, radius: float, sides: int, xf: Transform3D, colour: Color) -> void:
	var rings := maxi(3, ceili(sides * 0.75))
	var point := func(ring: int, side: int) -> Vector3:
		var down := PI * ring / rings
		var round := TAU * side / sides
		return Vector3(sin(down) * sin(round), cos(down), sin(down) * cos(round)) * radius
	for ring in rings:
		for side in sides:
			var a: Vector3 = point.call(ring, side)
			var b: Vector3 = point.call(ring, side + 1)
			var c: Vector3 = point.call(ring + 1, side + 1)
			var d: Vector3 = point.call(ring + 1, side)
			# (The caps' quads come to a point: one triangle each.)
			for v: Vector3 in ([a, c, d] if ring == 0 else ([a, b, d] if ring == rings - 1 else [a, b, c, a, c, d])):
				st.set_color(colour)
				st.add_vertex(xf * v)
