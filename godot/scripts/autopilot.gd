class_name Autopilot
extends RefCounted
## Plays a town the way the web game's play-test bot does (scripts/playthrough.cjs, its `decide` and `steer`):
## the tutorial's hand first, then a rush job, then the pad on show once it's affordable, a pile worth fetching, a car waiting at a
## station nobody works (at the farm and the park, someone at a counter), the cheapest upgrade at most a quarter of the next pad's price, and otherwise it waits on the
## next pad. It walks round what's built (the rush jobs' walking grid; it slides past cars, and side-steps when
## stuck) and gives up a while on anything it has gone for for a minute. Used by the headless tests, and in the game as a debug autopilot (`-- --autopilot`).

## Plan the way again this often.
const REPLAN := 0.6
## Choose again this often.
const DECIDE := 0.25
## The web bot taps the screen after each second of play: up to 4 taps, a tenth of a second apart (it walks on
## meanwhile, so an upgrade panel often closes after a tap or two).
const TAP := 1.0
const TAP_GAP := 0.1
const TAPS := 4
## How wide the hero is (metres each side), walking straight in somewhere.
const HERO_RADIUS := 0.43

var _rules: TownRules
var _path: Array[Vector2] = []
## Where the way was planned to, and when it's planned again.
var _plan_to := Vector2.INF
var _plan_in := 0.0
## Stuck: seconds not getting anywhere, seconds left of stepping sideways, side-steps in a row (and how far off the
## target was when they began), seconds left of heading off in a random direction (and which way).
var _stuck := 0.0
var _side := 0.0
var _sides := 0
var _side_from := INF
var _escape := 0.0
var _escape_dir := 0.0
var _last := Vector2.INF
## What it's going for: {"at": Vector2, "why": String, "upgrade": pad id or ""}, or {}.
var _choice := {}
var _decide_in := 0.0
## Seconds spent going for the same thing.
var _on_target := 0.0
## Things given up on for a while: key -> until (seconds of play).
var _avoid := {}
## Upgrade pads lately visited: id -> seconds of play.
var _visited := {}
var _tap_in := TAP
## Taps made in a row, and the card opened by one (""; "goals", "missions", "board", "orders", "routes"): its claims are a tap each, then
## one more closes it.
var _taps := 0
var _card := ""
## The contracts board's card opens once each time the hero walks up to it.
var _board_seen := false
## What it did, for the tests' report: {"upgrades": [keys bought], "gave_up": [whys], "escapes": [whys]}.
var record := {"upgrades": [], "gave_up": [], "escapes": []}


func _init(rules: TownRules) -> void:
	_rules = rules


## Where it's heading now.
func goal() -> Vector2:
	return _choice.get("at", _rules.layout.player_start)


## What to go for now, and why (the web bot's `decide`).
func _decide() -> Dictionary:
	var r := _rules
	var s := r.state
	var now := s.play_seconds
	var hero := r.hero.position
	var has_next := not r.pads.current.is_empty()
	var next_cost: float = r.pads.current.cost if has_next else -1.0
	# The guide's hand first (the tutorial, then whatever's holding the business up).
	if not r.hint.is_empty() and _ok("hint:" + r.hint.text, now):
		return {"at": r.hint.at, "why": "hint:" + r.hint.text}
	# A rush job (a keen player does them all).
	var job := r.jobs.active()
	if job != null and _ok("job:" + job.def.id, now):
		var to: Variant = r.jobs.target(hero)
		if to != null:
			return {"at": to, "why": "job:" + job.def.id, "job": job}
	if has_next and s.cash >= r.pads.owed() and _ok("pad", now):
		return {"at": r.pads.at, "why": "pad"}
	# A finished contract to claim on the board.
	if r.board_spot != null and Contracts.ready_count(s) > 0 and _ok("board", now):
		return {"at": r.board_spot, "why": "contracts"}
	# Cash lying in a pile, if it's worth going for now (a good share of the next pad, or enough to buy it).
	var pile := r.cash.fullest_pile()
	var in_pile: float = s.piles.get(pile.get("id", ""), 0.0)
	var cap := r.cash.pile_cap()
	if not pile.is_empty() and in_pile > 0.0 and _ok("pile:" + pile.id, now):
		var share := 0.2 * (next_cost if has_next else maxf(1000.0, s.cash))
		if in_pile >= 0.5 * cap or in_pile >= share or (has_next and s.cash + in_pile >= r.pads.owed()):
			return {"at": pile.at, "why": "cash"}
	# Someone waiting at a station nobody works: a car (wash it, fill it up...: stand beside it), or a villager or
	# a visitor at a counter (behind it).
	var best := _waiting_at_a_station(now)
	if not best.is_empty():
		return best
	# An upgrade worth buying: the cheapest, at most a quarter of the next pad's price.
	var cheapest := {}
	for id: String in r.upgrades.shown:
		if now - _visited.get(id, -1e9) < 25.0 or not _ok("up:" + id, now):
			continue
		for row in r.upgrades.rows(id):
			if _wanted(row, next_cost) and (cheapest.is_empty() or row.cost < cheapest.cost):
				cheapest = {"id": id, "cost": row.cost}
	if not cheapest.is_empty():
		return {"at": r.upgrades.shown[cheapest.id], "why": "upgrade:" + cheapest.id, "upgrade": cheapest.id}
	if not pile.is_empty() and in_pile > 0.0 and _ok("pile:" + pile.id, now) and has_next:
		return {"at": pile.at, "why": "cash"}
	# Nothing else: wait on the next pad (it fills as the cash comes in).
	if has_next and _ok("pad", now):
		return {"at": r.pads.at, "why": "wait on pad"}
	return {"at": r.layout.player_start, "why": "idle"}


