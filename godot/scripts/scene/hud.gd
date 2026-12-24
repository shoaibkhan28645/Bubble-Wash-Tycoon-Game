class_name Hud
extends Control
## The interface over the lot: the cash and star counters at the top (src/ui/hud.ts; cash counts up smoothly as it
## arrives), a settings button with the picture settings, the frame rate and a "play itself" switch for testing,
## the end of the content's card (src/ui/endScreen.ts), the welcome-back card (src/ui/welcomeBack.ts: what the crew
## earned while the player was away, already banked), the town story's cards (src/core/press.ts), and short toasts.
## It fits a phone held upright or sideways.

var _state: GameState
var _look: Look
var _cash: Label
var _stars: Label
var _shown_cash := 0.0
var _gear: TextureButton
var _panel: Sheet
var _fps: Label
var _setting_buttons := {}
var _end: Sheet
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
				_panel.open()
var _crash_note: Label
var on_autopilot: Callable = func(_on: bool) -> void: pass
## The phone test was asked for (it plays itself while it runs).
var on_phone_test: Callable = func() -> void: pass
var _auto: Button
var _welcome: Sheet
var _welcome_cash: Label
var _welcome_away: Label
## The story card showing (its news item from Story.news, or {}), and what's on it.
var card_item: Dictionary = {}
var on_card_closed: Callable = func() -> void: pass
var _card: Sheet
var _card_shout: Label
var _card_headline: Label
var _card_body: Label
var _card_quote: Label
var _card_button: Button
## The cash counter and the rating, in the middle of the top.
var _top_row: HBoxContainer
var _toast: Label
var _toast_seconds := 0.0
## The free starter pick (one of three items): `on_starter_picked(id)` runs on a tap.
var on_starter_picked: Callable = func(_id: String) -> void: pass
var starter_offer: Array = []
var _starter: Sheet
var _starter_buttons: VBoxContainer
## The contracts board's pop-up: its slots, from `board_view()` {"slots", "now"}; `on_claim(i)` claims one.
var board_view: Callable = func() -> Dictionary: return {"slots": [], "now": 0.0}
var on_claim: Callable = func(_i: int) -> void: pass
var _board: Sheet
var _board_list: VBoxContainer
var _board_seconds := 0.0
## The upgrade pad's panel (a bottom sheet).
var upgrades := UpgradePanel.new()
## Every pop-up, over the rest.
var sheets := Sheet.Layer.new()
## The town goals' bar and list.
var goals: GoalsView
## The daily gift and missions buttons and pop-ups (the scene adds them: they need the rules).
var daily: DailyView = null
## The Bubble Shop (the scene adds it: it needs the rules and what dresses the hero).
var shop: ShopView = null
const TOAST_SECONDS := 3.0
## Another message waiting lets this one go after this long.
const TOAST_LEAST := 1.6
var _toasts: Array[String] = []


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
	_build_card()
	_build_toast()
	_build_starter()
	_build_board()
	add_child(upgrades)
	goals = GoalsView.new(state, sheets)
	goals.beside = _top_row
	add_child(goals)
	add_child(sheets)


## Whether a touch here is on a button (not for the joystick).
func blocks(at: Vector2) -> bool:
	if _gear.get_global_rect().grow(8).has_point(at):
		return true
	# The pop-ups take every tap until they're closed.
	if sheets.is_open() or shop_open():
		return true
	if upgrades.visible and upgrades.get_global_rect().has_point(at):
		return true
	return goals.blocks(at) or (daily != null and daily.blocks(at))


## The phone's back button: closes what's open, the top one first. False if nothing was.
func back() -> bool:
	if sheets.back():
		return true
	if shop_open():
		shop.close()
		return true
	if upgrades.visible:
		upgrades.close()
		return true
	return false


