class_name AirLamps
extends MeshInstance3D
## Little lamps on something at the airport (a plane's beacon and wingtips, a fire engine's flashers), all in one mesh:
## each one's lit or out (the web game's blinkers, src/render/models/airport.ts).

static var _shader: Shader = load("res://shaders/lamps.gdshader")

## Which are lit, a bit for each.
var lit := 0:
	set(on):
		if on != lit:
			lit = on
			_material.set_shader_parameter("lit", on)
var _material := ShaderMaterial.new()


## `lamps`: [[where (Vector3), radius, colour], ...].
func _init(lamps: Array) -> void:
	mesh = AirLamps.made(lamps)
	custom_aabb = mesh.get_aabb()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material.shader = _shader
	_material.set_shader_parameter("lit", 0)
	material_override = _material


static func made(lamps: Array) -> ArrayMesh:
	var shape := TownModels.Shape.new()
	for i in lamps.size():
		shape.add(Kit.mesh([{"ball": [lamps[i][1], 8], "color": lamps[i][2]}]), Transform3D(Basis.IDENTITY, lamps[i][0]), i / 255.0)
	return shape.done()
