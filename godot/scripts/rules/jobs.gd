class_name JobBoard
extends RefCounted
## Rush jobs: short hands-on jobs only the hero can do, offered whenever the next purchase is a while off, so there's
## always something worth doing. One at a time: walking to it starts it (no buttons); finishing pays at once, and
## back-to-back jobs pay a streak bonus. Letting one run out costs nothing but the streak. Every so often a job is
## golden: it pays several times over. The web game's src/systems/jobs.ts (pure logic: the scene draws the job).
##
## Five kinds: collect (things lying about to pick up, and maybe bring somewhere), deliver (fetch from one place, take
## to another), escort (someone found follows the hero), work (stand at it a while), signal (be there when something
## happens there).
##
## Points are Vector2 (x, z). A spot is {"at": Vector2, "id": String, "needs": String, "face": float}.
##
## The context the town hands over each frame (`ctx`):
##   town: String, hero: Vector2, hero_speed: float, income_per_minute: float,
##   next: {"cost", "owed"} or {} (nothing left to buy), built: Callable(pad) -> bool,
##   spots: {name: Array of spots}, usable: Callable(def, spot) -> bool or null, reachable: Callable(Vector2) -> bool or
##   null, done: int or -1 (jobs done ever; the board's own count if -1), allowed: bool, paused: bool, blocked: bool,
##   free: Callable(Vector2) -> bool or null, walk: Callable(Vector2, Vector2) -> float or null.


## A job on offer or under way.
class Job:
	var def: Dictionary
	## What it pays if done (streak and gold included), and the streak multiplier in that.
	var pay := 0.0
	var multiplier := 1.0
	var golden := false
	## Seconds it was given, and seconds left.
	var limit := 0.0
	var left := 0.0
	var overtime := false
	## Where it starts and ends (spots; `to` is {} for a collect job done once all are picked up).
	var from: Dictionary
	var to: Dictionary
	## Collect: the things still lying about ({"at": Vector2, "heading", "turn"}), picked up so far. Deliver: 1 once
	## fetched.
	var items: Array[Dictionary] = []
	var carried := 0
	## Escort: where the person is (following once reached).
	var person: Variant = null
	var following := false
	## Work: seconds worked so far, and whether the hero's at it this moment.
	var held := 0.0
	var working := false
	## The hero has done anything towards it, and how far along it is (0..1).
	var started := false
	var progress := 0.0


## Jobs done in a row (the streak), and ignored (run out untouched) in a row.
var streak := 0
var ignored := 0
var _job: Job = null
var _defs: Array
var _tuning: Dictionary
var _random: Callable
## Seconds since the last job ended (or since arriving).
var _since := 0.0
var _offered_any := false
var _last := ""
## Jobs done here (for which is golden, when the game doesn't say how many ever).
var _done_count := 0
## What the town signalled since the last update.
var _signals: Array[String] = []
## The hero's way behind them (for someone following).
var _trail: Array[Vector2] = []


func _init(defs: Array, tuning: Dictionary, random: Callable = randf) -> void:
	_defs = defs
	_tuning = tuning
	_random = random


## The job on offer or under way, or null.
func active() -> Job:
	return _job


## Rounds to two significant figures ($1,534 -> $1,500), so pay reads cleanly.
static func round_pay(amount: float) -> float:
	if amount <= 0.0:
		return 0.0
	var step := pow(10.0, maxf(0.0, floorf(log(amount) / log(10.0)) - 1.0))
	return roundf(amount / step) * step


## Seconds of income until the next purchase is affordable (0 if it is now, INF if never or none).
static func seconds_to_next(ctx: Dictionary) -> float:
	if ctx.next.is_empty():
		return INF
	if ctx.next.owed <= 0.0:
		return 0.0
	return ctx.next.owed / (ctx.income_per_minute / 60.0) if ctx.income_per_minute > 0.0 else INF


