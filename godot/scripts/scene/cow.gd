class_name Cow
extends RefCounted
## A cow in her pasture, as she moves (the web game's src/systems/cows.ts). No drawing here: she works out where she is
## and how she holds herself, and CowRig puts her model's joints there.
##
## Grounded: a hoof that's down stays exactly where it was put while her body moves over it; her legs bend at the knee
## to reach it (and to lift it, one leg at a time, in a walking cow's order). Smooth: she speeds up and slows down,
## turns in an arc, and every joint eases to where it's going. Engaging: she grazes, tugging and chewing and shuffling
## on a step; chews the cud; looks about; moos with her head up; kneels down front first to lie and doze, and gets up
## hind first; eats at the trough at feeding time; and when the hero comes by she lifts her head, pricks her ears, and
## often walks over to the fence.

enum { WALKING, GRAZING, CHEWING, LOOKING, MOOING, LYING_DOWN, LYING, GETTING_UP, GREETING, EATING }

## Where the model's joints are (art/blender/farm.py, cow(): keep the two in step): hips fore left, fore right, hind
## left, hind right (x to her left, y here ahead), how high they are, and the lengths of thigh and shin.
const HIPS: Array[Vector2] = [Vector2(-0.25, 0.5), Vector2(0.25, 0.5), Vector2(-0.25, -0.55), Vector2(0.25, -0.55)]
const HIP_HEIGHT := 0.78
const THIGH := 0.38
const SHIN := 0.4
## The neck turns at the shoulders (height, ahead); the head at the poll, this far on; her mouth this far on again.
const SHOULDER := Vector2(0.62, 1.16)
const NECK_ON := Vector2(0.42, 0.2)
const MOUTH_ON := Vector2(0.54, -0.32)
## Room she takes up (other cows keep twice this between middles).
const RADIUS := 0.95
## Walking speed (m/s), a grazing shuffle, and how quickly she picks up speed and slows.
const WALK := 0.55
const SHUFFLE := 0.2
const ACCEL := 0.6
const DECEL := 0.9
## How fast she turns (radians a second) and how quickly she starts and stops turning.
const TURN := 1.1
const TURN_ACCEL := 3.5
## A walking stride (metres a full cycle of the four legs), and the share of it each hoof is down.
const STRIDE := 0.72
const DUTY := 0.68
## When in the cycle each leg lifts: hind, then the fore on its side.
const OFFSETS: Array[float] = [0.25, 0.75, 0.0, 0.5]
## How high a hoof lifts (fore, hind).
const LIFT := Vector2(0.11, 0.085)
## Turning counts as walking this far a radian (her hooves go round her middle); on the spot she turns no faster than this.
const TURN_REACH := 0.6
const TURN_STANDING := 0.7
## Setting off, her first strides are short (this long), lengthening over this far.
const FIRST_STRIDE := 0.3
const STRIDE_UP := 0.9
## Standing, a hoof this far from under its hip is put right; this far, it's lifted at once, whatever the cycle says.
const OUT_OF_PLACE := 0.09
const OVERSTRETCHED := 0.29
## She stands tall: each end of her rides as high as its legs allow, all but straight, so her body dips as her legs
## reach out in a stride and rises over each planted hoof; it sinks quickly when a leg needs the room and rises gently.
const STRAIGHT := 0.985
const STAND_DROP := 0.012
const HOCK_DROP := 0.028
const SINK := 30.0
const RISE := 7.0
## Lying down (hips and shoulders).
const LIE_DROP := 0.5
## Grazing, her shoulders dip this much more; her mouth reaches this far ahead of her shoulders, at this height; and she
## stands with one forefoot ahead and the other back. Lying, her hind hooves are tucked this far forward under her.
const GRAZE_DIP := 0.02
const GRAZE_REACH := 0.28
const GRAZE_STANCE := Vector2(0.22, -0.2)
const TUCK := 0.4
const GRASS := 0.05
## Kept this far inside the fence; a cow come to see the hero stands closer.
const MARGIN := 1.1
const FENCE := 0.85
## The trough: kept clear of its middle by this much; she stands this far from it to eat, at one of these places along it.
const TROUGH_CLEAR := 1.25
const TROUGH_STAND := 1.18
const TROUGH_PLACES: Array[float] = [-0.63, 0.63]
const TROUGH_TOP := 0.5
## She notices the hero this close to the pasture's fence, and not again for a while; moos at most this often; lying
## down and getting up take this long, and she doesn't lie down again for a while.
const NOTICE := 3.0
const NOTICE_EVERY := 14.0
const MOO_EVERY := 18.0
const LIE_SECONDS := 1.9
const LIE_EVERY := 40.0
## Half her body's width; her body is a line this long down her middle with that much round it.
const BODY := 0.42
const SPINE := 0.38
## Hemmed in, she backs off a few steps: how fast, and for how long.
const BACK_PACE := 0.26
const BACK_SECONDS := 1.7
## Down her back, and on along her neck to her nose: how far ahead of her middle; and how much narrower her neck and head
## are than her body (so may come that much nearer another cow).
const BACK: Array[float] = [-SPINE, -SPINE / 2.0, 0.0, SPINE / 2.0, SPINE]
const NECK: Array[float] = [0.64, 0.9, 1.15, 1.4]
const NECK_SLIM := 0.22
## Whose heads count when two come near: nobody's, hers (she doesn't walk her head into another's side), or both (nor
## stand where the other's head is).
enum { NO_HEADS, MY_HEAD, BOTH_HEADS }


## What a cow needs to know of her pasture each frame.
class Pasture:
	var run: Rect2
	var trough: Vector2
	## There's feed in the trough.
	var fed := false
	## Where the hero is.
	var hero := Vector2.INF
	var cows: Array[Cow] = []


class Foot:
	var at: Vector2
	## Lifted this high now (0: down).
	var lift := 0.0
	## Swinging: from, how far through (0..1) and how long it takes, and whether it's only being put right.
	var swinging := false
	var from: Vector2
	var u := 0.0
	var seconds := 1.0
	var home := false
	## Which stride it last lifted in.
	var stepped := 0


