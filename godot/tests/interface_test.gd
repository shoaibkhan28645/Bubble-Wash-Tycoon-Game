extends SceneTree
## Runs the real scene without a picture and checks the interface: every pop-up fits the screen held upright and
## sideways, so does every tab of the shop, the back button closes what's open (and then leaves, saved), buying the truck
## goes to Willowbrook, its road to Starlight, and the map's Travel button back home with everything kept, and nothing lays itself out for ever:
##   godot --headless --script res://tests/interface_test.gd -- --fresh --built=register,washer,bay2,pump1,mart

const WARM := 45
## More layout changes than this to one control in one frame means it's going round in circles.
const TOO_MANY := 200

var _game: Node
var _frame := 0
var _failures: Array[String] = []
var _errors: Logger
var _changes := {}
var _steps: Array[Callable] = []
var _at := 0
var _played := 0.0


func _init() -> void:
	_errors = load("res://tests/script_errors.gd").watch()
	node_added.connect(func(node: Node) -> void:
		if node is Control:
			var id := node.get_instance_id()
			for change: Signal in [node.resized, node.minimum_size_changed]:
				change.connect(func() -> void: _count(id)))
	_game = (load("res://scenes/town.tscn") as PackedScene).instantiate()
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
			# (No story cards or starter pick, which come with time played, over what's tested next.)
			_game.state.play_seconds = _played
			_game.set_process(true))
	_steps.append(_buy)
	_steps.append(_check_top)
	_steps.append(_check_nudge)
	_steps.append(_check_ads)
	_steps.append(_check_store_shut)
	_steps.append(_check_store_open)
	_steps.append(_check_store_bought)
	_steps.append(_card_waits)
	_steps.append(func() -> void:
		_expect(_hud().card_item.is_empty() and _hud().shop.visible, "a story card waits while the shop is open")
		_hud().shop.close())
	_steps.append(func() -> void: pass)
	_steps.append(func() -> void:
		_expect(not _hud().card_item.is_empty() and _hud()._card.visible, "it opens once the shop is closed")
		_press_back())
	_steps.append(func() -> void: pass)
	_steps.append(func() -> void:
		_expect(_hud().empire.visible, "the story's map opens after its card")
		_press_back())
	_steps.append(_open_two)
	_steps.append(_check_back)
	_steps.append(_buy_truck)
	_steps.append(_arrived.bind("willowbrook"))
	_steps.append(_check_farm)
	_steps.append(func() -> void: pass)
	_steps.append(_check_farm_end)
	_steps.append(_open_orders)
	for i in 3:
		_steps.append(func() -> void: pass)
	_steps.append(_check_orders)
	_steps.append(_buy_park)
	_steps.append(_arrived.bind("starlight"))
	_steps.append(_check_park)
	for i in 3:
		_steps.append(func() -> void: pass)
	_steps.append(_check_park_panels)
	_steps.append(_buy_airport)
	_steps.append(_arrived.bind("skyport"))
	_steps.append(_check_airport)
	for i in 3:
		_steps.append(func() -> void: pass)
	_steps.append(_check_airport_panels)
	_steps.append(func() -> void: pass)
	_steps.append(_check_routes)
	_steps.append(_check_airport_end)
	_steps.append(func() -> void: pass)
	_steps.append(_check_finale)
	_steps.append(_map_back)
	_steps.append(_arrived.bind("roadside"))
	_steps.append(_check_home)
	_steps.append(func() -> void: pass)
	_steps.append(_look_round)
	_steps.append(_arrived.bind("willowbrook"))
	_steps.append(_check_look_round)
	_steps.append(_arrived.bind("roadside"))
	_steps.append(_check_own_game)
	_steps.append(func() -> void: pass)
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
		# (A step that isn't done yet returns false: it's asked again next frame.)
		if _steps[_at].call() != false:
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
	_expect(_hud().sheets.opened().size() == 11, "%s: %d pop-ups, not 11" % [size, _hud().sheets.opened().size()])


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


