class_name EmpireMap
extends Sheet
## The empire map (the web game's src/ui/empireMap.ts): the hero's rank and net worth, then every town on the journey:
## the one he's in, the ones he owns (with what they earn), the next one, and the rest still locked.

const WIDE := 300.0
## Room for a town's Travel button.
const GO_WIDE := 74.0

## Takes the hero to a town (its id).
var on_travel: Callable = func(_id: String) -> void: pass

var _state: GameState
var _summary: Label
var _stars: Label
var _list := VBoxContainer.new()


func _init(state: GameState) -> void:
	super._init("🗺️ " + Words.t("mapTitle"), "", WIDE)
	_state = state
	_summary = UiTheme.label("", 17, UiTheme.NAVY)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.custom_minimum_size.x = WIDE * UiTheme.PX
	body.add_child(_summary)
	_stars = UiTheme.label("", 14, UiTheme.SOFT, false)
	body.add_child(_stars)
	_list.add_theme_constant_override("separation", int(8 * UiTheme.PX))
	body.add_child(_list)
	var ok := Sheet.button(Words.t("mapClose"))
	ok.pressed.connect(close)
	foot.add_child(ok)
	_fill()


func open() -> void:
	_fill()
	super.open()


func _fill() -> void:
	var worth := Economy.format_cash(Career.net_worth(_state))
	var rank := Career.current_rank(_state)
	var next := Career.next_rank(_state)
	# An earned title (a completed set's) goes after the rank's name.
	var title := Wardrobe.shown_title(_state)
	var words := {"icon": rank.icon, "rank": "%s · %s" % [rank.name, title] if title != "" else rank.name, "worth": worth}
	if not next.is_empty():
		words.merge({"next": next.rank.name, "at": Economy.format_cash(next.rank.netWorth)})
	_summary.text = Words.t("mapSummary" if next.is_empty() else "mapSummaryNext", words)
	_stars.text = Words.t("mapStars", {"stars": int(_state.franchise_stars)})
	for old in _list.get_children():
		_list.remove_child(old)
		old.queue_free()
	for entry in Empire.stops(_state):
		_list.add_child(_row(entry))


func _row(entry: Dictionary) -> Control:
	var px := UiTheme.PX
	var stop: Dictionary = entry.stop
	var status: String = entry.status
	var here := status == "here"
	var shut := status in ["locked", "soon"]
	var card := PanelContainer.new()
	var box := UiTheme.panel(Color("#fff3c4") if here else Color("#f1f8fa"), 18, 3 if here else 2, 3 if here else 0, UiTheme.INK if here else Color("#cfe3e8"))
	box.set_content_margin_all(9 * px)
	card.add_theme_stylebox_override("panel", box)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(10 * px))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	var disc := PanelContainer.new()
	disc.add_theme_stylebox_override("panel", UiTheme.panel(Color.WHITE, 23, 2, 0))
	disc.custom_minimum_size = Vector2(46, 46) * px
	disc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if status == "locked":
		var lock := Icons.rect("lock", 26)
		lock.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		lock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		disc.add_child(lock)
	else:
		disc.add_child(UiTheme.label(stop.icon, 23, UiTheme.NAVY))
	row.add_child(disc)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(1 * px))
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(column)
	# (Joined up, so "8.2K/min" never breaks at its slash.)
	var rate := Economy.format_cash(entry.rate)
	var says := ""
	match status:
		"here":
			says = Words.t("mapHere", {"rate": rate})
		"owned":
			says = Words.t("mapOwned", {"rate": rate})
		"open":
			says = Words.t("mapOpen")
		"soon":
			says = Words.t("mapSoon")
		_:
			says = Words.t("mapLocked", {"town": Empire.previous_stop(stop).get("name", "")})
	var can_go := status in ["owned", "open"]
	var wide := WIDE - 18.0 - 46.0 - 10.0 - 6.0 - (GO_WIDE + 10.0 if can_go else 0.0)
	for line: Array in [[Words.t("mapChapter", {"n": stop.chapter, "name": stop.name}), 16, UiTheme.NAVY, true], [stop.teaser, 12.5, UiTheme.SOFT, false], [says, 12.5, Color("#12858b"), false]]:
		var l := UiTheme.label(str(line[0]).replace("/", "/\u2060"), line[1], line[2], line[3])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = wide * px
		column.add_child(l)
	if can_go:
		var go := Sheet.button(Words.t("mapTravel"), UiTheme.SKY, 14.0)
		go.custom_minimum_size.x = GO_WIDE * px
		go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		go.pressed.connect(func() -> void:
			close()
			on_travel.call(stop.id))
		row.add_child(go)
	if shut:
		card.modulate.a = 0.75
	return card
