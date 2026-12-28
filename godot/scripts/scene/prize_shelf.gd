class_name PrizeShelf
extends Sheet
## The prize shelf (the web game's src/ui/prizeShelf.ts): the twelve plush toys to win at ring toss, those on the shelf so
## far, and what the full sets add to every ride ticket.

const WIDE := 290.0
const TILE := 56.0

var _state: GameState
var _title := UiTheme.label("", 22, UiTheme.NAVY)
var _words: Label
## Each toy's tile and its picture, in the shelf's order.
var _tiles: Array[Array] = []


func _init(state: GameState) -> void:
	super._init("", "", WIDE)
	_state = state
	var px := UiTheme.PX
	body.add_child(_title)
	_words = Sheet.text("", 14, UiTheme.SOFT, WIDE)
	body.add_child(_words)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", int(8 * px))
	grid.add_theme_constant_override("v_separation", int(8 * px))
	body.add_child(grid)
	for plush in Prizes.PLUSH:
		var tile := PanelContainer.new()
		tile.custom_minimum_size = Vector2((WIDE - 24.0) / 4.0, TILE) * px
		tile.mouse_filter = Control.MOUSE_FILTER_PASS
		var picture := UiTheme.label("?", 22, Color("#9fb3bd"))
		tile.add_child(picture)
		grid.add_child(tile)
		_tiles.append([tile, picture])
	var ok := Sheet.button("OK")
	ok.pressed.connect(close)
	foot.add_child(ok)


func open() -> void:
	fill()
	super.open()


func fill() -> void:
	var px := UiTheme.PX
	var found := Prizes.shelf(_state).map(func(p: Dictionary) -> String: return p.id)
	var rules: Dictionary = Data.tuning.park.prizes
	_title.text = "🧸 " + Words.t("shelfTitle", {"found": found.size(), "all": Prizes.PLUSH.size()})
	_words.text = Words.t("shelfBody", {"size": int(rules.setSize), "percent": roundi(rules.setBonus * 100.0), "sets": floori(found.size() / float(rules.setSize)), "now": roundi(Prizes.shelf_bonus(found.size()) * 100.0)})
	for i in _tiles.size():
		var plush := Prizes.PLUSH[i]
		var picture: Label = _tiles[i][1]
		var have := found.has(plush.id)
		var rare: bool = plush.get("golden", false)
		var box := UiTheme.panel(Color("#f1f8fa"), 16, 2, 0, Color("#b9cfd6"))
		if have:
			box = UiTheme.panel(Color("#fff3c4") if rare else Color("#ffe6f3"), 16, 2, 2, UiTheme.SUN_DEEP if rare else UiTheme.INK)
		(_tiles[i][0] as Control).add_theme_stylebox_override("panel", box)
		picture.text = plush.icon if have else "?"
		picture.add_theme_font_size_override("font_size", int((30 if have else 22) * px))