## Where she is, which way she faces, how fast she's walking and turning.
var at: Vector2
var heading: float
var speed := 0.0
var turning := 0.0
var act := LOOKING
## Seconds into what she's doing, and how long it lasts.
var act_time := 0.0
var act_for := 2.0
var feet: Array[Foot] = []

# How she holds herself this frame, for the rig: where her model stands, and its joints (radians; down is positive).
var stands := Vector3.ZERO
var pitch := 0.0
var roll := 0.0
## Each leg: out to the side at the hip, the thigh's swing (forward is negative), the knee's bend.
var legs := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
var neck_pitch := 0.0
var neck_yaw := 0.0
var head_pitch := 0.0
var head_yaw := 0.0
var head_roll := 0.0
var jaw_open := 0.0
var jaw_slide := 0.0
## Each ear's droop (flicks), and how far both are turned forward.
var ears := Vector2.ZERO
var ears_turn := 0.0
## 0 open, 1 shut.
var blink := 0.0
var tail := 0.0
var tail_tip := 0.0
var tail_lift := 0.0
## -1..1: her sides swell as she breathes.
var breath := 0.0

## Where she's walking to, which way she'll face there (NAN: any), and what she'll do; no faster than this.
var _target: Vector2
var _face := NAN
var _intent := GRAZING
var _pace := WALK
var _cycle := 0.0
## Seconds she has stood still, and how far she has come since.
var _stood := 0.0
var _come := 0.0
## How far her body is carried forward of where she stands (tipping forward, she tips about her middle).
var _shift := 0.0
var _shoulder_drop := STAND_DROP
var _hip_drop := HOCK_DROP
## Which forefoot is forward as she grazes.
var _lead := 0
## How far ahead of its hip each hoof belongs now.
var _stance := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
## How low her shoulders and hips were when she began what she's doing.
var _from_shoulders := STAND_DROP
var _from_hips := HOCK_DROP
var _time: float
var _mooed := -MOO_EVERY
var _noticed := -NOTICE_EVERY
var _lay := -LIE_EVERY
## Grazing: seconds to her next tug at the grass and her next shuffle on; how far through a tug she is.
var _tug_in := 1.0
var _tug := 0.0
var _shuffle_in := 4.0
var _dozing := false
## Little things: seconds to the next blink, ear flicks and tail flick; how far through each.
var _blink_in := 2.0
var _blinking := 0.0
var _ear_in := Vector2(1.5, 3.0)
var _ear_flick := Vector2.ZERO
var _tail_in := 3.0
var _tail_flick := 0.0
var _tail_side := 1.0
var _tilt := 0.0
var _tilt_in := 2.0
var _droop := 0.0
## How fast her neck and head are swinging to where they're going (neck pitch, head pitch, neck yaw, head yaw, head roll).
var _swing := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
## Seconds she has been walking but getting nowhere, and whether she was held back last frame.
var _stuck := 0.0
var _blocked := false
var _backing := 0.0
var _back_turn := 0.0
var _backed := false
## Which side she's going round each thing in her way (the trough: null, or a cow): -1 or 1.
var _sides := {}
## Carrying her head round to one side (-1, 1) because another cow's where it would be; 0: not.
var _aside := 0.0
## Whether she's mooed in this moo (the sound comes once her head's up).
var _sounded := false
var _on_moo: Callable


func _init(where: Vector2, facing: float, on_moo: Callable) -> void:
	at = where
	heading = facing
	_on_moo = on_moo
	_target = where
	_time = randf() * 20.0
	for hip in HIPS:
		var foot := Foot.new()
		foot.at = _under(hip, heading)
		feet.append(foot)
	stands = Vector3(at.x, 0, at.y)
	act_for = 0.5 + randf() * 2.5
	_carry(0.0)


## How far apart a cow standing at `p` facing `facing` and another's middles are, body to body (0.84: touching).
static func bodies_apart(p: Vector2, facing: float, other: Cow, heads: int) -> float:
	# Far apart: no need to look closely (they're at least this far from touching).
	var middles := p.distance_to(other.at)
	if middles > 3.2:
		return middles - 1.8
	var way := Vector2(sin(facing), cos(facing))
	var hers := Vector2(sin(other.heading), cos(other.heading))
	var least := INF
	for m in BACK:
		var mine := p + way * m - other.at
		for h in BACK:
			least = minf(least, (mine - hers * h).length_squared())
	least = sqrt(least)
	if heads == BOTH_HEADS:
		var near := INF
		for m in BACK:
			var mine := p + way * m - other.at
			for h in NECK:
				near = minf(near, (mine - hers * h).length_squared())
		least = minf(least, sqrt(near) + NECK_SLIM)
	if heads != NO_HEADS:
		var near := INF
		for m in NECK:
			var mine := p + way * m - other.at
			for h in BACK:
				near = minf(near, (mine - hers * h).length_squared())
		least = minf(least, sqrt(near) + NECK_SLIM)
	return least


static func _ease(u: float) -> float:
	return 0.0 if u <= 0.0 else 1.0 if u >= 1.0 else u * u * (3.0 - 2.0 * u)


## Eases `from` towards `to` (the faster the bigger `rate`), whatever the frame rate.
static func _toward(from: float, to: float, rate: float, dt: float) -> float:
	return from + (to - from) * (1.0 - exp(-rate * dt))


## Lying down (or on her way down or up): she stays where she is.
func down() -> bool:
	return act == LYING_DOWN or act == LYING or act == GETTING_UP


## Where she means to be (others keep clear of it).
func goal() -> Vector2:
	return _target if act == WALKING else at


## At the trough, or on her way to it.
func feeding() -> bool:
	return act == EATING or (act == WALKING and _intent == EATING)


## The ground under a hip, as she stands now.
func _under(hip: Vector2, facing: float) -> Vector2:
	var s := sin(facing)
	var c := cos(facing)
	var z := hip.y + _shift
	return Vector2(at.x + hip.x * c + z * s, at.y - hip.x * s + z * c)


