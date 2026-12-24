extends SceneTree
## Runs the real scene without a picture and checks the interface: every pop-up fits the screen held upright and
## sideways, so does every tab of the shop, the back button closes what's open (and then leaves, saved), buying the truck shows the end card, and
## nothing lays itself out for ever:
##   godot --headless --script res://tests/interface_test.gd -- --fresh --built=register,washer,bay2,pump1,mart

const WARM := 45
## More layout changes than this to one control in one frame means it's going round in circles.
const TOO_MANY := 200

var _game: Node
var _frame := 0
var _failures: Array[String] = []
var _changes := {}
var _steps: Array[Callable] = []
var _at := 0
var _played := 0.0


func _init() -> void:
	node_added.connect(func(node: Node) -> void:
		if node is Control:
			var id := node.get_instance_id()
			for change: Signal in [node.resized, node.minimum_size_changed]:
				change.connect(func() -> void: _count(id)))
	_game = (load("res://scenes/roadside.tscn") as PackedScene).instantiate()
	root.add_child(_game)
	for size: Vector2i in [Vector2i(720, 1280), Vector2i(1280, 720), Vector2i(1080, 2400), Vector2i(2400, 1080), Vector2i(1200, 1600)]:
		_steps.append(func() -> void: root.size = size)
		_steps.append(func() -> void: _check_turned(size))
		# (The game stands still meanwhile: it would close the cards it didn't open.)
		_steps.append(func() -> void:
			_game.set_process(false)
			_hud().sheets.warm(true))
		_steps.append(func() -> void: pass)
		_steps.append(func() -> void: _check_fits(size))
		_steps.append(func() -> void:
			_hud().sheets.warm(false)
			_dress_up()
			_hud().shop.open())
		for tab: Array in ShopView.TABS:
			_steps.append(func() -> void: _hud().shop._show_tab(tab[0]))
			_steps.append(func() -> void: pass)
			_steps.append(func() -> void: pass)
			_steps.append(func() -> void: _check_shop(size, tab[0]))
		_steps.append(func() -> void:
			_hud().shop.close()
			_game.set_process(true))
	_steps.append(_buy)
	_steps.append(_open_two)
	_steps.append(_check_back)
	_steps.append(func() -> void: _game.rules._on_built("truck"))
	_steps.append(func() -> void: pass)
	_steps.append(_check_end)
	_steps.append(_leave)


func _count(id: int) -> void:
	_changes[id] = _changes.get(id, 0) + 1
	if _changes[id] == TOO_MANY:
		print("FAIL: %s lays itself out for ever" % instance_from_id(id))
		# (It would never get to the end of this frame.)
		OS.kill(OS.get_process_id())


func _process(_dt: float) -> bool:
	_changes.clear()
	_frame += 1
	if _frame < WARM:
		return false
	if _frame == WARM:
		_expect(_game._picture.visible and _game.camera.current and _game.look.window == Vector2i.ZERO, "the town shows once it's loaded")
		# (Its own cards would come and go meanwhile.)
		_game.rules.calendar_offer = false
		_game.rules.starter_offer = []
		_game.rules.story.news.clear()
		_hud().sheets.warm(false)
	if _at < _steps.size():
		_steps[_at].call()
		_at += 1
		return false
	# The last step left the game: getting here means it didn't.
	print("FAIL: the back button didn't leave the game")
	quit(1)
	return true


func _hud() -> Hud:
	return _game.hud


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failures.append(what)


func _press_back() -> void:
	_game.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)


func _check_turned(size: Vector2i) -> void:
	var upright := size.y >= size.x
	_expect((_hud().size.y >= _hud().size.x) == upright, "%s: the interface didn't turn (%s)" % [size, _hud().size])
	_expect(minf(_hud().size.x, _hud().size.y) >= 719.0, "%s: the interface is too small (%s)" % [size, _hud().size])


func _check_fits(size: Vector2i) -> void:
	var clear := UiTheme.clear_area(_hud().size).grow(0.5)
	for sheet in _hud().sheets.opened():
		_expect(clear.encloses(sheet.get_rect()), "%s: a pop-up doesn't fit: %s in %s" % [size, sheet.get_rect(), clear])
	_expect(_hud().sheets.opened().size() == 10, "%s: %d pop-ups, not 10" % [size, _hud().sheets.opened().size()])


