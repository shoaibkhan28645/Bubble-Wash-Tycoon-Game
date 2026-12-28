class_name Plate
## A painted sign: words on a rounded board, with a soap bubble on its left if asked for (the web game's
## src/render/models/kit.ts plate). The board is a small mesh coloured per vertex, so it's sharp at any size and there's
## no picture to paint while the game loads.

## Signs are laid out on a board this many units wide, as on the web.
const WIDE := 256.0
const CORNER_STEPS := 5
const FONT_SIZE := 96
## The corners, anticlockwise from the top right (as the arcs are drawn).
const CORNERS: Array[Vector2] = [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]


## The words of the signs that light up after dark, painted a little grey by day (see `shine`).
const BY_DAY := Color(0.8, 0.8, 0.82)


## A sign `width` x `height` metres, facing +z. `lit`: it lights up after dark (Starlight Fun Park's).
static func make(text: String, width: float, height: float, colour: Color, bubble := true, lit := false) -> Node3D:
	var k := width / WIDE
	var h := roundf(WIDE * height / width)
	var group := Node3D.new()
	var board := MeshInstance3D.new()
	# (The board of a sign that lights up is marked with its colour's alpha: shaders/evening.gdshader.)
	board.mesh = _board(Vector2(WIDE, h), k, Color(colour, 0.0) if lit else colour, bubble)
	board.material_override = Kit.evening if lit else Kit.toy
	group.add_child(board)
	var lines := text.split("\n")
	var longest := 1
	for line in lines:
		longest = maxi(longest, line.length())
	var size := minf(54.0, minf(h * 0.62 / lines.size(), 330.0 / longest))
	var words := Label3D.new()
	words.text = text
	words.font = UiTheme.body
	words.font_size = FONT_SIZE
	words.outline_size = 0
	words.modulate = BY_DAY if lit else Color.WHITE
	words.shaded = not lit
	words.name = "words"
	words.pixel_size = size * k / FONT_SIZE
	words.line_spacing = FONT_SIZE * 1.05 - words.font.get_height(FONT_SIZE)
	words.position = Vector3(((150.0 if bubble else 128.0) - 128.0) * k, -2.0 * k, 0.02)
	words.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.add_child(words)
	return group


## Lights a sign's words up (0 by day, 1 at night); its board does it by itself.
static func shine(plate: Node3D, night: float) -> void:
	(plate.get_node("words") as Label3D).modulate = BY_DAY.lerp(Color.WHITE, night)


## The board: a rounded rectangle 4 units in from the edge, with the bubble (a ring and its shine) just in front.
static func _board(size: Vector2, k: float, colour: Color, bubble: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	st.set_color(colour)
	var radius := minf(22.0, size.y / 4.0)
	var half := size / 2.0 - Vector2.ONE * (4.0 + radius)
	var edge: Array[Vector2] = []
	for corner in 4:
		var middle: Vector2 = half * CORNERS[corner]
		for i in CORNER_STEPS + 1:
			edge.append(middle + Vector2.from_angle(PI / 2.0 * (corner + i / float(CORNER_STEPS))) * radius)
	_fan(st, Vector2.ZERO, edge, k, 0.0)
	if bubble:
		st.set_color(colour.lerp(Color.WHITE, 0.85))
		var at := Vector2(46.0 - size.x / 2.0, 0.0)
		var ring := minf(22.0, size.y / 4.0)
		for i in 20:
			var a := Vector2.from_angle(TAU * i / 20.0)
			var b := Vector2.from_angle(TAU * (i + 1) / 20.0)
			for p: Vector2 in [a * (ring - 3), b * (ring + 3), a * (ring + 3), a * (ring - 3), b * (ring - 3), b * (ring + 3)]:
				st.add_vertex(Vector3((at + p).x * k, (at + p).y * k, 0.01))
		var dot: Array[Vector2] = []
		for i in 10:
			dot.append(Vector2(39.0 - size.x / 2.0, 7.0) + Vector2.from_angle(TAU * i / 10.0) * 6.0)
		_fan(st, Vector2(39.0 - size.x / 2.0, 7.0), dot, k, 0.01)
	return st.commit()


## A filled shape round `middle`, its edge given anticlockwise.
static func _fan(st: SurfaceTool, middle: Vector2, edge: Array[Vector2], k: float, z: float) -> void:
	for i in edge.size():
		for p: Vector2 in [middle, edge[(i + 1) % edge.size()], edge[i]]:
			st.add_vertex(Vector3(p.x * k, p.y * k, z))