## The rank opens the map and the gems the shop; the counters, the settings button and the side buttons are all on the
## screen, clear of each other, with everything out at once.
func _check_top() -> void:
	var hud := _hud()
	hud._chip.pressed.emit()
	_expect(hud.empire.visible and hud.empire._list.get_child_count() == Data.journey.size(), "the rank opens the map")
	hud.empire.close()
	var tap := InputEventMouseButton.new()
	tap.pressed = false
	hud.daily.shop_out = true
	hud._gem_pill.gui_input.emit(tap)
	_expect(hud.shop.visible, "the gems open the shop")
	hud.shop.close()
	var state: GameState = _game.state
	state.gems = 12500
	state.building["truck"] = {"endsAt": WallClock.now_ms() + 4000000.0, "halved": false}
	# (The pads that open the calendar, the shop and the convoy, for as long as this takes.)
	state.unlocked.append_array(["attendant", "dryer"])
	_game.rules.hero_carry.push("soap")
	_game.rules.boosts.update(1.0)
	state.play_seconds = 5000.0
	var clear := UiTheme.clear_area(hud.size).grow(0.5)
	hud.update(0.1)
	var parts := {"counters": hud._top_row.get_global_rect(), "settings": hud._gear.get_global_rect(), "goals": hud.goals._bar.get_global_rect()}
	for action: String in hud.daily._buttons:
		var b: Button = hud.daily._buttons[action].button
		if b.visible:
			parts[action] = Rect2(b.global_position, b.size * b.get_global_transform().get_scale())
	_expect(parts.size() == 10, "the side buttons are out (%s)" % ", ".join(parts.keys()))
	for a: String in parts:
		_expect(clear.encloses(parts[a]), "%s doesn't fit: %s in %s" % [a, parts[a], clear])
		for b: String in parts:
			_expect(a >= b or not (parts[a] as Rect2).grow(-1.0).intersects(parts[b]), "%s and %s overlap: %s, %s" % [a, b, parts[a], parts[b]])
	hud.daily._buttons.discard.button.pressed.emit()
	_expect(_game.rules.hero_carry.stack.is_empty(), "what the hero carries is put down")
	state.building.erase("truck")
	state.unlocked.erase("attendant")
	state.unlocked.erase("dryer")
	state.play_seconds = _played


## A suggestion opens the shop on what it's about.
func _check_nudge() -> void:
	_game.rules.nudge = {"kind": "carry", "text": "Hands full?", "item": "royal", "tab": "outfit", "offer": "buy"}
	_game._show_story()
	_expect(_hud()._nudge.visible and _hud().blocks(_hud()._nudge.get_global_rect().get_center()), "a suggestion shows, and takes its tap")
	_hud()._nudge.pressed.emit()
	_expect(_hud().shop.visible and _hud().shop._picked == "royal" and not _hud()._nudge.visible, "it opens the shop on its item")
	_hud().shop.close()


