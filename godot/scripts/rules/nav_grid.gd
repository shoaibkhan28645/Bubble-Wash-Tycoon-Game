class_name NavGrid
extends RefCounted
## Walkable grid over the lot for staff: blocked cells are the solid props grown by the walker's radius. The search
## (Godot's AStarGrid2D, diagonals only where both cells beside them are free, as the web game's) finds a path around
## them, then the path is straightened where there's a clear line. In the park people keep to the paving: a metre on it
## costs a metre, anywhere else (the grass) more. The web game's src/systems/nav.ts.

const CELL := 0.5
## A cell whose middle is right on an obstacle's grown edge is free. Rectangles here are single precision (the web's are
## double), so "right on it" allows for this much rounding (in cells).
const EDGE := 0.0001
const DIAGONAL := 1.4142135623730951
## A shortcut may cost this much more (metres' worth) than the way it cuts out, and still be taken.
const SHORTCUT_SLACK := 0.2

var _bounds: Rect2
var _cols: int
var _rows: int
var _grid := AStarGrid2D.new()
## What crossing each cell costs (1 on the paving), or empty: the same everywhere.
var _weight := PackedFloat32Array()


## `paved`: the ground people would rather walk on, everywhere else costing `off_path` times as much (none: it's all the same).
func _init(bounds: Rect2, obstacles: Array[Rect2], radius: float, paved: Array[Rect2] = [], off_path := 1.0) -> void:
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
		if c1 >= c0 and r1 >= r0:
			_grid.fill_solid_region(Rect2i(c0, r0, c1 - c0 + 1, r1 - r0 + 1))
	if paved.is_empty():
		return
	# The search adds what the cell stepped onto costs; the web's adds the middle of the two. They differ by the same
	# half a step wherever a way leaves the paving or joins it, so the same way is cheapest (and `spent` counts the web's).
	_weight.resize(_cols * _rows)
	_weight.fill(maxf(1.0, off_path))
	_grid.fill_weight_scale_region(_grid.region, maxf(1.0, off_path))
	for p in paved:
		# (Its edges too.)
		var c0 := maxi(0, ceili((p.position.x - bounds.position.x) / CELL - 0.5 - EDGE))
		var c1 := mini(_cols - 1, floori((p.end.x - bounds.position.x) / CELL - 0.5 + EDGE))
		var r0 := maxi(0, ceili((p.position.y - bounds.position.y) / CELL - 0.5 - EDGE))
		var r1 := mini(_rows - 1, floori((p.end.y - bounds.position.y) / CELL - 0.5 + EDGE))
		if c1 < c0 or r1 < r0:
			continue
		_grid.fill_weight_scale_region(Rect2i(c0, r0, c1 - c0 + 1, r1 - r0 + 1), 1.0)
		for r in range(r0, r1 + 1):
			for c in range(c0, c1 + 1):
				_weight[r * _cols + c] = 1.0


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
	# What getting to each point the long way costs, in metres (over the paving and the grass).
	var spent := PackedFloat64Array()
	if not _weight.is_empty():
		var total := 0.0
		for i in range(1, cells.size()):
			var a := cells[i - 1]
			var b := cells[i]
			total += (DIAGONAL if a.x != b.x and a.y != b.y else 1.0) * (_weight[a.y * _cols + a.x] + _weight[b.y * _cols + b.x]) / 2.0 * CELL
			spent.append(total)
	return _straighten(from, points, spent)


## True if a point is outside every grown obstacle.
func is_free(p: Vector2) -> bool:
	return _free(floori((p.x - _bounds.position.x) / CELL), floori((p.y - _bounds.position.y) / CELL))


## Drops waypoints that can be skipped with a clear straight line (that costs no more than the way it cuts out: no
## cutting across the grass between two paths). `spent`: what getting to each point costs (empty: it's all the same).
func _straighten(from: Vector2, points: Array[Vector2], spent: PackedFloat64Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var anchor := from
	var paid := 0.0
	var i := 0
	while i < points.size():
		var far := i
		for j in range(points.size() - 1, i, -1):
			if _clear_line(anchor, points[j]) and (spent.is_empty() or _line_cost(anchor, points[j]) <= spent[j] - paid + SHORTCUT_SLACK):
				far = j
				break
		out.append(points[far])
		anchor = points[far]
		if not spent.is_empty():
			paid = spent[far]
		i = far + 1
	return out


## What walking straight from `a` to `b` costs (metres, weighted by the ground underfoot).
func _line_cost(a: Vector2, b: Vector2) -> float:
	var length := a.distance_to(b)
	var steps := maxi(1, ceili(length / (CELL / 2.0)))
	var total := 0.0
	for s in steps:
		var p := a.lerp(b, (s + 0.5) / steps)
		var c := floori((p.x - _bounds.position.x) / CELL)
		var r := floori((p.y - _bounds.position.y) / CELL)
		if not _free(c, r):
			return INF
		total += _weight[r * _cols + c]
	return total * length / steps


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