## The nearest place to stand where someone waits and nobody works, or {}.
func _waiting_at_a_station(now: float) -> Dictionary:
	var r := _rules
	var hero := r.hero.position
	var best := {}
	# (The airport's desk and shops are the guide's to point out: the web bot has no eye for them.)
	if r is AirportRules:
		return best
	if r is FarmRules or r is ParkRules:
		for c: WalkUps.Counter in (r.walkups if r is FarmRules else r.crowd).counters:
			if c.front() == null or c.out_of_stock or r.staff.rate_for(c) > 0.0 or not _ok("station:" + c.id, now):
				continue
			if best.is_empty() or hero.distance_to(c.at) < hero.distance_to(best.at):
				best = {"at": c.at, "why": "station:" + c.id}
		return best
	for st: Station in r.traffic.all():
		var waiting: bool = st.serving if st is Mart.Counter else st.customer != null and st.customer.state == Car.WAITING
		if not waiting or r.staff.rate_for(st) > 0.0 or not _ok("station:" + st.id, now):
			continue
		var half := st.zone.size.x / 2.0
		var off := minf(1.25, half - 0.3)
		var spots: Array = [st.side] if st.side != null else [Vector2(st.at.x - off, st.at.y), Vector2(st.at.x + off, st.at.y)]
		for at: Vector2 in spots:
			if best.is_empty() or hero.distance_to(at) < hero.distance_to(best.at):
				best = {"at": at, "why": "station:" + st.id}
	return best


## Whether the hero can walk straight from `a` to `b` past what's built (at the farm, where a way in may be off the
## planner's grid).
func _straight(a: Vector2, b: Vector2) -> bool:
	if not _rules is FarmRules:
		return true
	var walls: Array[Rect2] = _rules.solids + _rules._fixed
	var n := ceili(a.distance_to(b) / 0.1)
	for i in n + 1:
		var q := a.lerp(b, float(i) / n)
		for wall in walls:
			if q.distance_to(q.clamp(wall.position, wall.end)) < HERO_RADIUS:
				return false
	return true


func _ok(key: String, now: float) -> bool:
	return not _avoid.get(key, -1.0) > now


## An upgrade the bot would buy now: not maxed, affordable, at most a quarter of the next pad's price.
func _wanted(row: Dictionary, next_cost: float) -> bool:
	return row.level < row.max and row.cost <= _rules.state.cash and (next_cost < 0.0 or row.cost <= next_cost * 0.25)


## The key a choice is given up under (the web bot's; a pile's never matches the one it checks, so piles never are).
static func _avoid_key(choice: Dictionary) -> String:
	var why: String = choice.why
	if choice.has("job"):
		return "job:" + choice.job.def.id
	if why.begins_with("hint:") or why.begins_with("station:"):
		return why
	if why.begins_with("pad"):
		return "pad"
	if choice.get("upgrade", "") != "":
		return "up:" + choice.upgrade
	if why == "contracts":
		return "board"
	return "pile" if why == "cash" else why


