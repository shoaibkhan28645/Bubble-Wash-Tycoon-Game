class_name DailyView
extends Control
## The daily rewards on screen (the web game's src/ui/sideBar.ts and src/ui/dailyPanels.ts): round buttons down the
## right edge for the daily gift calendar, the shop and today's missions, each with a badge when something's waiting, and the
## two pop-ups they open: seven day tiles (today's to claim, day 7 a chest), and the three missions with their progress.

## Rules for the buttons and claiming: an object with `state`, `claim_calendar()`, `claim_mission(i)`, `calendar_offer`.
var _rules: RoadsideRules
## The shop's button was tapped.
var on_shop: Callable = func() -> void: pass
var _today: Callable
var _column: VBoxContainer
## action -> {"button": Button, "badge": PanelContainer, "badge_text": Label}
var _buttons := {}
var _calendar: Sheet
var _calendar_grid: GridContainer
var _calendar_button: Button
## The calendar is open because it was offered (not from its button).
var _offered := false
var _missions: Sheet
var _mission_list: VBoxContainer
var _shown := ""
var _time := 0.0


## `today() -> String`: the local date; `sheets`: where its pop-ups open.
func _init(rules: RoadsideRules, today: Callable, sheets: Sheet.Layer) -> void:
	_rules = rules
	_today = today
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", int(12 * UiTheme.PX))
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_column)
	_add_button("calendar", "gift", open_calendar)
	_add_button("shop", "bag", func() -> void: on_shop.call())
	_add_button("missions", "clipboard", open_missions)
	_calendar = Sheet.new("🎁 Daily gifts", "Pop in every day for gems! Day 7 brings a free gift from the shop. Miss a day? No worries, you keep your spot.")
	_calendar_grid = GridContainer.new()
	_calendar_grid.columns = 4
	_calendar_grid.add_theme_constant_override("h_separation", int(6 * UiTheme.PX))
	_calendar_grid.add_theme_constant_override("v_separation", int(6 * UiTheme.PX))
	_calendar_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_calendar.body.add_child(_calendar_grid)
	_calendar_button = Sheet.button("Get it!", UiTheme.SUN)
	_calendar_button.pressed.connect(func() -> void:
		if Daily.calendar_ready(_rules.state, _today.call()):
			_rules.claim_calendar()
		_calendar.on_back.call())
	# (Put away with the back button, today's gift waits behind its button.)
	_calendar.on_back = func() -> void:
		_rules.calendar_offer = false
		_calendar.close()
	_calendar.foot.add_child(_calendar_button)
	sheets.add_child(_calendar)
	_missions = Sheet.new("📋 Daily missions", "Three fresh missions every day. Finish them for gems!")
	_mission_list = VBoxContainer.new()
	_mission_list.add_theme_constant_override("separation", int(8 * UiTheme.PX))
	_missions.body.add_child(_mission_list)
	var ok := Sheet.button("OK")
	ok.pressed.connect(_missions.close)
	_missions.foot.add_child(ok)
	sheets.add_child(_missions)
	resized.connect(_place)


## Whether a touch here is on a button or an open pop-up.
func blocks(at: Vector2) -> bool:
	if _calendar.visible or _missions.visible:
		return true
	for action: String in _buttons:
		var b: Button = _buttons[action].button
		if b.is_visible_in_tree() and b.get_global_rect().grow(4).has_point(at):
			return true
	return false


func update(dt: float) -> void:
	var state := _rules.state
	var today: String = _today.call()
	var waiting := Daily.claimable(state, today) if today != "" else {"calendar": false, "missions": 0}
	var calendar_out := Guide.side_button_open(state, "calendar")
	var missions_out: bool = Guide.side_button_open(state, "missions") and not state.daily.missions.is_empty()
	var shop_out := _rules.shop_open()
	var shop_new := _rules.shop_dot()
	var key := "%s|%s|%s|%d|%s|%s" % [calendar_out, missions_out, waiting.calendar, waiting.missions, shop_out, shop_new]
	if key != _shown:
		_shown = key
		_show_button("calendar", calendar_out, "!" if waiting.calendar else "")
		_show_button("shop", shop_out, "!" if shop_new else "")
		_show_button("missions", missions_out, str(waiting.missions) if waiting.missions > 0 else "")
		_place()
	# Something waiting pulses (1.1 s).
	_time += dt
	var pulse := 1.0 + 0.06 * (1.0 - cos(_time * TAU / 1.1)) / 2.0
	for action: String in _buttons:
		var b: Button = _buttons[action].button
		b.pivot_offset = b.size / 2
		b.scale = Vector2.ONE * (pulse if (_buttons[action].badge as Control).visible else 1.0)
	# The calendar offered as a session opens; taken some other way (the autopilot), it closes again.
	if _rules.calendar_offer and not _calendar.visible:
		open_calendar()
		_offered = true
	elif _offered and not _rules.calendar_offer:
		_offered = false
		_calendar.close()
	if _missions.visible and Engine.get_process_frames() % 30 == 0:
		_fill_missions()


func _show_button(action: String, out: bool, badge: String) -> void:
	var b: Dictionary = _buttons[action]
	(b.button as Button).visible = out
	(b.badge as Control).visible = badge != ""
	(b.badge_text as Label).text = badge