## Where hoof `i` belongs as she stands: under its hip, but grazing, one forefoot ahead and the other back.
func _place(i: int) -> Vector2:
	return HIPS[i] + Vector2(0, _stance[i])


func update(dt: float, pasture: Pasture) -> void:
	_time += dt
	act_time += dt
	_decide(pasture)
	_travel(dt, pasture)
	_step(dt)
	_carry(dt)
	_hold(dt, pasture)


# --- What she does --------------------------------------------------------------------------------------------------


func _begin(what: int, seconds: float) -> void:
	act = what
	act_time = 0.0
	act_for = seconds
	_sounded = false
	_from_shoulders = _shoulder_drop
	_from_hips = _hip_drop
	if what == GRAZING:
		_lead = 0 if randf() < 0.5 else 1
		_tug_in = 0.6 + randf() * 0.8
		_shuffle_in = 3.0 + randf() * 3.0


func _walk_to(target: Vector2, intent: int, facing := NAN, pace := WALK) -> void:
	_target = target
	_intent = intent
	_face = facing
	_pace = pace
	_backed = false
	_backing = 0.0
	_sides.clear()
	_begin(WALKING, 30.0)


func _decide(pasture: Pasture) -> void:
	var hero := pasture.hero
	var hero_near := hero.distance_to(hero.clamp(pasture.run.position, pasture.run.end)) if hero != Vector2.INF else INF
	# The hero comes by: she looks up from what she's doing (not from a nap, or when she's off somewhere).
	if hero_near < NOTICE and _time - _noticed > NOTICE_EVERY and (act == GRAZING or act == CHEWING or act == LOOKING):
		_noticed = _time
		# Often she walks over to the fence for a closer look.
		var spot: Variant = _by_fence(hero, pasture) if randf() < 0.6 else null
		if spot != null:
			_walk_to(spot, GREETING, Geo.heading(hero - spot))
		else:
			_begin(GREETING, 3.5 + randf() * 3.0)
		return
	match act:
		WALKING:
			if _arrived():
				_arrive(pasture)
			# Something in the way for a while (or she's been at it too long): think again.
			elif act_time > act_for or _stuck > 2.5:
				_next(pasture)
		LYING_DOWN:
			if act_time >= LIE_SECONDS:
				_begin(LYING, 10.0 + randf() * 12.0)
				_dozing = randf() < 0.45
		LYING:
			# Up for the feed, or when she's had her rest.
			if act_time >= act_for or (pasture.fed and act_time > 3.0 and randf() < 0.01):
				_begin(GETTING_UP, LIE_SECONDS)
		GETTING_UP:
			if act_time >= LIE_SECONDS:
				_lay = _time
				_next(pasture)
		GREETING:
			# She watches as long as the hero's about (a while), then goes back to her day.
			if act_time >= act_for or (hero_near > NOTICE + 2.0 and act_time > 1.5):
				_next(pasture)
		_:
			if act_time >= act_for:
				_next(pasture)


## What next: mostly grazing somewhere new; now and then the cud, a look about, a moo, a lie down; the trough when it's
## full.
func _next(pasture: Pasture) -> void:
	if pasture.fed and randf() < 0.5:
		var place := _at_trough(pasture)
		if not place.is_empty():
			_walk_to(place.at, EATING, place.face)
			return
	var pick := randf()
	if pick < 0.5:
		var spot: Variant = _spot(pasture)
		if spot != null:
			_walk_to(spot, GRAZING)
		else:
			_begin(GRAZING, 5.0 + randf() * 5.0)
	elif pick < 0.63:
		_begin(CHEWING, 4.0 + randf() * 4.0)
	elif pick < 0.76:
		_begin(LOOKING, 3.0 + randf() * 3.0)
	elif pick < 0.86 and _time - _mooed > MOO_EVERY:
		_begin(MOOING, 2.4)
	elif pick < 0.97 and _time - _lay > LIE_EVERY and _clear(pasture, at, 1.9):
		_begin(LYING_DOWN, LIE_SECONDS)
	else:
		_begin(CHEWING, 3.0 + randf() * 3.0)


func _arrived() -> bool:
	if _target.distance_to(at) > 0.1 or absf(speed) > 0.06 or _backing > 0.0:
		return false
	return is_nan(_face) or (absf(angle_difference(heading, _face)) < 0.05 and absf(turning) < 0.15)


func _arrive(pasture: Pasture) -> void:
	match _intent:
		EATING:
			_begin(EATING, 5.0 + randf() * 5.0 if pasture.fed else 0.5)
		GREETING:
			_begin(GREETING, 5.0 + randf() * 4.0)
		_:
			# Grazing with her head through the fence (or in the trough) won't do: she turns to the pasture first.
			if not _can_graze(pasture, at, heading):
				var middle := Geo.heading(pasture.run.get_center() - at)
				for more: float in [0.0, 0.5, -0.5, 1.0, -1.0]:
					if _can_graze(pasture, at, middle + more):
						_walk_to(at, GRAZING, middle + more)
						return
			_begin(GRAZING, 10.0 + randf() * 12.0)


## Nobody else is (or is heading) within `room` of a spot.
func _clear(pasture: Pasture, spot: Vector2, room: float) -> bool:
	for o in pasture.cows:
		if o != self and (o.at.distance_to(spot) <= room or o.goal().distance_to(spot) <= room):
			return false
	return true


## Her mouth, grazing at `spot` facing `facing`, would be inside the fence and clear of the trough.
func _can_graze(pasture: Pasture, spot: Vector2, facing: float) -> bool:
	var mouth := spot + Vector2(sin(facing), cos(facing)) * (SHOULDER.x + GRAZE_REACH + 0.25)
	return pasture.run.grow(-0.3).has_point(mouth) and mouth.distance_to(pasture.trough) > 1.2


