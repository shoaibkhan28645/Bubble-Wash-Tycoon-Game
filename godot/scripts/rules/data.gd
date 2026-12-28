class_name Data
## The game's data, read once from data/ (copied from the web game's src/data by `npm run godot:sync`): the web game's
## src/core/config.ts. Numbers come in as floats (JSON has no integers).

const DIR := "res://data/"

static var tuning: Dictionary = _json("tuning")
static var cars: Array = _json("cars")
static var stages: Array = _json("stages")
static var stations: Dictionary = _json("stations")
static var needs: Dictionary = _json("needs")
static var upgrades: Dictionary = _json("upgrades")
static var characters: Dictionary = _json("characters")
static var ads: Dictionary = _json("ads")
static var jobs: Variant = _json("jobs")
static var contracts: Variant = _json("contracts")
static var daily: Variant = _json("daily")
static var shop: Variant = _json("shop")
## A farm's crops, and everything it sells (the crops, then eggs, milk, bread and pies), in the web game's order; the
## goods' ids, in that order.
static var crops: Dictionary = _json("crops")
static var goods: Dictionary = crops.merged(_json("goods"))
static var good_ids: Array = goods.keys()
## The park's rides by kind: seats, how long one lasts, what a seat costs, its shape.
static var rides: Dictionary = _json("rides")
static var ranks: Variant = _json("ranks")
## The towns in the order they open: [{"id", "name", ...}].
static var journey: Variant = _json("journey")
## The town being played: its id, its pads (in unlock order), its layout, goals and story.
static var town_id := "roadside"
static var pads: Array = _json("towns/roadside/pads")
static var layout := TownLayout.new(_json("towns/roadside/layout"))
static var goals: Variant = _json("towns/roadside/goals")
static var story: Variant = _json("towns/roadside/story")

## A field's plot (width across, depth along), in metres.
const PLOT := Vector2(2.6, 2.8)
## Half the gap in the lot's side hedge where each driveway goes out (art: render/terrain.ts).
const DRIVEWAY_GAP := 1.75
## The side hedge starts this far in from the lot's front, leaving the pavement by the crossing open.
const SIDE_HEDGE_START := 5.0
## Half the width of Main Street, and of Bubble Lane, kerb to kerb (metres).
const STREET_HALF := 2.35
const SIDE_STREET_HALF := 2.35
## Half the width of a street tree's trunk.
const TRUNK := 0.35


static func _json(name: String) -> Variant:
	var text := FileAccess.get_file_as_string(DIR + name + ".json")
	if text.is_empty():
		push_error("Missing data file %s.json: run `npm run godot:sync` in the web game" % name)
		return {}
	return JSON.parse_string(text)


## Makes this the town being played (call before its game is built).
static func use_town(id: String) -> void:
	town_id = id
	pads = _json("towns/%s/pads" % id)
	layout = TownLayout.new(_json("towns/%s/layout" % id))
	goals = _json("towns/%s/goals" % id)
	story = _json("towns/%s/story" % id)


## Any town's pads by id (for what the other towns are worth); [] for a town whose data isn't here.
static func town_pads(id: String) -> Array:
	if id == town_id:
		return pads
	if not _other_pads.has(id):
		var path := "res://data/towns/%s/pads.json" % id
		_other_pads[id] = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else []
	return _other_pads[id]


static var _other_pads := {}


## The park's tables, worked out by the web game's own code (scripts/godot-tables.ts): {"solids", "tracks", "boatLoop",
## "models"}. Read the first time they're wanted.
static func park() -> Dictionary:
	if _park.is_empty():
		_park = _json("park")
	return _park


static var _park := {}


## The airport's tables, from the same place: {"planes", "liveries", "seats", "catering", "solids"}.
static func airport() -> Dictionary:
	if _airport.is_empty():
		_airport = _json("airport")
	return _airport


static var _airport := {}


## A station kind's definition (stations.json); an error for a kind it doesn't have.
static func station_def(kind: String) -> Dictionary:
	assert(stations.has(kind), "Unknown station kind: %s" % kind)
	return stations.get(kind, {})


static func stage_by_id(id: String) -> Variant:
	for stage in stages:
		if stage.id == id:
			return stage
	return null


## A pad of the town being played, or null.
static func pad_by_id(id: String) -> Variant:
	for pad in pads:
		if pad.id == id:
			return pad
	return null


static func car_by_id(id: String) -> Variant:
	for car in cars:
		if car.id == id:
			return car
	return null


## Which lane of the road a point is in: Main Street's far ("west") or near ("east") side, Bubble Lane ("side"), or
## "" (off the road).
static func road_lane_at(l: TownLayout, p: Vector2) -> String:
	if absf(p.y - l.road_z) < STREET_HALF:
		return "west" if p.y < l.road_z else "east"
	return "side" if p.y > l.road_z and absf(p.x - l.side_street_x) < SIDE_STREET_HALF else ""


## Ground nobody walks through, whatever is built: off the lot, the flower beds, town pieces set on the lot, the
## street trees, and in the car wash town the hedge along the side street (open at the driveways).
static func fixed_solids(l: TownLayout) -> Array[Rect2]:
	var out: Array[Rect2] = []
	out.append_array(l.blocked)
	out.append_array(l.planters)
	out.append_array(l.town_solids)
	if l.has_road():
		out.append_array(_hedge(l))
	for t in l.street_trees:
		out.append(Geo.rect(t.x - TRUNK, t.x + TRUNK, t.y - TRUNK, t.y + TRUNK))
	return out


static func _hedge(l: TownLayout) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var from := l.lot.position.y + SIDE_HEDGE_START
	var exits := [l.early_exit_z, l.exit_z]
	exits.sort()
	exits.append(l.lot.end.y + DRIVEWAY_GAP + 1.0)
	for z in exits:
		if z - DRIVEWAY_GAP > from:
			rects.append(Geo.rect(l.lot.end.x + 0.1, l.lot.end.x + 0.8, from, z - DRIVEWAY_GAP))
		from = z + DRIVEWAY_GAP
	return rects