## What a job pays before the streak: some seconds of income, held to a share of the next purchase's price.
static func base_pay(tuning: Dictionary, ctx: Dictionary) -> float:
	var from_income: float = tuning.paySeconds * maxf(0.0, ctx.income_per_minute) / 60.0
	if ctx.next.is_empty():
		return maxf(from_income, tuning.minPay)
	return minf(tuning.payShareMax * ctx.next.cost, maxf(tuning.payShareMin * ctx.next.cost, from_income))


## The pay multiplier for a job done after `in_a_row` in a row.
static func streak_multiplier(tuning: Dictionary, in_a_row: int) -> float:
	var s: Array = tuning.streak
	return s[mini(in_a_row, s.size() - 1)] if not s.is_empty() else 1.0


## The ground a job's solid thing takes up at its spot (a parked car), or an empty Rect2 if it has none.
static func footprint(def: Dictionary, spot: Dictionary) -> Rect2:
	if not def.has("solid"):
		return Rect2()
	var turned := absf(sin(spot.get("face", 0.0))) > 0.7
	var hx: float = def.solid[1] if turned else def.solid[0]
	var hz: float = def.solid[0] if turned else def.solid[1]
	return Geo.rect(spot.at.x - hx, spot.at.x + hx, spot.at.y - hz, spot.at.y + hz)


## Where the hero should head now: the nearest thing to pick up, the person, or where it all goes.
func target(hero: Vector2) -> Variant:
	if _job == null:
		return null
	match _job.def.pattern:
		"collect":
			if not _job.items.is_empty():
				var best: Vector2 = _job.items[0].at
				for item in _job.items:
					if hero.distance_to(item.at) < hero.distance_to(best):
						best = item.at
				return best
			return _job.to.at if not _job.to.is_empty() else null
		"deliver":
			return _job.to.at if _job.carried > 0 else _job.from.at
		"escort":
			return _job.to.at if _job.following else _job.person
	return _job.from.at


## Something happened in town that a job may be waiting for ("perfect:carousel": a perfect launch there).
func send_signal(key: String) -> void:
	if _job != null and _job.def.pattern == "signal":
		_signals.append(key)


## Seconds until the next job may be offered (0: as soon as it's worth it), for the given situation.
func gap(ctx: Dictionary) -> float:
	if not _offered_any:
		return _tuning.firstSeconds
	if ignored >= _tuning.backoffAfter:
		return _tuning.gapBackoff
	return _tuning.gapFar if seconds_to_next(ctx) > _tuning.farSeconds else _tuning.gapNear


## The job's gone (the hero left town): no pay, but the streak stands.
func cancel() -> void:
	_job = null
	_since = 0.0
	_trail.clear()


## Offers a job now if any can be (for testing, and a debug switch).
func force(ctx: Dictionary, id := "") -> Job:
	if _job != null:
		return _job
	return _offer(ctx, id)


## One frame. Returns what happened: [{"kind": "offered" | "picked" | "reached" | "overtime" | "done" | "expired",
## "job": Job, "at": Vector2 (picked), "pay": float (done)}].
func update(dt: float, ctx: Dictionary) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if ctx.paused:
		if _job != null:
			_job.working = false
		return events
	if _job == null:
		if not ctx.allowed or ctx.blocked:
			return events
		_since += dt
		if _since < gap(ctx) or seconds_to_next(ctx) < _tuning.nearSeconds:
			return events
		var offered := _offer(ctx)
		if offered != null:
			events.append({"kind": "offered", "job": offered})
		return events
	var job := _job
	_work(dt, job, ctx, events)
	_signals.clear()
	if _job == null:
		return events
	job.left -= dt
	if job.left <= 0.0:
		if not job.overtime and job.progress >= 0.5:
			job.overtime = true
			job.left = _tuning.overtime
			events.append({"kind": "overtime", "job": job})
		else:
			_end(false)
			events.append({"kind": "expired", "job": job})
	return events


