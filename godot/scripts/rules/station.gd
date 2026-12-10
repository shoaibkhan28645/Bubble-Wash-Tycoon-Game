class_name Station
extends RefCounted
## A place where customers get one kind of service, one at a time: a hand-wash bay or a fuel pump (each with a line
## of waiting cars), the dryer, the waxing station. What it does comes from its kind's entry in stations.json. The
## web game's src/systems/stations.ts; its progress ring is drawn by the scene (it reads `ring_*`).

var id: String
## A key of stations.json: bay, tunnel, dryer, wax, garage, pump, counter...
var kind: String
var at: Vector2
## Its footprint (width across, length along), for the scene to place its ring.
var size: Vector2
var def: Dictionary
## Where a worker must stand to work here.
var zone: Rect2
## The customer being served here, or on the way in (a Car).
var customer: Car = null
## Lanes only: customers waiting in line, front first.
var queue: Array[Car] = []
## Supply this station uses up per car (soap, towel, wax), or "".
var supply := ""
## Where a worker stands to work here, if not beside the zone's edge (null).
var side: Variant = null
## The progress ring over it: shown, how full (0..1), out of supply, the driver getting impatient.
var ring_visible := false
var ring_fill := 0.0
var ring_empty := false
var ring_hurry := false
## Where the ring hangs (Vector3), if not over the station's middle: side-by-side pumps' rings don't overlap.
var ring_at: Variant = null


func _init(station_id: String, station_kind: String, spot: Vector2, size_m: Vector2, padding: float) -> void:
	id = station_id
	kind = station_kind
	at = spot
	size = size_m
	def = Data.station_def(station_kind)
	zone = Geo.rect(at.x - size.x / 2 - padding, at.x + size.x / 2 + padding, at.y - size.y / 2 - padding, at.y + size.y / 2 + padding)


## Free to take the next customer (a bay with nobody in it).
func is_idle() -> bool:
	return customer == null


## A customer here who still needs this station's service.
func needs_work() -> bool:
	return customer != null and customer.state == Car.WAITING


## Moves the progress ring (e.g. so side-by-side pumps' rings don't overlap).
func move_ring(x: float, y: float, z: float) -> void:
	ring_at = Vector3(x, y, z)


## Shows the progress ring (and an "empty supply" warning, or that the driver is losing patience).
func show_progress(visible: bool, fraction: float, out_of_supply: bool, hurry := false) -> void:
	ring_visible = visible
	ring_fill = fraction
	ring_empty = out_of_supply
	ring_hurry = hurry


## Where a worker stands to work a station, from its spot and its definition's offset (null: beside its zone).
static func work_spot(station_def: Dictionary, spot: Vector2) -> Variant:
	var w = station_def.get("workSpot")
	if w == null:
		return null
	var x: float = -w.x if w.get("mirror", false) and spot.x <= 0.0 else w.x
	return Vector2(spot.x + x, spot.y + w.z)
