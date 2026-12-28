class_name AirportLabels
extends RefCounted
## What each plane on its stand is waiting for, over its back, while the hero's near it or in its lounge (the web game's
## `describe` and `heroNear`, src/core/skyportGame.ts); and when the Sky Queen's home, over her gantry.

const NEAR := 10.0
const KEEP := 11.5
## How high the label is over each kind of plane, and each stand's row: two planes side by side never share one.
const HEIGHT := {"prop": 4.0, "private": 4.0, "freighter": 4.0, "queen": 4.0, "jet": 5.0, "wide": 6.4}
const ROWS := {"mogul": 4, "mogul2": 4, "hangar": 4, "vip": 5, "jetwash": 5, "cargo": 6, "skyqueen": 4}
const ROW_APART := 2.6
const AWAY_HEIGHT := 9.6

var _rules: AirportRules
var _labels: WorldLabels
## Flight -> {"label": FlightLabel, "pin", "near"}.
var _shown := {}
var _away: UiPill = null
var _away_pin: WorldLabels.Pin


func _init(rules: AirportRules, labels: WorldLabels) -> void:
	_rules = rules
	_labels = labels


func update(dt: float, camera: Camera3D) -> void:
	var flights := _rules.airfield.flights
	for f in flights:
		if f.phase != AirFlight.PARKED:
			if _shown.has(f):
				_shown[f].pin.shown = false
			continue
		if not _shown.has(f):
			var label := FlightLabel.new()
			_shown[f] = {"label": label, "pin": _labels.add(label, Vector3.ZERO), "near": false}
		var one: Dictionary = _shown[f]
		one.near = _hero_near(f, KEEP if one.near else NEAR)
		one.pin.shown = one.near
		if one.near:
			var row: int = _rules.layout.raw.gates.keys().find(f.gate) if _rules.layout.raw.gates.has(f.gate) else ROWS.get(f.gate, 5)
			one.pin.at = Vector3(f.x, HEIGHT[f.kind], f.z + 0.6 + (row % 4) * ROW_APART)
			var says := _describe(f)
			one.label.say(says[0], says[1])
			if camera != null:
				var screen := (one.label as Control).get_parent_area_size()
				var picture := camera.get_viewport().get_visible_rect().size
				one.label.clear_of(camera.unproject_position(Vector3(_rules.hero.position.x, 1.0, _rules.hero.position.y)) * screen / picture, dt)
	for f: AirFlight in _shown.keys():
		if not flights.has(f):
			_labels.remove(_shown[f].pin)
			_shown.erase(f)
	_show_away()


## Within `reach` of its fuselage, or in its lounge.
func _hero_near(f: AirFlight, reach: float) -> bool:
	var at := _rules.hero.position
	var plane: Dictionary = Data.airport().planes[f.kind]
	var box := Geo.rect(f.x - plane.half, f.x + plane.half, f.z + plane.tail, f.z + plane.nose)
	var off := Vector2(maxf(maxf(box.position.x - at.x, 0.0), at.x - box.end.x), maxf(maxf(box.position.y - at.y, 0.0), at.y - box.end.y))
	if off.length() < reach:
		return true
	var raw := _rules.layout.raw
	var lounge: Variant = raw.vip.lounge if f.gate == "vip" else raw.gates.get(f.gate, {}).get("lounge")
	return lounge != null and Geo.inside(at, Geo.rect_of(lounge))


static func _part(icon: String, got: float, of: float) -> Array:
	return ["%s %d/%d" % [icon, got, of], "done" if got >= of else ""]