## Ads are offered only when something can show them; then each button plays one, and its reward comes.
func _check_ads() -> void:
	var hud := _hud()
	var rules: RoadsideRules = _game.rules
	var state: GameState = _game.state
	var hidden := rules.ads.backend
	hud.welcome_back({"cash": 100.0, "seconds": 900.0})
	hud.shop.offer_boost("speed")
	_expect(not hud._welcome_twice.visible and not hud.shop._offer_ad.visible, "no ads offered without an ad service")
	hud.shop._offer.close()
	hud._welcome.close()
	var ads := Ads.Pretend.new()
	rules.ads.backend = ads
	var cash := state.cash
	hud.welcome_back({"cash": 100.0, "seconds": 900.0})
	_expect(hud._welcome_twice.visible, "the welcome-back cash can be doubled")
	hud._welcome_twice.pressed.emit()
	_expect(state.cash == cash + 100.0 and not hud._welcome.visible, "it's doubled")
	state.unlocked.append_array(["attendant", "dryer"])
	var gems := state.gems
	hud.shop.offer_boost("speed")
	_expect(hud.shop._offer_ad.visible, "a boost for an ad")
	hud.shop._offer_ad.pressed.emit()
	_expect(state.boost_seconds > 0.0 and state.gems == gems, "the boost comes, and costs no gems")
	state.boost_seconds = 0.0
	ads.works = false
	hud.shop.offer_boost("speed")
	hud.shop._offer_ad.pressed.emit()
	_expect(state.boost_seconds == 0.0 and rules.toasts.has(Words.t("adFailed")), "no ad, no boost, and it says so")
	rules.toasts.clear()
	ads.works = true
	state.gems = 100
	hud.shop.offer_double(300.0)
	hud.shop._offer_yes.pressed.emit()
	_expect(state.gems == 100 - int(Data.ads.jobDouble.gems) and state.cash == cash + 400.0, "a golden job doubled for gems")
	state.gems = gems
	state.cash = cash
	state.unlocked.erase("attendant")
	state.unlocked.erase("dryer")
	_expect(ads.asked == ["double-offline-cash", "speed-boost", "speed-boost"], "the ads asked for: %s" % [ads.asked])
	rules.ads.backend = hidden


## The buttons on the shop's page that say `words`.
func _shop_buttons(words: String) -> Array:
	return _hud().shop._body.find_children("*", "Button", true, false).filter(func(b: Button) -> bool:
		return b.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == words))


## The shop's gem packs: only with a store; bought at a tap, the page showing what changed.
func _check_store_shut() -> void:
	_hud().shop.open("today")
	_expect(_shop_buttons("TEST").is_empty(), "nothing's sold for money without a store")
	_game.rules.purchases.start(Purchases.Pretend.new(), func() -> bool: return true)


func _check_store_open() -> void:
	var state: GameState = _game.state
	var packs := _shop_buttons("TEST")
	_expect(packs.size() == Purchases.PRODUCTS.size(), "everything on sale has its button (%d)" % packs.size())
	var gems := state.gems
	if packs.size() > 1:
		packs[1].pressed.emit()
		packs[0].pressed.emit()
	_expect(state.gems == gems + 200.0 and state.store.noAds, "gems and no ads, each at a tap (%s)" % state.gems)
	state.gems = gems


func _check_store_bought() -> void:
	var hud := _hud()
	var rules: RoadsideRules = _game.rules
	var state: GameState = _game.state
	_expect(_shop_buttons("TEST").size() == Purchases.PRODUCTS.size() - 1, "no ads isn't sold twice")
	hud.shop._show_tab("hat")
	hud.shop._to_store()
	_expect(hud.shop._more.visible and hud.shop._tab == "today", "the gem counter leads to the packs")
	hud.shop.close()
	hud.welcome_back({"cash": 100.0, "seconds": 900.0})
	var cash := state.cash
	_expect(hud._welcome_twice.visible and hud._welcome_twice.text == Words.t("collectDouble"), "the welcome-back cash doubled, with no ad on the button (%s)" % hud._welcome_twice.text)
	hud._welcome_twice.pressed.emit()
	_expect(state.cash == cash + 100.0, "and without one")
	state.cash = cash
	state.unlocked.append_array(["attendant", "dryer"])
	hud.shop.offer_boost("speed")
	_expect(hud.shop._offer_ad.visible and hud.shop._offer_ad.text == Words.t("free") and not hud.shop._offer_yes.visible, "a boost is free")
	hud.shop._offer_ad.pressed.emit()
	_expect(state.boost_seconds > 0.0, "and comes")
	state.boost_seconds = 0.0
	state.unlocked.erase("attendant")
	state.unlocked.erase("dryer")
	rules.purchases.start(Purchases.Backend.new(), func() -> bool: return true)
	state.store = {"noAds": false, "settled": []}
	rules.toasts.clear()