## Somewhere in the pasture to graze: inside the fence, clear of the trough and of the others (well clear if there's
## room; a body's width if not). Mostly a few steps on from where she is; now and then across the field. Null: nowhere.
func _spot(pasture: Pasture) -> Variant:
	var inner := pasture.run.grow(-MARGIN)
	var nearby := randf() < 0.75
	for room: float in [RADIUS * 2.0 + 0.4, RADIUS * 2.0 - 0.1]:
		for i in 14:
			var spot: Vector2
			if nearby and i < 10:
				var way := heading + (randf() - 0.5) * 2.4
				spot = at + Vector2(sin(way), cos(way)) * (1.3 + randf() * 2.2)
				if not inner.has_point(spot):
					continue
			else:
				spot = inner.position + inner.size * Vector2(randf(), randf())
			if spot.distance_to(pasture.trough) < TROUGH_CLEAR + 0.5 or spot.distance_to(at) < 1.2:
				continue
			if _clear(pasture, spot, room):
				return spot
	return null


## The spot just inside the fence nearest the hero (if it's free and not at the trough), or null.
func _by_fence(hero: Vector2, pasture: Pasture) -> Variant:
	var inner := pasture.run.grow(-FENCE)
	var spot := hero.clamp(inner.position, inner.end)
	if spot.distance_to(pasture.trough) < TROUGH_CLEAR + 0.3 or spot.distance_to(hero) < 0.4:
		return null
	return spot if _clear(pasture, spot, RADIUS * 2.0) else null


## A free place at the trough, facing it: {"at", "face"} or {}.
func _at_trough(pasture: Pasture) -> Dictionary:
	var best := {}
	var least := INF
	for side: float in [-1.0, 1.0]:
		for along in TROUGH_PLACES:
			var spot := pasture.trough + Vector2(along, side * TROUGH_STAND)
			if not Rect2(pasture.run.position + Vector2(0.6, FENCE), pasture.run.size - Vector2(1.2, FENCE * 2.0)).has_point(spot):
				continue
			var facing := 0.0 if side < 0.0 else PI
			# Free: nobody's body where she'd stand, and nobody else on their way there.
			var free := true
			for o in pasture.cows:
				if o != self and (bodies_apart(spot, facing, o, BOTH_HEADS) <= BODY * 2.0 + 0.15 or o.goal().distance_to(spot) <= 1.0):
					free = false
			if free and spot.distance_to(at) < least:
				least = spot.distance_to(at)
				best = {"at": spot, "face": facing}
	return best


# --- Getting about --------------------------------------------------------------------------------------------------


func _travel(dt: float, pasture: Pasture) -> void:
	var want_speed := 0.0
	var want_turn := 0.0
	if act == WALKING or (act == GRAZING and _shuffling(dt, pasture)):
		var way := _target - at
		var dist := way.length()
		if dist > 0.08:
			var steered := _steer(way / dist, dist, pasture)
			var off := angle_difference(heading, atan2(steered.x, steered.y))
			want_turn = clampf(off * 2.5, -TURN, TURN)
			# She walks once she's mostly facing the way she's going; slows to stop where she's going, and for anyone in
			# the way.
			var facing := 0.0 if absf(off) > 1.1 else cos(off) * cos(off)
			want_speed = minf(minf(_pace * facing, sqrt(2.0 * DECEL * 0.6 * maxf(0.0, dist - 0.04))), steered.z)
		elif not is_nan(_face):
			want_turn = angle_difference(heading, _face) * 2.5
	elif act == GREETING and pasture.hero != Vector2.INF:
		# The hero's round behind her: she turns to see.
		var off := angle_difference(heading, Geo.heading(pasture.hero - at))
		if absf(off) > 1.0:
			want_turn = clampf(off * 1.5, -TURN * 0.7, TURN * 0.7)
	# Hemmed in (someone's in her way, and she can't turn clear): she backs off a few steps and tries again.
	if act == WALKING and _backing <= 0.0 and not _backed and _stuck > 1.1 and _room_behind(pasture) > 0.35:
		_backing = BACK_SECONDS
		_backed = true
		_back_turn = (-1.0 if randf() < 0.5 else 1.0) * 0.22
		_stuck = 0.0
	if _backing > 0.0:
		_backing = _backing - dt if act == WALKING and _room_behind(pasture) > 0.12 else 0.0
		want_speed = -BACK_PACE if _backing > 0.45 else 0.0
		want_turn = _back_turn if _backing > 0.45 else 0.0
	# On the spot she turns slowly (her hooves have to keep up); walking, in an arc.
	var most := TURN_STANDING + (TURN - TURN_STANDING) * minf(1.0, absf(speed) / 0.3)
	want_turn = clampf(want_turn, -most, most)
	if _blocked:
		want_speed = 0.0
		want_turn = 0.0
	_stuck = _stuck + dt if act == WALKING and _backing <= 0.0 and (_blocked or (absf(speed) < 0.03 and absf(turning) < 0.1)) else 0.0
	turning = move_toward(turning, want_turn, TURN_ACCEL * dt)
	speed += clampf(want_speed - speed, -DECEL * dt, ACCEL * dt)
	if absf(speed) < 1e-4:
		speed = 0.0
	_blocked = false
	if speed == 0.0 and turning == 0.0:
		return
	# Bodies are solid: she doesn't walk or swing her rump into another cow, nor walk her head into one's side (she
	# stops, and thinks again). Her head's no bar to turning where she stands: she'd carry it clear. Held back, she isn't
	# going anywhere: her speed and her turn die away as they would stopping.
	var turned := heading + turning * dt
	var on := at + Vector2(sin(turned), cos(turned)) * speed * dt
	if not _into(pasture, on, turned, MY_HEAD if speed > 0.0 else NO_HEADS):
		heading = turned
		at = on
	else:
		_blocked = true
		if not _into(pasture, at, turned, NO_HEADS):
			heading = turned
	# Never through the fence or the trough (her way keeps her clear of them anyway).
	var inner := pasture.run.grow(-FENCE * 0.8)
	at = at.clamp(inner.position, inner.end)
	var off := at - pasture.trough
	var far := off.length()
	if far < TROUGH_CLEAR - 0.25 and far > 1e-3:
		at = pasture.trough + off / far * (TROUGH_CLEAR - 0.25)