func update(dt: float) -> void:
	if _toast_seconds > 0.0:
		_toast_seconds -= dt
		_place_toast()
		_toast.modulate.a = clampf(_toast_seconds / 0.5, 0.0, 1.0)
		_toast.visible = _toast_seconds > 0.0
	if not _toasts.is_empty() and _toast_seconds <= TOAST_SECONDS - TOAST_LEAST:
		_say(_toasts.pop_front())
	goals.update(dt)
	if daily != null:
		daily.update(dt)
	# The board's timers tick while it's open.
	if _board.visible:
		_board_seconds -= dt
		if _board_seconds <= 0.0:
			_fill_board()
	var cash := _state.cash
	if cash > _shown_cash + 0.5:
		_shown_cash += maxf(1.0, (cash - _shown_cash) * minf(1.0, dt * 8.0))
	else:
		_shown_cash = cash
	_cash.text = Economy.format_cash(_shown_cash)
	_stars.text = "%.1f" % _state.stars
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
	_top_row = row
	row.set_anchors_preset(Control.PRESET_CENTER_TOP)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(8 * px))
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
	# In the middle of the top, whatever its width.
	var place := func() -> void:
		var clear := UiTheme.clear_area(size)
		row.position = Vector2((size.x - row.size.x) / 2, clear.position.y + 10 * px)
	row.resized.connect(place)
	row.resized.connect(func() -> void: goals._place())
	resized.connect(place)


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
	add_child(_gear)
	resized.connect(func() -> void:
		var clear := UiTheme.clear_area(size)
		_gear.position = Vector2(clear.end.x - 50 * px, clear.position.y + 10 * px))
	_panel = Sheet.new("Settings", "", 260)
	_panel.dims = false
	_fps = UiTheme.label("", 13, UiTheme.SOFT, false)
	_panel.body.add_child(_fps)
	for setting in Look.OPTIONS:
		var b := Sheet.button(_look.label(setting))
		b.pressed.connect(func() -> void:
			_look.next(setting)
			b.text = _look.label(setting))
		_setting_buttons[setting] = b
		_panel.body.add_child(b)
	_auto = Sheet.button("Play itself: off")
	_auto.pressed.connect(func() -> void: set_autopilot(not autopilot))
	_panel.body.add_child(_auto)
	var test := Sheet.button("Phone test (2 min)")
	test.pressed.connect(func() -> void:
		_panel.close()
		set_autopilot(true)
		on_phone_test.call())
	_panel.body.add_child(test)
	_crash_note = UiTheme.label("The game closed by itself last time.\nCopy its log and send it over.", 13, UiTheme.PINK_DEEP, false)
	_crash_note.visible = false
	_panel.body.add_child(_crash_note)
	var copy := Sheet.button("Copy the last log")
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(_last_log())
		copy.text = "Copied: paste it in a message")
	_panel.body.add_child(copy)
	_add_ok(_panel, "Close")
	sheets.add_child(_panel)
	_gear.pressed.connect(func() -> void:
		if _panel.visible:
			_panel.close()
		else:
			_panel.open())


## A button at a sheet's foot that closes it.
func _add_ok(sheet: Sheet, words := "OK") -> void:
	var ok := Sheet.button(words)
	ok.pressed.connect(func() -> void: sheet.on_back.call())
	sheet.foot.add_child(ok)


func set_autopilot(on: bool) -> void:
	if on == autopilot:
		return
	autopilot = on
	_auto.text = "Play itself: %s" % ("on" if on else "off")
	on_autopilot.call(on)


## The truck to the next town is bought, and that town isn't open yet: that's all there is for now (the lot keeps
## running).
func end_card() -> void:
	_end.open()


func _build_end() -> void:
	_end = Sheet.new("You finished your first town!", "", 280)
	var trophy := Icons.rect("trophy", 76)
	trophy.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_end.body.add_child(trophy)
	_end.body.add_child(Sheet.text("Next stop: Willowbrook, a farming village. It opens soon! Your businesses here keep earning while you wait.", 14, UiTheme.SOFT, 280))
	_add_ok(_end, "Keep playing")
	sheets.add_child(_end)


## The welcome-back card: `earned` {"cash", "seconds"} (already added to the cash).
func welcome_back(earned: Dictionary) -> void:
	_welcome_cash.text = Economy.format_cash(earned.cash)
	_welcome_away.text = "Your crew made this while you were out · %s" % Offline.format_away(earned.seconds)
	_welcome.open()


func _build_welcome() -> void:
	_welcome = Sheet.new("Welcome back!", "", 260)
	var bag := Icons.rect("cash", 72)
	bag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_welcome.body.add_child(bag)
	_welcome_cash = UiTheme.label("0", 30, UiTheme.NOTE_DARK)
	_welcome.body.add_child(_welcome_cash)
	_welcome_away = Sheet.text("", 14, UiTheme.SOFT, 260)
	_welcome.body.add_child(_welcome_away)
	_welcome.body.add_child(Sheet.text("Your crew saves up to 20 minutes of earnings while you’re away. The manager’s Offline time upgrade stretches that!", 12, UiTheme.SOFT, 260))
	_add_ok(_welcome, "Grab it!")
	sheets.add_child(_welcome)