## Its dial and its chips.
func _describe(f: AirFlight) -> Array:
	match f.gate:
		"mogul", "mogul2", "hangar":
			return _describe_mogul(f)
		"cargo":
			if f.cleared:
				return [{}, [["📦 " + Words.t("cargoLoaded"), "go"]]]
			return [{}, [["✈️ " + Words.t("cargoChip"), ""], _part("📦", f.cases, f.needs_cases)]]
		"jetwash":
			if f.cleared:
				return [{}, [["✨ " + Words.t("washDone"), "go"]]]
			return [{}, [["💦 %s %d%%" % [Words.t("washChip"), floori(_rules.wash.progress * 100.0)], ""]]]
		"vip":
			return _describe_star()
		"skyqueen":
			return _describe_queen(f)
	if f.cleared:
		return [{}, [["✈️ " + Words.t("flightHolding"), "go"]]]
	var chips := [["👥 %d/%d" % [f.boarded, f.seats], "done" if f.full() else ""]]
	if f.needs_fuel:
		chips.append(["⛽ ✓" if f.fuel >= 1.0 else "⛽ %d%%" % floori(f.fuel * 100.0), "done" if f.fuel >= 1.0 else ""])
	if f.needs_cases > 0:
		chips.append(_part("🧳", f.cases, f.needs_cases))
	if f.needs_meals > 0:
		chips.append(_part("🍱", f.meals, f.needs_meals))
	if f.ready():
		chips.append([Words.t("flightReady"), "go"])
	return [{"share": f.clock / f.clock_max if f.clock_max > 0.0 else 0.0, "text": "!" if f.late else str(ceili(f.clock)), "late": f.late}, chips]


func _describe_mogul(f: AirFlight) -> Array:
	var mogul := _rules.mogul
	var k := mogul.plane_of(f.gate)
	var route := mogul.airline.route_of(k) if k >= 0 else {}
	if f.cleared:
		return [{}, [["✈️ " + Words.t("mogulOff", {"city": Words.t("city_" + route.id) if not route.is_empty() else ""}), "go"]]]
	if f.gate == "hangar" and mogul.in_hangar >= 0 and mogul.progress < 1.0:
		return [{}, [["🔧 %s %d%%" % [Words.t("hangarChip"), floori(mogul.progress * 100.0)], ""]]]
	var chips := [["✈️ " + Words.t("mogulChip") + (" %d" % (k + 1) if mogul.fleet > 1 else ""), ""]]
	if mogul.airline.worn(k):
		chips.append(["🔧", ""])
	chips.append(["🗺️ " + Words.t("mogulPick"), "go"])
	if not route.is_empty():
		chips.append(["🔁 %s %d" % [route.icon, maxi(0, ceili(_rules.rules.airline.waitSeconds - mogul.home_for[k]))], ""])
	return [{}, chips]


func _describe_star() -> Array:
	var vip := _rules.vip
	if vip.star == null:
		return [{}, [["🌟", "go"]]]
	var chips := []
	for wish: String in AirVip.ICONS:
		var granted := vip.star.granted.has(wish)
		chips.append(["%s %s" % [AirVip.ICONS[wish], "✓" if granted else Words.t("wish_" + wish)], "done" if granted else ""])
	return [{"share": vip.star.patience / _rules.rules.vip.patience, "text": str(ceili(vip.star.patience))}, chips]


func _describe_queen(f: AirFlight) -> Array:
	var queen := _rules.queen
	var tuning: Dictionary = _rules.rules.skyqueen
	if f.cleared:
		return [{}, [["👑 " + Words.t("queenOff"), "go"]]]
	if queen.ground < tuning.ground:
		return [{}, [["👑 " + Words.t("queenChip"), ""], ["⛽ %s %d%%" % [Words.t("queenGetReady"), floori(queen.ground / tuning.ground * 100.0)], ""]]]
	var share := maxf(0.0, 1.0 - queen.ready_for / tuning.sendoff)
	return [{"share": share, "text": str(ceili(share * tuning.sendoff)), "low_at": 0.3}, [["👑 " + Words.t("queenWave"), "go"]]]


## Over her gantry while she's away: when she's home.
func _show_away() -> void:
	if _rules.queen == null:
		return
	if _away == null:
		_away = UiPill.new(Color("#dff4fb"), 13, 7, 2)
		var sign_: Dictionary = _rules.layout.raw.skyqueen.sign
		_away_pin = _labels.add(_away, Vector3(sign_.x, AWAY_HEIGHT, sign_.z))
	var left := _rules.queen.away()
	_away_pin.shown = left > 0.0
	if left > 0.0:
		_away.say("👑 " + Words.t("queenAway", {"time": Words.clock(left)}))