## The hero's doing this frame: picking up, reaching, bringing.
func _work(dt: float, job: Job, ctx: Dictionary, events: Array[Dictionary]) -> void:
	var hero: Vector2 = ctx.hero
	var reach: float = job.def.get("reach", _tuning.reach)
	job.working = false
	match job.def.pattern:
		"collect":
			if job.def.get("wander", 0.0) > 0.0:
				_roam(dt, job, ctx)
			for i in range(job.items.size() - 1, -1, -1):
				var item: Dictionary = job.items[i]
				if hero.distance_to(item.at) > reach:
					continue
				job.items.remove_at(i)
				job.carried += 1
				job.started = true
				events.append({"kind": "picked", "job": job, "at": item.at})
			var total: float = job.def.get("count", 1)
			var share := 0.8 if not job.to.is_empty() else 1.0
			job.progress = share * job.carried / total
			if job.items.is_empty() and (job.to.is_empty() or hero.distance_to(job.to.at) <= _tuning.dropRadius):
				_finish(job, events)
		"deliver":
			if job.carried == 0 and hero.distance_to(job.from.at) <= reach:
				job.carried = 1
				job.started = true
				events.append({"kind": "picked", "job": job, "at": job.from.at})
			if job.carried > 0 and not job.to.is_empty():
				var whole := maxf(0.5, job.from.at.distance_to(job.to.at))
				job.progress = 0.5 + 0.5 * clampf(1.0 - hero.distance_to(job.to.at) / whole, 0.0, 1.0)
				if hero.distance_to(job.to.at) <= _tuning.dropRadius:
					_finish(job, events)
		"escort":
			if not job.following and hero.distance_to(job.person) <= reach + 0.3:
				job.following = true
				job.started = true
				_trail.clear()
				_trail.append(hero)
				events.append({"kind": "reached", "job": job})
			if job.following:
				_follow(dt, job, ctx)
				if not job.to.is_empty():
					var whole := maxf(0.5, job.from.at.distance_to(job.to.at))
					job.progress = 0.3 + 0.7 * clampf(1.0 - job.person.distance_to(job.to.at) / whole, 0.0, 1.0)
					if job.person.distance_to(job.to.at) <= _tuning.dropRadius:
						_finish(job, events)
		"work":
			# Standing at it works it; stepping away keeps what's done so far.
			if hero.distance_to(job.from.at) > reach:
				return
			if not job.started:
				events.append({"kind": "reached", "job": job})
			job.started = true
			job.working = true
			job.held += dt
			var hold := maxf(0.1, job.def.get("hold", 3.0))
			job.progress = minf(1.0, job.held / hold)
			if job.held >= hold:
				_finish(job, events)
		"signal":
			if hero.distance_to(job.from.at) <= reach and not job.started:
				job.started = true
				job.progress = 0.5
				events.append({"kind": "reached", "job": job})
			var key := "%s:%s" % [job.def.get("signal", job.def.id), job.from.get("id", "")]
			if _signals.has(key):
				_finish(job, events)


## Wandering things amble about, turning now and then, and back towards the middle at the edge or anything in the way.
func _roam(dt: float, job: Job, ctx: Dictionary) -> void:
	var speed: float = job.def.get("wander", 0.0)
	var spread: float = job.def.get("spread", 2.0)
	for item in job.items:
		item.turn -= dt
		if item.turn <= 0.0:
			item.heading += (_random.call() - 0.5) * 1.8
			item.turn = 1.0 + _random.call() * 2.0
		var next: Vector2 = item.at + Vector2(sin(item.heading), cos(item.heading)) * speed * dt
		var blocked: bool = (ctx.get("free") != null and not ctx.free.call(next)) or (ctx.get("reachable") != null and not ctx.reachable.call(next))
		if next.distance_to(job.from.at) > spread or blocked:
			item.heading = atan2(job.from.at.x - item.at.x, job.from.at.y - item.at.y) + (_random.call() - 0.5) * 1.2
			item.turn = 1.0 + _random.call() * 2.0
			continue
		item.at = next