## A story card that comes while the shop is open.
func _card_waits() -> void:
	_hud().shop.open()
	_game._card_wait = 0.0
	_game.rules.story.news.append({"beat": {"headline": "A card"}, "close": func() -> void: _game.rules.map_asked = true})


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


## What the save held before the trip.
var _before := {}
var _wait := 0


## Goes to the next town as the game does, in place of the whole scene.
func _change() -> void:
	root.remove_child(_game)
	_game.free()
	_game = (load("res://scenes/town.tscn") as PackedScene).instantiate()
	root.add_child(_game)
	_wait = 0


func _buy_truck() -> void:
	_game.go = _change
	_game.rules._on_built("truck")
	_before = {"gems": _game.state.gems, "cash": _game.state.cash, "unlocked": _game.state.unlocked.duplicate()}


## Waits for the trip to be over and the next town to show (long enough for the few seconds the truck stands there).
func _arrived(town: String) -> bool:
	_wait += 1
	if _wait > 600:
		_expect(false, "the hero gets to %s" % town)
		return true
	if _game.saves == null or _game.state.current_town != town or _game._warm_left > 0:
		return false
	_game.rules.calendar_offer = false
	_game.rules.starter_offer = []
	_game.rules.story.news.clear()
	return true


func _check_farm() -> void:
	var state: GameState = _game.state
	_expect(_game.town is FarmView and _game.rules is FarmRules, "buying the truck goes to Willowbrook")
	_expect(state.unlocked.has("stand") and state.towns.has("roadside"), "the farm starts with its stand, and Roadside is kept")
	_expect(state.towns.get("roadside", {}).get("unlocked", []).size() >= _before.unlocked.size(), "Roadside keeps everything built there")
	_expect(state.gems >= _before.gems, "the gems come along")
	_expect(_game.sounds.track == "farm", "the farm's own music plays")
	for def: Dictionary in Data.shop.decor:
		if def.town in ["roadside", "willowbrook"]:
			_expect(_game.dresser._thing("decor_" + def.id) != null, "the decoration %s has its model" % def.id)
	_game.go = _change
	_game.rules.content_ended = true
	state.gems += 7
	_before.gems = state.gems


func _check_farm_end() -> void:
	_expect(_hud()._end.visible, "the farm's road shows the end card")
	_press_back()
	_expect(not _hud()._end.visible, "back closes the end card")


## The hero steps up to the orders board, with a van in the yard.
func _open_orders() -> void:
	_game.state.unlocked.append("van")
	_game.rules._on_built("van")
	_game.rules.story.news.clear()
	_game.rules.deliveries.update(WallClock.now_ms())
	_game.rules.orders_asked = true


func _check_orders() -> void:
	var board: OrdersBoard = _game.orders
	_expect(board.visible, "stepping up to the orders board opens it")
	_expect(board.size.y <= _hud().size.y + 0.5, "the orders board fits")
	var send: Button = null
	for b: Button in board.find_children("*", "Button", true, false):
		if b.text.begins_with("Send") and not b.disabled and send == null:
			send = b
	_expect(send != null, "an order offers the van")
	if send != null:
		send.pressed.emit()
	_expect(not _game.rules.deliveries.order_of("van").is_empty(), "the van takes the order")
	_press_back()
	_expect(not board.visible, "back closes the orders board")


## The road to Starlight (the farm's last pad), with a plush won and an ad to watch there.
func _buy_park() -> void:
	_game.go = _change
	_before.gems = _game.state.gems
	_game.rules._on_built(Data.pads.filter(func(pad: Dictionary) -> bool: return pad.get("effects", {}).get("travel", "") != "")[0].id)