## Standing at `spot` facing `facing` would bring her into another cow, nearer than she is.
func _into(pasture: Pasture, spot: Vector2, facing: float, heads: int) -> bool:
	for o in pasture.cows:
		if o == self or spot.distance_squared_to(o.at) > 9.0:
			continue
		var then := bodies_apart(spot, facing, o, heads)
		if then < BODY * 2.0 + 0.04 and then < bodies_apart(at, heading, o, heads) - 1e-6:
			return true
	return false


## How far she could back straight off: to the fence, the trough, or another cow behind her.
func _room_behind(pasture: Pasture) -> float:
	var way := Vector2(sin(heading), cos(heading))
	var inner := pasture.run.grow(-FENCE)
	# (A cow already at her side is no bar, so long as backing doesn't bring them nearer.)
	var gaps := pasture.cows.map(func(o: Cow) -> float: return INF if o == self else bodies_apart(at, heading, o, NO_HEADS))
	var room := 0.0
	while room < 0.8:
		var spot := at - way * (room + 0.1)
		if not inner.has_point(spot) or spot.distance_to(pasture.trough) < TROUGH_CLEAR - 0.2:
			break
		var into := false
		for i in pasture.cows.size():
			if pasture.cows[i] == self:
				continue
			var gap := bodies_apart(spot, heading, pasture.cows[i], NO_HEADS)
			var nearer: bool = gap < gaps[i] - 1e-6
			gaps[i] = gap
			if nearer and gap < BODY * 2.0 + 0.1:
				into = true
		if into:
			break
		room += 0.1
	return room


## Grazing, she shuffles on a step or two now and then, head still down. True while she's shuffling.
func _shuffling(dt: float, pasture: Pasture) -> bool:
	if _pace == SHUFFLE and _target.distance_to(at) > 0.08:
		return true
	_shuffle_in -= dt
	if _shuffle_in > 0.0 or act_for - act_time < 2.0:
		return false
	_shuffle_in = 3.5 + randf() * 4.0
	# A step or two on, a little to one side: only where there's room (her head reaches a metre ahead of her).
	var way := heading + (randf() - 0.5) * 1.2
	var spot := at + Vector2(sin(way), cos(way)) * (0.45 + randf() * 0.35)
	if not pasture.run.grow(-MARGIN).has_point(spot) or spot.distance_to(pasture.trough) < TROUGH_CLEAR + 0.6 or not _clear(pasture, spot, RADIUS * 2.0 + 0.5) or not _can_graze(pasture, spot, way):
		return false
	_target = spot
	_face = NAN
	_pace = SHUFFLE
	return true


## The way to go: towards where she's going, round the trough and the other cows (x and y), and how fast she may go for
## the room ahead (z).
func _steer(way: Vector2, dist: float, pasture: Pasture) -> Vector3:
	var out := _round(Vector3(way.x, way.y, INF), way, dist, pasture, pasture.trough, TROUGH_CLEAR - (0.25 if _intent == EATING else 0.0), null)
	for o in pasture.cows:
		if o != self:
			# (Two at the trough stand side by side.)
			out = _round(out, way, dist, pasture, o.at, 1.22 if feeding() and o.feeding() else RADIUS * 2.0 - 0.3, o)
	var length := Vector2(out.x, out.y).length()
	return Vector3(out.x / length, out.y / length, out.z) if length > 0.0 else out


func _round(out: Vector3, way: Vector2, dist: float, pasture: Pasture, thing: Vector2, keep: float, cow: Cow) -> Vector3:
	var off := at - thing
	var d := maxf(off.length(), 1e-3)
	var near := keep + 0.9
	if d > near:
		_sides.erase(cow)
		return out
	var ahead := Vector2(sin(heading), cos(heading))
	# Walking at it, she slows as she nears it and stops short (of a cow: of her body, however she's standing).
	if -ahead.dot(off) / d > 0.3:
		out.z = minf(out.z, maxf(0.0, (d - keep) * 1.5))
	if cow != null:
		# Would a step on bring them nearer, body to body (heads count)? Then she has only the room between them.
		var now := bodies_apart(at, heading, cow, BOTH_HEADS)
		var then := bodies_apart(at + ahead * 0.3, heading, cow, BOTH_HEADS)
		var nearing := (now - then) / 0.3
		if nearing > 0.05:
			out.z = minf(out.z, maxf(0.0, now - BODY * 2.0 - 0.1) * 1.5 / maxf(nearing, 0.25))
	# Where she's going is this side of it: nothing to go round.
	if dist < d - keep * 0.5:
		return out
	var push := (near - d) / 0.9
	var from := off / d
	# Away from it, and round it on the side she's already heading, unless there's no room that side (the fence). Once
	# she's chosen a side she keeps to it until she's past (heading straight at it, she'd dither).
	if not _sides.has(cow):
		var side := 1.0 if off.x * way.y - off.y * way.x >= 0.0 else -1.0
		var inner := pasture.run.grow(-FENCE)
		var fits := func(k: float) -> bool: return inner.has_point(thing + from * 0.3 * keep + Vector2(from.y, -from.x) * k * (keep + 0.5))
		if not fits.call(side) and fits.call(-side):
			side = -side
		_sides[cow] = side
	var round_it: float = _sides[cow]
	out.x += from.x * push * 1.2 + from.y * round_it * push * 1.4
	out.y += from.y * push * 1.2 - from.x * round_it * push * 1.4
	return out


# --- Her feet -------------------------------------------------------------------------------------------------------


func _lift(foot: Foot, seconds: float, home: bool) -> void:
	foot.swinging = true
	foot.from = foot.at
	foot.u = 0.0
	foot.seconds = seconds
	foot.home = home


