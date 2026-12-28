class_name GoodsView
extends Node3D
## What people carry on their backs (the web game's src/systems/carry.ts): the town's goods (TownView.items) stacked
## up, wobbling as they walk, and other stacks of them (a pickup's bed), each kind drawn in one go.

const ITEM_HEIGHT := 0.24
## On the back, above the waist, drawn larger than life so it reads on a phone.
const BACK := Vector3(0, 1.0, -0.5)
const PILE_SCALE := 1.6
const MAX_ITEMS := 48

## Kind -> MultiMeshInstance3D.
var _meshes := {}
## Carrier -> its wobble (radians into it).
var _sway := {}


func _init(items: Dictionary) -> void:
	for kind in items:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Kit.mesh(items[kind])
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


## One frame. `carriers`: [[Carrier, the PersonView carrying, moving?]]; `piles`: other stacks (TownView.piles).
func update(dt: float, carriers: Array, piles: Array = []) -> void:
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
	for p: Array in piles:
		var stack: Array[String] = p[0]
		for i in stack.size():
			var kind := stack[i]
			var n: int = counts.get(kind, 0)
			if n >= MAX_ITEMS:
				continue
			counts[kind] = n + 1
			(_meshes[kind] as MultiMeshInstance3D).multimesh.set_instance_transform(n, p[1] * Transform3D(Basis.IDENTITY, p[2].call(i)))
	for kind in _meshes:
		var node: MultiMeshInstance3D = _meshes[kind]
		var n: int = counts.get(kind, 0)
		if node.multimesh.visible_instance_count != n:
			node.multimesh.visible_instance_count = n
			node.visible = n > 0


## Where someone's pile is: on their back, leaning a little from side to side.
func pile_of(person: Node3D, carrier: Carrier, moving: bool) -> Transform3D:
	var wobble := sin(_sway.get(carrier, 0.0)) * (0.06 if moving else 0.015) * minf(1.0, carrier.stack.size() / 4.0)
	return person.transform * Transform3D(Basis(Vector3.BACK, wobble).scaled(Vector3.ONE * PILE_SCALE), BACK)
