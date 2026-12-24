class_name GoalsView
extends Control
## The town goals on screen (the web game's src/ui/goalsBar.ts): a pink bar under the cash counter (how many are
## reached and the next one, or "Reward waiting" in sunny yellow, pulsing), and the list it opens, where reached goals
## are claimed for their gems. The bar shows from the first cash collected (the first goals are the tutorial's).

var _state: GameState
var _bar: PanelContainer
var _bar_box: StyleBoxFlat
var _text: Label
var _count: Label
var _fill: ColorRect
var _track: Control
var _dialog: Sheet
var _sheets: Sheet.Layer
## Its words changed (and so how wide it would like to be).
signal changed
## A goal's gems were taken.
signal claimed(id: String, gems: int)
## The counters: on a screen held sideways the bar has the room up to them.
var beside: Control
var _stars: Label
var _list: VBoxContainer
var _shown := ""
var _time := 0.0
var _hot := false


## `sheets`: where its list opens.
func _init(state: GameState, sheets: Sheet.Layer) -> void:
	_state = state
	_sheets = sheets
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_bar()
	_build_dialog()
	resized.connect(place)


## "Open the Mini-Mart", "Serve 40 combos"… (a goal with no words of its own: "Build" and its pad's name).
static func goal_text(goal: Dictionary) -> String:
	var key: String = "goal_" + goal.id
	if Words.TEXT.has(key):
		return Words.TEXT[key].replace("{n}", String.num(goal.get("goal", goal.get("stars", 1)), 1).trim_suffix(".0"))
	var pad = Data.pad_by_id(goal.get("built", ""))
	return "Build: %s" % (pad.name if pad != null else goal.id)


## Whether a touch here is on the bar or the open list.
func blocks(at: Vector2) -> bool:
	return _dialog.visible or (_bar.visible and _bar.get_global_rect().has_point(at))




func update(dt: float) -> void:
	var s := TownGoals.summary(_state)
	var visible_now := _state.has_flag("collected")
	var key := "%s|%d|%d|%s" % [visible_now, s.done, s.ready, s.next.get("id", "")]
	if key != _shown:
		_shown = key
		_bar.visible = visible_now
		_count.text = "%d/%d" % [s.done, s.total]
		_text.text = "Reward waiting. Tap to grab it!" if s.ready > 0 else ("Next up: %s" % goal_text(s.next) if not s.next.is_empty() else "Every goal smashed!")
		_hot = s.ready > 0
		_bar_box.bg_color = UiTheme.SUN if _hot else UiTheme.PINK
		_text.add_theme_color_override("font_color", UiTheme.NAVY if _hot else Color.WHITE)
		_fill.anchor_right = float(s.done) / maxf(1.0, s.total)
		place()
		# (Held sideways, the counters stand beside it.)
		if beside != null:
			changed.emit()
	# The waiting reward pulses (1.1 s).
	_time += dt
	_bar.pivot_offset = _bar.size / 2
	_bar.scale = Vector2.ONE * (1.0 + 0.04 * (1.0 - cos(_time * TAU / 1.1)) / 2.0) if _hot else Vector2.ONE


func _build_bar() -> void:
	var px := UiTheme.PX
	_bar = PanelContainer.new()
	_bar_box = UiTheme.panel(UiTheme.PINK, 999, 3, 3)
	_bar_box.content_margin_left = 9 * px
	_bar_box.content_margin_right = 6 * px
	_bar_box.content_margin_top = 2 * px
	_bar_box.content_margin_bottom = 5 * px
	_bar.add_theme_stylebox_override("panel", _bar_box)
	_bar.custom_minimum_size.y = 36 * px
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(7 * px))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(Icons.rect("flag", 22))
	_text = UiTheme.label("", 15, Color.WHITE)
	_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_text.clip_text = true
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_text)
	var count_pill := PanelContainer.new()
	var count_box := StyleBoxFlat.new()
	count_box.bg_color = Color.WHITE
	count_box.set_corner_radius_all(int(999 * px))
	count_box.content_margin_left = 8 * px
	count_box.content_margin_right = 8 * px
	count_box.content_margin_top = 2 * px
	count_box.content_margin_bottom = 2 * px
	count_pill.add_theme_stylebox_override("panel", count_box)
	count_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	count_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count = UiTheme.label("", 13, UiTheme.PINK_DEEP, false)
	count_pill.add_child(_count)
	row.add_child(count_pill)
	_bar.add_child(row)
	# The thin track along its foot, filling as goals are reached.
	_track = Control.new()
	_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track.set_anchors_preset(Control.PRESET_FULL_RECT)
	var back := ColorRect.new()
	back.color = Color(1, 1, 1, 0.35)
	_fill = ColorRect.new()
	_fill.color = Color.WHITE
	for r: ColorRect in [back, _fill]:
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.anchor_left = 0.0
		r.anchor_right = 1.0
		r.anchor_top = 1.0
		r.anchor_bottom = 1.0
		# (3 px over the content's foot, inset as the web's track is from the padding box.)
		r.offset_left = 10 * px
		r.offset_right = -13 * px
		r.offset_top = -3 * px
		r.offset_bottom = 0
		_track.add_child(r)
	_fill.offset_right = 0.0
	_bar.add_child(_track)
	_bar.gui_input.connect(func(e: InputEvent) -> void:
		if (e is InputEventMouseButton or e is InputEventScreenTouch) and not e.pressed:
			open_list())
	_bar.visible = false
	add_child(_bar)