func _step(dt: float) -> void:
	var moving := absf(speed) > 0.03 or absf(turning) > 0.12
	var pace := absf(speed) + absf(turning) * TURN_REACH
	# Setting off from a stand, her strides start short: every hoof gets its turn before it's left behind.
	if not moving and _stood > 0.25:
		_come = 0.0
	_come += pace * dt
	var stride := FIRST_STRIDE + (STRIDE - FIRST_STRIDE) * _ease(_come / STRIDE_UP)
	_cycle += pace * dt / stride
	_stood = 0.0 if moving else _stood + dt
	for i in 2:
		_stance[i] = _toward(_stance[i], (GRAZE_STANCE.x if i == _lead else GRAZE_STANCE.y) if act == GRAZING else 0.0, 3.0, dt)
	var tucked := (act == LYING_DOWN and act_time > 0.45) or act == LYING
	var up := 0
	for i in 4:
		if feet[i].swinging:
			up += 1
		elif i >= 2:
			_stance[i] = TUCK if tucked else 0.0
	var lying := down()
	var ahead_way := Vector2(sin(heading), cos(heading))
	for i in 4:
		var foot := feet[i]
		var hip := _place(i)
		if not foot.swinging and not lying:
			var number := floori(_cycle - OFFSETS[i])
			if moving and number > foot.stepped:
				# Her turn in the stride.
				foot.stepped = number
				_lift(foot, clampf((1.0 - DUTY) * stride / maxf(pace, 0.3), 0.26, 0.6), false)
				up += 1
			elif up < 2 and foot.at.distance_to(_under(hip, heading)) > OVERSTRETCHED:
				_lift(foot, 0.28, false)
				up += 1
		if not foot.swinging:
			continue
		foot.u = minf(1.0, foot.u + dt / foot.seconds)
		# Where it comes down: under its hip as she'll stand (and be turned) then, and half its time on the ground's travel
		# ahead of that while she's walking or turning on.
		var left := (1.0 - foot.u) * foot.seconds
		var ahead := 0.0 if foot.home else DUTY * stride / 2.0 * minf(1.0, pace / 0.3)
		var then := _under(hip, heading + turning * (left + (ahead / pace if pace > 0.05 else 0.0)))
		var lead := ahead * speed / pace if pace > 0.05 else 0.0
		foot.at = foot.from.lerp(then + ahead_way * (lead + speed * left), _ease(foot.u))
		# Up and down gently at either end (her knee folds as it lifts, and straightens as it's set down).
		foot.lift = (0.5 - 0.5 * cos(TAU * foot.u)) * (LIFT.x if i < 2 else LIFT.y) * (0.7 if foot.home else 1.0)
		if foot.u >= 1.0:
			foot.lift = 0.0
			foot.swinging = false
			up -= 1
	if lying:
		# Lying down she draws her hind hooves in under her; getting up, she sets them back under her hips first.
		for i in range(2, 4):
			if not feet[i].swinging and feet[i].at.distance_to(_under(_place(i), heading)) > 0.06:
				_lift(feet[i], 0.55 if i == 2 else 0.7, true)
	elif not moving and _stood > 0.25 and up == 0:
		# Standing: a hoof left out of place (she stopped mid-stride, or turned) is put right, one at a time.
		var worst: Foot = null
		var most := OUT_OF_PLACE
		for i in 4:
			var off := feet[i].at.distance_to(_under(_place(i), heading))
			if off > most:
				most = off
				worst = feet[i]
		if worst != null:
			_lift(worst, 0.42, true)


# --- Her body -------------------------------------------------------------------------------------------------------


## How far one end of her must sink for a leg to reach its hoof, all but straight.
func _sink(i: int) -> float:
	var reach := (THIGH + SHIN) * STRAIGHT
	var off := feet[i].at.distance_squared_to(_under(HIPS[i], heading))
	return HIP_HEIGHT - feet[i].lift - sqrt(maxf(0.09, reach * reach - off))


func _carry(dt: float) -> void:
	var walking := _ease((absf(speed) + absf(turning) * TURN_REACH) / 0.35)
	var u := act_time
	match act:
		LYING_DOWN:
			# Down on her knees first, then her hindquarters (from however she stood).
			_shoulder_drop = _from_shoulders + (LIE_DROP - _from_shoulders) * _ease(u / 1.0)
			_hip_drop = _from_hips + (LIE_DROP - _from_hips) * _ease((u - 0.5) / (LIE_SECONDS - 0.55))
		LYING:
			_shoulder_drop = LIE_DROP
			_hip_drop = LIE_DROP
		GETTING_UP:
			# Hindquarters up first, then her front.
			_hip_drop = LIE_DROP - (LIE_DROP - HOCK_DROP) * _ease(u / 1.0)
			_shoulder_drop = LIE_DROP - (LIE_DROP - STAND_DROP) * _ease((u - 0.45) / (LIE_SECONDS - 0.5))
		_:
			# As tall as her legs allow.
			var shoulders := maxf(STAND_DROP, maxf(_sink(0), _sink(1))) + (GRAZE_DIP if act == GRAZING else 0.0)
			var hips := maxf(HOCK_DROP, maxf(_sink(2), _sink(3)))
			_shoulder_drop = _toward(_shoulder_drop, shoulders, SINK if shoulders > _shoulder_drop else RISE, dt)
			_hip_drop = _toward(_hip_drop, hips, SINK if hips > _hip_drop else RISE, dt)
	# Walking, she rolls a little from side to side; lying, she leans over.
	var lean := 0.07 * _ease((_shoulder_drop - 0.3) / 0.2) if act == LYING or act == LYING_DOWN else 0.0
	roll = _toward(roll, sin(_cycle * TAU) * 0.028 * walking + lean, 8.0, dt)
	pitch = (_shoulder_drop - _hip_drop) / (HIPS[0].y - HIPS[2].y)
	# Tipping forward about her feet would carry her hips on: she tips about her middle instead.
	var shift := -0.75 * HIP_HEIGHT * sin(pitch)
	_shift = HIP_HEIGHT * sin(pitch) + shift
	stands = Vector3(at.x + sin(heading) * shift, -(_hip_drop - HIPS[2].y * pitch), at.y + cos(heading) * shift)
	_reach_feet(dt)


## A point in the pasture, as her body sees it (x to her left, y up, z ahead; from her middle on the ground).
func _local(p: Vector3) -> Vector3:
	var d := p - stands
	# Undo the turn, then the tip, then the roll.
	var sh := sin(heading)
	var ch := cos(heading)
	var x := d.x * ch - d.z * sh
	var z := d.x * sh + d.z * ch
	var sp := sin(pitch)
	var cp := cos(pitch)
	var y := d.y * cp + z * sp
	var sr := sin(roll)
	var cr := cos(roll)
	return Vector3(x * cr + y * sr, -x * sr + y * cr, -d.y * sp + z * cp)


