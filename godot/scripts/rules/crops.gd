class_name Crops
extends RefCounted
## A farm's crops (the web game's src/systems/crops.ts). Fields are rows of plots; a plot ripens on the clock (also
## while the game is closed). Whoever stands on a ripe plot for a moment harvests a crate of it onto their back, and
## the plot is planted again at once. The scene draws each plot from `growth`.


## One plot of a field: a patch of one crop.
class Plot:
	## Its key in the save: "<field pad id>.<index>".
	var id: String
	var field: String
	## "veg", "corn" or "apple".
	var crop: String
	var at: Vector2
	## The ground it covers: standing anywhere on it harvests it.
	var rect: Rect2


var plots: Array[Plot] = []
## Who is harvesting right now: Carrier -> {"plot": Plot, "progress": 0..1}.
var harvesting := {}
var _state: GameState
var _layout: TownLayout
## (field) -> float: how fast a field's crops grow (1: normally; more with the well and the field's upgrades).
var _speed: Callable
## (carrier, plot): a crate was just picked.
var _on_harvest: Callable


func _init(state: GameState, layout: TownLayout, speed: Callable, on_harvest: Callable = func(_c: Carrier, _p: Plot) -> void: pass) -> void:
	_state = state
	_layout = layout
	_speed = speed
	_on_harvest = on_harvest


## Plants a built field's plots (they start ripe).
func add_field(pad_id: String, crop: String) -> void:
	if not _layout.fields.has(pad_id) or plots.any(func(p: Plot) -> bool: return p.field == pad_id):
		return
	var i := 0
	for at: Vector2 in _layout.fields[pad_id]:
		var plot := Plot.new()
		plot.id = "%s.%d" % [pad_id, i]
		plot.field = pad_id
		plot.crop = crop
		plot.at = at
		plot.rect = Rect2(at - Data.PLOT / 2.0, Data.PLOT)
		plots.append(plot)
		i += 1


## Milliseconds a plot's crop takes to grow, sped up by the well and the field's upgrades.
func grow_ms(plot: Plot) -> float:
	return (Data.crops[plot.crop].growSeconds * 1000.0) / _speed.call(plot.field)


## How grown a plot is, 0 (just planted) to 1 (ripe).
func growth(plot: Plot, now: float) -> float:
	var ripe_at: float = _state.plots.get(plot.id, 0.0)
	return 1.0 if ripe_at <= now else maxf(0.0, 1.0 - (ripe_at - now) / grow_ms(plot))


func ripe(plot: Plot, now: float) -> bool:
	return _state.plots.get(plot.id, 0.0) <= now


## The ripe plot nearest a point, leaving out the ones `skip(plot)` says, or null if none is ripe.
func nearest_ripe(from: Vector2, now: float, skip: Callable = Callable()) -> Plot:
	var best: Plot = null
	var best_distance := INF
	for plot in plots:
		if not ripe(plot, now) or (skip.is_valid() and skip.call(plot)):
			continue
		var d := plot.at.distance_to(from)
		if d < best_distance:
			best = plot
			best_distance = d
	return best


## The plot a point is on, or null.
func plot_at(p: Vector2) -> Plot:
	for plot in plots:
		if Geo.inside(p, plot.rect):
			return plot
	return null


## One frame: everyone standing on a ripe plot with room on their back harvests it, a crate after `harvestSeconds`;
## it's replanted at once. `now` is wall-clock ms; `only`: the one crop these carriers pick ("" for any).
func update(dt: float, now: float, carriers: Array, only := "") -> void:
	for carrier: Carrier in carriers:
		var plot: Plot = null if carrier.full() else plot_at(carrier.position())
		if plot == null or not ripe(plot, now) or (only != "" and plot.crop != only):
			harvesting.erase(carrier)
			continue
		var current: Dictionary = harvesting.get(carrier, {})
		var progress: float = (current.progress if current.get("plot") == plot else 0.0) + (dt * carrier.hand_speed.call()) / Data.tuning.farm.harvestSeconds
		if progress < 1.0:
			harvesting[carrier] = {"plot": plot, "progress": progress}
			continue
		harvesting.erase(carrier)
		_state.plots[plot.id] = Geo.js_round(now + grow_ms(plot))
		carrier.push(plot.crop)
		_on_harvest.call(carrier, plot)
