class_name Repaint
## Repaints a colour family on a vertex-painted model: the hero's suit, the staff's polos (the web game's
## src/render/repaint.ts). The models carry their shading baked into the vertex colours, so every shade of one paint is
## a "family"; each vertex of it gets the new colour at the same brightness next to the family's own colour, so the
## folds and shadows stay.


## A copy of `mesh` (one surface) with its families in new colours. `family_of(r, g, b) -> int` says which family a
## colour (0..255) belongs to (-1: none); `bases` are the families' own paints, `paints` the new ones.
static func painted(mesh: ArrayMesh, family_of: Callable, bases: Array, paints: Array) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var lights := bases.map(func(base: String) -> float: return _light(Color(base).srgb_to_linear()))
	var to := paints.map(func(paint: String) -> Color: return Color(paint).srgb_to_linear())
	for i in colours.size():
		var c := colours[i]
		var family: int = family_of.call(c.r * 255.0, c.g * 255.0, c.b * 255.0)
		if family < 0:
			continue
		var shade: float = _light(c.srgb_to_linear()) / lights[family]
		var paint: Color = to[family]
		# (The alpha is kept: the farm vehicles keep a joint's number there.)
		colours[i] = Color(minf(1.0, paint.r * shade), minf(1.0, paint.g * shade), minf(1.0, paint.b * shade), c.a).linear_to_srgb()
	arrays[Mesh.ARRAY_COLOR] = colours
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	out.surface_set_material(0, mesh.surface_get_material(0))
	return out


static func _light(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