## Each leg bent to put its hoof where it's planted (or swinging): the knee forward on a foreleg, the hock back on a hind.
func _reach_feet(dt: float) -> void:
	# (Near a straight leg a small move swings the joints a long way: they follow a touch behind, with no snap.)
	var k := 1.0 - exp(-45.0 * dt) if dt > 0.0 else 1.0
	for i in 4:
		var foot := feet[i]
		var to := _local(Vector3(foot.at.x, foot.lift, foot.at.y)) - Vector3(HIPS[i].x, HIP_HEIGHT, HIPS[i].y)
		var below := Vector2(to.x, to.y).length()
		var d := clampf(Vector2(below, to.z).length(), absf(THIGH - SHIN) + 0.02, (THIGH + SHIN) * 0.992)
		var bend := PI - acos(clampf((THIGH * THIGH + SHIN * SHIN - d * d) / (2.0 * THIGH * SHIN), -1.0, 1.0))
		var inner := acos(clampf((THIGH * THIGH + d * d - SHIN * SHIN) / (2.0 * THIGH * d), -1.0, 1.0))
		var side := 1.0 if i < 2 else -1.0
		legs[i] = legs[i].lerp(Vector3(atan2(to.x, -to.y), -(atan2(to.z, below) + side * inner), side * bend), k)


# --- Her head, and the little things --------------------------------------------------------------------------------


## Which side to carry her head round to (-1, 1) when another cow's body is where it would be, straight ahead of her; 0
## when it's clear.
func _head_aside(pasture: Pasture) -> float:
	# (Once it's round, it stays round until there's a little more room.)
	var least := 0.74 if _aside != 0.0 else 0.58
	var side := 0.0
	var way := Vector2(sin(heading), cos(heading))
	for o in pasture.cows:
		if o == self or o.at.distance_squared_to(at) > 9.0:
			continue
		var hers := Vector2(sin(o.heading), cos(o.heading))
		for ahead: float in [0.95, 1.35]:
			var head := at + way * ahead
			for k in BACK:
				var p := o.at + hers * k
				var d := head.distance_to(p)
				if d >= least:
					continue
				least = d
				# Away from the nearest of her, as seen from her own shoulders.
				side = -1.0 if angle_difference(heading, Geo.heading(p - at - way * SHOULDER.x)) > 0.0 else 1.0
	return _aside if side != 0.0 and _aside != 0.0 else side


## A spring, just short of bouncing: how fast joint `i` is swinging from `now` to `to`.
func _spring(i: int, now: float, to: float, quick: float, dt: float) -> float:
	_swing[i] += (quick * quick * (to - now) - 2.0 * quick * _swing[i]) * dt
	return now + _swing[i] * dt


