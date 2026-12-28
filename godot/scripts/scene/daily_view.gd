class_name DailyView
extends Control
## The side buttons and daily rewards (the web game's src/ui/sideBar.ts and src/ui/dailyPanels.ts): round buttons down
## the right edge for the daily gift calendar, the shop, today's missions, the boosts, and putting down what the hero
## carries, each with a badge when something's waiting, and the two pop-ups the daily ones open: seven day tiles (today's to claim, day 7 a chest), and the three missions with their progress.

## Rules for the buttons and claiming: an object with `state`, `claim_calendar()`, `claim_mission(i)`, `calendar_offer`.
var _rules: TownRules
## The shop's button was tapped.
var on_shop: Callable = func() -> void: pass
## A boost's button was tapped (its kind).
var on_boost: Callable = func(_kind: String) -> void: pass
## The prize shelf's button was tapped (Starlight).
var on_shelf: Callable = func() -> void: pass
## The control tower's button was tapped (Skyport).
var on_tower: Callable = func() -> void: pass
## The shop is open for business, and has something new that the gems would buy.
var shop_out := false
var shop_new := false
const BOOST_ICONS := {"speed": "bolt", "convoy": "crown", "refill": "bottle", "finish": "crane", "build": "cone", "fix": "wrench"}
## One that has just come out (not one that comes and goes with what's happening) glows this long.
const GLOW_SECONDS := 4.0
var _started := false
var _today: Callable
## Under the buttons, which it places itself (a second column when one's too tall).
var _column := Control.new()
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
func _init(rules: TownRules, today: Callable, sheets: Sheet.Layer) -> void:
	_rules = rules
	_today = today
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_column)
	_add_button("calendar", "gift", open_calendar)
	_add_button("shop", "bag", func() -> void: on_shop.call())
	_add_button("missions", "clipboard", open_missions)
	for kind: String in BOOST_ICONS:
		_add_button(kind, BOOST_ICONS[kind], func() -> void: on_boost.call(kind), Color.WHITE)
	_add_button("shelf", "teddy", func() -> void: on_shelf.call())
	_add_button("tower", "tower", func() -> void: on_tower.call())
	_add_button("discard", "drop", func() -> void: _rules.put_down())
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


## How far across the screen it's clear of the buttons down the right (screen units).
func clear_to() -> float:
	var left := size.x
	for action: String in _buttons:
		var b: Button = _buttons[action].button
		if b.visible:
			left = minf(left, _column.position.x + b.position.x * _column.scale.x)
	return left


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
	shop_out = _rules.shop_open()
	shop_new = _rules.shop_dot()
	var key := "%s|%s|%s|%d|%s|%s|%d" % [calendar_out, missions_out, waiting.calendar, waiting.missions, shop_out, shop_new, _rules.hero_carry.stack.size()]
	for kind: String in BOOST_ICONS:
		key += "|%d" % ceili(_rules.boosts.left(kind)) if _rules.boosts.wanted(kind) else "|-"
	# What pays for a boost: an ad, or gems where there are none.
	var pays := Words.t("free") if _rules.purchases.no_ads() else "📺" if _rules.ads.has_rewarded() else "💎"
	var prizes := _rules.prizes_found()
	var tower := _rules is AirportRules and (_rules as AirportRules).built("tower")
	var foggy := tower and (_rules as AirportRules).fog.down
	key += "%s|%d|%s%s" % [pays, prizes, tower, foggy]
	if key != _shown:
		_shown = key
		_show_button("calendar", calendar_out, "!" if waiting.calendar else "", waiting.calendar)
		_show_button("shop", shop_out, "!" if shop_new else "", shop_new)
		_show_button("missions", missions_out, str(waiting.missions) if waiting.missions > 0 else "", waiting.missions > 0)
		for kind: String in BOOST_ICONS:
			# The boosts' sign: the time left on one that's running, or what pays for one.
			var left := _rules.boosts.left(kind)
			_show_button(kind, _rules.boosts.wanted(kind), Words.short_clock(left) if left > 0.0 else pays, kind == "speed" and left > 0.0)
		(_buttons.convoy.button as Button).modulate = Color(1, 1, 1, 0.75) if _rules.boosts.left("convoy") > 0.0 else Color.WHITE
		_show_button("shelf", prizes >= 0 and Guide.side_button_open(state, "shelf"), str(prizes), false)
		_show_button("tower", tower and Guide.side_button_open(state, "tower"), "🌫️" if foggy else "", foggy)
		var carried := _rules.hero_carry.stack.size()
		_show_button("discard", carried > 0, str(carried), false)
		_place()
		_started = true
	# Something waiting pulses (1.1 s); one that's new glows.
	_time += dt
	var wave := (1.0 - cos(_time * TAU / 1.1)) / 2.0
	for action: String in _buttons:
		var it: Dictionary = _buttons[action]
		it.glow = maxf(0.0, it.glow - dt)
		var b: Button = it.button
		b.pivot_offset = b.size / 2
		b.scale = Vector2.ONE * (1.0 + 0.18 * wave if it.glow > 0.0 else 1.0 + 0.06 * wave if it.hot else 1.0)
	# The calendar offered as a session opens; taken some other way (the autopilot), it closes again.
	if _rules.calendar_offer and not _calendar.visible:
		open_calendar()
		_offered = true
	elif _offered and not _rules.calendar_offer:
		_offered = false
		_calendar.close()
	if _missions.visible and Engine.get_process_frames() % 30 == 0:
		_fill_missions()


