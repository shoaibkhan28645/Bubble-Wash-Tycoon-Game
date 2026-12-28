class_name Dresser
extends Node3D
## What the shop's things look like in the town: the hero's outfit, hat and walking trail, the brand's colour on the
## staff's polos, this town's decorations and the earned title over the hero's head (the web game's `showLooks` in
## src/core/meta.ts, src/systems/player.ts and src/render/townDecor.ts). In the shop, one thing can be tried on over
## what's saved, and the close-up is pointed at it.

const THINGS := "res://exported/wardrobe.glb"
## The paints the models come in: the hero's suit, tie and shirt (shop.json), the staff's polos
## (art/blender/kenney_staff.py).
const POLO := "#22c3c9"
## A walking trail's puffs start this high (metres), this far behind the hero, and not when they walk slower than this
## (m/s); posing in the shop, they come as if walking at this pace.
const TRAIL_HEIGHT := 0.35
const TRAIL_BEHIND := 0.35
const TRAIL_MIN_SPEED := 0.8
const POSING_PACE := 1.4
const TITLE_HEIGHT := 3.1
## Where the member of staff showing off a brand may stand, beside the hero (metres east and south of them).
## The hero doesn't stand behind or in front of them, as the close-up sees it (metres to the side, at least).
const STAND_IN_ASIDE := 0.95
const STAND_IN_SWING := 0.25
const STAND_IN_SPOTS := [Vector2(1.3, 0.4), Vector2(-1.3, 0.4), Vector2(1.1, 1.3), Vector2(-1.1, 1.3), Vector2(0, 1.6), Vector2(1.4, -0.9), Vector2(-1.4, -0.9)]

## The game's own camera (the scene sets it).
var game_camera: Camera3D
## The shop's close-up camera, and whether the shop is open (the hero poses, facing `facing`).
var close_up := CloseUp.new()
var posing := false
var facing := 0.0
var _rules: TownRules
var _look: Look
var _hero: PersonView
var _particles: Particles
## The models of the hats and decorations, read when first needed.
var _things: Node = null
var _seen := -1
## What's tried on: a slot ("" for nothing) and an item's id ("" for the slot's "none").
var _slot := ""
var _id := ""
var _trail := {}
var _walked := 0.0
## Bodies already painted: "model|colours" -> mesh (each model's own under "model").
var _bodies := {}
var _staff: Array[PersonView] = []
var _to_paint: Array[PersonView] = []
var _stand_in: PersonView = null
## Decorations up: id -> {"node", "def", "t", "next", "segments": the Tube Dancer's, "wheel": the Bubble Blower's}.
var _decor := {}
var _title: UiPill
var _title_pin: WorldLabels.Pin


func _init(rules: TownRules, hero: PersonView, look: Look, particles: Particles, labels: WorldLabels) -> void:
	_rules = rules
	_hero = hero
	_look = look
	_particles = particles
	_title = UiPill.new(UiTheme.SUN, 12, 6, 1)
	_title_pin = labels.add(_title, Vector3.ZERO)
	_title_pin.shown = false


func _exit_tree() -> void:
	if _things != null:
		_things.free()
		_things = null


## Reads the shop's models in the background, for when they're wanted.
func read_ahead() -> void:
	if _things == null:
		ResourceLoader.load_threaded_request(THINGS)


## A member of staff was hired: their polo is in the brand's colour.
func add_staff(view: PersonView) -> void:
	_staff.append(view)
	_paint_polo(view)


func update(dt: float) -> void:
	if _seen != Perks.changes:
		_dress()
	if not _to_paint.is_empty():
		_paint_polo(_to_paint.pop_back())
	_leave_trail(dt)
	_move_decor(dt)
	var title := Wardrobe.shown_title(_rules.state)
	_title_pin.shown = title != ""
	if title != "":
		_title.say("🏅 " + title)
		_title_pin.at = Vector3(_hero.position.x, TITLE_HEIGHT, _hero.position.z)
	if posing:
		if _slot == "" or _slot in ["outfit", "hat", "trail"] or (_slot == "decor" and _id == ""):
			close_up.follow(_hero.position)
		close_up.aim(dt)
		if _stand_in != null and _stand_in.visible:
			_stand_in.show_at(Vector2(_stand_in.position.x, _stand_in.position.z), _stand_in.rotation.y, 0.0)


