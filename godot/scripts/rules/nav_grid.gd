class_name NavGrid
extends RefCounted
## Walkable grid over the lot for staff: blocked cells are the solid props grown by the walker's radius. The search
## (Godot's AStarGrid2D, diagonals only where both cells beside them are free, as the web game's) finds a path around
## them, then the path is straightened where there's a clear line. The web game's src/systems/nav.ts (its paved-path
## costs, used in the park, come with the park).

const CELL := 0.5
## A cell whose middle is right on an obstacle's grown edge is free. Rectangles here are single precision (the web's are
## double), so "right on it" allows for this much rounding (in cells).
const EDGE := 0.0001

var _bounds: Rect2
var _cols: int
var _rows: int
var _grid := AStarGrid2D.new()


func _init(bounds: Rect2, obstacles: Array[Rect2], radius: float) -> void:
	_bounds = bounds
	_cols = ceili(bounds.size.x / CELL)
	_rows = ceili(bounds.size.y / CELL)
	_grid.region = Rect2i(0, 0, _cols, _rows)
	_grid.cell_size = Vector2.ONE
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()
	# A cell is blocked if its middle is inside an obstacle grown by the radius.
	for o in obstacles:
		var c0 := maxi(0, floori((o.position.x - radius - bounds.position.x) / CELL - 0.5 + EDGE) + 1)
		var c1 := mini(_cols - 1, ceili((o.end.x + radius - bounds.position.x) / CELL - 0.5 - EDGE) - 1)
		var r0 := maxi(0, floori((o.position.y - radius - bounds.position.y) / CELL - 0.5 + EDGE) + 1)
		var r1 := mini(_rows - 1, ceili((o.end.y + radius - bounds.position.y) / CELL - 0.5 - EDGE) - 1)
		for r in range(r0, r1 + 1):
			for c in range(c0, c1 + 1):
				_grid.set_point_solid(Vector2i(c, r))


## Waypoints from `from` to `to` (not `from` itself), or a straight line if no path exists.
func find_path(from: Vector2, to: Vector2) -> Array[Vector2]:
	var start: Variant = _nearest_free(_cell_of(from))
	var goal: Variant = _nearest_free(_cell_of(to))
	if start == null or goal == null or start == goal:
		return [to]
	var cells := _grid.get_id_path(start, goal)
	if cells.size() < 2:
		return [to]
	var points: Array[Vector2] = []
	for i in range(1, cells.size()):
		points.append(_center(cells[i]))
	if is_free(to):
		points[points.size() - 1] = to
	return _straighten(from, points)


## True if a point is outside every grown obstacle.
func is_free(p: Vector2) -> bool:
	return _free(floori((p.x - _bounds.position.x) / CELL), floori((p.y - _bounds.position.y) / CELL))


## Drops waypoints that can be skipped with a clear straight line.
func _straighten(from: Vector2, points: Array[Vector2]) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var anchor := from
	var i := 0
	while i < points.size():
		var far := i
		for j in range(points.size() - 1, i, -1):
			if _clear_line(anchor, points[j]):
				far = j
				break
		out.append(points[far])
		anchor = points[far]
		i = far + 1
	return out


## Whether the straight line from `a` to `b` crosses only free cells: every cell it passes through (a walk along
## the grid, so it can't slip past the corner of a blocked one), bar the one it starts in.
func _clear_line(a: Vector2, b: Vector2) -> bool:
	var dx := b.x - a.x
	var dz := b.y - a.y
	var c := floori((a.x - _bounds.position.x) / CELL)
	var r := floori((a.y - _bounds.position.y) / CELL)
	var end_c := floori((b.x - _bounds.position.x) / CELL)
	var end_r := floori((b.y - _bounds.position.y) / CELL)
	var step_c := int(signf(dx))
	var step_r := int(signf(dz))
	var delta_x := CELL / absf(dx) if step_c != 0 else INF
	var delta_z := CELL / absf(dz) if step_r != 0 else INF
	var next_x := INF
	if step_c > 0:
		next_x = (_bounds.position.x + (c + 1) * CELL - a.x) / dx
	elif step_c < 0:
		next_x = (_bounds.position.x + c * CELL - a.x) / dx
	var next_z := INF
	if step_r > 0:
		next_z = (_bounds.position.y + (r + 1) * CELL - a.y) / dz
	elif step_r < 0:
		next_z = (_bounds.position.y + r * CELL - a.y) / dz
	var guard := absi(end_c - c) + absi(end_r - r) + 2
	while guard > 0 and (c != end_c or r != end_r):
		guard -= 1
		if absf(next_x - next_z) < 1e-9:
			# Through a corner: both cells beside it must be free too.
			if not _free(c + step_c, r) or not _free(c, r + step_r):
				return false
			c += step_c
			r += step_r
			next_x += delta_x
			next_z += delta_z
		elif next_x < next_z:
			c += step_c
			next_x += delta_x
		else:
			r += step_r
			next_z += delta_z
		if not _free(c, r):
			return false
	return true


func _free(c: int, r: int) -> bool:
	return c >= 0 and r >= 0 and c < _cols and r < _rows and not _grid.is_point_solid(Vector2i(c, r))


func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i(clampi(floori((p.x - _bounds.position.x) / CELL), 0, _cols - 1), clampi(floori((p.y - _bounds.position.y) / CELL), 0, _rows - 1))


## The cell itself if free, else the closest free cell (spiralling out), or null.
func _nearest_free(cell: Vector2i) -> Variant:
	for ring in maxi(_cols, _rows):
		for dr in range(-ring, ring + 1):
			for dc in range(-ring, ring + 1):
				if maxi(absi(dr), absi(dc)) != ring:
					continue
				if _free(cell.x + dc, cell.y + dr):
					return Vector2i(cell.x + dc, cell.y + dr)
	return null


func _center(cell: Vector2i) -> Vector2:
	return Vector2(_bounds.position.x + (cell.x + 0.5) * CELL, _bounds.position.y + (cell.y + 0.5) * CELL)