func _show_button(action: String, out: bool, badge: String, hot: bool) -> void:
	var b: Dictionary = _buttons[action]
	if out and not (b.button as Button).visible and _started and not action in ["refill", "finish", "build", "discard", "fix"]:
		b.glow = GLOW_SECONDS
	b.hot = hot
	(b.button as Button).visible = out
	(b.badge as Control).visible = badge != ""
	(b.badge_text as Label).text = badge


func _add_button(action: String, icon: String, on_tap: Callable, badge_fill := UiTheme.PINK) -> void:
	var px := UiTheme.PX
	var b := Button.new()
	b.custom_minimum_size = Vector2(56, 56) * px
	b.focus_mode = Control.FOCUS_NONE
	var round_box := UiTheme.panel(Color.WHITE, 28, 3, 4)
	for st in ["normal", "hover", "focus"]:
		b.add_theme_stylebox_override(st, round_box)
	b.add_theme_stylebox_override("pressed", UiTheme.panel(Color.WHITE, 28, 3, 1))
	var picture := Icons.rect(icon, 32)
	picture.position = (Vector2(56, 56) - Vector2(32, 32)) / 2 * px
	b.add_child(picture)
	var badge := PanelContainer.new()
	var white := badge_fill == Color.WHITE
	var badge_box := UiTheme.panel(badge_fill, 11, 2, 0, UiTheme.INK if white else Color.WHITE)
	badge_box.content_margin_left = 5 * px
	badge_box.content_margin_right = 5 * px
	badge.add_theme_stylebox_override("panel", badge_box)
	badge.custom_minimum_size = Vector2(22, 22) * px
	# (Its right edge stays put, however long its words.)
	badge.resized.connect(func() -> void: badge.position = Vector2((56 + 7) * px - badge.size.x, -7 * px))
	badge.position = Vector2(56 - 22 + 7, -7) * px
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge_text := UiTheme.label("", 13, UiTheme.NAVY if white else Color.WHITE)
	badge.add_child(badge_text)
	b.add_child(badge)
	b.pressed.connect(on_tap)
	b.visible = false
	_column.add_child(b)
	_buttons[action] = {"button": b, "badge": badge, "badge_text": badge_text, "hot": false, "glow": 0.0}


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


## The buttons down the right edge, under the counters: a second column to their left when one's too tall (a little
## smaller on a screen held sideways). There, the days are in one row.
func _place() -> void:
	var px := UiTheme.PX
	var clear := UiTheme.clear_area(size)
	var sideways := size.x > size.y
	var k := 0.86 if sideways else 1.0
	var top := clear.position.y + (60.0 if sideways else 66.0) * px
	var step := 68.0 * k * px
	var rows := maxi(1, floori((clear.end.y - (12.0 if sideways else 220.0) * px - top + 12.0 * k * px) / step))
	_column.position = Vector2(clear.end.x - 8.0 * px, top)
	_column.scale = Vector2.ONE * k
	var column := 0
	var row := 0
	for action: String in _buttons:
		var b: Button = _buttons[action].button
		if b.visible:
			b.size = Vector2(56, 56) * px
			b.position = Vector2(-56.0 - 68.0 * column, 68.0 * row) * px
			row += 1
			if row >= rows:
				column += 1
				# (Upright, the goals bar reaches over the second column's first place.)
				row = 0 if sideways else 1
	_calendar_grid.columns = 7 if size.x > size.y else 4