## The joystick this frame (the web bot's `steer`), and the screen taps it makes (buying upgrades).
func move(dt: float) -> Vector2:
	var s := _rules.state
	var hero := _rules.hero.position
	_tap(dt)
	_decide_in -= dt
	if _decide_in <= 0.0:
		_decide_in = DECIDE
		var choice := _decide()
		if choice.why != _choice.get("why", ""):
			_on_target = 0.0
		_choice = choice
	_on_target += dt
	# Going for the same thing far too long: give it up a while.
	var job: JobBoard.Job = _choice.get("job")
	var limit := 90.0 if job != null else 1e9 if _choice.why.begins_with("wait") else 60.0
	if _on_target > limit:
		_avoid[_avoid_key(_choice)] = s.play_seconds + 45.0
		record.gave_up.append(_choice.why)
		_on_target = 0.0
		_decide_in = 0.0
		return Vector2.ZERO
	var target: Vector2 = _choice.at
	# Somewhere to work or wait (a car to polish): stay there.
	if job != null and (job.def.pattern == "work" or job.def.pattern == "signal") and hero.distance_to(job.from.at) <= job.def.get("reach", Data.jobs.tuning.reach) * 0.85:
		_stuck = 0.0
		_side = 0.0
		_last = hero
		if job.def.pattern == "work":
			return Vector2.ZERO
		return (job.from.at - hero).normalized() * 0.3
	# At an upgrade pad: stand on it a moment (the panel opens, the taps buy), then on.
	if _choice.get("upgrade", "") != "" and hero.distance_to(target) < 0.5:
		_visited[_choice.upgrade] = s.play_seconds
		return Vector2.ZERO
	# Close enough to a spot to stand on (a pad, a pile, a car): stop there.
	if job == null and hero.distance_to(target) < 0.35:
		_stuck = 0.0
		return Vector2.ZERO
	# The way there, round the buildings (not the cars: it slides past those), planned again now and then.
	_plan_in -= dt
	if _plan_in <= 0.0 or _plan_to == Vector2.INF or _plan_to.distance_to(target) > 0.3:
		_path = _rules.job_path(hero, target)
		# The spot itself is off the grid (a gap beside a car just the hero's width): walk up to it from whichever
		# side is open, then straight in, as a player would.
		if not _path.is_empty() and _path.back().distance_to(target) > 0.8:
			var best: Array[Vector2] = []
			var best_length := INF
			for r: float in [1.2, 1.8, 2.5]:
				for k in 8:
					var c := target + Vector2(cos(k * PI / 4.0), sin(k * PI / 4.0)) * r
					if not _straight(c, target):
						continue
					var way := _rules.job_path(hero, c)
					if way.is_empty() or way.back().distance_to(c) > 0.3:
						continue
					var length := 0.0
					var at := hero
					for w in way:
						length += at.distance_to(w)
						at = w
					if length < best_length:
						best = way
						best_length = length
				if not best.is_empty():
					break
			if not best.is_empty():
				_path = best
				_path.append(target)
		_plan_to = target
		_plan_in = REPLAN
	while _path.size() > 1 and _path[0].distance_to(hero) < 0.6:
		_path.pop_front()
	var to: Vector2 = _path[0] if not _path.is_empty() else target
	var d := to.distance_to(hero)
	var dir := (to - hero) / d if d > 0.0 else Vector2.ZERO
	# Slow down onto a spot (so as not to overshoot it in a big step).
	var slow := maxf(0.35, d) if job == null and _path.size() <= 1 and d < 1.0 else 1.0
	if _last != Vector2.INF and hero.distance_to(_last) < 0.5 * dt:
		_stuck += dt
	else:
		_stuck = maxf(0.0, _stuck - dt)
	# Wedged somewhere tight (side-stepping hasn't got it closer): off in a random direction a moment.
	if _escape > 0.0:
		_escape -= dt
		_last = hero
		return Vector2(sin(_escape_dir), cos(_escape_dir))
	if _stuck > 0.6 and _side == 0.0:
		_side = 1.0
		_sides += 1
		var away := hero.distance_to(_choice.at)
		if is_inf(_side_from) or away < _side_from - 1.0:
			_sides = 1
			_side_from = away
		if _sides >= 3:
			_sides = 0
			_side_from = INF
			_escape = 1.5
			_escape_dir = randf() * TAU
			record.escapes.append(_choice.why)
	# Stuck: step sideways a moment (round whatever's in the way), then try again.
	if _side > 0.0:
		_side -= dt
		dir = (dir * 0.3 + Vector2(-dir.y, dir.x)).normalized()
		if _side <= 0.0:
			_side = 0.0
			_stuck = 0.0
			_plan_in = 0.0
	_last = hero
	return dir * slow