func _check_park() -> void:
	var state: GameState = _game.state
	_expect(_game.town is ParkView and _game.rules is ParkRules, "the farm's road goes to Starlight")
	_expect(state.towns.has("roadside") and state.towns.has("willowbrook"), "the first two towns are kept")
	_expect(state.gems >= _before.gems, "the gems come along to the park")
	_expect(_game.sounds.track == "park", "the park's own music plays")
	for def: Dictionary in Data.shop.decor:
		_expect(_game.dresser._thing("decor_" + def.id) != null, "the decoration %s has its model" % def.id)
	_expect(not _hud().daily._buttons.shelf.button.visible, "no prize shelf before the ring toss")
	# A ring toss with two prizes won, a broken-down ride, and a school trip on.
	state.unlocked.append("ringtoss")
	state.flags.append_array(["plush:duck", "plush:golden"])
	var park: ParkRules = _game.rules
	park.crowd.rides[0].broken = true
	park.trip = {"rides": 3, "goal": 24, "left": 60.0}
	park.festival_forced = true
	state.play_seconds = maxf(state.play_seconds, 5000.0)


func _check_park_panels() -> void:
	var park: ParkRules = _game.rules
	_expect(_hud().daily._buttons.shelf.button.visible and _hud().daily._buttons.fix.button.visible, "the prize shelf and the fix have their buttons")
	var chips := park.chips()
	_expect(chips.any(func(chip: Dictionary) -> bool: return chip.tone == "trip" and chip.text.contains("3/24")), "the school trip has its chip")
	_expect(_game._chips.visible and _game._chips._shown == chips.size(), "the chips show")
	_expect(_game._chips.position.y >= _hud().top_band(), "the chips are clear of the counters")
	_hud().daily.on_shelf.call()
	var shelf: PrizeShelf = _hud().sheets.opened().back()
	_expect(shelf != null and shelf._title.text.contains("2/12"), "the prize shelf shows two of twelve")
	_expect(shelf.size.y <= _hud().size.y + 0.5, "the prize shelf fits")
	_press_back()
	_game.state.gems = 50.0
	_expect(park.boosts.use("fix") and park.broken_rides() == 0 and _game.state.gems == 42.0, "fixing every ride costs 8 gems")
	_expect(not park.boosts.ready("fix"), "with nothing broken there's nothing to fix")
	_game.go = _change
	_before.gems = _game.state.gems


## The land outside Bay City (the park's last pad).
func _buy_airport() -> void:
	_game.go = _change
	_before.gems = _game.state.gems
	_game.rules._on_built(Data.pads.filter(func(pad: Dictionary) -> bool: return pad.get("effects", {}).get("travel", "") != "")[0].id)


func _check_airport() -> void:
	var state: GameState = _game.state
	_expect(_game.town is AirportView and _game.rules is AirportRules, "the park's road goes to Skyport")
	_expect(["roadside", "willowbrook", "starlight"].all(func(id: String) -> bool: return state.towns.has(id)), "the first three towns are kept")
	_expect(state.gems >= _before.gems, "the gems come along to the airport")
	_expect(_game.sounds.track == "skyport", "the airport's own music plays")
	for def: Dictionary in Data.shop.decor:
		_expect(_game.dresser._thing("decor_" + def.id) != null, "the decoration %s has its model" % def.id)
	_expect(not _hud().daily._buttons.tower.button.visible, "no tower button before the control tower")
	# The control tower, its fog down, and an airline of his own.
	for id: String in ["tower", "mogulair"]:
		state.unlocked.append(id)
		_game.rules._on_built(id)
	_game.rules.story.news.clear()
	_game.rules.fog.down = true
	state.play_seconds = maxf(state.play_seconds, 5000.0)


