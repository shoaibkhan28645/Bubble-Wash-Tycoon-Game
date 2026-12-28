class_name EventChips
extends HFlowContainer
## What's going on in the town, in small chips under the counters (the web game's `.event-chips`): a grand opening, a
## spotless park, a school trip, a festival weekend. On the left with the phone upright (clear of the side buttons), in
## the middle on its side; under the rush job's own chip when there's one.

const TONES := {"": Color.WHITE, "party": Color("#ffe0f0"), "good": Color("#d9f8e6"), "trip": Color("#fff3c4")}
const GAP := 6.0

## Tone -> its spare pills, and those showing, by the order they came in.
var _pills: Array[UiPill] = []
var _shown := -1


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("h_separation", int(GAP * UiTheme.PX))
	add_theme_constant_override("v_separation", int(GAP * UiTheme.PX))


## `chips`: the town's (`TownRules.chips`); `top`: how far down the screen they may start; `right`: how far across they may
## reach (screen units).
func show_all(chips: Array[Dictionary], top: float, right: float) -> void:
	for i in chips.size():
		if i >= _pills.size():
			_pills.append(UiPill.new(Color.WHITE, 14, 11, 4))
			add_child(_pills[i])
		var pill := _pills[i]
		pill.say("%s %s" % [chips[i].icon, chips[i].text])
		pill.paint(TONES[chips[i].tone])
		pill.visible = true
	if chips.size() != _shown:
		_shown = chips.size()
		for i in range(_shown, _pills.size()):
			_pills[i].visible = false
	visible = _shown > 0
	if not visible:
		return
	var px := UiTheme.PX
	var screen := get_parent_area_size()
	var clear := UiTheme.clear_area(screen)
	var upright := screen.y > screen.x
	alignment = FlowContainer.ALIGNMENT_BEGIN if upright else FlowContainer.ALIGNMENT_CENTER
	var left := clear.position.x + 10.0 * px
	# (On its side, as far in from the left as from the right: they're in the middle.)
	if not upright:
		left = maxf(left, screen.x - right + 10.0 * px)
	position = Vector2(left, top + GAP * px)
	size = Vector2(right - 10.0 * px - left, 0)


## How far down the screen they reach, or `top` when there are none.
func bottom(top: float) -> float:
	return position.y + get_combined_minimum_size().y if visible else top
