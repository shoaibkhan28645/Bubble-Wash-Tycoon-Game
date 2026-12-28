extends SceneTree
## Pictures of every panel over the game, for looking at how they fit, on a phone held upright or sideways:
##   godot --rendering-driver opengl3 --resolution 1560x720 --fixed-fps 10 --script res://tests/panel_shots.gd
##     -- --fresh --built=all --cash=200000 --out=/some/dir [--edges=66,0,0,0] [--only=settings,board]
##     [--pretend-ads]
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
	_game = (load("res://scenes/town.tscn") as PackedScene).instantiate()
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
		"shop_today": func() -> void: _open_shop("today"),
		"store": func() -> void: _open_store(false),
		"store_owned": func() -> void: _open_store(true),
		"boosts_free": func() -> void:
			_open_store(true)
			_hud().shop.close()
			_open_shop("boosts"),
		"offer_free": func() -> void:
			_open_store(true)
			_hud().shop.offer_boost("speed"),
		"shop_outfit": func() -> void: _open_shop("outfit", "tan"),
		"shop_hat": func() -> void: _open_shop("hat", "wizard"),
		"shop_trail": func() -> void: _open_shop("trail", "bubbles"),
		"shop_brand": func() -> void: _open_shop("brand", "gold"),
		"shop_decor": func() -> void: _open_shop("decor", "tubeman"),
		"shop_bunting": func() -> void: _open_shop("decor", "bunting"),
		"shop_elsewhere": func() -> void: _open_shop("decor", "goldjet"),
		"shop_sets": func() -> void: _open_shop("sets"),
		"shop_boosts": func() -> void: _open_shop("boosts"),
		"board_done": func() -> void:
			var slots: Array = _game.state.contracts.slots
			for slot: Dictionary in slots.slice(0, 2):
				slot.progress = slot.goal
			slots[1].merge({"cash": 0.0, "gems": 12}, true)
			_hud().open_board(),
		"offer_job": func() -> void:
			_game.state.gems = 40
			_hud().shop.offer_double(12500.0),
		"offer": func() -> void: _hud().shop.offer_boost("speed"),
		"map": func() -> void: _hud().empire.open(),
		"orders": func() -> void: _game.orders.open(),
		"orders_sent": func() -> void:
			var d: Deliveries = _game.rules.deliveries
			for order: Dictionary in d.orders():
				for van: String in _game.rules.van_ids:
					if d.assign(order.id, van):
						order.loaded = 3
						order.special = "buyer"
			_game.orders.open(),
		"tower": func() -> void: _hud().daily.on_tower.call(),
		"routes": func() -> void:
			var store: Dictionary = _game.state.counts
			for name: String in ["sunnycove", "maplefalls", "portwillow"]:
				store["air.city." + name] = 1.0
			_game.routes_card.open(),
		"shelf": func() -> void:
			_game.state.flags.append_array(["plush:duck", "plush:star", "plush:bear", "plush:unicorn", "plush:golden"])
			_hud().daily.on_shelf.call(),
		"play_all": _all_out,
		"upgrades": func() -> void: _hud().upgrades.open("bay1", "Wash bay 1", func() -> Array[Dictionary]: return _game.rules.upgrades.rows("bay1"), func() -> float: return 900.0),
	}


## The shop's gem packs at prices as long as they get, before the "no ads" pack is bought or after.
func _open_store(owned: bool) -> void:
	var store := Purchases.Pretend.new()
	store.price = "Rs 1,400.00"
	_game.rules.purchases.start(store, func() -> bool: return true)
	if owned:
		_game.rules.purchases.buy(Purchases.NO_ADS)
	_open_shop("today")
	_hud().shop._to_store()


## The shop with a few things bought, on one tab, one thing picked.
func _open_shop(tab: String, item := "") -> void:
	var state: GameState = _game.state
	state.gems = 400
	for id in ["cap", "tan", "blower", "crown"]:
		if not state.wardrobe.owned.has(id):
			state.wardrobe.owned.append(id)
	state.wardrobe.levels = {"cap": 2, "crown": 3}
	state.wardrobe.equipped = {"outfit": "tan", "hat": "cap"}
	if state.wardrobe.loadouts.is_empty():
		Wardrobe.save_loadout(state, 0, "Car wash", "roadside")
	state.play_seconds = 5000.0
	Perks.changed()
	_hud().shop.open(tab, item)


## The town with everything out at once: every side button, a suggestion and a long gem count.
func _all_out() -> void:
	var state: GameState = _game.state
	state.play_seconds = 5000.0
	state.gems = 1250
	state.supplies["bay1.soap"] = 0.0
	state.building["truck"] = {"endsAt": WallClock.now_ms() + 4000000.0, "halved": false}
	_game.rules.hero_carry.push("soap" if _game.rules is not ParkRules else "sugar")
	if _game.rules is ParkRules:
		var park: ParkRules = _game.rules
		park.crowd.rides[0].broken = true
		park.trip = {"rides": 3, "goal": 24, "left": 290.0}
		park.festival = true
		park.spotless = true
		park.crowd.open_ride(park.crowd.rides[1].id)
	_game.rules.boosts.update(1.0)
	_hud().suggest(Words.t("nudgeBuy", {"lead": Words.t("nudgeCarry"), "item": "Backpack Blue", "perk": "Carry +2", "gems": 120}), func() -> void: pass)
	_hud().update(0.1)
	_game._chips.show_all(_game.rules.chips(), _hud().top_band(), _hud().daily.clear_to())
	_hud().chips_down = _game._chips.bottom(_hud().top_band())
	_hud()._place_toast()


func _hud() -> Hud:
	return _game.hud


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < WARM:
		return false
	# The game stands still: it would close what it hasn't opened itself, and open cards of its own over it.
	_game.set_process(false)
	# A few frames each: open it, let it settle, take the picture.
	if _hud().shop_open():
		_game.dresser.update(0.1)
	match (_frame - WARM) % 6:
		0:
			_close_all()
		1:
			_panels()[_names[_at]].call()
		5:
			root.get_texture().get_image().save_png("%s/%s.png" % [_out, _names[_at]])
			_measure(_names[_at])
			_at += 1
			if _at >= _names.size():
				return true
	return false


func _close_all() -> void:
	_hud().sheets.warm(false)
	_hud().upgrades.close()
	_hud().shop.close()


func _measure(name: String) -> void:
	var clear := UiTheme.clear_area(_hud().size)
	for c in _hud().find_children("*", "PanelContainer", true, false):
		if (c is Sheet or c is UpgradePanel) and c.visible:
			var r: Rect2 = c.get_global_rect()
			print("%s: %s of %s%s" % [name, r, clear, "" if clear.grow(0.5).encloses(r) else "  <- DOESN'T FIT"])