## A card or panel is open (rush jobs wait meanwhile).
func panel_open() -> bool:
	return sheets.is_open() or upgrades.visible or shop_open()


func shop_open() -> bool:
	return shop != null and shop.visible


## A story beat's card: `item` from Story.news ({"beat", ...}); `story` the town's story data (who's who).
func story_card(item: Dictionary, story: Dictionary) -> void:
	card_item = item
	var beat: Dictionary = item.beat
	_card_shout.text = "%s %s" % [beat.get("icon", ""), beat.get("shout", "")]
	_card_headline.text = beat.get("headline", "")
	_card_body.text = beat.get("body", "")
	var who: Variant = story.get(beat.get("speaker", ""), null) if beat.get("speaker", "") in ["mentor", "rival"] else null
	_card_quote.visible = who != null and beat.has("words")
	if _card_quote.visible:
		_card_quote.text = "%s %s: “%s”" % [who.icon, who.name, beat.words]
	_card_button.text = beat.get("button", "OK")
	_card.open()


## No story card (the autopilot closed it, or there's none).
func hide_card() -> void:
	card_item = {}
	_card.close()


## A short message for a few seconds ("🌟 Car of the Day: Fire truck! Pays 10×"); one after the other when several
## come at once (`now`: straight away, in place of any other).
func toast(text: String, now := false) -> void:
	if not now and _toast_seconds > 0.0 and _toast_seconds > TOAST_SECONDS - TOAST_LEAST:
		_toasts.append(text)
		return
	_say(text)


func _say(text: String) -> void:
	_toast.text = text
	# (A long one is written smaller, to fit across.)
	var room := size.x / UiTheme.PX - 16.0
	_toast.add_theme_font_size_override("font_size", int(clampf(16.0 * room / maxf(1.0, UiTheme.width(text, 16)), 11.0, 16.0) * UiTheme.PX))
	_toast.reset_size()
	_toast.visible = true
	_place_toast()
	_toast.modulate.a = 1.0
	_toast_seconds = TOAST_SECONDS


func _build_card() -> void:
	_card = Sheet.new("", "", 280)
	_card_shout = UiTheme.label("", 16, UiTheme.SOFT)
	_card.body.add_child(_card_shout)
	_card_headline = UiTheme.label("", 24, UiTheme.NAVY)
	_card_headline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_headline.custom_minimum_size.x = 280 * UiTheme.PX
	_card.body.add_child(_card_headline)
	_card_body = Sheet.text("", 14, UiTheme.SOFT, 280)
	_card.body.add_child(_card_body)
	_card_quote = Sheet.text("", 13, UiTheme.NOTE_DARK, 280)
	_card.body.add_child(_card_quote)
	_card.on_back = func() -> void:
		hide_card()
		on_card_closed.call()
	_add_ok(_card)
	_card_button = _card.foot.get_child(0)
	sheets.add_child(_card)


## Offers the free starter pick: `offer` the items' ids.
func starter_card(offer: Array) -> void:
	starter_offer = offer
	for child in _starter_buttons.get_children():
		child.queue_free()
	for id: String in offer:
		var item: Dictionary = Wardrobe.items.get(id, {})
		if item.is_empty():
			continue
		var icon: String = item.get("icon", "🎁") if item.slot in ["hat", "trail"] else "👔"
		var perk := (" · " + Words.perk_short(item.perk)) if item.has("perk") else ""
		var b := Sheet.button("%s %s%s" % [icon, item.name, perk])
		b.pressed.connect(func() -> void:
			_starter.close()
			starter_offer = []
			on_starter_picked.call(id))
		_starter_buttons.add_child(b)
	_starter.open()


## No starter pick on screen (it was picked, here or by the autopilot).
func hide_starter() -> void:
	starter_offer = []
	_starter.close()


func _build_starter() -> void:
	_starter = Sheet.new("🎁 Pick a free starter item!", "Everything you wear has a perk. Pick one to start; you can swap it any time in the Bubble Shop.")
	_starter.keeps = true
	_starter_buttons = VBoxContainer.new()
	_starter_buttons.add_theme_constant_override("separation", int(6 * UiTheme.PX))
	_starter.body.add_child(_starter_buttons)
	sheets.add_child(_starter)