func _hold(dt: float, pasture: Pasture) -> void:
	var t := _time
	var walking := _ease(speed / 0.35)
	var want_neck := 0.02
	var want_head := 0.04
	var yaw := 0.0
	var tilt := 0.0
	var open := 0.0
	var chewing := 0.0
	var turned := 0.0
	var droop := 0.0
	var shut := 0.0
	var rate := 3.5
	var reach := Vector3.INF
	match act:
		WALKING:
			# Head a little low and nodding with her steps, looking into her turns; lifting it to look where the hero is on
			# her way over.
			want_neck = 0.14 + sin(_cycle * TAU * 2.0 + 0.6) * 0.05 * walking
			want_head = 0.02
			yaw = clampf(turning * 0.3, -0.35, 0.35)
			if _intent == GREETING:
				want_neck = -0.02
				turned = 0.3
		GRAZING:
			# Muzzle in the grass, drifting from side to side; a tug as she tears a mouthful, chewing all the while.
			_tug_in -= dt
			if _tug_in <= 0.0:
				_tug_in = 1.1 + randf() * 0.9
				_tug = 0.32
			_tug = maxf(0.0, _tug - dt)
			var pull := sin(_tug / 0.32 * PI)
			var way := Vector2(sin(heading), cos(heading))
			var mouth := at + way * (SHOULDER.x + GRAZE_REACH - pull * 0.05) + Vector2(way.y, -way.x) * sin(t * 0.5) * 0.2
			reach = _local(Vector3(mouth.x, GRASS + pull * 0.07, mouth.y))
			chewing = 1.0
			rate = 4.5
		EATING:
			# Her mouth in the trough, as near as she can reach.
			reach = _local(Vector3(clampf(at.x + sin(t * 0.6) * 0.15, pasture.trough.x - 0.9, pasture.trough.x + 0.9), TROUGH_TOP + 0.04, pasture.trough.y))
			chewing = 1.0
			rate = 4.5
		CHEWING:
			want_neck = 0.05
			want_head = 0.08
			yaw = sin(t * 0.35) * 0.12
			chewing = 1.0
		LOOKING:
			# Head up, looking about the field, ears turning to what she hears.
			want_neck = -0.12
			want_head = -0.04
			yaw = sin(t * 0.55) * 0.55 + sin(t * 1.3) * 0.12
			turned = 0.2
		MOOING:
			# A breath, then head up and out, mouth open; the sound as it opens.
			var u := act_time
			var up := _ease((u - 0.15) / 0.45) * (1.0 - _ease((u - 1.75) / 0.45))
			want_neck = 0.06 - up * 0.34
			want_head = -up * 0.3
			open = _ease((u - 0.5) / 0.25) * (1.0 - _ease((u - 1.6) / 0.3)) * 0.42 * (0.85 + 0.15 * sin(t * 22.0))
			rate = 5.0
			if not _sounded and u > 0.55:
				_sounded = true
				_mooed = _time
				_on_moo.call(at)
		GREETING:
			# Watching the hero: head up, ears pricked, a curious tilt of the head now and then.
			want_neck = -0.1
			want_head = -0.02
			turned = 0.4
			if pasture.hero != Vector2.INF:
				yaw = clampf(angle_difference(heading, Geo.heading(pasture.hero - at)), -1.25, 1.25)
			_tilt_in -= dt
			if _tilt_in <= 0.0:
				_tilt_in = 2.5 + randf() * 3.0
				_tilt = (-0.2 if randf() < 0.5 else 0.2) if _tilt == 0.0 else 0.0
			tilt = _tilt
			rate = 5.0
			# A moo of hello, sometimes.
			if not _sounded and act_time > 1.2 and _time - _mooed > MOO_EVERY:
				_sounded = true
				if randf() < 0.5:
					_begin(MOOING, 2.4)
		LYING_DOWN, GETTING_UP:
			# Her head goes out and a little down for balance as she goes.
			want_neck = 0.12 * sin(minf(1.0, act_time / LIE_SECONDS) * PI)
		LYING:
			if _dozing and act_time > 2.0 and act_for - act_time > 1.5:
				# Dozing: head low, eyes shut, ears down.
				want_neck = 0.42
				want_head = 0.1
				shut = 1.0
				droop = 0.3
				rate = 1.5
			else:
				want_neck = -0.04
				yaw = sin(t * 0.3) * 0.25
				chewing = 1.0
	# Another cow where her head would be: she lifts it and carries it round to the clear side.
	_aside = _head_aside(pasture)
	if _aside != 0.0:
		reach = Vector3.INF
		yaw = _aside * 1.2
		want_neck = minf(want_neck, -0.06)
		want_head = minf(want_head, 0.02)
		rate = maxf(rate, 5.0)
	var want_neck_yaw := yaw * 0.6
	var want_head_yaw := yaw * 0.4
	# Her head stays level as her body tips (kneeling to lie down, hindquarters first getting up).
	want_neck -= pitch * 0.9
	if reach != Vector3.INF:
		# Neck and head bent to put her mouth there (the poll above the line from her shoulders to it).
		var up := reach.y - SHOULDER.y
		var on := reach.z - SHOULDER.x
		var out := Vector2(reach.x, on).length()
		var neck := NECK_ON.length()
		var head := MOUTH_ON.length()
		var d := clampf(Vector2(out, up).length(), absf(neck - head) + 0.02, neck + head - 1e-3)
		var inner := acos(clampf((neck * neck + d * d - head * head) / (2.0 * neck * d), -1.0, 1.0))
		var bend := PI - acos(clampf((neck * neck + head * head - d * d) / (2.0 * neck * head), -1.0, 1.0))
		var neck_up := atan2(up, out) + inner
		want_neck = NECK_ON.angle() - neck_up
		want_head = MOUTH_ON.angle() - (neck_up - bend) - want_neck
		want_neck_yaw = clampf(atan2(reach.x, on), -0.6, 0.6)
		want_head_yaw = 0.0
	# Her head doesn't snap to it: it gathers way, swings over and settles.
	neck_pitch = _spring(0, neck_pitch, want_neck, rate * 1.6, dt)
	head_pitch = _spring(1, head_pitch, want_head, rate * 1.6, dt)
	neck_yaw = _spring(2, neck_yaw, want_neck_yaw, rate * 1.3, dt)
	head_yaw = _spring(3, head_yaw, want_head_yaw, rate * 1.3, dt)
	head_roll = _spring(4, head_roll, tilt, 4.5, dt)
	# The jaw: grinding round as she chews (open, across, shut, back), with a swallow's pause now and then.
	var grind := t * 9.5
	if sin(t * 0.8) > 0.9:
		chewing = 0.0
	jaw_open = _toward(jaw_open, open + chewing * (0.07 + 0.06 * sin(grind)), 18.0, dt)
	jaw_slide = _toward(jaw_slide, chewing * 0.022 * cos(grind), 18.0, dt)
	# Ears: turned to what she's watching; drooping as she dozes; a flick each, now and then.
	ears_turn = _toward(ears_turn, turned, 5.0, dt)
	_droop = _toward(_droop, droop, 3.0, dt)
	for i in 2:
		_ear_in[i] -= dt
		if _ear_in[i] <= 0.0:
			_ear_in[i] = 1.8 + randf() * 4.5
			_ear_flick[i] = 0.22
		_ear_flick[i] = maxf(0.0, _ear_flick[i] - dt)
		ears[i] = _droop + sin(_ear_flick[i] / 0.22 * PI) * 0.42
	# Eyes: a blink every few seconds; shut while she dozes.
	_blink_in -= dt
	if _blink_in <= 0.0:
		_blink_in = 2.2 + randf() * 3.5
		_blinking = 0.16
	_blinking = maxf(0.0, _blinking - dt)
	blink = _toward(blink, maxf(shut, 1.0 if _blinking > 0.0 else 0.0), 4.0 if shut > 0.0 else 30.0, dt)
	# The tail: swinging slowly, its end trailing after; a flick at the flies; swaying with her walk.
	_tail_in -= dt
	if _tail_in <= 0.0:
		_tail_in = (5.0 if act == LYING else 2.5) + randf() * 5.0
		_tail_flick = 0.55
		_tail_side = -1.0 if randf() < 0.5 else 1.0
	_tail_flick = maxf(0.0, _tail_flick - dt)
	var flick := sin((1.0 - _tail_flick / 0.55) * PI) * _tail_side if _tail_flick > 0.0 else 0.0
	var late := sin((1.0 - minf(1.0, (_tail_flick + 0.12) / 0.55)) * PI) * _tail_side if _tail_flick > 0.0 else 0.0
	var calm := 0.25 if act == LYING else 1.0
	tail = _toward(tail, sin(t * 1.5) * 0.2 * calm + sin(_cycle * TAU) * 0.12 * walking + flick * 0.75, 14.0, dt)
	tail_tip = _toward(tail_tip, sin(t * 1.5 - 0.9) * 0.28 * calm + late * 0.95, 12.0, dt)
	tail_lift = _toward(tail_lift, 0.06 + absf(flick) * 0.35 + (0.08 if act == GREETING else 0.0), 10.0, dt)
	breath = sin(t * (1.1 if shut > 0.0 else 1.7))