# --- The shop ---------------------------------------------------------------------------------------------------------

## The hero poses for the shop, turned to where the close-up can see them.
func pose() -> void:
	posing = true
	_hero.glow(false)
	close_up.restart()
	var clear: Variant = CloseUp.clear_facing(_rules.hero.position, _in_the_way(), _rules.hero.heading)
	facing = clear if clear != null else _rules.hero.heading


## The shop closed: everything shows as saved.
func rest() -> void:
	posing = false
	_hero.glow(true)
	_rules.hero.heading = facing
	try_on("", "")


## Shows one thing over what's saved, bought or not ("" for the slot's "none"; no slot: as saved), and points the
## close-up at it. False if it can't be seen from here (a decoration of another town).
func try_on(slot: String, id: String) -> bool:
	_slot = slot
	_id = id
	_dress()
	if _stand_in != null:
		_stand_in.visible = false
	if slot == "decor" and id != "":
		var def: Dictionary = Wardrobe.items[id]
		if def.town != _rules.state.current_town:
			return false
		var ball := _ball(def)
		close_up.on_thing(ball.centre, ball.radius, def.has("to"))
		return true
	if slot == "brand":
		_stand_beside()
		# (Hardly swinging: the hero beside them would get in the way.)
		close_up.on_person(_stand_in.position, _stand_in.rotation.y, STAND_IN_SWING)
		return true
	close_up.on_person(Vector3(_rules.hero.position.x, 0, _rules.hero.position.y), facing)
	return true


## What someone can't stand in, or be seen past.
func _in_the_way() -> Array[Rect2]:
	var out: Array[Rect2] = []
	out.append_array(_rules.solids)
	out.append_array(_rules.car_rects)
	out.append_array(_rules.decor_solids)
	return out


## A member of staff beside the hero, to show off a brand: in a spot the close-up can see clearly. (The real staff
## stand behind counters and go indoors, out of sight.)
func _stand_beside() -> void:
	if _stand_in == null:
		_stand_in = PersonView.new(Data.characters.staff.washer, _look)
		add_child(_stand_in)
		add_staff(_stand_in)
	var hero := _rules.hero.position
	var seen_past := _in_the_way()
	var solid := seen_past.duplicate()
	solid.append_array(Data.fixed_solids(_rules.layout))
	_stand_in.show_at(hero + STAND_IN_SPOTS[0], 0.0, 0.0)
	_stand_in.visible = true
	# Seen from the game camera's side first (the open ground the player can see), then turned.
	for turned: float in CloseUp.FACINGS:
		var across := Vector2(cos(turned), -sin(turned))
		for spot: Vector2 in STAND_IN_SPOTS:
			if absf(spot.dot(across)) >= STAND_IN_ASIDE and CloseUp.has_room(hero + spot, solid) and CloseUp.is_clear(hero + spot, turned, seen_past, STAND_IN_SWING):
				_stand_in.show_at(hero + spot, turned, 0.0)
				return


# --- Clothes ----------------------------------------------------------------------------------------------------------

func _dress() -> void:
	_seen = Perks.changes
	var state := _rules.state
	var worn := Wardrobe.hero_look(state, _slot, _id)
	_paint_suit(worn.outfit)
	_hero.wear(null if worn.hat.is_empty() else (_thing("hat_" + worn.hat.id) as MeshInstance3D).mesh)
	if worn.trail != _trail:
		_trail = worn.trail
		_walked = 0.0
	# (One a frame, but for the one beside the hero.)
	_to_paint = _staff.duplicate()
	if _stand_in != null:
		_paint_polo(_stand_in)
	var trying := _id if _slot == "decor" and _id != "" and not Wardrobe.owns(state, _id) else ""
	_put_up(Wardrobe.town_decor(state, state.current_town, trying))


