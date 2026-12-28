class_name PensView
extends Node3D
## The farm's pens as drawn (the web game's src/render/models/pens.ts): the hen house's egg table and white picket run,
## the cow barn's dairy and railed pasture, each with a trough that fills with corn while the animals are fed, and the
## animals: hens that trot about on stepping legs, bobbing their heads, pecking, wagging their tails and now and then
## flapping (the rooster crows), all heading for the trough at feeding time; and the cows (Cow), put on their models here.

const CORN := "#ffcf33"
## How each kind of animal's pen looks: its models in turn, its table, how far the hens keep from the fence, its
## trough's size and its fence.
const LOOKS := {
	"hens": {"models": ["fm_hen", "fm_hen_brown", "fm_hen", "fm_rooster"], "table": "fm_eggtable", "trough": 1.0, "picket": true},
	"cows": {"models": ["fm_cow", "fm_cow_brown"], "table": "fm_dairy", "trough": 1.6, "picket": false},
}
## Open in the fence where the animals come out of their house (the run's side nearest it).
const GAP := 0.65
## Hens: walking speed (m/s), how long they stop to peck, how far they lower their heads (radians) and how fast they
## peck, metres a stride, how far the legs swing, the little hop in each step, how fast they turn; kept this far from
## the fence. A flap lasts this long, and beats this fast.
const SPEED := 0.7
const PAUSE := Vector2(0.8, 2.6)
const NOD := 1.05
const NOD_RATE := 9.0
const STRIDE := 0.22
const SWING := 0.75
const HOP := 0.03
const TURN := 8.0
const MARGIN := 0.45
const FLAP_SECONDS := 0.7
const FLAP_RATE := 32.0
## A cow's body swells about its middle as she breathes.
const COW_MIDDLE := Vector3(0, 0.99, -0.05)
const LEGS: Array[String] = ["fl", "fr", "bl", "br"]
## Long frames are taken in short steps (the cows' feet and easing keep their timing).
const COW_STEP := 0.04


class Hen:
	var model: JointedModel
	var rooster: bool
	var at: Vector2
	var target: Vector2
	## Seconds left pecking where she stands.
	var pause := randf() * 3.0
	var phase := randf() * 6.0
	## How far through her stride (grows with distance walked).
	var stride := 0.0
	var heading := randf() * TAU
	var head := 0.0
	var leg := 0.0
	var flap := 0.0


class PenView:
	var pen: Livestock.Pen
	var fill: MeshInstance3D
	var hens: Array[Hen] = []
	var pasture: Cow.Pasture = null
	var cows: Array[JointedModel] = []


## A cow moos: `moo(at)`, where she stands.
var on_moo: Callable = func(_at: Vector2) -> void: pass
var _livestock: Livestock
## (pen id) -> float: how many animals a pen has now.
var _count: Callable
var _views: Array[PenView] = []
var _time := 0.0


func _init(livestock: Livestock, count: Callable) -> void:
	_livestock = livestock
	_count = count


## Draws a newly built pen's table, fence, trough and animals (the house itself is the pad's model, at `house`).
func add_pen(pen: Livestock.Pen, house: Vector2) -> void:
	var kind: Dictionary = LOOKS[pen.animal]
	var view := PenView.new()
	view.pen = pen
	var table := FarmModels.piece(kind.table)
	table.position = Vector3(pen.table.x, 0, pen.table.y)
	var trough := FarmModels.piece("fm_trough")
	trough.position = Vector3(pen.trough.x, 0, pen.trough.y)
	trough.scale = Vector3.ONE * kind.trough
	view.fill = MeshInstance3D.new()
	view.fill.mesh = Kit.mesh([{"box": Vector3(1.2, 0.08, 0.32), "color": CORN, "at": Vector3(0, 0.3, 0)}])
	view.fill.material_override = Kit.toy
	view.fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trough.add_child(view.fill)
	var fence := MeshInstance3D.new()
	fence.mesh = _fence(pen.run, clampf(house.y - 0.3, pen.run.position.y + 0.8, pen.run.end.y - 0.8), kind.picket)
	fence.material_override = Kit.toy
	for node: Node in [table, trough, fence]:
		add_child(node)
	if pen.animal == "cows":
		view.pasture = Cow.Pasture.new()
		view.pasture.run = pen.run
		view.pasture.trough = pen.trough
	_views.append(view)


## One frame; the cows look up (and come over) when the hero is by their fence.
func update(dt: float, hero: Vector2) -> void:
	_time += dt
	var fed := _livestock.fed()
	for view in _views:
		_fill(view)
		view.fill.visible = fed
		for hen in view.hens:
			_move(hen, view.pen, fed, dt)
		if view.pasture != null:
			view.pasture.fed = fed
			view.pasture.hero = hero
			var steps := maxi(1, ceili(dt / COW_STEP))
			for i in steps:
				for cow in view.pasture.cows:
					cow.update(dt / steps, view.pasture)
			for i in view.cows.size():
				show_cow(view.cows[i], view.pasture.cows[i])