## How long till it first taps the screen (seconds).
func first_tap(seconds: float) -> void:
	_tap_in = seconds


## Taps the screen as the web bot does: after a second of play, up to 4 taps a tenth of a second apart, until there's
## nothing to tap.
func _tap(dt: float) -> void:
	if not _rules.on_board:
		_board_seen = false
	_tap_in -= dt
	# (Due within a thousandth of a second is due: whole steps don't add up to exactly 0.1 s, and a tap a step late
	# often finds the panel closed, the hero gone.)
	if _tap_in > 0.001:
		return
	if _tap_once():
		_taps += 1
		if _taps < TAPS:
			_tap_in = TAP_GAP
			return
		_tap_in = TAP + TAP_GAP
	else:
		_tap_in = TAP
	_taps = 0


## One tap, on the first of these that's there (the web bot's `tapUI`): a paper or card, the open upgrade panel, the
## goals bar, a side button. False if there was nothing to tap.
func _tap_once() -> bool:
	var r := _rules
	var s := r.state
	# A story card: closed.
	if not r.story.news.is_empty():
		r.story.close_news()
		return true
	# The starter pick: the first one (the web bot taps the first free button).
	if not r.starter_offer.is_empty():
		r.pick_starter(r.starter_offer[0])
		return true
	# Today's calendar gift, offered: claimed.
	if r.calendar_offer:
		r.claim_calendar()
		return true
	# The contracts board, walked up to: its card is open.
	if r.on_board and not _board_seen and _card == "":
		_board_seen = true
		_card = "board"
	# The farm's orders board, walked up to: its card is open.
	if r is FarmRules and r.orders_asked:
		r.orders_asked = false
		_card = "orders"
	# Mogul Air's board, stepped up to: its routes are open.
	if r is AirportRules and r.routes_asked:
		r.routes_asked = false
		_card = "routes"
	# An open card: a claim a tap, then closed.
	if _card != "":
		# (A city chosen closes the routes by itself.)
		if not _claim_one() or _card == "routes":
			_card = ""
		return true
	# The open upgrade panel: the cheapest upgrade wanted there.
	var up := r.upgrades
	if up.standing_on != "":
		var next_cost: float = r.pads.current.cost if not r.pads.current.is_empty() else -1.0
		var want := up.rows(up.standing_on).filter(func(row: Dictionary) -> bool: return _wanted(row, next_cost))
		want.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.cost < b.cost)
		if not want.is_empty() and up.buy(want[0].key):
			record.upgrades.append(want[0].key)
			return true
	# The goals bar, glowing (a reached goal's gems to claim): opens the goals.
	if TownGoals.summary(s).ready > 0:
		_card = "goals"
		return true
	# The missions button, with a badge: opens the missions.
	if Guide.side_button_open(s, "missions") and range(s.daily.missions.size()).any(func(i: int) -> bool: return Daily.mission_ready(s, i)):
		_card = "missions"
		return true
	return false


## Claims the first thing ready on the open card. False if there's nothing (left) to claim.
func _claim_one() -> bool:
	var s := _rules.state
	match _card:
		"goals":
			var ready: int = TownGoals.summary(s).ready
			for goal: Dictionary in TownGoals.goals():
				TownGoals.claim_goal(s, goal.id)
				if TownGoals.summary(s).ready < ready:
					return true
		"missions":
			for i in s.daily.missions.size():
				if Daily.mission_ready(s, i):
					_rules.claim_mission(i)
					return true
		"orders":
			for order: Dictionary in _rules.deliveries.orders():
				for van: String in _rules.van_ids:
					if not _rules.auto_vans and _rules.deliveries.can_send(order, van):
						return _rules.send_order(order.id, van)
		"routes":
			# The first city it can fly to.
			if _rules.mogul.ready_plane() >= 0:
				_rules.mogul.fly(Data.tuning.airport.airline.cities[0].id)
				return true
		"board":
			for i in s.contracts.slots.size():
				if Contracts.contract_done(s.contracts.slots[i]):
					_rules.claim_contract(i)
					return true
	return false
