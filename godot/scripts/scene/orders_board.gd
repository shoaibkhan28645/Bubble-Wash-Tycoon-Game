class_name OrdersBoard
extends Sheet
## The farm's orders board (the web game's src/ui/ordersPanel.ts): each delivery order with who wants it, how much, what
## it pays and its time left, and a button for each van that could take it now; orders already taken show the van loading
## or out on the road. The cards are rebuilt only when the orders change (so a tap never lands on one being replaced);
## the clocks tick in place.

const WIDE := 290.0

## Tells the rules a van was sent: `on_send(order id, van)`.
var on_send: Callable = func(_order: float, _van: String) -> void: pass
var _rules: FarmRules
var _words: Label
var _list := VBoxContainer.new()
var _shown := ""
## Order id -> its clock's label; and the clocks of the empty slots.
var _clocks := {}
var _coming: Array[Label] = []
var _tick := 0.0


func _init(rules: FarmRules) -> void:
	super._init("🚚 " + Words.t("ordersTitle"), "", WIDE)
	_rules = rules
	_words = Sheet.text("", 14, UiTheme.SOFT, WIDE)
	body.add_child(_words)
	_list.add_theme_constant_override("separation", int(8 * UiTheme.PX))
	body.add_child(_list)
	var ok := Sheet.button("OK")
	ok.pressed.connect(close)
	foot.add_child(ok)


func open() -> void:
	_shown = ""
	fill()
	super.open()


## Once a second while it's open.
func update(dt: float) -> void:
	if not visible:
		return
	_tick -= dt
	if _tick <= 0.0:
		fill()


func fill() -> void:
	_tick = 1.0
	var d := _rules.deliveries
	var now := WallClock.now_ms()
	var orders := d.orders()
	var key := str([orders.map(func(o: Dictionary) -> Array: return [o.id, o.van, o.loaded, o.van != null and not d.at_yard(o.van)]), _rules.van_ids.map(d.at_yard), _rules.auto_vans, d.slot_count()])
	if key != _shown:
		_shown = key
		_words.text = Words.t("ordersBodyAuto" if _rules.auto_vans else "ordersBody")
		_clocks.clear()
		_coming.clear()
		for old in _list.get_children():
			_list.remove_child(old)
			old.queue_free()
		for order: Dictionary in orders:
			_list.add_child(_card(order))
		for i in range(orders.size(), d.slot_count()):
			var empty := _box(UiTheme.SKY.lerp(Color.WHITE, 0.5), Color("#9fc6cf"))
			var words := Sheet.text("", 13, UiTheme.SOFT, WIDE - 20.0)
			empty.get_child(0).add_child(words)
			_coming.append(words)
			_list.add_child(empty)
	for order: Dictionary in orders:
		(_clocks[order.id] as Label).text = _time(order, now)
	for words in _coming:
		words.text = Words.t("orderNew", {"time": _clock(_rules.state.deliveries.refillAt - now)})


## Time left on the board, the van loading, or time until the van's back.
func _time(order: Dictionary, now: float) -> String:
	if order.van == null:
		return "⏱ " + Words.t("contractLeft", {"time": _clock(order.endsAt - now)})
	var back := _rules.deliveries.back_at(order.van)
	if back > 0.0:
		return "🚚 " + Words.t("orderOnRoad", {"time": _clock(back - now)})
	return "📦 " + Words.t("orderLoading", {"van": _van(order.van), "time": _clock(order.endsAt - now)})


static func _clock(ms: float) -> String:
	return Words.clock(maxf(0.0, ms) / 1000.0)


static func _van(id: String) -> String:
	return Words.t("vanName_" + id)


static func _box(fill_: Color, rim: Color) -> PanelContainer:
	var px := UiTheme.PX
	var card := PanelContainer.new()
	var box := UiTheme.panel(fill_, 14, 2, 2, rim)
	box.set_content_margin_all(8 * px)
	card.add_theme_stylebox_override("panel", box)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", int(3 * px))
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(lines)
	return card


func _card(order: Dictionary) -> Control:
	var px := UiTheme.PX
	var special: String = order.get("special", "") if order.get("special") != null else ""
	var card := _box(Color("#fff3c4") if special != "" else UiTheme.SKY, Color("#c98a00") if special != "" else UiTheme.INK)
	var lines := card.get_child(0) as VBoxContainer
	var badge := ""
	if special == "buyer":
		badge = "⭐ %s · " % Words.t("buyerOfDay")
	elif special == "fair":
		badge = "🎀 %s · " % Words.t("countyFair")
	var wide := WIDE - 20.0
	var who := Sheet.text(badge + Words.t("orderFor", {"buyer": order.buyer}), 13, UiTheme.SOFT, wide)
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lines.add_child(who)
	var what := UiTheme.label("%s %s" % [Data.goods[order.good].icon, Words.t("unit_" + order.good, {"n": order.qty})], 16, UiTheme.NAVY)
	what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	what.custom_minimum_size.x = wide * px
	what.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lines.add_child(what)
	var clock := Sheet.text("", 13, UiTheme.SOFT, wide)
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lines.add_child(clock)
	_clocks[order.id] = clock
	# How much is in the van, once one has it.
	if order.van != null:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", int(8 * px))
		var bar := Sheet.progress(float(order.loaded) / maxf(1.0, order.qty), 190)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		row.add_child(UiTheme.label("%d / %d" % [int(order.loaded), int(order.qty)], 14, UiTheme.NAVY))
		lines.add_child(row)
	var gems := int(order.get("gems", 0)) if order.get("gems") != null else 0
	var reward := UiTheme.label(Economy.format_cash(order.pay) + ("  💎 %d" % gems if gems > 0 else ""), 17, UiTheme.NOTE_DARK)
	reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lines.add_child(reward)
	if order.van == null and not _rules.auto_vans:
		var one := _rules.van_ids.size() == 1
		for van in _rules.van_ids:
			var can := _rules.deliveries.can_send(order, van)
			if not can and not one:
				continue
			var send := Sheet.button(Words.t("sendVan", {"van": _van(van)}), UiTheme.SUN, 16)
			send.disabled = not can
			send.pressed.connect(func() -> void:
				on_send.call(order.id, van)
				fill())
			lines.add_child(send)
	return card