## How many animals are out.
func animals() -> int:
	var n := 0
	for view in _views:
		n += view.hens.size() + view.cows.size()
	return n


## Adds animals as the pen's herd or flock grows (its upgrade).
func _fill(view: PenView) -> void:
	var models: Array = LOOKS[view.pen.animal].models
	var wanted := int(_count.call(view.pen.id))
	while view.pasture != null and view.cows.size() < wanted:
		var cow := Cow.new(_clear_spot(view.pasture), randf() * TAU, on_moo)
		view.pasture.cows.append(cow)
		var model := JointedModel.new(models[view.cows.size() % models.size()], "round")
		add_child(model)
		view.cows.append(model)
	while view.pasture == null and view.hens.size() < wanted:
		var hen := Hen.new()
		var name_: String = models[view.hens.size() % models.size()]
		hen.model = JointedModel.new(name_, "round")
		hen.rooster = name_ == "fm_rooster"
		hen.at = _spot_in(view.pen.run)
		hen.target = _spot_in(view.pen.run)
		add_child(hen.model)
		view.hens.append(hen)


## Of a good many places in the pasture, the one furthest from the other cows (and clear of the trough).
static func _clear_spot(pasture: Cow.Pasture) -> Vector2:
	var inner := pasture.run.grow(-Cow.MARGIN)
	var best := Vector2(inner.get_center().x, inner.position.y)
	var room := -1.0
	for i in 60:
		var spot := inner.position + inner.size * Vector2(randf(), randf())
		if spot.distance_to(pasture.trough) < Cow.TROUGH_CLEAR + 0.5:
			continue
		var nearest := 6.0
		for cow in pasture.cows:
			nearest = minf(nearest, cow.at.distance_to(spot))
		if nearest > room:
			room = nearest
			best = spot
	return best


static func _spot_in(run: Rect2) -> Vector2:
	var inner := run.grow(-MARGIN)
	return inner.position + inner.size * Vector2(randf(), randf())


## A hen's moment: pecking where she stands, or on her way to the next spot (often the trough when there's feed).
func _move(hen: Hen, pen: Livestock.Pen, fed: bool, dt: float) -> void:
	var eating := hen.pause > 0.0
	var high := hen.model.position.y
	if eating:
		hen.pause -= dt
		if hen.pause <= 0.0:
			if fed and randf() < 0.45:
				hen.target = pen.trough + Vector2((randf() - 0.5) * 1.1, 0.88 if randf() < 0.5 else -0.88)
			else:
				hen.target = _spot_in(pen.run)
			# Off again: she sometimes flaps as she sets off (and the rooster stops to crow).
			if randf() < 0.25:
				hen.flap = FLAP_SECONDS * (2.2 if hen.rooster else 1.0)
		# Standing: she settles.
		high -= high * minf(1.0, dt * 6.0)
	else:
		# Turning to face where she's going, and walking on as she comes round.
		var way := hen.target - hen.at
		var dist := way.length()
		var off := angle_difference(hen.heading, Geo.heading(way))
		hen.heading += signf(off) * minf(absf(off), TURN * dt)
		var step := minf(dist, SPEED * dt * maxf(0.15, cos(minf(absf(off), PI / 2.0))))
		hen.stride += step / STRIDE
		if dist <= SPEED * dt:
			hen.at = hen.target
			hen.pause = randf_range(PAUSE.x, PAUSE.y)
		else:
			hen.at += way / dist * step
		# A little hop in each step.
		high = absf(sin(hen.stride * TAU)) * HOP
	hen.model.position = Vector3(hen.at.x, high, hen.at.y)
	hen.model.rotation.y = hen.heading
	_pose(hen, eating, dt)


## Legs, head, tail and wings for this moment.
func _pose(hen: Hen, eating: bool, dt: float) -> void:
	var m := hen.model
	var t := _time + hen.phase
	# Legs: a stepping stride while walking, standing square while still.
	hen.leg += ((0.0 if eating else sin(hen.stride * TAU) * SWING) - hen.leg) * minf(1.0, dt * 14.0)
	m.turn[m.ids.leg_l] = Basis(Vector3.RIGHT, hen.leg)
	m.turn[m.ids.leg_r] = Basis(Vector3.RIGHT, -hen.leg)
	# The head: pecking while still; while walking, it bobs with the steps; the rooster's goes up to crow.
	var head := sin(hen.stride * TAU * 2.0) * 0.22
	if hen.flap > 0.0 and hen.rooster:
		head = -0.5
	elif eating:
		head = pow(maxf(0.0, sin(t * NOD_RATE)), 3.0) * NOD
	hen.head += (head - hen.head) * minf(1.0, dt * 22.0)
	m.turn[m.ids.head] = Basis(Vector3.RIGHT, hen.head)
	# The tail wags in quick bursts.
	m.turn[m.ids.tail] = Basis(Vector3.UP, sin(t * 13.0) * 0.3 * pow(maxf(0.0, sin(t * 0.9)), 4.0))
	# Wings: folded, or beating out from her sides while she flaps.
	hen.flap = maxf(0.0, hen.flap - dt)
	var spread := (0.55 + sin(_time * FLAP_RATE) * 0.45) * minf(1.0, hen.flap * 6.0) * 1.1 if hen.flap > 0.0 else 0.0
	m.turn[m.ids.wing_l] = Basis(Vector3.BACK, -spread)
	m.turn[m.ids.wing_r] = Basis(Vector3.BACK, spread)
	m.pose()


