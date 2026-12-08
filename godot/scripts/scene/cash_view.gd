class_name CashView
extends Node3D
## The cash piles: green bundles of notes with a sunny paper band, stacked four to a layer, more the fuller the pile
## (src/systems/cash.ts and src/render/models/money.ts). The notes that fly come from Money.note().

## A bundle's size (metres): what a pile stacks, four to a layer.
const BUNDLE := Vector3(0.44, 0.1, 0.26)
const MAX_BILLS := 32
const COLUMNS := [Vector2(-0.24, -0.15), Vector2(0.24, -0.15), Vector2(-0.24, 0.15), Vector2(0.24, 0.15)]
const DARK := "#3fae5f"
const MID := "#5cc977"
const FACE := "#8be6a0"
const PRINT := "#2f9e57"
const SEAL := "#d9f8df"
const BAND := "#ffd24a"
const BAND_EDGE := "#e0a800"

static var _bundle: ArrayMesh
static var _note: ArrayMesh

var _cash: CashSystem
## Each pile's drawing: {"mesh": MultiMeshInstance3D, "shadow": MeshInstance3D, "shown": int}.
var _piles := {}


func _init(cash: CashSystem) -> void:
	_cash = cash


## Grows or empties the stacks to match what each pile holds.
func refresh() -> void:
	for id in _cash.pile_ids():
		var pile: Dictionary = _piles.get(id, {})
		if pile.is_empty():
			pile = _make(id)
		var bills := _cash.bills(id)
		if bills == pile.shown:
			continue
		var mm := (pile.mesh as MultiMeshInstance3D).multimesh
		for i in range(pile.shown, bills):
			var col: Vector2 = COLUMNS[i % COLUMNS.size()]
			var y := BUNDLE.y / 2.0 + floorf(i / float(COLUMNS.size())) * (BUNDLE.y + 0.014)
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, sin(i * 12.9898) * 0.25), Vector3(col.x, y, col.y)))
		mm.visible_instance_count = bills
		pile.mesh.visible = bills > 0
		pile.shadow.visible = bills > 0
		pile.shown = bills


func _make(id: String) -> Dictionary:
	var at := _cash.pile_at(id)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bundle()
	mm.instance_count = MAX_BILLS
	mm.visible_instance_count = 0
	var mesh := MultiMeshInstance3D.new()
	mesh.multimesh = mm
	mesh.material_override = Kit.toy
	mesh.position = Vector3(at.x, 0, at.y)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.visible = false
	add_child(mesh)
	var shadow := BlobShadow.make(1.3, 1.0)
	shadow.position = Vector3(at.x, shadow.position.y, at.y)
	shadow.visible = false
	add_child(shadow)
	var pile := {"mesh": mesh, "shadow": shadow, "shown": 0}
	_piles[id] = pile
	return pile


## The printing on a note's face (`y`: its top): a frame round the edge and a round seal at each end.
static func _print(w: float, d: float, y: float) -> Array:
	var line := 0.008
	var inset := 0.03
	var parts := [
		{"box": Vector3(w - inset * 2, 0.004, line), "color": PRINT, "at": Vector3(0, y, d / 2 - inset)},
		{"box": Vector3(w - inset * 2, 0.004, line), "color": PRINT, "at": Vector3(0, y, -(d / 2 - inset))},
		{"box": Vector3(line, 0.004, d - inset * 2), "color": PRINT, "at": Vector3(w / 2 - inset, y, 0)},
		{"box": Vector3(line, 0.004, d - inset * 2), "color": PRINT, "at": Vector3(-(w / 2 - inset), y, 0)},
	]
	for side in [-1, 1]:
		parts.append({"disc": [0.046, 0.004, 14], "color": PRINT, "at": Vector3(side * w * 0.3, y, 0)})
		parts.append({"disc": [0.034, 0.006, 14], "color": SEAL, "at": Vector3(side * w * 0.3, y + 0.001, 0)})
	return parts


## A bundle of notes: a few sheets a little out of line (their edges show as stripes), a paper band round the middle.
static func bundle() -> ArrayMesh:
	if _bundle != null:
		return _bundle
	var w := BUNDLE.x
	var h := BUNDLE.y
	var d := BUNDLE.z
	var sheet := (h - 0.012) / 3.0
	var parts := [
		{"box": Vector3(w, sheet, d), "color": DARK, "at": Vector3(0, -h / 2 + sheet / 2, 0), "turn": Vector3(0, 0.025, 0)},
		{"box": Vector3(w, sheet, d), "color": MID, "at": Vector3(0.006, -h / 2 + sheet * 1.5, 0), "turn": Vector3(0, -0.02, 0)},
		{"box": Vector3(w, sheet, d), "color": DARK, "at": Vector3(-0.004, -h / 2 + sheet * 2.5, 0), "turn": Vector3(0, 0.012, 0)},
		# The top note, a lighter green, with its printing.
		{"box": Vector3(w, 0.012, d), "color": FACE, "at": Vector3(0, h / 2 - 0.006, 0)},
	]
	parts.append_array(_print(w, d, h / 2 + 0.002))
	# The band: a touch bigger than the stack, so it wraps it; a darker line along each edge.
	parts.append({"box": Vector3(0.09, h + 0.012, d + 0.014), "color": BAND})
	parts.append({"box": Vector3(0.094, 0.006, d + 0.016), "color": BAND_EDGE, "at": Vector3(0, h / 2 + 0.004, 0)})
	_bundle = Kit.mesh(parts)
	return _bundle


## One note on its own, folded a little (it flies, turning, from a pile to the player or into a pad).
static func note() -> ArrayMesh:
	if _note != null:
		return _note
	var w := 0.42
	var d := 0.24
	var t := 0.018
	var parts := [
		{"box": Vector3(w / 2, t, d), "color": FACE, "at": Vector3(-w / 4, 0.012, 0), "turn": Vector3(0, 0, 0.12)},
		{"box": Vector3(w / 2, t, d), "color": MID, "at": Vector3(w / 4, 0.012, 0), "turn": Vector3(0, 0, -0.12)},
		{"box": Vector3(0.07, t + 0.012, d + 0.008), "color": BAND},
	]
	for side in [-1, 1]:
		parts.append({"disc": [0.035, 0.006, 12], "color": SEAL, "at": Vector3(side * w * 0.28, 0.034, 0)})
	_note = Kit.mesh(parts)
	return _note
