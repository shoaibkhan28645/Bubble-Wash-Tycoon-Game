class_name TownLayout
extends RefCounted
## A town's layout (data/towns/<town>/layout.json), read once into typed fields: the web game's TownLayout and
## LocationLayout (src/core/config.ts). `raw` keeps the whole file for what the slice doesn't use yet.

var raw: Dictionary
var name: String
## The paved lot, and where people can walk (the lot, the road and the forecourt across it).
var lot: Rect2
var walk: Rect2
## Ground inside `walk` nobody can go, and the raised flower beds on the lot.
var blocked: Array[Rect2] = []
var planters: Array[Rect2] = []
## The town round the lot: the solid pieces' footprints.
var town_solids: Array[Rect2] = []
var street_trees: Array[Vector2] = []
## More ground the player may walk and the camera show once a pad is built: {"rect": Rect2, "after": pad id}.
var views: Array[Dictionary] = []
var camera_base: Rect2
var player_start: Vector2
## By pad id: where its building stands (if not on the pad), the ground it covers, its building site.
var build_at: Dictionary = {}
var areas: Dictionary = {}
var sites: Dictionary = {}
## By id: cash piles, unlock pads, upgrade pads, where each staff member stands when idle.
var piles: Dictionary = {}
var pads: Dictionary = {}
var upgrade_pads: Dictionary = {}
var staff_spots: Dictionary = {}
## Where rush jobs happen, by name: [{"at": Vector2, "id", "needs", "face"}] (see JobBoard).
var job_spots: Dictionary = {}
## The road and the lanes cars use (see config.ts LocationLayout).
var road_z := 0.0
var spawn_x := 0.0
var road_lane := 0.0
var side_lane := 0.0
var collect_z := 0.0
var finish_x := 0.0
var exit_z := 0.0
var early_exit_z := 0.0
var side_street_x := 0.0
var leave_x := 0.0
var queue_gap := 0.0
## The fuel forecourt across the road: {"entryX", "exitX", "waitZ", "leaveX"} ({} for none).
var forecourt: Dictionary = {}
## The Mini-Mart's till: where it is, the zone it's served from, and the spots its line stands on.
var mart_counter := Vector2.ZERO
var mart_zone := Rect2()
var mart_queue: Array[Vector2] = []
## Station sizes by kind (bay, station, tunnel, garage, pump): Vector2(width, length).
var sizes: Dictionary = {}
## A farm's fields by pad id: the middles of their plots.
var fields: Dictionary = {}


func _init(d: Dictionary) -> void:
	raw = d
	name = d.get("name", "")
	lot = Geo.rect_of(d.lot)
	walk = Geo.rect_of(d.walk)
	for r in d.get("blocked", []):
		blocked.append(Geo.rect_of(r))
	for r in d.get("planters", []):
		planters.append(Geo.rect_of(r))
	for piece in d.get("town", []):
		if piece.has("solid"):
			var s: Array = piece.solid
			town_solids.append(Geo.rect(piece.x - s[0], piece.x + s[0], piece.z - s[1], piece.z + s[1]))
	for t in d.get("streetTrees", []):
		street_trees.append(Geo.point(t))
	for v in d.get("views", []):
		views.append({"rect": Geo.rect_of(v), "after": v.after})
	camera_base = Geo.rect_of(d.cameraBase)
	player_start = Geo.point(d.playerStart)
	for key in ["buildAt", "piles", "pads", "upgradePads", "staffSpots"]:
		var into: Dictionary = {"buildAt": build_at, "piles": piles, "pads": pads, "upgradePads": upgrade_pads, "staffSpots": staff_spots}[key]
		var from: Dictionary = d.get(key, {})
		for id in from:
			into[id] = Geo.point(from[id])
	var spot_data: Dictionary = d.get("jobSpots", {})
	for name in spot_data:
		job_spots[name] = spot_data[name].map(func(p: Dictionary) -> Dictionary:
			return {"at": Geo.point(p), "id": p.get("id", ""), "needs": p.get("needs", ""), "face": p.get("face", 0.0)})
	var area_data: Dictionary = d.get("areas", {})
	for id in area_data:
		areas[id] = Geo.rect_of(area_data[id])
	sites = d.get("sites", {})
	road_z = d.get("roadZ", 0.0)
	spawn_x = d.get("spawnX", 0.0)
	road_lane = d.get("roadLane", 0.0)
	side_lane = d.get("sideLane", 0.0)
	collect_z = d.get("collectZ", 0.0)
	finish_x = d.get("finishX", 0.0)
	exit_z = d.get("exitZ", 0.0)
	early_exit_z = d.get("earlyExitZ", 0.0)
	side_street_x = d.get("sideStreetX", 0.0)
	leave_x = d.get("leaveX", 0.0)
	queue_gap = d.get("queueGap", 0.0)
	for kind in ["bay", "station", "tunnel", "garage", "pump"]:
		if d.has(kind):
			sizes[kind] = Vector2(d[kind].width, d[kind].length)
	forecourt = d.get("forecourt", {})
	var field_data: Dictionary = d.get("fields", {})
	for id in field_data:
		fields[id] = field_data[id].plots.map(func(p: Dictionary) -> Vector2: return Geo.point(p))
	if d.has("mart"):
		mart_counter = Geo.point(d.mart.counter)
		mart_zone = Geo.rect_of(d.mart.zone)
		for q in d.mart.queue:
			mart_queue.append(Geo.point(q))


## A town with a road and car lanes (the car wash's), not a farm or a park.
func has_road() -> bool:
	return raw.has("exitZ")
