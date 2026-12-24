class_name RankChip
extends Button
## The hero's rank beside the cash, stars and gems (the web game's src/ui/rankChip.ts), with a bar filling towards the
## next one. A tap opens the empire map.

const HIGH := 40.0
const WIDE := 50.0

var _icon: Label
var _fill := ColorRect.new()
var _shown := ""


func _init() -> void:
	var px := UiTheme.PX
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(WIDE, HIGH) * px
	for st in ["normal", "hover", "focus"]:
		add_theme_stylebox_override(st, UiTheme.panel(UiTheme.SUN, 20, 3, 4))
	add_theme_stylebox_override("pressed", UiTheme.panel(UiTheme.SUN, 20, 3, 2))
	_icon = UiTheme.label("", 19, UiTheme.NAVY)
	_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	_icon.offset_bottom = -5 * px
	add_child(_icon)
	var track := ColorRect.new()
	track.color = Color(UiTheme.INK, 0.25)
	track.position = Vector2(12, HIGH - 10.0) * px
	track.size = Vector2(WIDE - 24.0, 4) * px
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(track)
	_fill.color = UiTheme.INK
	_fill.size = Vector2(0, 4) * px
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(_fill)


func show_rank(state: GameState) -> void:
	var rank := Career.current_rank(state)
	var next := Career.next_rank(state)
	var share: float = 1.0 if next.is_empty() else next.progress
	var key := "%s|%d" % [rank.id, floori(share * 100.0)]
	if key == _shown:
		return
	_shown = key
	_icon.text = rank.icon
	_fill.size.x = (WIDE - 24.0) * UiTheme.PX * share
