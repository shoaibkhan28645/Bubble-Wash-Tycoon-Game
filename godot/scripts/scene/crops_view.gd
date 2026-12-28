class_name CropsView
extends Node3D
## The fields (the web game's src/render/models/farm.ts CropPlots): each plot's bed of soil, and its plants, which pop up
## into each stage of growing, swell as they near the next, move a little when they're ripe (so the eye finds what's
## ready), sink as they're picked, and sway in the breeze. Every plant of a stage is drawn in one go.

## The plants of each crop, by stage (sown, half grown, ripe); an apple tree stands all the time, bare at first.
const STAGES := {
	"veg": ["fm_veg_1", "fm_veg_2", "fm_veg_3"],
	"corn": ["fm_corn_1", "fm_corn_2", "fm_corn_3"],
	"apple": ["", "fm_apple_blossom", "fm_apple_fruit"],
}
const STANDING := {"apple": "fm_apple_tree"}
## Metres of sway per metre of height, squared.
const SWAY := {"veg": 0.05, "corn": 0.05, "apple": 0.012}
## Half grown from here on (0..1); seconds a new stage takes to pop up; how high the plants stand (on their bed).
const MIDDLE := 0.4
const POP_SECONDS := 0.45
const BED := 0.1
const MOST := 24

static var _materials := {}


class PlotView:
	var plot: Crops.Plot
	var shown := -1
	var bob: float
	var pop := 0.0


var _crops: Crops
var _views: Array[PlotView] = []
## Model -> its MultiMeshInstance3D; and how many of each are up this frame.
var _plants := {}
var _up := {}
var _time := 0.0


func _init(crops: Crops) -> void:
	_crops = crops


## Draws a newly planted field (its plots are already in the rules).
func add_field(field: String) -> void:
	var beds := []
	var i := 0
	for plot in _crops.plots:
		if plot.field != field:
			continue
		var view := PlotView.new()
		view.plot = plot
		view.bob = i * 1.3
		_views.append(view)
		i += 1
		for stage: String in STAGES[plot.crop]:
			_stand(stage, plot.crop)
		if STANDING.has(plot.crop):
			var trees := _stand(STANDING[plot.crop], plot.crop)
			var n := trees.multimesh.visible_instance_count
			trees.multimesh.set_instance_transform(n, Transform3D(Basis.IDENTITY, Vector3(plot.at.x, BED, plot.at.y)))
			trees.multimesh.visible_instance_count = n + 1
			trees.visible = true
		else:
			beds.append_array(_bed(plot.at))
	if not beds.is_empty():
		var soil := MeshInstance3D.new()
		soil.mesh = Kit.mesh(beds)
		soil.material_override = Kit.toy
		soil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(soil)


## Shows each plot's stage for `now` (wall-clock ms).
func update(dt: float, now: float) -> void:
	_time += dt
	var picking := {}
	for by in _crops.harvesting:
		var h: Dictionary = _crops.harvesting[by]
		picking[h.plot] = maxf(picking.get(h.plot, 0.0), h.progress)
	for model: String in _up:
		_up[model] = 0
	for view in _views:
		var plot := view.plot
		var growth := _crops.growth(plot, now)
		var stage := 2 if growth >= 1.0 else 1 if growth >= MIDDLE else 0
		if stage != view.shown:
			view.pop = 1.0 if view.shown != -1 else 0.0
			view.shown = stage
		# Popping up into a new stage: from half size, a little past full, and settling.
		view.pop = maxf(0.0, view.pop - dt / POP_SECONDS)
		var k := 1.0 - view.pop
		var pop := 0.5 + 0.5 * k + 0.22 * sin(k * PI) if view.pop > 0.0 else 1.0
		var picked: float = picking.get(plot, 0.0)
		var size := Vector3.ONE * pop
		if picked > 0.0:
			size = Vector3(1, maxf(0.2, 1.0 - picked * 0.8), 1)
		elif stage == 2:
			var swell := sin(_time * 2.2 + view.bob) * 0.04
			size *= Vector3(1.0 + swell, 1.0 - swell, 1.0 + swell)
		else:
			# Growing: the plants swell as they near the next stage.
			size.y *= 0.7 + 0.3 * (growth / MIDDLE if stage == 0 else (growth - MIDDLE) / (1.0 - MIDDLE))
		var model: String = STAGES[plot.crop][stage]
		if model == "":
			continue
		var n: int = _up[model]
		(_plants[model] as MultiMeshInstance3D).multimesh.set_instance_transform(n, Transform3D(Basis.from_scale(size), Vector3(plot.at.x, BED, plot.at.y)))
		_up[model] = n + 1
	for model: String in _up:
		var plants: MultiMeshInstance3D = _plants[model]
		plants.multimesh.visible_instance_count = _up[model]
		plants.visible = _up[model] > 0


## One of each plant, to be drawn once behind the loading screen.
func warm(stage: Node3D) -> void:
	for crop: String in STAGES:
		var m := MeshInstance3D.new()
		m.mesh = TownModels.mesh(STAGES[crop][2])
		m.material_override = sway(SWAY[crop])
		stage.add_child(m)


## The plants of one stage, ready for more of them.
func _stand(model: String, crop: String) -> MultiMeshInstance3D:
	if model == "":
		return null
	if not _plants.has(model):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = TownModels.mesh(model)
		mm.instance_count = MOST
		mm.visible_instance_count = 0
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = sway(SWAY[crop])
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		add_child(node)
		_plants[model] = node
		if not STANDING.values().has(model):
			_up[model] = 0
	return _plants[model]


static func sway(strength: float) -> ShaderMaterial:
	if not _materials.has(strength):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/sway.gdshader")
		m.set_shader_parameter("strength", strength)
		_materials[strength] = m
	return _materials[strength]


## A plot's bed: a grassy edge, soil and three furrows.
static func _bed(at: Vector2) -> Array:
	var w: float = Data.PLOT.x
	var d: float = Data.PLOT.y
	var parts := [
		{"box": Vector3(w + 0.3, 0.05, d + 0.3), "color": "#5aa548", "at": Vector3(at.x, 0, at.y)},
		{"box": Vector3(w, 0.08, d), "color": "#7a5236", "at": Vector3(at.x, 0.03, at.y)}]
	for z: float in [-0.9, 0.0, 0.9]:
		parts.append({"box": Vector3(w - 0.2, 0.08, 0.42), "color": "#664229", "at": Vector3(at.x, 0.09, at.y + z)})
	return parts
