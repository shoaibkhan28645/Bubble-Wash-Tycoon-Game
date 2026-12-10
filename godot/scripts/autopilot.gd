class_name Autopilot
extends RefCounted
## Plays the car wash the way the web game's play-test bot does (scripts/playthrough.cjs, its `decide` and `steer`):
## the tutorial's hand first, then a rush job, then the pad on show once it's affordable, a pile worth fetching, a car waiting at a
## station nobody works, the cheapest upgrade at most a quarter of the next pad's price, and otherwise it waits on the
## next pad. It walks round what's built (a path on the lot's grid) and gives up a while on anything it has gone for
## for a minute. Used by the headless tests, and in the game as a debug autopilot (`-- --autopilot`).

## Re-plan the way this often (cars move).
const REPLAN := 0.4
## Choose again this often.
const DECIDE := 0.25
## The web bot taps the screen once a second of play (an open upgrade panel: up to 4 buttons, cheapest first).
const TAP := 1.0
const TAPS := 4

var _rules: RoadsideRules
var _path: Array[Vector2] = []
var _goal := Vector2.INF
var _replan := 0.0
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
## What it did, for the tests' report: {"upgrades": [keys bought], "gave_up": [whys]}.
var record := {"upgrades": [], "gave_up": []}


func _init(rules: RoadsideRules) -> void:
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
	# Cash lying in a pile, if it's worth going for now (a good share of the next pad, or enough to buy it).
	var pile := r.cash.fullest_pile()
	var in_pile: float = s.piles.get(pile.get("id", ""), 0.0)
	var cap := r.cash.pile_cap()
	if not pile.is_empty() and in_pile > 0.0 and _ok("pile:" + pile.id, now):
		var share := 0.2 * (next_cost if has_next else maxf(1000.0, s.cash))
		if in_pile >= 0.5 * cap or in_pile >= share or (has_next and s.cash + in_pile >= r.pads.owed()):
			return {"at": pile.at, "why": "cash"}
	# A car waiting at a station nobody works (wash it, fill it up...): stand beside it.
	var best := {}
	for st in r.traffic.all():
		var waiting: bool = st.serving if st is Mart.Counter else st.customer != null and st.customer.state == Car.WAITING
		if not waiting or r.staff.rate_for(st) > 0.0 or not _ok("station:" + st.id, now):
			continue
		var half := st.zone.size.x / 2.0
		var off := minf(1.25, half - 0.3)
		var spots: Array = [st.side] if st.side != null else [Vector2(st.at.x - off, st.at.y), Vector2(st.at.x + off, st.at.y)]
		for at: Vector2 in spots:
			if best.is_empty() or hero.distance_to(at) < hero.distance_to(best.at):
				best = {"at": at, "why": "station:" + st.id}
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
		if job.def.pattern == "work":
			return Vector2.ZERO
		return (job.from.at - hero).normalized() * 0.3
	# At an upgrade pad: stand on it a moment (the panel opens, the taps buy), then on.
	if _choice.get("upgrade", "") != "" and hero.distance_to(target) < 0.5:
		_visited[_choice.upgrade] = s.play_seconds
		return Vector2.ZERO
	# Close enough to a spot to stand on (a pad, a pile, a car): stop there.
	if job == null and hero.distance_to(target) < 0.35:
		return Vector2.ZERO
	_replan -= dt
	if _replan <= 0.0 or target.distance_to(_goal) > 0.3:
		_replan = REPLAN
		_goal = target
		var solid: Array[Rect2] = []
		solid.append_array(_rules.solids)
		solid.append_array(Data.fixed_solids(_rules.layout))
		# Round the cars, but not the one it's going to.
		for rect in _rules.car_rects:
			if not rect.grow(0.3).has_point(target):
				solid.append(rect)
		_path = NavGrid.new(_rules.walkable, solid, Data.tuning.player.radius).find_path(hero, target)
	while not _path.is_empty() and hero.distance_to(_path[0]) < 0.25:
		_path.pop_front()
	var next: Vector2 = _path[0] if not _path.is_empty() else target
	var d := next - hero
	if d.length() < 0.1:
		return Vector2.ZERO
	# Full speed, easing off for the last half metre (not on a job: things are picked up in passing).
	return d.normalized() * (1.0 if job != null else clampf(d.length() / 0.5, 0.3, 1.0))


## Once a second, an open upgrade panel (the hero on its pad): buys what's wanted there, cheapest first, up to 4.
func _tap(dt: float) -> void:
	_tap_in -= dt
	if _tap_in > 0.0:
		return
	_tap_in = TAP
	# A story card: closed (the web bot taps papers and cards before anything else).
	if not _rules.story.news.is_empty():
		_rules.story.close_news()
		return
	var up := _rules.upgrades
	for i in TAPS:
		if up.standing_on == "":
			return
		var next_cost: float = _rules.pads.current.cost if not _rules.pads.current.is_empty() else -1.0
		var want := up.rows(up.standing_on).filter(func(row: Dictionary) -> bool: return _wanted(row, next_cost))
		if want.is_empty():
			return
		want.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.cost < b.cost)
		if up.buy(want[0].key):
			record.upgrades.append(want[0].key)
