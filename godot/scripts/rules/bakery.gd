class_name Bakery
extends RefCounted
## The mill and bakery (the web game's src/systems/bakery.ts): it takes corn from the barn, grinds it and bakes, on the
## clock (also while the game is closed): a crate of corn makes two loaves of bread, or with a crate of apples, an
## apple pie. The baking waits on the bread table until someone packs it onto their back.

const BAKED := ["pie", "bread"]
const CLOCK := "bakery.baked"

## Who is packing the baking right now: Carrier -> 0..1.
var packing := {}
var open := false
## Where to stand to pick up the baking, and the bread table.
var zone: Rect2
var table: Vector2
var _state: GameState
var _barn: BarnStore
## () -> float: a batch's time against the usual (its upgrade); (carrier, good): one was packed.
var _speed: Callable
var _on_packed: Callable


func _init(state: GameState, spot: Dictionary, barn: BarnStore, speed: Callable = func() -> float: return 1.0, on_packed: Callable = func(_c: Carrier, _g: String) -> void: pass) -> void:
	_state = state
	zone = Geo.rect_of(spot.zone)
	table = Geo.point(spot.table)
	_barn = barn
	_speed = speed
	_on_packed = on_packed


func made(good: String) -> int:
	return int(_state.supplies.get("bakery." + good, 0))


func total() -> int:
	return made("pie") + made("bread")


## Opens the bakery: it starts baking now.
func start(now: float) -> void:
	open = true
	if not _state.plots.has(CLOCK):
		_state.plots[CLOCK] = now


## Bakes everything due up to `now` (wall-clock ms), a batch every `seconds`: a pie when the barn has corn and apples,
## else two loaves when it has corn. A full bread table, or an empty barn, stops it. Time away counts up to the feed
## store's `awayHours`.
func bake(now: float) -> void:
	if not open:
		return
	var shelf: float = Data.tuning.bakery.shelf
	var since: float = _state.plots.get(CLOCK, now)
	var left := minf(now - since, Data.tuning.feed.awayHours * 3600000.0)
	var batch: float = (Data.tuning.bakery.seconds * 1000.0) / _speed.call()
	var counted := now - left
	while left >= batch and total() < shelf:
		if _barn.count("corn") > 0 and _barn.count("apple") > 0:
			_barn.take("corn")
			_barn.take("apple")
			_add("pie", 1)
		elif _barn.take("corn"):
			_add("bread", 2)
		else:
			break
		left -= batch
		counted += batch
	# Waiting for corn, or a full table: no time banks up.
	_state.plots[CLOCK] = now if total() >= shelf or _barn.count("corn") == 0 else Geo.js_round(counted)


## One frame: bake, and whoever stands at the bread table with room on their back packs the baking, pies first.
func update(dt: float, now: float, carriers: Array) -> void:
	bake(now)
	if not open:
		return
	for carrier: Carrier in carriers:
		var good: String = "pie" if made("pie") > 0 else "bread" if made("bread") > 0 else ""
		if good == "" or carrier.full() or not Geo.inside(carrier.position(), zone):
			packing.erase(carrier)
			continue
		var progress: float = packing.get(carrier, 0.0) + (dt * carrier.hand_speed.call()) / Data.tuning.bakery.packSeconds
		if progress < 1.0:
			packing[carrier] = progress
			continue
		packing.erase(carrier)
		_add(good, -1)
		carrier.push(good)
		_on_packed.call(carrier, good)


func _add(good: String, n: int) -> void:
	_state.supplies["bakery." + good] = maxi(0, made(good) + n)