func _check_airport_panels() -> void:
	var airport: AirportRules = _game.rules
	_expect(_hud().daily._buttons.tower.button.visible and _hud().daily._buttons.tower.badge.visible, "the control tower has its button, with the fog on it")
	_hud().daily.on_tower.call()
	var card: TowerCard = _game.tower_card
	_expect(card.visible and card._list.get_child_count() > airport.tower.cards.size(), "the tower shows the flights waiting")
	_expect(card.size.y <= _hud().size.y + 0.5, "the tower's card fits")
	var land := card.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == Words.t("landNext"))
	_expect(land.size() == airport.tower.cards.size(), "each flight can be chosen")
	(land[1] as Button).pressed.emit()
	_expect(airport.tower.chosen == 1, "the flight he taps lands next")
	_press_back()
	_expect(not card.visible, "back closes the tower's card")
	airport.routes_asked = true


func _check_routes() -> void:
	var card: RoutesCard = _game.routes_card
	_expect(card.visible, "stepping up to Mogul Air's board opens its routes")
	_expect(card.size.y <= _hud().size.y + 0.5, "the routes fit")
	var fly := card.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == Words.t("routeFly"))
	_expect(fly.size() == 4, "the four nearest cities to begin with")
	_press_back()
	_expect(not card.visible, "back closes the routes")


func _check_airport_end() -> void:
	_game.rules.content_ended = true


func _check_finale() -> void:
	var titles: Array = _hud()._end.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	_expect(_hud()._end.visible and titles.has(Words.t("endTitleSkyport")), "the last town's end card says so")
	_press_back()
	_game.go = _change
	_before.gems = _game.state.gems


func _map_back() -> void:
	_hud().empire.open()
	var go: Button = null
	for b: Button in _hud().empire.find_children("*", "Button", true, false):
		# (The first stop is home.)
		if b.text == Words.t("mapTravel") and go == null:
			go = b
	_expect(go != null, "the map offers to travel")
	if go != null:
		go.pressed.emit()


func _check_home() -> void:
	var state: GameState = _game.state
	_expect(_game.town is RoadsideView and _game.rules is RoadsideRules, "the map's Travel button goes back to Roadside")
	_expect(state.unlocked.has("mart") and state.towns.has("willowbrook") and state.towns.has("starlight"), "all the towns are kept")
	_expect(state.gems >= _before.gems, "the gems come back too")
	_expect(state.current_town == "roadside" and not state.towns.has("roadside"), "Roadside is the town he's in")
	# (Its story may have a card for him by now.)
	_hold_still()


## The trial version's look round the finished farm, from the settings.
func _look_round() -> void:
	_game.set_process(true)
	_game.go = _change
	_hud().offer_look_round(_game._look_round, false)
	_expect(_hud()._look_button.visible, "the settings offer a look round a finished town")
	_hud()._look_button.pressed.emit()
	_expect(_hud()._look_sheet.visible, "which town is asked")
	for b: Button in _hud()._look_sheet.find_children("*", "Button", true, false):
		if b.text.contains("Willowbrook"):
			b.pressed.emit()


func _check_look_round() -> void:
	var state: GameState = _game.state
	_expect(_game._looking_round and _game.town is FarmView, "the look round is at the farm")
	_expect(Data.pads.all(func(pad: Dictionary) -> bool: return state.unlocked.has(pad.id)), "everything's built there")
	_expect(not _game.saves.enabled, "a look round is never saved")
	_game.go = _change
	_game._look_round("")


## (A test run saves nothing, so his own game is a new one here.)
func _check_own_game() -> void:
	_expect(not _game._looking_round and not _game.state.towns.has("willowbrook"), "and back: nothing of the look round is kept")
	_hold_still()


func _hold_still() -> void:
	_game.set_process(false)
	for sheet: Sheet in _hud().sheets.opened():
		sheet.close()


func _leave() -> void:
	_press_back()
	_expect(_hud()._toast.visible and _hud()._toast.text.contains("again"), "the first press asks")
	_failures.append_array(_errors.found())
	for failure in _failures:
		print("FAIL: ", failure)
	print("INTERFACE ", "PASS" if _failures.is_empty() else "FAIL")
	if _failures.is_empty():
		_press_back()
	else:
		quit(1)
