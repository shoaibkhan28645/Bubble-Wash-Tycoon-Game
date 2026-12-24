class_name EdgeArrow
extends Control
## Points to something off screen from the screen's edge (the web game's src/ui/edgePointer.ts): the next thing to do
## (sunny), or a rush job (orange).

const SIZE := 46.0
## Kept clear of the screen's edges, and of the column of buttons on the right (CSS px).
const MARGIN := 34.0
const SIDE_BAR := 58.0

var _fill: Color
var _angle := 0.0
var _time := 0.0


func _init(fill: Color) -> void:
	_fill = fill
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2.ONE * SIZE * UiTheme.PX
	visible = false


## One frame. `target`: where to point (a spot on the ground), or null; `scale`: screen units per pixel of the camera's
## picture; `top`: the band at the top taken by the HUD (screen units).
func point(dt: float, camera: Camera3D, scale: Vector2, target: Variant, top: float) -> void:
	_time += dt
	visible = false
	if target == null:
		return
	var screen := get_parent_area_size()
	var px := UiTheme.PX
	var at := Vector3(target.x, 0.5, target.y)
	var p := camera.unproject_position(at) * scale
	var behind := camera.is_position_behind(at)
	if behind:
		p = screen - p
	var clear := UiTheme.clear_area(screen)
	var right := clear.end.x - SIDE_BAR * px
	if not behind and p.x > 0.0 and p.x < right and p.y > top and p.y < screen.y:
		return
	var from := Vector2(clear.position.x + MARGIN * px, top + MARGIN * px)
	var to := Vector2(right - MARGIN * px, clear.end.y - MARGIN * px)
	var middle := (from + to) / 2.0
	var d := p - middle
	# Along the line from the middle towards the target, to where it meets the edge.
	var reach_x := INF if d.x == 0.0 else ((to.x if d.x > 0.0 else from.x) - middle.x) / d.x
	var reach_y := INF if d.y == 0.0 else ((to.y if d.y > 0.0 else from.y) - middle.y) / d.y
	position = (middle + d * minf(reach_x, reach_y) - size / 2.0).round()
	_angle = d.angle()
	visible = true
	queue_redraw()


func _draw() -> void:
	var px := UiTheme.PX
	var c := size / 2.0
	var r := c.x
	draw_circle(c + Vector2(0, 3 * px), r, UiTheme.INK, true, -1.0, true)
	draw_circle(c, r, UiTheme.INK, true, -1.0, true)
	draw_circle(c, r - 3 * px, _fill, true, -1.0, true)
	# The arrow, nudging the way it points.
	draw_set_transform(c + Vector2.from_angle(_angle) * (1.0 - cos(_time * TAU / 0.8)) * 2.0 * px, _angle)
	draw_colored_polygon(PackedVector2Array([Vector2(-10, -3.5), Vector2(1, -3.5), Vector2(1, -9.5), Vector2(12, 0), Vector2(1, 9.5), Vector2(1, 3.5), Vector2(-10, 3.5)].map(func(v: Vector2) -> Vector2: return v * px)), UiTheme.NAVY)