func _thing(named: String) -> Node:
	if _things == null:
		_things = (load(THINGS) as PackedScene).instantiate()
	return _things.find_child(named, true, false)


## A model's body in other colours (painted once each), or as it came (`paints` empty).
func _body(view: PersonView, paints: Array, family_of: Callable, bases: Array) -> void:
	var body := view.body()
	if body == null:
		return
	if not _bodies.has(view.character):
		_bodies[view.character] = body.mesh
	var key := view.character if paints.is_empty() else "%s|%s" % [view.character, "|".join(paints)]
	if not _bodies.has(key):
		_bodies[key] = Repaint.painted(_bodies[view.character], family_of, bases, paints)
	body.mesh = _bodies[key]


func _paint_suit(outfit: Dictionary) -> void:
	var own: Dictionary = Data.shop.hero
	var paints := [outfit.suit, outfit.tie, outfit.get("shirt", own.shirt)]
	var bases := [own.suit, own.tie, own.shirt]
	_body(_hero, [] if paints == bases else paints, _suit_family, bases)


## Navy: the suit (blue clearly over red, and dark: the shoes and glasses are near-grey, the skin warm). Red: the tie
## (skin has far more green). White: the shirt.
static func _suit_family(r: float, g: float, b: float) -> int:
	if b - r > 18.0 and r < 80.0 and b < 130.0:
		return 0
	if r > 140.0 and g < 75.0 and b < 80.0:
		return 1
	return 2 if minf(r, minf(g, b)) > 195.0 and maxf(r, maxf(g, b)) - minf(r, minf(g, b)) < 24.0 else -1


func _paint_polo(view: PersonView) -> void:
	if not view.character.ends_with("-staff"):
		return
	var brand := Wardrobe.brand_colours(_rules.state, _id if _slot == "brand" else "")
	_body(view, [brand.main] if brand.has("main") else [], _polo_family, [POLO])


## The team polo's aqua shades (the badge's paler bubble is left).
static func _polo_family(r: float, g: float, b: float) -> int:
	return 0 if r < 90.0 and g > 120.0 and b > 120.0 and absf(g - b) < 30.0 else -1


## Every so many metres walked, a puff of the trail's particles behind the hero (round their feet when posing).
func _leave_trail(dt: float) -> void:
	if _trail.is_empty() or not _particles.visible:
		return
	var h := _rules.hero
	var still := h.ground_speed < TRAIL_MIN_SPEED
	if still and not posing:
		return
	_walked += (POSING_PACE if still else h.ground_speed) * dt
	if _walked < _trail.every:
		return
	_walked = 0.0
	var back := Vector2(sin(h.heading), cos(h.heading)) * -TRAIL_BEHIND
	if still:
		back = Vector2.from_angle(randf() * TAU) * TRAIL_BEHIND * 1.5
	_particles.burst(_trail.particle, Vector3(h.position.x + back.x, TRAIL_HEIGHT, h.position.y + back.y), int(_trail.count), _trail.speed, 0.3)


# --- Decorations ------------------------------------------------------------------------------------------------------

## Puts up exactly these decorations, taking down any others.
func _put_up(defs: Array) -> void:
	for id: String in _decor.keys():
		if not defs.any(func(d: Dictionary) -> bool: return d.id == id):
			(_decor[id].node as Node3D).queue_free()
			_decor.erase(id)
	for def: Dictionary in defs:
		if _decor.has(def.id):
			continue
		var model := _thing("decor_" + def.id)
		if model == null:
			continue
		var node := model.duplicate() as Node3D
		node.position = Vector3(def.x, def.get("y", 0.0), def.z)
		node.rotation.y = def.get("rot", 0.0)
		for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			var paint: Color = UNLIT.get(String(m.name), Color.WHITE)
			m.material_override = _gold if m.name.begins_with("gold_") else Kit.toy if paint == Color.WHITE else _lamp(paint)
		add_child(node)
		_decor[def.id] = {
			"node": node, "def": def, "t": 0.0, "next": 0.0,
			"segments": _numbered(node, "segment_%d"), "wheel": node.find_child("wheel", true, false),
			"sway": node.find_child("sway", true, false), "bees": _numbered(node, "bee_%d"),
			"part": node.find_child(MOVES[def.id], true, false) if MOVES.has(def.id) else null,
			"second": node.find_child(SECOND[def.id], true, false) if SECOND.has(def.id) else null,
		}
	_crown_statue()


