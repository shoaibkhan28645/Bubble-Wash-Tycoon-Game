class_name Hud
extends Control
## The interface over the lot: the cash and star counters at the top (src/ui/hud.ts; cash counts up smoothly as it
## arrives), a settings button with the picture settings, the frame rate and a "play itself" switch for testing,
## the trial's end note once the slice is built, and the welcome-back card (src/ui/welcomeBack.ts: what the crew
## earned while the player was away, already banked).

var _state: GameState
var _look: Look
var _cash: Label
var _stars: Label
var _shown_cash := 0.0
var _gear: TextureButton
var _panel: PanelContainer
var _fps: Label
var _setting_buttons := {}
var _end: PanelContainer
const END_SECONDS := 8.0
var _end_seconds := 0.0
var _frames := 0
var _frame_time := 0.0
var _seconds := 0.0
## Switched from the settings panel: the game plays itself (the tests' autopilot), for watching on a phone.
var autopilot := false
## The last session ended without being closed (it crashed): the settings panel says so, and offers its log.
var crashed_before := false:
	set(value):
		crashed_before = value
		if _crash_note != null:
			_crash_note.visible = value
			if value:
				_panel.visible = true
				_panel.position = (size - _panel.size) / 2
var _crash_note: Label
var on_autopilot: Callable = func(_on: bool) -> void: pass
## The phone test was asked for (it plays itself while it runs).
var on_phone_test: Callable = func() -> void: pass
var _auto: Button
var _welcome: PanelContainer
var _welcome_cash: Label
var _welcome_away: Label


func _init(state: GameState, look: Look) -> void:
	_state = state
	_look = look
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shown_cash = state.cash
	_build_top()
	_build_settings()
	_build_end()
	_build_welcome()


## Whether a touch here is on a button (not for the joystick).
func blocks(at: Vector2) -> bool:
	if _gear.get_global_rect().grow(8).has_point(at):
		return true
	# The welcome-back card takes every tap until it's closed.
	if _welcome.visible:
		return true
	return _panel.visible and _panel.get_global_rect().has_point(at)


func update(dt: float, slice_done: bool) -> void:
	var cash := _state.cash
	if cash > _shown_cash + 0.5:
		_shown_cash += maxf(1.0, (cash - _shown_cash) * minf(1.0, dt * 8.0))
	else:
		_shown_cash = cash
	_cash.text = Economy.format_cash(_shown_cash)
	_stars.text = "%.1f" % _state.stars
	# The trial's end note shows for a few seconds once it's built (it would cover the till's cash).
	if slice_done:
		_end_seconds += dt
	_end.visible = slice_done and _end_seconds < END_SECONDS and not _panel.visible and not _welcome.visible
	_frames += 1
	_frame_time += dt
	_seconds += dt
	if _seconds >= 0.5:
		var fps := _frames / _seconds
		_fps.text = "%d fps · %.1f ms" % [roundi(fps), 1000.0 * _frame_time / _frames]
		_frames = 0
		_frame_time = 0.0
		_seconds = 0.0
		if _panel.visible:
			for setting in _setting_buttons:
				(_setting_buttons[setting] as Button).text = _look.label(setting)


func _build_top() -> void:
	var px := UiTheme.PX
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_CENTER_TOP)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(8 * px))
	row.position = Vector2(0, 10 * px + _safe_top())
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The cash pill: the note sticks out on its left.
	var cash_pill := _pill(38, 14)
	_cash = UiTheme.label("0", 22, UiTheme.NAVY)
	_cash.custom_minimum_size.x = 22 * 2.7 * px
	cash_pill.add_child(_cash)
	var wrap := Control.new()
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(cash_pill)
	var note := Icons.rect("cash", 34)
	note.size = Vector2.ONE * 34 * px
	note.position = Vector2(-12 * px, (40 - 34) / 2.0 * px)
	wrap.add_child(note)
	cash_pill.resized.connect(func() -> void: wrap.custom_minimum_size = cash_pill.size)
	row.add_child(wrap)
	var star_pill := _pill(6, 12)
	var star_row := HBoxContainer.new()
	star_row.add_theme_constant_override("separation", int(4 * px))
	star_row.add_child(Icons.rect("star", 24))
	_stars = UiTheme.label("3.0", 19, UiTheme.NAVY)
	star_row.add_child(_stars)
	star_pill.add_child(star_row)
	row.add_child(star_pill)
	add_child(row)
	# Keeps the row centred as it changes width.
	row.resized.connect(func() -> void: row.position.x = (size.x - row.size.x) / 2)
	resized.connect(func() -> void: row.position.x = (size.x - row.size.x) / 2)