func _build_dialog() -> void:
	_dialog = Sheet.new("🏁 Town goals", "Reach every goal to put the land for your next business up for sale. Each goal reached earns a franchise star; claim its gems here.", 300)
	_stars = UiTheme.label("", 15, Color("#b07a00"), false)
	_dialog.body.add_child(_stars)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", int(6 * UiTheme.PX))
	_dialog.body.add_child(_list)
	var ok := Sheet.button("OK")
	ok.pressed.connect(_dialog.close)
	_dialog.foot.add_child(ok)
	_sheets.add_child(_dialog)


## Opens the list: every goal with its progress; reached ones are claimed here for their gems.
func open_list() -> void:
	_fill_list()
	_dialog.open()


func _fill_list() -> void:
	var px := UiTheme.PX
	_stars.text = "⭐ %d franchise stars" % int(_state.franchise_stars)
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for goal: Dictionary in TownGoals.goals():
		var p := TownGoals.goal_progress(_state, goal)
		var done: bool = _state.goals.done.has(goal.id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", int(8 * px))
		var left := VBoxContainer.new()
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left.add_theme_constant_override("separation", int(2 * px))
		var words := UiTheme.label(goal_text(goal), 14, UiTheme.NAVY, false)
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		left.add_child(words)
		var bar := Sheet.progress(1.0 if done else float(p.value) / maxf(1e-6, float(p.target)))
		left.add_child(bar)
		var count := "✓" if done else ("★ %.1f / %s" % [p.value, p.target] if goal.has("stars") else ("" if goal.has("built") else "%d / %d" % [floori(p.value), p.target]))
		if count != "":
			var c := UiTheme.label(count, 12, UiTheme.SOFT, false)
			c.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			left.add_child(c)
		row.add_child(left)
		var claim := Sheet.button("", UiTheme.SUN, 15)
		claim.custom_minimum_size = Vector2(84, 40) * px
		claim.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if _state.goals.claimed.has(goal.id):
			claim.text = "✓"
			claim.disabled = true
		else:
			claim.text = "💎 %d" % int(goal.gems)
			claim.disabled = not done
			var id: String = goal.id
			claim.pressed.connect(func() -> void:
				var gems := TownGoals.claim_goal(_state, id)
				if gems > 0:
					claimed.emit(id, gems)
				_fill_list())
		row.add_child(claim)
		_list.add_child(row)


## How wide all its words are (screen units; 0 while it's hidden).
func natural_width() -> float:
	return _bar.get_combined_minimum_size().x + UiTheme.width(_text.text, 15) * UiTheme.PX + 4.0 if _bar.visible else 0.0


## The bar under the cash counter on the left (at the top in landscape, up to it).
func place() -> void:
	var px := UiTheme.PX
	var landscape := size.x > size.y
	var clear := UiTheme.clear_area(size)
	var top := clear.position.y + (10.0 if landscape else 64.0) * px
	var max_width := maxf(120 * px, beside.position.x - clear.position.x - 30 * px) if landscape else size.x - 96 * px
	# As wide as its words, up to max_width (then they end in "…").
	_bar.size = Vector2(minf(natural_width(), max_width), _bar.get_combined_minimum_size().y)
	_bar.position = Vector2(clear.position.x + 10 * px, top)


## Where the bar's lower edge is (screen units), or 0 while it's hidden.
func bottom() -> float:
	return _bar.position.y + _bar.size.y if _bar.visible else 0.0
