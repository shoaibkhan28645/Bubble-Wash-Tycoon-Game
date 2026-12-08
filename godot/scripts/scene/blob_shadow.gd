class_name BlobShadow
## Soft shadows on the ground under people (round) and cars (a soft-edged box), as the web game draws them
## (src/render/models/actors.ts): people and cars cast no real shadow, only buildings and trees do.

static var _materials := {}


## A flat soft shadow `width` x `length` metres, lying just above the ground.
static func make(width: float, length: float, box := false) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(width, length)
	quad.orientation = PlaneMesh.FACE_Y
	var m := MeshInstance3D.new()
	m.mesh = quad
	m.position.y = 0.05
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.material_override = _material(box)
	return m


static func _material(box: bool) -> StandardMaterial3D:
	if _materials.has(box):
		return _materials[box]
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var alpha := 0.0
			if box:
				var u := maxf(0.0, absf((x + 0.5) / 32.0 - 1.0) - 0.6) / 0.4
				var v := maxf(0.0, absf((y + 0.5) / 32.0 - 1.0) - 0.6) / 0.4
				var t := minf(1.0, sqrt(u * u + v * v))
				alpha = 0.4 * (1.0 - t * t * (3.0 - 2.0 * t))
			else:
				var r := Vector2(x + 0.5 - 32.0, y + 0.5 - 32.0).length() / 32.0
				alpha = lerpf(0.42, 0.25, r / 0.6) if r < 0.6 else (lerpf(0.25, 0.0, (r - 0.6) / 0.4) if r < 1.0 else 0.0)
			image.set_pixel(x, y, Color(0, 0, 0, alpha))
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material.render_priority = -1
	_materials[box] = material
	return material
