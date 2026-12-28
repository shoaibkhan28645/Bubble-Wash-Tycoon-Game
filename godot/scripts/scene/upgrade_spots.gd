class_name UpgradeSpots
extends Node3D
## The upgrade pads on the lot (the web game's src/systems/upgrades.ts showAvailable, with src/render/models/padModel.ts):
## a smaller dashed square with a sky-blue tint beside each station (and the staff room), pulsing gently, with a
## "⬆" sign over it; brighter while the hero stands on it.

## The upgrade pad's size (metres) and tint.
const SIZE := 1.5
const TINT := Color("#6cc4ff")

var _upgrades: UpgradeSystem
var _labels: WorldLabels
## id -> SpotMark.
var _spots := {}


func _init(upgrades: UpgradeSystem, labels: WorldLabels) -> void:
	_upgrades = upgrades
	_labels = labels
	name = "UpgradeSpots"


func update(dt: float) -> void:
	for id: String in _upgrades.shown:
		if not _spots.has(id):
			_add(id, _upgrades.shown[id])
	for id: String in _spots:
		(_spots[id] as SpotMark).update(dt, _upgrades.standing_on == id)


func _add(id: String, at: Vector2) -> void:
	var mark := SpotMark.new(SIZE, TINT)
	mark.position = Vector3(at.x, 0, at.y)
	add_child(mark)
	_spots[id] = mark
	# The sign: an aqua pill, "⬆" (the staff room's says so).
	var pill := PanelContainer.new()
	var box := UiTheme.panel(UiTheme.AQUA, 999, 2, 2)
	box.content_margin_left = 9 * UiTheme.PX
	box.content_margin_right = 9 * UiTheme.PX
	box.content_margin_top = 2 * UiTheme.PX
	box.content_margin_bottom = 3 * UiTheme.PX
	pill.add_theme_stylebox_override("panel", box)
	pill.add_child(UiTheme.label("⬆ Staff room" if id == "staffRoom" else "⬆", 14, Color.WHITE))
	_labels.add(pill, Vector3(at.x, 0.3, at.y + 1.0))
