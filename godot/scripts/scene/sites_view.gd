class_name SitesView
extends Node3D
## Building sites (the web game's src/render/models/site.ts): while a building's timer runs, its spot shows scaffolding
## round a concrete slab, a striped barrier, a pallet of bricks and a countdown over it.

const HEIGHT := 3.2
const STEEL := "#9aa5b3"
const PLANK := "#d9a866"
const WHITE := "#f6f8fb"
const RED := "#ff5c6c"
const DARK := "#3b4a5e"

var _rules: RoadsideRules
var _labels: WorldLabels
## Pad id -> {"node": MeshInstance3D, "pin": Pin, "pill": UiPill}.
var _sites := {}


func _init(rules: RoadsideRules, labels: WorldLabels) -> void:
	_rules = rules
	_labels = labels


## Puts up a site for each building begun, counts down, and takes it away once the building opens.
func update() -> void:
	var building: Dictionary = _rules.state.building
	if building.is_empty() and _sites.is_empty():
		return
	for id: String in building:
		if not _sites.has(id):
			_show(id)
		var left: float = maxf(0.0, (building[id].endsAt - WallClock.now_ms()) / 1000.0)
		(_sites[id].pill as UiPill).say("🚧 " + Words.clock(left))
	for id: String in _sites.keys():
		if not building.has(id):
			(_sites[id].node as Node3D).queue_free()
			_labels.remove(_sites[id].pin)
			_sites.erase(id)


func _show(id: String) -> void:
	var layout := _rules.layout
	var at: Vector2 = layout.build_at.get(id, layout.pads.get(id, Vector2.ZERO))
	var size := Vector2(3, 3)
	var site: Dictionary = layout.sites.get(id, {})
	if not site.is_empty():
		at = Vector2(site.x, site.z)
		size = Vector2(site.width, site.depth)
	var node := MeshInstance3D.new()
	node.mesh = scaffold(size.x, size.y)
	node.material_override = Kit.toy
	node.position = Vector3(at.x, 0, at.y)
	add_child(node)
	var pill := UiPill.new(UiTheme.SUN, 16)
	_sites[id] = {"node": node, "pin": _labels.add(pill, Vector3(at.x, HEIGHT + 0.8, at.y)), "pill": pill}


## Scaffolding for a width x depth footprint, centred on the origin.
static func scaffold(width: float, depth: float) -> ArrayMesh:
	var hw := width / 2.0
	var hd := depth / 2.0
	var parts := [{"box": Vector3(width - 0.6, 0.12, depth - 0.6), "color": "#c3c7cc", "at": Vector3(0, 0.06, 0)}]
	# Poles every metre and a half or so along each side, planks at two levels.
	var n := _posts(width)
	for sz in [-1, 1]:
		for i in n:
			parts.append({"disc": [0.06, HEIGHT, 6], "color": STEEL, "at": Vector3(-hw + i * width / (n - 1), HEIGHT / 2, sz * hd)})
	n = _posts(depth)
	for sx in [-1, 1]:
		for i in range(1, n - 1):
			parts.append({"disc": [0.06, HEIGHT, 6], "color": STEEL, "at": Vector3(sx * hw, HEIGHT / 2, -hd + i * depth / (n - 1))})
	for y: float in [1.5, HEIGHT - 0.1]:
		for side in [-1, 1]:
			parts.append({"box": Vector3(width + 0.1, 0.08, 0.36), "color": PLANK, "at": Vector3(0, y, side * (hd - 0.18))})
			parts.append({"box": Vector3(0.36, 0.08, depth - 0.7), "color": PLANK, "at": Vector3(side * (hw - 0.18), y, 0)})
			parts.append({"box": Vector3(width, 0.05, 0.05), "color": STEEL, "at": Vector3(0, y + 0.55, side * hd)})
	# A brace across the front, so it reads as scaffolding from the camera.
	var brace := atan2(1.4, width)
	var long := Vector2(width, 1.4).length()
	parts.append({"box": Vector3(long, 0.05, 0.05), "color": STEEL, "at": Vector3(0, 0.8, hd), "turn": Vector3(0, 0, brace)})
	parts.append({"box": Vector3(long, 0.05, 0.05), "color": STEEL, "at": Vector3(0, 2.3, hd), "turn": Vector3(0, 0, -brace)})
	# A striped barrier round the front and sides, on little feet.
	_barrier(parts, width + 0.8, true, hd + 0.4)
	_barrier(parts, depth + 0.8, false, -hw - 0.4)
	_barrier(parts, depth + 0.8, false, hw + 0.4)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			parts.append({"box": Vector3(0.08, 0.5, 0.08), "color": DARK, "at": Vector3(sx * (hw + 0.4), 0.25, sz * (hd + 0.4))})
	# A pallet of bricks at the front corner.
	parts.append({"box": Vector3(0.9, 0.12, 0.7), "color": PLANK, "at": Vector3(hw - 0.8, 0.18, hd - 0.7)})
	for i in 6:
		parts.append({"box": Vector3(0.26, 0.12, 0.6), "color": "#d9775b", "at": Vector3(hw - 1.1 + (i % 3) * 0.29, 0.31 + (i / 3) * 0.13, hd - 0.7)})
	return Kit.mesh(parts)


static func _posts(length: float) -> int:
	return maxi(2, roundi(length / 1.6) + 1)


static func _barrier(parts: Array, length: float, along_x: bool, at: float) -> void:
	var n := maxi(2, roundi(length / 0.6))
	for i in n:
		var offset := -length / 2.0 + length / n * (i + 0.5)
		var step := length / n + 0.01
		parts.append({
			"box": Vector3(step, 0.14, 0.06) if along_x else Vector3(0.06, 0.14, step),
			"color": WHITE if i % 2 == 1 else RED,
			"at": Vector3(offset, 0.5, at) if along_x else Vector3(at, 0.5, offset)})
