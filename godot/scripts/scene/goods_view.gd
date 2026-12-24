class_name GoodsView
extends Node3D
## Supplies on people's backs and on the shelf's sign (the web game's src/systems/carry.ts and supplies.ts): soap
## bottles, folded towels and wax tins stacked on the hero's and the runner's back, wobbling as they walk, each kind
## drawn in one go; and what's left on the shelf, over it.

const ITEMS := {
	"soap": [
		{"disc": [0.13, 0.26, 12], "color": "#6cc4ff", "at": Vector3(0, 0.13, 0)},
		{"disc": [0.05, 0.08, 12], "color": "#ffffff", "at": Vector3(0, 0.3, 0)}],
	"towel": [
		{"box": Vector3(0.42, 0.12, 0.3), "color": "#ff8fc8", "at": Vector3(0, 0.06, 0)},
		{"box": Vector3(0.42, 0.04, 0.3), "color": "#ffffff", "at": Vector3(0, 0.13, 0)}],
	"wax": [
		{"disc": [0.17, 0.14, 14], "color": "#ffc94d", "at": Vector3(0, 0.07, 0)},
		{"disc": [0.12, 0.04, 14], "color": "#ffffff", "at": Vector3(0, 0.16, 0)}],
}
const ICONS := {"soap": "🧴", "towel": "🧺", "wax": "✨"}
const ITEM_HEIGHT := 0.24
## On the back, above the waist, drawn larger than life so it reads on a phone.
const BACK := Vector3(0, 1.0, -0.5)
const PILE_SCALE := 1.6
const MAX_ITEMS := 48

var _rules: RoadsideRules
var _labels: WorldLabels
## Kind -> MultiMeshInstance3D.
var _meshes := {}
## Carrier -> its wobble (radians into it).
var _sway := {}
var _shelf_pin: WorldLabels.Pin
var _shelf: UiPill


func _init(rules: RoadsideRules, labels: WorldLabels) -> void:
	_rules = rules
	_labels = labels
	for kind in ITEMS:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Kit.mesh(ITEMS[kind])
		mm.instance_count = MAX_ITEMS
		mm.visible_instance_count = 0
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = Kit.toy_in_front
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3(-60, 0, -60), Vector3(120, 8, 120))
		node.visible = false
		add_child(node)
		_meshes[kind] = node


## One frame. `carriers`: [[Carrier, the PersonView carrying, moving?]].
func update(dt: float, carriers: Array) -> void:
	var counts := {}
	for c in carriers:
		var stack: Array[String] = (c[0] as Carrier).stack
		if stack.is_empty() or not (c[1] as Node3D).visible:
			continue
		_sway[c[0]] = _sway.get(c[0], 0.0) + dt * (10.0 if c[2] else 2.0)
		var pile := pile_of(c[1], c[0], c[2])
		for i in stack.size():
			var kind := stack[i]
			var n: int = counts.get(kind, 0)
			if n >= MAX_ITEMS:
				continue
			counts[kind] = n + 1
			var item := Transform3D(Basis(Vector3.UP, 0.3 if i % 2 == 0 else 0.0), Vector3(0, i * ITEM_HEIGHT, 0))
			(_meshes[kind] as MultiMeshInstance3D).multimesh.set_instance_transform(n, pile * item)
	for kind in _meshes:
		var node: MultiMeshInstance3D = _meshes[kind]
		var n: int = counts.get(kind, 0)
		if node.multimesh.visible_instance_count != n:
			node.multimesh.visible_instance_count = n
			node.visible = n > 0
	_show_shelf()


## Where someone's pile is: on their back, leaning a little from side to side.
func pile_of(person: Node3D, carrier: Carrier, moving: bool) -> Transform3D:
	var wobble := sin(_sway.get(carrier, 0.0)) * (0.06 if moving else 0.015) * minf(1.0, carrier.stack.size() / 4.0)
	return person.transform * Transform3D(Basis(Vector3.BACK, wobble).scaled(Vector3.ONE * PILE_SCALE), BACK)


func _show_shelf() -> void:
	var at: Variant = _rules.layout.pads.get("soap")
	if at == null or not _rules.state.unlocked.has("soap"):
		return
	if _shelf == null:
		_shelf = UiPill.new(Color.WHITE, 14, 9)
		_shelf_pin = _labels.add(_shelf, Vector3(at.x, 2.5, at.y))
	var words := PackedStringArray()
	for kind in _rules.supplies.types():
		words.append("%s %d" % [ICONS[kind], int(_rules.supplies.on_shelf(kind))])
	_shelf_pin.shown = not words.is_empty()
	_shelf.say("  ".join(words))
