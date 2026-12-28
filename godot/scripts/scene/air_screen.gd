class_name AirScreen
extends MeshInstance3D
## A board that's painted again now and then (the departures, Mogul Air's routes): drawn as interface into a picture of
## its own, once each time what it shows changes (the web game paints these on canvases).

var _view := SubViewport.new()
var _page := Control.new()


## `width` x `height` metres, painted `pixels` across by `paint(page: Control)` (called while it draws).
func _init(width: float, height: float, pixels: int, paint: Callable) -> void:
	var size := Vector2i(pixels, roundi(pixels * height / width))
	_view.size = size
	_view.disable_3d = true
	_view.transparent_bg = false
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_page.size = Vector2(size)
	_page.draw.connect(paint.bind(_page))
	_view.add_child(_page)
	add_child(_view)
	var quad := QuadMesh.new()
	quad.size = Vector2(width, height)
	mesh = quad
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _ready() -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _view.get_texture()
	material_override = m


func repaint() -> void:
	_page.queue_redraw()
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE


## Words in the middle of `at`, `size` pixels tall.
static func words(page: Control, text: String, at: Vector2, size: int, ink: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var font := UiTheme.display
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var from := at.x if align == HORIZONTAL_ALIGNMENT_LEFT else at.x - wide / (2.0 if align == HORIZONTAL_ALIGNMENT_CENTER else 1.0)
	page.draw_string(font, Vector2(from, at.y + (font.get_ascent(size) - font.get_descent(size)) / 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)