## Puts each of a cow's joints where she holds it (the web game's cowRig.ts).
static func show_cow(m: JointedModel, cow: Cow) -> void:
	m.position = cow.stands
	m.basis = Basis.from_euler(Vector3(cow.pitch, cow.heading, cow.roll))
	m.shadow_flat(cow.heading)
	for i in 4:
		var leg := cow.legs[i]
		# Out to the side at the hip first, then swung.
		m.turn[m.ids["leg_" + LEGS[i]]] = Basis.from_euler(Vector3(leg.y, 0, leg.x), EULER_ORDER_ZXY)
		m.turn[m.ids["shin_" + LEGS[i]]] = Basis(Vector3.RIGHT, leg.z)
	m.turn[m.ids.neck] = Basis.from_euler(Vector3(cow.neck_pitch, cow.neck_yaw, 0))
	m.turn[m.ids.head] = Basis.from_euler(Vector3(cow.head_pitch, cow.head_yaw, cow.head_roll))
	m.turn[m.ids.jaw] = Basis(Vector3.RIGHT, cow.jaw_open)
	m.at[m.ids.jaw].x = cow.jaw_slide
	# Lids: her eyes close from top and bottom.
	m.turn[m.ids.eyes] = Basis.from_scale(Vector3(1, 1.0 - 0.92 * cow.blink, 1))
	# (Down is the other way round for each ear.)
	m.turn[m.ids.ear_l] = Basis.from_euler(Vector3(0, cow.ears_turn, cow.ears.x), EULER_ORDER_XYZ)
	m.turn[m.ids.ear_r] = Basis.from_euler(Vector3(0, -cow.ears_turn, -cow.ears.y), EULER_ORDER_XYZ)
	m.turn[m.ids.tail] = Basis.from_euler(Vector3(cow.tail_lift, 0, cow.tail), EULER_ORDER_XYZ)
	m.turn[m.ids.tail_tip] = Basis(Vector3.BACK, cow.tail_tip)
	var swell := Vector3(1.0 + 0.014 * cow.breath, 1.0 + 0.006 * cow.breath, 1.0)
	m.turn[0] = Basis.from_scale(swell)
	m.at[0] = COW_MIDDLE - COW_MIDDLE * swell
	m.pose()


## A fence round a pen: white pickets for the hens, a wooden rail fence for the cows' pasture; open on the house's side.
static func _fence(run: Rect2, gap_at: float, picket: bool) -> ArrayMesh:
	var parts := []
	var a := run.position
	var b := run.end
	_side(parts, a, Vector2(b.x, a.y), picket, INF)
	_side(parts, Vector2(a.x, b.y), b, picket, INF)
	_side(parts, Vector2(b.x, a.y), b, picket, INF)
	_side(parts, a, Vector2(a.x, b.y), picket, gap_at)
	return Kit.mesh(parts)


## One side of a fence, from `a` to `b`, with a way through at `gap_at` (z; INF: none).
static func _side(parts: Array, a: Vector2, b: Vector2, picket: bool, gap_at: float) -> void:
	var way := b - a
	var n := maxi(1, roundi(way.length() / (0.28 if picket else 1.6)))
	for i in n + 1:
		var p := a + way * (i / float(n))
		if absf(p.y - gap_at) < GAP:
			continue
		var tall := (0.8 if i % 4 == 0 else 0.66) if picket else 1.1
		parts.append({
			"box": Vector3(0.09, tall, 0.05) if picket else Vector3(0.16, tall, 0.16), "color": "#fbf6ea" if picket else "#8f6036",
			"at": Vector3(p.x, tall / 2.0, p.y), "turn": Vector3(0, Geo.heading(way) + PI / 2.0, 0)})
	var spans := [[a, b]] if gap_at == INF else [[a, Vector2(a.x, gap_at - GAP)], [Vector2(a.x, gap_at + GAP), b]]
	for y: float in ([0.22, 0.5] if picket else [0.45, 0.85]):
		for span: Array in spans:
			var long: Vector2 = (span[1] - span[0]).abs()
			var middle: Vector2 = (span[0] + span[1]) / 2.0
			parts.append({"box": Vector3(maxf(long.x, 0.06), 0.07, maxf(long.y, 0.06)), "color": "#e9e1cc" if picket else "#c08a55", "at": Vector3(middle.x, y, middle.y)})