## Things owned, worn and kept as a loadout, for the fullest shop there is.
func _dress_up() -> void:
	var state: GameState = _game.state
	if state.play_seconds < 5000.0:
		_played = state.play_seconds
		state.play_seconds = 5000.0
	for id in ["cap", "tan", "blower", "crown", "royal", "bubbles", "sponge"]:
		if not state.wardrobe.owned.has(id):
			state.wardrobe.owned.append(id)
	Wardrobe.equip(state, "cap")
	Wardrobe.save_loadout(state, 0, "Car wash", "roadside")


## Every part of the shop is on the screen, clear of its cut-outs, and nothing on the shelves is wider than they are.
func _check_shop(size: Vector2i, tab: String) -> void:
	var shop := _hud().shop
	var clear := UiTheme.clear_area(_hud().size).grow(0.5)
	for part: Control in [shop._head, shop._tabs, shop._scroll, shop._foot, shop._caption, shop._window]:
		if part.visible:
			_expect(clear.encloses(part.get_rect()), "%s: the shop's %s tab doesn't fit: %s in %s" % [size, tab, part.get_rect(), clear])
	_expect(shop._scroll.size.y >= 150.0, "%s: the shop's %s tab has only %.0f units of shelf" % [size, tab, shop._scroll.size.y])
	_expect(shop._body.get_combined_minimum_size().x <= shop._scroll.size.x + 0.5, "%s: the shop's %s tab is too wide: %s of %s" % [size, tab, shop._body.get_combined_minimum_size().x, shop._scroll.size.x])
	if shop._foot.visible:
		_expect(shop._scroll.get_rect().end.y <= shop._foot.position.y + 0.5, "%s: the shop's %s tab runs under its button" % [size, tab])


## Something bought in the shop is worn and paid for; the back button closes the shop, and the town's picture is back.
func _buy() -> void:
	var state: GameState = _game.state
	var shop := _hud().shop
	var gems := state.gems
	state.gems = 1000
	state.wardrobe.owned.erase("crown")
	shop.open("hat", "crown")
	_expect(_hud().panel_open() and _hud().blocks(Vector2(5, 5)), "the shop takes every tap")
	_expect(not Wardrobe.owns(state, "crown") and Wardrobe.equipped(state, "hat").get("id", "") != "crown", "an unowned hat is only tried on")
	_expect(_game.dresser._hero._hat.visible, "the hero shows it")
	shop._buy(Wardrobe.items["crown"])
	_expect(Wardrobe.equipped(state, "hat").get("id", "") == "crown" and state.gems < 1000, "a hat bought is worn and paid for")
	_expect(_game.view3d.size.y < _game.get_viewport().size.y and not _game._picture.visible, "the close-up is drawn for the shop's window")
	_press_back()
	_expect(not shop.visible and _game._picture.visible and _game.camera.current, "back closes the shop, and the town shows again")
	Wardrobe.unequip(state, "hat")
	state.gems = gems
	# (No starter pick is offered so early.)
	state.play_seconds = _played


func _open_two() -> void:
	_hud().goals.open_list()
	_hud()._panel.open()


func _check_back() -> void:
	_expect(_hud().sheets.opened().size() == 2, "two pop-ups open")
	_press_back()
	_expect(not _hud()._panel.visible and _hud().goals._dialog.visible, "back closes the top one only")
	_press_back()
	_expect(not _hud().sheets.is_open(), "back closes the other")
	# A choice that has to be made stays.
	_hud()._starter.open()
	_press_back()
	_expect(_hud()._starter.visible, "back leaves the starter pick open")
	_hud()._starter.close()


func _check_end() -> void:
	_expect(_hud()._end.visible, "buying the truck shows the end card")
	_expect(_game.state.has_flag("ended"), "buying the truck is remembered")
	_press_back()
	_expect(not _hud()._end.visible, "back closes the end card")


func _leave() -> void:
	_press_back()
	_expect(_hud()._toast.visible and _hud()._toast.text.contains("again"), "the first press asks")
	for failure in _failures:
		print("FAIL: ", failure)
	print("INTERFACE ", "PASS" if _failures.is_empty() else "FAIL")
	if _failures.is_empty():
		_press_back()
	else:
		quit(1)