## Something that shines by itself in one colour (a flame, a jet of lit water).
static func _lamp(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = colour
	if colour.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


static func _golden() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("#f0c040")
	m.emission_enabled = true
	m.emission = Color("#3a2800")
	m.metallic_specular = 0.0
	m.roughness = 1.0
	return m


## The statue wears what the hero wears on their head, in gold.
func _crown_statue() -> void:
	if not _decor.has("statue"):
		return
	var head := (_decor.statue.node as Node3D).find_child("statue_head", true, false) as Node3D
	var hat: Dictionary = Wardrobe.hero_look(_rules.state, _slot, _id).hat
	var worn: String = hat.get("id", "")
	if head == null or head.get_meta("hat", "") == worn:
		return
	head.set_meta("hat", worn)
	for old in head.get_children():
		old.queue_free()
	if worn != "":
		var crown := MeshInstance3D.new()
		crown.mesh = (_thing("hat_" + worn) as MeshInstance3D).mesh
		crown.material_override = _gold
		head.add_child(crown)


## A decoration's moving parts that go by number, from 0.
static func _numbered(node: Node3D, named: String) -> Array:
	var found := []
	while true:
		var part := node.find_child(named % found.size(), true, false)
		if part == null:
			break
		found.append(part)
	return found


## The ball round a decoration (a string of flags: a stretch of it near its first pole; one put away: its spot).
func _ball(def: Dictionary) -> Dictionary:
	if def.has("to"):
		return {"centre": Vector3(lerpf(def.x, def.to.x, 0.25), 3.4, lerpf(def.z, def.to.z, 0.25)), "radius": 4.5}
	if not _decor.has(def.id):
		return {"centre": Vector3(def.x, def.get("y", 0.0) + 0.8, def.z), "radius": 1.6}
	var box := AABB()
	for m: MeshInstance3D in (_decor[def.id].node as Node3D).find_children("*", "MeshInstance3D", true, false):
		var part := m.global_transform * m.get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
	return {"centre": box.get_center(), "radius": box.size.length() / 2.0}


## What glints: how often, how many sparkles, how fast and how spread, and where from (anywhere this far either side).
const GLINTS := {
	"goldcar": {"every": 1.6, "count": 2, "speed": 1.2, "spread": 0.6, "up": 1.6, "side": 1.0},
	"goldcow": {"every": 1.8, "count": 2, "speed": 1.1, "spread": 0.5, "up": 1.7, "side": 0.6},
	"trophy": {"every": 2.2, "count": 2, "speed": 1.0, "spread": 0.3, "up": 1.4, "side": 0.0},
	"goldjet": {"every": 1.5, "count": 2, "speed": 1.2, "spread": 0.5, "up": 2.0, "side": 1.0, "deep": 0.6},
	"monument": {"every": 1.2, "count": 3, "speed": 1.5, "spread": 0.4, "up": 3.4, "side": 0.0},
}
## The parts that move on others (named by scripts/export-godot-wardrobe.cjs), and those that shine by themselves.
const MOVES := {"airballoon": "afloat", "fountain": "jet", "telescope": "scope", "globe": "earth", "biplane": "propeller", "monument": "top"}
const SECOND := {"airballoon": "flame", "globe": "orbit"}
const UNLIT := {"flame": Color("#ffb52e"), "jet": Color("#7ee0ff", 0.85)}
static var _gold := _golden()


## The Tube Dancer dances, the Bubble Blower blows bubbles, the scarecrow sways, the bees buzz round their hives, and
## what's gold glints (when they're on screen).
func _move_decor(dt: float) -> void:
	for id: String in _decor:
		var d: Dictionary = _decor[id]
		d.t += dt
		var node: Node3D = d.node
		var camera: Camera3D = close_up if posing else game_camera
		if camera == null or not camera.is_position_in_frustum(node.position + Vector3.UP):
			continue
		for i in d.segments.size():
			(d.segments[i] as Node3D).rotation.z = sin(d.t * 5.2 + i * 0.9) * (0.12 + i * 0.05)
			(d.segments[i] as Node3D).rotation.x = sin(d.t * 3.7 + i * 1.3) * (0.06 + i * 0.03)
		if d.wheel != null:
			(d.wheel as Node3D).rotation.z += dt * 2.4
		if d.sway != null:
			(d.sway as Node3D).rotation.z = sin(d.t * 1.3) * 0.035
		for i in d.bees.size():
			var a: float = d.t * (1.4 + i * 0.2) + i * 1.7
			(d.bees[i] as Node3D).position = Vector3(((i % 3) - 1) * 0.8 + cos(a) * 0.55, 1.0 + sin(a * 2.3) * 0.25, sin(a) * 0.45)
			(d.bees[i] as Node3D).rotation.y = -a
		if d.part != null:
			_move_part(id, d.part, d.second, d.t, dt)
		if d.t < d.next or not _particles.visible:
			continue
		if id == "blower":
			d.next = d.t + 0.35
			_particles.burst("bubble", (d.wheel as Node3D).global_position, 2, 1.3, 0.3)
		elif id == "fountain":
			d.next = d.t + 0.22
			_particles.burst("water", node.to_global(Vector3(0, 1.12 + (d.part as Node3D).scale.y, 0)), 3, 2.2, 0.15)
		elif GLINTS.has(id):
			var glint: Dictionary = GLINTS[id]
			d.next = d.t + glint.every
			_particles.burst("sparkle", node.to_global(Vector3(randf_range(-glint.side, glint.side), glint.up, randf_range(-1.0, 1.0) * glint.get("deep", 0.0))), glint.count, glint.speed, glint.spread)


## The balloon floats and turns over the lake, its burner flickering; the fountain's jet changes colour; the telescope
## looks about; the globe turns, a plane flying round it; the biplane's propeller idles; the monument's star turns.
static func _move_part(id: String, part: Node3D, second: Node3D, t: float, dt: float) -> void:
	match id:
		"airballoon":
			part.position.y = sin(t * 0.55) * 0.35
			part.rotation.y = t * 0.08
			second.scale = Vector3.ONE * (0.7 + absf(sin(t * 9.1)) * 0.6)
		"fountain":
			part.scale.y = 0.9 + sin(t * 2.2) * 0.3
			var hue := _hsl(fposmod(t * 0.08, 1.0), 0.75, 0.68)
			((part as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = Color(hue, 0.85)
		"telescope":
			part.rotation = Vector3(0.16 + sin(t * 0.7) * 0.06, sin(t * 0.45) * 0.7 + sin(t * 1.3) * 0.08, 0)
		"globe":
			part.rotation.y = t * 0.35
			second.rotation = Vector3(sin(t * 0.9) * 0.12, t * 0.9, 0)
		"biplane":
			part.rotation.x += dt * (3.0 + sin(t * 0.4) * 2.5)
		"monument":
			part.rotation.y = t * 0.8
			part.position.y = 3.35 + sin(t * 1.6) * 0.06


## A colour by its hue, saturation and lightness (Godot's own is by value).
static func _hsl(h: float, s: float, l: float) -> Color:
	var v := l + s * minf(l, 1.0 - l)
	return Color.from_hsv(h, 0.0 if v == 0.0 else 2.0 * (1.0 - l / v), v)