## A white pill with an ink rim, `left`/`right` CSS px of padding, 40 px tall.
func _pill(left: float, right: float) -> PanelContainer:
	var px := UiTheme.PX
	var p := PanelContainer.new()
	var box := UiTheme.panel(Color.WHITE, 999, 3, 4)
	box.content_margin_left = (left + 3) * px
	box.content_margin_right = (right + 3) * px
	p.add_theme_stylebox_override("panel", box)
	p.custom_minimum_size.y = 40 * px
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _build_settings() -> void:
	var px := UiTheme.PX
	_gear = TextureButton.new()
	_gear.texture_normal = Icons.texture("gear", int(40 * px * 1.5))
	_gear.ignore_texture_size = true
	_gear.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_gear.custom_minimum_size = Vector2.ONE * 40 * px
	_gear.size = Vector2.ONE * 40 * px
	_gear.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_gear.position = Vector2(-50 * px, 10 * px + _safe_top())
	add_child(_gear)
	_panel = PanelContainer.new()
	var box := UiTheme.panel(Color.WHITE, 20, 3, 4)
	box.set_content_margin_all(14 * px)
	_panel.add_theme_stylebox_override("panel", box)
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.visible = false
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(8 * px))
	column.add_child(UiTheme.label("Settings", 22, UiTheme.NAVY))
	_fps = UiTheme.label("", 13, UiTheme.SOFT, false)
	column.add_child(_fps)
	for setting in Look.OPTIONS:
		var b := _button(_look.label(setting))
		b.pressed.connect(func() -> void:
			_look.next(setting)
			b.text = _look.label(setting))
		_setting_buttons[setting] = b
		column.add_child(b)
	_auto = _button("Play itself: off")
	_auto.pressed.connect(func() -> void: set_autopilot(not autopilot))
	column.add_child(_auto)
	var test := _button("Phone test (2 min)")
	test.pressed.connect(func() -> void:
		_panel.visible = false
		set_autopilot(true)
		on_phone_test.call())
	column.add_child(test)
	_crash_note = UiTheme.label("The game closed by itself last time.\nCopy its log and send it over.", 13, UiTheme.PINK_DEEP, false)
	_crash_note.visible = false
	column.add_child(_crash_note)
	var copy := _button("Copy the last log")
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(_last_log())
		copy.text = "Copied: paste it in a message")
	column.add_child(copy)
	var close := _button("Close")
	close.pressed.connect(func() -> void: _panel.visible = false)
	column.add_child(close)
	_panel.add_child(column)
	add_child(_panel)
	_panel.resized.connect(func() -> void: _panel.position = (size - _panel.size) / 2)
	_gear.pressed.connect(func() -> void:
		_panel.visible = not _panel.visible
		_panel.position = (size - _panel.size) / 2)


func set_autopilot(on: bool) -> void:
	if on == autopilot:
		return
	autopilot = on
	_auto.text = "Play itself: %s" % ("on" if on else "off")
	on_autopilot.call(on)


func _button(text: String) -> Button:
	var px := UiTheme.PX
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", UiTheme.display)
	b.add_theme_font_size_override("font_size", int(17 * px))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, UiTheme.NAVY)
	var normal := UiTheme.panel(UiTheme.SKY, 14, 2, 3)
	normal.set_content_margin_all(9 * px)
	var pressed := UiTheme.panel(UiTheme.MINT, 14, 2, 1)
	pressed.set_content_margin_all(9 * px)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", normal)
	b.add_theme_stylebox_override("focus", normal)
	b.add_theme_stylebox_override("pressed", pressed)
	b.custom_minimum_size.x = 260 * px
	return b


func _build_end() -> void:
	var px := UiTheme.PX
	_end = PanelContainer.new()
	var box := UiTheme.panel(Color.WHITE, 20, 3, 4)
	box.set_content_margin_all(13 * px)
	_end.add_theme_stylebox_override("panel", box)
	_end.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(4 * px))
	column.add_child(UiTheme.label("Trial built!", 22, UiTheme.NAVY))
	column.add_child(UiTheme.label("More of the town is coming next.", 14, UiTheme.SOFT, false))
	_end.add_child(column)
	_end.visible = false
	_end.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	add_child(_end)
	_end.resized.connect(func() -> void: _end.position = Vector2((size.x - _end.size.x) / 2, size.y - _end.size.y - 40 * px))
	resized.connect(func() -> void: _end.position = Vector2((size.x - _end.size.x) / 2, size.y - _end.size.y - 40 * px))