## Someone following walks the hero's own way (round whatever the hero went round), a little behind.
func _follow(dt: float, job: Job, ctx: Dictionary) -> void:
	var hero: Vector2 = ctx.hero
	if _trail.is_empty() or _trail.back().distance_to(hero) > 0.25:
		_trail.append(hero)
	var budget: float = ctx.hero_speed * _tuning.followSpeed * dt
	var person: Vector2 = job.person
	while budget > 0.0 and not _trail.is_empty() and person.distance_to(hero) > _tuning.followGap:
		var next: Vector2 = _trail[0]
		var d := person.distance_to(next)
		if d <= budget:
			person = next
			budget -= d
			_trail.pop_front()
		else:
			person += (next - person) / d * budget
			budget = 0.0
	job.person = person


func _finish(job: Job, events: Array[Dictionary]) -> void:
	job.progress = 1.0
	job.working = false
	_done_count += 1
	_end(true)
	events.append({"kind": "done", "job": job, "pay": job.pay})


func _end(done: bool) -> void:
	if done:
		streak += 1
		ignored = 0
	else:
		streak = 0
		ignored = 0 if _job.started else ignored + 1
	_job = null
	_since = 0.0
	_trail.clear()


## A job's spots of a kind that can be used now: what they need built, and (where it starts) ready for it.
func _places(def: Dictionary, name: String, ctx: Dictionary) -> Array:
	var out := []
	for s in ctx.spots.get(name, []):
		if s.get("needs", "") != "" and not ctx.built.call(s.needs):
			continue
		if ctx.get("reachable") != null and not ctx.reachable.call(s.at):
			continue
		if name == def.from and ctx.get("usable") != null and not ctx.usable.call(def, s):
			continue
		out.append(s)
	return out


## Jobs that can be done here now: built what they need, and have their spots.
func eligible(ctx: Dictionary) -> Array:
	return _defs.filter(func(d: Dictionary) -> bool:
		return d.town == ctx.town and d.needs.all(func(p: String) -> bool: return ctx.built.call(p)) \
			and not _places(d, d.from, ctx).is_empty() and (not d.has("to") or not _places(d, d.to, ctx).is_empty()))


func _offer(ctx: Dictionary, id := "") -> Job:
	var pool := eligible(ctx)
	if id != "":
		pool = pool.filter(func(d: Dictionary) -> bool: return d.id == id)
	if pool.is_empty():
		return null
	# Not the same job twice running, if there's another.
	var fresh := pool.filter(func(d: Dictionary) -> bool: return d.id != _last) if pool.size() > 1 else pool
	var def: Dictionary = fresh[floori(_random.call() * fresh.size())]
	var job := _make(def, ctx)
	if job == null:
		return null
	_job = job
	_last = def.id
	_offered_any = true
	_trail.clear()
	return job


## Metres of walking, the real way round if the town says (else the straight line, allowing for going round).
func _way(ctx: Dictionary, a: Vector2, b: Vector2) -> float:
	return ctx.walk.call(a, b) * _tuning.wander if ctx.get("walk") != null else a.distance_to(b) * _tuning.detour