func _add_button(action: String, icon: String, on_tap: Callable) -> void:
	var px := UiTheme.PX
	var b := Button.new()
	b.custom_minimum_size = Vector2(56, 56) * px
	var round_box := UiTheme.panel(Color.WHITE, 28, 3, 4)
	for st in ["normal", "hover", "focus"]:
		b.add_theme_stylebox_override(st, round_box)
	b.add_theme_stylebox_override("pressed", UiTheme.panel(Color.WHITE, 28, 3, 1))
	var picture := Icons.rect(icon, 32)
	picture.position = (Vector2(56, 56) - Vector2(32, 32)) / 2 * px
	b.add_child(picture)
	var badge := PanelContainer.new()
	var badge_box := UiTheme.panel(UiTheme.PINK, 11, 2, 0, Color.WHITE)
	badge_box.content_margin_left = 5 * px
	badge_box.content_margin_right = 5 * px
	badge.add_theme_stylebox_override("panel", badge_box)
	badge.custom_minimum_size = Vector2(22, 22) * px
	badge.position = Vector2(56 - 22 + 7, -7) * px
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge_text := UiTheme.label("", 13, Color.WHITE)
	badge.add_child(badge_text)
	b.add_child(badge)
	b.pressed.connect(on_tap)
	b.visible = false
	_column.add_child(b)
	_buttons[action] = {"button": b, "badge": badge, "badge_text": badge_text}


## Seven day tiles: claimed ones ticked, today's highlighted, day 7 a chest.
func open_calendar() -> void:
	var px := UiTheme.PX
	var state := _rules.state
	var ready := Daily.calendar_ready(state, _today.call())
	var calendar: Array = Data.daily.calendar
	# The tile to claim next (or, if today's is claimed, the one just claimed).
	var current: int = int(state.daily.loginDay) if ready else (int(state.daily.loginDay) + calendar.size() - 1) % calendar.size()
	for child in _calendar_grid.get_children():
		_calendar_grid.remove_child(child)
		child.queue_free()
	for i in calendar.size():
		var reward: Dictionary = calendar[i]
		var done := i < current or (i == current and not ready)
		var today := i == current and ready
		var tile := PanelContainer.new()
		var fill := UiTheme.SUN if today else (Color("#e6f7ee") if done else UiTheme.SKY)
		var tile_box := UiTheme.panel(fill, 12, 2, 2)
		tile_box.set_content_margin_all(4 * px)
		tile.add_theme_stylebox_override("panel", tile_box)
		tile.custom_minimum_size = Vector2(64, 76) * px
		var col := VBoxContainer.new()
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", int(1 * px))
		col.add_child(UiTheme.label("Day %d" % (i + 1), 12, UiTheme.SOFT, false))
		var picture := Icons.rect("check" if done else ("gift" if reward.get("chest", false) else "gem"), 28)
		if done:
			picture.modulate = UiTheme.NOTE_DARK
		picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(picture)
		col.add_child(UiTheme.label(str(int(reward.gems)), 15, UiTheme.NAVY))
		tile.add_child(col)
		_calendar_grid.add_child(tile)
	_calendar_button.text = "Get it!" if ready else "Come back tomorrow!"
	_calendar.open()


## Today's three missions with progress bars; finished ones can be claimed right here.
func open_missions() -> void:
	_fill_missions()
	_missions.open()


func _fill_missions() -> void:
	var px := UiTheme.PX
	var state := _rules.state
	var d := state.daily
	for child in _mission_list.get_children():
		_mission_list.remove_child(child)
		child.queue_free()
	for i in d.missions.size():
		var id: String = d.missions[i]
		var goal: float = d.goals[i]
		var done := minf(goal, float(d.progress[i]))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", int(8 * px))
		var left := VBoxContainer.new()
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left.add_theme_constant_override("separation", int(2 * px))
		var words := UiTheme.label(Words.mission_text(id, goal), 14, UiTheme.NAVY, false)
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		left.add_child(words)
		var bar := Sheet.progress(done / maxf(1.0, goal))
		left.add_child(bar)
		var count := "%s / %s" % [Economy.format_cash(done), Economy.format_cash(goal)] if id in ["earn", "parkEarn", "airEarn"] else "%d / %d" % [floori(done), int(goal)]
		var count_label := UiTheme.label(count, 12, UiTheme.SOFT, false)
		count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		left.add_child(count_label)
		row.add_child(left)
		var claim := Sheet.button("✓" if d.claimed[i] else "💎 %d" % int(Daily.mission_def(id).get("gems", 0)), UiTheme.SUN)
		claim.custom_minimum_size = Vector2(84, 40) * px
		claim.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		claim.disabled = d.claimed[i] or not Daily.mission_ready(state, i)
		var index: int = i
		claim.pressed.connect(func() -> void:
			_rules.claim_mission(index)
			_fill_missions())
		row.add_child(claim)
		_mission_list.add_child(row)


## The buttons down the right edge, under the settings gear. On a screen held sideways the days are in one row.
func _place() -> void:
	var px := UiTheme.PX
	var clear := UiTheme.clear_area(size)
	_column.reset_size()
	_column.position = Vector2(clear.end.x - _column.size.x - 8 * px, clear.position.y + 66 * px)
	_calendar_grid.columns = 7 if size.x > size.y else 4