## The welcome-back card: `earned` {"cash", "seconds"} (already added to the cash).
func welcome_back(earned: Dictionary) -> void:
	_welcome_cash.text = Economy.format_cash(earned.cash)
	_welcome_away.text = "Your crew made this while you were out · %s" % Offline.format_away(earned.seconds)
	_welcome.visible = true


func _build_welcome() -> void:
	var px := UiTheme.PX
	_welcome = PanelContainer.new()
	var box := UiTheme.panel(Color.WHITE, 20, 3, 4)
	box.set_content_margin_all(16 * px)
	_welcome.add_theme_stylebox_override("panel", box)
	_welcome.set_anchors_preset(Control.PRESET_CENTER)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(8 * px))
	column.add_child(UiTheme.label("Welcome back!", 24, UiTheme.NAVY))
	var bag := Icons.rect("cash", 72)
	bag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(bag)
	_welcome_cash = UiTheme.label("0", 30, UiTheme.NOTE_DARK)
	column.add_child(_welcome_cash)
	_welcome_away = UiTheme.label("", 14, UiTheme.SOFT, false)
	_welcome_away.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_welcome_away.custom_minimum_size.x = 260 * px
	column.add_child(_welcome_away)
	var note := UiTheme.label("Your crew saves up to 20 minutes of earnings while you’re away. The manager’s Offline time upgrade stretches that!", 12, UiTheme.SOFT, false)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 260 * px
	column.add_child(note)
	var grab := _button("Grab it!")
	grab.pressed.connect(func() -> void: _welcome.visible = false)
	column.add_child(grab)
	_welcome.add_child(column)
	_welcome.visible = false
	add_child(_welcome)
	_welcome.resized.connect(func() -> void: _welcome.position = (size - _welcome.size) / 2)
	resized.connect(func() -> void: _welcome.position = (size - _welcome.size) / 2)


## Shows the panels once (the loading screen covers them), so their first showing doesn't stall a frame.
func warm(on: bool) -> void:
	_panel.visible = on
	_end.visible = on
	_welcome.visible = on


## The end of the last session's log (and this one's start): what the game noted before it stopped.
static func _last_log() -> String:
	var dir := DirAccess.open("user://logs")
	if dir == null:
		return "No log found."
	var files := Array(dir.get_files()).filter(func(f: String) -> bool: return f.ends_with(".log"))
	files.sort()
	var out := ""
	# The newest earlier log (rotated, named by its date), then the current one.
	var earlier := files.filter(func(f: String) -> bool: return f != "godot.log")
	for name in ([earlier.back()] if not earlier.is_empty() else []) + ["godot.log"]:
		var lines := FileAccess.get_file_as_string("user://logs/" + name).split("\n")
		out += "== %s ==\n%s\n" % [name, "\n".join(lines.slice(maxi(0, lines.size() - 120)))]
	return out + _android_log()


## On a phone, what Android itself noted about the game's last crash (an app may read its own lines of the system
## log): the crash buffer, and the main buffer's errors and fatal lines.
static func _android_log() -> String:
	if OS.get_name() != "Android":
		return ""
	var out := ""
	var crash: Array = []
	OS.execute("logcat", ["-d", "-b", "crash", "-v", "time", "-t", "200"], crash, true)
	out += "== Android crash log ==\n%s\n" % "".join(crash).strip_edges()
	var main: Array = []
	OS.execute("logcat", ["-d", "-v", "time", "-t", "3000", "*:E"], main, true)
	var lines := "".join(main).split("\n")
	out += "== Android errors ==\n%s\n" % "\n".join(lines.slice(maxi(0, lines.size() - 80)))
	return out


## The screen's unsafe band at the top (a notch, the status bar), in screen units.
func _safe_top() -> float:
	var safe := DisplayServer.get_display_safe_area()
	var window := DisplayServer.window_get_size()
	if window.y <= 0 or safe.size.y <= 0:
		return 0.0
	var view := get_viewport_rect().size if is_inside_tree() else Vector2(720, 1280)
	return maxf(0.0, safe.position.y * view.y / window.y)