## Opens the contracts board (the hero stepped onto its spot); it keeps its timers ticking while open.
func open_board() -> void:
	_fill_board()
	_board.open()


func close_board() -> void:
	_board.close()


func board_open() -> bool:
	return _board.visible


func _build_board() -> void:
	_board = Sheet.new("📋 Contracts board", "Big jobs from local fleets. Finish them before the time runs out!")
	_board_list = VBoxContainer.new()
	_board_list.add_theme_constant_override("separation", int(6 * UiTheme.PX))
	_board.body.add_child(_board_list)
	_add_ok(_board)
	sheets.add_child(_board)


## Redraws the board's slots: client, task, progress, time left, reward and the claim button.
func _fill_board() -> void:
	_board_seconds = 1.0
	var px := UiTheme.PX
	var view: Dictionary = board_view.call()
	for child in _board_list.get_children():
		child.queue_free()
	for i in view.slots.size():
		var c: Dictionary = view.slots[i]
		var row := PanelContainer.new()
		var box := UiTheme.panel(UiTheme.SKY, 14, 2, 2)
		box.set_content_margin_all(8 * px)
		row.add_theme_stylebox_override("panel", box)
		var lines := VBoxContainer.new()
		lines.add_theme_constant_override("separation", int(2 * px))
		row.add_child(lines)
		_board_list.add_child(row)
		var def := Contracts.contract_def(c.kind)
		if def.is_empty():
			var waits: bool = c.endsAt > view.now
			var note := UiTheme.label("New contract in %s" % Words.clock((c.endsAt - view.now) / 1000.0) if waits else "More contracts come as your car wash grows.", 13, UiTheme.SOFT, false)
			note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			note.custom_minimum_size.x = 270 * px
			lines.add_child(note)
			continue
		var done := Contracts.contract_done(c)
		lines.add_child(UiTheme.label("%s %s" % [def.icon, def.client], 15, UiTheme.NAVY))
		var left := "✓ Done" if done else "⏱ %s left" % Words.clock(maxf(0.0, c.endsAt - view.now) / 1000.0)
		var task := UiTheme.label("%s · %d / %d · %s" % [Words.task_text(def.task, int(c.goal)), mini(int(c.progress), int(c.goal)), int(c.goal), left], 13, UiTheme.SOFT, false)
		task.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		task.custom_minimum_size.x = 270 * px
		lines.add_child(task)
		var foot := HBoxContainer.new()
		foot.add_theme_constant_override("separation", int(8 * px))
		var reward := UiTheme.label("💎 %d" % c.gems if c.gems > 0 else Economy.format_cash(c.cash), 16, UiTheme.NOTE_DARK)
		reward.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		foot.add_child(reward)
		var claim := Sheet.button("Get it!", UiTheme.SUN)
		claim.custom_minimum_size.x = 110 * px
		claim.disabled = not done
		claim.pressed.connect(func() -> void:
			on_claim.call(i)
			_fill_board())
		foot.add_child(claim)
		lines.add_child(foot)


func _build_toast() -> void:
	_toast = UiTheme.label("", 16, Color.WHITE, true, 3.0)
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.visible = false
	add_child(_toast)
	_toast.resized.connect(_place_toast)
	resized.connect(_place_toast)


## Under the cash counter (in portrait, under the goals bar too); in the shop, clear of its tabs.
func _place_toast() -> void:
	var y := UiTheme.clear_area(size).position.y + (68.0 if size.x > size.y else 112.0) * UiTheme.PX
	_toast.position = Vector2((size.x - _toast.size.x) / 2, shop.toast_at() if shop_open() else y)


## Adds the daily buttons and pop-ups, under the other cards.
func add_daily(view: DailyView) -> void:
	daily = view
	add_child(view)
	move_child(view, goals.get_index())


## Adds the shop: over everything but the pop-ups and the short messages.
func add_shop(view: ShopView) -> void:
	shop = view
	add_child(view)
	move_child(view, sheets.get_index())
	move_child(_toast, view.get_index())


## Shows the panels once (the loading screen covers them), so their first showing doesn't stall a frame.
func warm(on: bool) -> void:
	sheets.warm(on)
	_toast.visible = on
	upgrades.visible = on
	if shop != null:
		shop.warm(on)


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


## How far down the screen the bars at its top reach (screen units): the cash, and the goals bar when it shows.
func top_band() -> float:
	return maxf(UiTheme.clear_area(size).position.y + 56.0 * UiTheme.PX, goals.bottom())
