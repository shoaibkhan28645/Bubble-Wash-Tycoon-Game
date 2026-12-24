extends SceneTree
## Pictures of every panel over the game, for looking at how they fit, on a phone held upright or sideways:
##   godot --rendering-driver opengl3 --resolution 1560x720 --fixed-fps 10 --script res://tests/panel_shots.gd
##     -- --fresh --built=all --cash=200000 --out=/some/dir [--edges=66,0,0,0] [--only=settings,board]
## (--edges: the screen's cut-outs, in screen units: left, top, right, bottom.) Prints each panel that doesn't fit.

const WARM := 25

var _game: Node
var _out := "."
var _only: PackedStringArray = []
var _frame := 0
var _at := 0
var _names: Array = []


func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--edges="):
			var e := arg.trim_prefix("--edges=").split_floats(",")
			UiTheme.pretend_edges = Vector4(e[0], e[1], e[2], e[3])
		elif arg.begins_with("--only="):
			_only = arg.trim_prefix("--only=").split(",")
	_game = (load("res://scenes/roadside.tscn") as PackedScene).instantiate()
	root.add_child(_game)
	_names = _panels().keys()
	if not _only.is_empty():
		_names = _names.filter(func(n: String) -> bool: return _only.has(n))


func _panels() -> Dictionary:
	return {
		"play": func() -> void: pass,
		"settings": func() -> void: _hud()._panel.open(),
		"welcome": func() -> void: _hud().welcome_back({"cash": 4210.0, "seconds": 5400.0}),
		"story": func() -> void: _hud().story_card({"beat": Data.story.beats[0]} if Data.story.has("beats") else {"beat": {"headline": "?"}}, Data.story),
		"starter": func() -> void: _hud().starter_card(Wardrobe.STARTER_PICKS),
		"board": func() -> void: _hud().open_board(),
		"end": func() -> void: _hud().end_card(),
		"goals": func() -> void: _hud().goals.open_list(),
		"calendar": func() -> void: _hud().daily.open_calendar(),
		"missions": func() -> void: _hud().daily.open_missions(),
		"upgrades": func() -> void: _hud().upgrades.open("bay1", "Wash bay 1", func() -> Array[Dictionary]: return _game.rules.upgrades.rows("bay1"), func() -> float: return 900.0),
	}


func _hud() -> Hud:
	return _game.hud


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < WARM:
		return false
	# The game stands still: it would close what it hasn't opened itself, and open cards of its own over it.
	_game.set_process(false)
	# Three frames each: open it, let it settle, take the picture.
	match (_frame - WARM) % 4:
		0:
			_close_all()
		1:
			_panels()[_names[_at]].call()
		3:
			root.get_texture().get_image().save_png("%s/%s.png" % [_out, _names[_at]])
			_measure(_names[_at])
			_at += 1
			if _at >= _names.size():
				return true
	return false


func _close_all() -> void:
	_hud().sheets.warm(false)
	_hud().upgrades.close()


func _measure(name: String) -> void:
	var clear := UiTheme.clear_area(_hud().size)
	for c in _hud().find_children("*", "PanelContainer", true, false):
		if (c is Sheet or c is UpgradePanel) and c.visible:
			var r: Rect2 = c.get_global_rect()
			print("%s: %s of %s%s" % [name, r, clear, "" if clear.grow(0.5).encloses(r) else "  <- DOESN'T FIT"])