func _make(def: Dictionary, ctx: Dictionary) -> Job:
	var t := _tuning
	var hero: Vector2 = ctx.hero
	# Where it starts and ends: any pair of the town's spots that can be done in the most time a job gets from where
	# the hero is now; failing that, the quickest.
	var froms := _places(def, def.from, ctx)
	var tos: Array = _places(def, def.to, ctx) if def.has("to") else [{}]
	if froms.is_empty() or tos.is_empty():
		return null
	var speed := maxf(0.5, ctx.hero_speed)
	var doing: float = def.get("work", 0.0) + def.get("hold", 0.0)
	var pairs := []
	for f in froms:
		for to in tos:
			var scatter: float = def.get("spread", 2.0) * def.get("count", 1) * 0.8 * t.detour if def.pattern == "collect" else 0.0
			var route := _way(ctx, hero, f.at) + scatter + (_way(ctx, f.at, to.at) if not to.is_empty() else 0.0)
			pairs.append({"f": f, "to": to, "estimate": route / speed + doing + t.buffer})
	var fits := pairs.filter(func(p: Dictionary) -> bool: return p.estimate <= t.maxSeconds * 0.9)
	var chosen: Dictionary
	if not fits.is_empty():
		chosen = fits[floori(_random.call() * fits.size())]
	else:
		chosen = pairs[0]
		for p in pairs:
			if p.estimate < chosen.estimate:
				chosen = p
	var from: Dictionary = chosen.f.duplicate()
	var to: Dictionary = chosen.to.duplicate()
	var items: Array[Dictionary] = []
	var count: int = def.get("count", 1)
	if def.pattern == "collect":
		var spread: float = def.get("spread", 2.0)
		var tries := 0
		while items.size() < count and tries < 200:
			tries += 1
			var a: float = _random.call() * PI * 2.0
			var r: float = sqrt(_random.call()) * spread
			var p := Vector2(from.at.x + cos(a) * r, from.at.y + sin(a) * r)
			var heading: float = _random.call() * PI * 2.0
			var turn: float = _random.call() * 2.0
			if (ctx.get("free") != null and not ctx.free.call(p)) or (ctx.get("reachable") != null and not ctx.reachable.call(p)):
				continue
			if items.any(func(q: Dictionary) -> bool: return p.distance_to(q.at) < t.itemGap):
				continue
			items.append({"at": p, "heading": heading, "turn": turn})
		if items.size() < count:
			return null
	# Time enough to walk it all (going round things) and do it, with some to spare.
	var route: float
	if def.pattern == "collect":
		# To the nearest first, then on round them (close together: straight lines, allowing for going round), then on.
		var first: Dictionary = items[0]
		for item in items:
			if hero.distance_to(item.at) < hero.distance_to(first.at):
				first = item
		var round := _tour(first.at, items.filter(func(q: Dictionary) -> bool: return q != first).map(func(q: Dictionary) -> Vector2: return q.at))
		route = _way(ctx, hero, first.at) + round.length * t.detour + (_way(ctx, round.end, to.at) if not to.is_empty() else 0.0)
	else:
		route = _way(ctx, hero, from.at) + (_way(ctx, from.at, to.at) if not to.is_empty() else 0.0)
	var job := Job.new()
	job.def = def
	job.limit = minf(t.maxSeconds, maxf(t.minSeconds, route / speed + doing + t.buffer))
	job.left = job.limit
	job.multiplier = streak_multiplier(t, streak)
	# Every few jobs done, the next one's golden (and stays so until it's done).
	var done: int = ctx.get("done", -1)
	if done < 0:
		done = _done_count
	job.golden = t.goldenEvery > 0 and (done + 1) % int(t.goldenEvery) == 0
	job.pay = round_pay(base_pay(t, ctx) * job.multiplier * (t.goldenPay if job.golden else 1.0))
	job.from = from
	job.to = to
	job.items = items
	job.person = from.at if def.pattern == "escort" else null
	return job


## A walk through points from `start`, nearest first each time: its length, and where it ends.
static func _tour(start: Vector2, points: Array) -> Dictionary:
	var left := points.duplicate()
	var at := start
	var length := 0.0
	while not left.is_empty():
		var best := 0
		for i in range(1, left.size()):
			if at.distance_to(left[i]) < at.distance_to(left[best]):
				best = i
		length += at.distance_to(left[best])
		at = left.pop_at(best)
	return {"length": length, "end": at}
