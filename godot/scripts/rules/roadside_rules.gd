class_name RoadsideRules
extends RefCounted
## The car wash town's rules, one frame at a time, with nothing drawn: the loop of the web game's
## src/core/roadsideGame.ts, the lot's walkable ground and camera area (src/core/view.ts LotView), the buildings'
## solid walls (src/systems/buildings.ts) and the tutorial's hand (src/core/onboarding.ts). The scene calls step()
## each frame and draws what it finds here; the tests call it with a pretend joystick.

## The trial slice: the first bay, the cash register, the washer and the second bay. The next pads come with the
## systems they need (the fuel pump's forecourt, the soap shelf's supplies...).
const SLICE_PADS := ["bay1", "register", "washer", "bay2"]
## How far past the built area the following camera may look, in metres; more at the back (tall things there rise
## up the screen past their footprint).
const CAMERA_MARGIN := 2.5
const CAMERA_BACK_MARGIN := 6.0
## Someone's kept waiting at a station this long (seconds) before the hand points there.
const WAIT_SECONDS := 6.0
## Rush jobs: the hero's earnings are measured over this long (seconds) for how far off the next purchase is; the
## walking grid for a job's time is made again after this long, with this much room; jobs keep this far inside where
## the hero may walk.
const JOB_EARN_WINDOW := 90.0
const JOB_NAV_SECONDS := 20.0
const JOB_NAV_RADIUS := 0.45
const JOB_REACH_MARGIN := 0.6
const DATE_CHECK_SECONDS := 20.0
## The contracts board opens from a spot this far in front of it (a square this big); contract timers and town goals
## are checked this often, net worth (the rank) this often.
const BOARD_SPOT_Z := 1.6
const BOARD_SPOT_RADIUS := 0.9
const TOWN_CHECK_SECONDS := 0.5
const RANK_CHECK_SECONDS := 1.0
const EARN_CHECK_SECONDS := 2.0
## A town's own loadout goes on by itself this long after arriving.
const AUTO_LOADOUT_SECONDS := 1.5
## What the player can't walk through, per building: half width, half depth, and an offset from where it's built.
const BAY_WALLS := [[0.2, 2.48, -2.0, 0.1], [0.2, 2.48, 2.0, 0.1], [0.22, 0.42, -1.95, 1.55]]
## (The web game's src/systems/buildings.ts SOLID.)
const SOLID := {
	"bay1": BAY_WALLS,
	"bay2": BAY_WALLS,
	"register": [[1.0, 0.45]],
	"soap": [[1.1, 0.4]],
	"vending": [[0.65, 0.45]],
	"sign": [[0.35, 0.35]],
	# The tunnel, its water tank and its control box.
	"tunnel": [[2.1, 4.3], [0.5, 0.5, 2.62, 2.6], [0.3, 0.45, -2.42, -1.6]],
	"truck": [[2.2, 1.1]],
	# The contracts board's posts (the board is between them, up high).
	"board": [[1.15, 0.2]],
	# The Duck Fountain's basin.
	"landmark": [[2.2, 2.2]],
	# The dryer's blower towers, its towel rack and laundry basket.
	"dryer": [[0.38, 0.85, -1.95, 0.0], [0.38, 0.85, 1.95, 0.0], [0.25, 0.4, -2.65, 1.25], [0.27, 0.27, -2.65, 0.35]],
	# The wax station's towers and its cart.
	"wax": [[0.36, 0.66, -1.95, 0.0], [0.36, 0.66, 1.95, 0.0], [0.32, 0.42, -2.6, 1.2]],
	# The detailing garage's walls, and its tool chest, tyre stack and vacuum outside.
	"garage": [[0.14, 2.05, -2.0, 0.0], [0.14, 2.05, 2.0, 0.0], [0.27, 0.42, -2.55, -0.5], [0.4, 0.4, -2.55, 1.3], [0.3, 0.3, 2.55, 1.3]],
	# The pump island and the price sign by the road.
	"pump1": [[1.7, 0.5], [0.35, 0.25, -5.9, 4.6]],
	# The shop, and its till out front (render/models/mart.ts MART_TILL_Z).
	"mart": [[2.45, 1.85], [1.15, 0.35, 0.0, 3.6]],
}

var state: GameState
var fx := Fx.new()
var layout: TownLayout
var pool := CarPool.new()
var cash: CashSystem
var traffic: Traffic
var pads: PadSystem
var upgrades: UpgradeSystem
var staff: StaffSystem
var hero: HeroMotion
## What the hero carries (supplies from the shelf).
var hero_carry: Carrier
var supplies: Supplies
## Rush jobs for the hero (one at a time; the scene draws `jobs.active()`).
var jobs: JobBoard
## A panel or card is open on screen (the scene says): rush jobs wait meanwhile, countdown and all.
var panel_open := false
## The shop's gem boosts.
var boosts: Boosts
## The ground this town's decorations take (solid to the hero only), and what they were worked out for.
var decor_solids: Array[Rect2] = []
var _decor_seen := -1
## The town's own loadout was looked for (once a visit).
var _auto_checked := false
## The town's story: beats told on cards (the scene shows `story.news`; closing one calls story.close_news()).
var story: Story
## Built pads still to be shown by the scene, in build order: [{"id", "animate"}].
var built_queue: Array[Dictionary] = []
## Where the player may walk, and what the camera may show (margins included).
var walkable: Rect2
var camera_area: Rect2
## Where the hand points this frame, and what it says: {"at": Vector2, "text": String} or {}.
var hint: Dictionary = {}
## Every car's footprint this frame: nobody walks through a car, parked or moving.
var car_rects: Array[Rect2] = []
## Drivers out of their cars (the vending machine).
var drivers: WaitingDrivers
## The town going about its day: people strolling the pavements, and cars passing along Main Street.
var strollers: Pedestrians
var passing: PassingTraffic
## How wide a berth a driver on foot gives things (metres).
const DRIVER_NAV_RADIUS := 0.3
## Every building's solid walls.
var solids: Array[Rect2] = []
## The slice is built: every pad it has is bought.
var slice_done := false
## Short messages for the scene to pop up ("🌟 Car of the Day: Fire truck!"), oldest first; it clears them.
var toasts: Array[String] = []
## The contracts board's spot (stepping on it opens the board), once it's built, or null; and whether the hero is on it
## (the scene shows the board; the autopilot claims what's done).
var board_spot: Variant = null
var on_board := false
## The free starter pick on offer (item ids to choose from; the scene shows them, pick_starter() takes one), or [].
var starter_offer: Array = []
## Every town goal reached (the land for the next town is up for sale).
var goals_open := false
## The truck to the next town was just bought, and there's nothing beyond it yet: the scene says so and clears this.
var content_ended := false
## The mentor should say what rush jobs are (the very first one offered): the scene shows it and clears this.
var job_intro := false
## The story shows the towns to come: the scene opens the empire map and clears this.
var map_asked := false
## A suggestion to show ({"kind", "text", "item", "tab"}: a tap opens the shop on the item), or {}: the scene clears it.
var nudge := {}
var suggestions: Suggestions
## Rush job pay so far this session.
var jobs_paid := 0.0
var ads: Ads
var purchases: Purchases
var stats := Stats.new()
## A golden job's pay the hero may have again, for an ad or gems (0: no offer now); the scene asks.
var double_offer := 0.0
const DOUBLE_DELAY := 1.2
var _double_in := 0.0
var _double_pay := 0.0
var _doubled_at := -INF
## What was paid this session, by kind ("hand", "staff", "bonus": the VIP and the Car of the Day, "snack"): the tests
## compare it with the web game's.
var takings := {}
## Cars paid for so far, washed by the hero and by the staff.
var paid_by_hand := 0
var paid_by_staff := 0
## Seconds played this session (the game clock: the income tracker's).
var clock := 0.0
## The staff's steady takings, measured (state.auto_rate, which offline earnings pay out).
var income: Offline.IncomeTracker
## Something worth keeping happened (a pad built or begun, a milestone): the scene saves and clears this.
var save_asked := false
var _rate_timer := 0.0
## Background income from the other towns, not yet a whole dollar.
var _owed := 0.0
var _fixed: Array[Rect2]
var _waits := {}
var _build_timer := 0.0
var _offered_key := ""
var _slice_only: bool
## What the hero earned lately, all told (by hand too; job pay left out): [[seconds, amount]], and the cash then.
var _earned: Array[Vector2] = []
var _last_cash := 0.0
## The walking grid a job's time is worked out on, when it was made, and for which walkable area.
var _job_nav: NavGrid = null
var _job_nav_at := -INF
var _job_nav_area := Rect2()
var _taken: Array[Rect2] = []
var _taken_ok := false
## The player's local date (looked at again every 20 s: a new day brings a new Car of the Day).
var _today := ""
var _date_timer := 0.0
var _town_timer := 0.0
## Seconds with nothing on screen (no card, panel or offer), and whether the starter pick was offered this session.
var _calm := 0.0
var _starter_offered := false
## Today's calendar gift is offered (once a session, as it opens): the scene shows it, claim_calendar() takes it.
var calendar_offer := false
var _calendar_checked := false
var _earn_timer := 0.0
var _rank_timer := 0.0
var _rand: Callable


func _init(game_state: GameState, slice_only := true, rand: Callable = randf) -> void:
	state = game_state
	_slice_only = slice_only
	income = Offline.IncomeTracker.new(Data.tuning.offline.incomeWindowSeconds, state.auto_rate)
	layout = Data.layout
	_fixed = Data.fixed_solids(layout)
	walkable = layout.walk
	cash = CashSystem.new(layout, Data.tuning.cash, state, fx)
	traffic = Traffic.new(pool, layout, state, cash, fx, _on_paid, rand)
	# Drivers who get out while they wait in line, for a can from the vending machine: they walk round what's built
	# and round the cars.
	drivers = WaitingDrivers.new(layout, func(id: String) -> bool: return state.unlocked.has(id), _driver_path, func(at: Vector2) -> void: traffic.till.sell_snack(at), rand)
	traffic.drivers = drivers
	strollers = Pedestrians.new(layout.raw.get("walkways", []), Pedestrians.visits_of(layout), rand)
	passing = PassingTraffic.new(pool, layout, rand)
	staff = StaffSystem.new(layout, state, cash)
	# Walk upgrades and perks add speed (and some only while carrying).
	hero = HeroMotion.new(layout.player_start, Data.tuning.player, func() -> float: return Perks.boost_here(state, "walk") * (Perks.boost_here(state, "walkLoaded") if not hero_carry.stack.is_empty() else 1.0))
	hero_carry = Carrier.new(func() -> Vector2: return hero.position, func() -> int: return int(Data.tuning.supplies.carryBase + Economy.level_step(Data.upgrades.kinds.carry, state.level("player.carry")) + Perks.here(state, "carry")))
	supplies = Supplies.new(state, layout, traffic.all, fx, func(c: Carrier) -> void:
		if c == hero_carry:
			flag("supplied"))
	Car.rules = RoadRules.new(func() -> Array[Car]: return pool.active, _people, func(p: Vector2) -> String: return Data.road_lane_at(layout, p), func() -> Variant: return hero.position)
	_rand = rand
	goals_open = TownGoals.all_done(state)
	ads = Ads.new(func() -> float: return state.play_seconds)
	ads.told = func(what: String, how: String) -> void: stats.event("ad_" + how, {"ad_for": what, "town": state.current_town})
	ads.skips = func() -> bool: return state.store.noAds
	purchases = Purchases.new(state, _say_bought, func(event: String, data: Dictionary) -> void: stats.event(event, data))
	jobs = JobBoard.new(Data.jobs.jobs, Data.jobs.tuning, rand)
	_last_cash = state.cash
	pads = PadSystem.new(layout, Data.tuning.pads, state, fx, _on_built, _on_started, func(id: String) -> bool: return not _slice_only or SLICE_PADS.has(id))
	upgrades = UpgradeSystem.new(layout, state, fx, _on_upgrade)
	boosts = Boosts.new(state, traffic.arrivals, supplies, pads)
	# Mabel's gift: double-speed washing (the ad boost's) while it lasts.
	story = Story.new(Data.town_id, Data.story, state, traffic.arrivals, flag, func(seconds: float) -> void:
		state.boost_seconds = maxf(state.boost_seconds, seconds)
		save_asked = true,
		func() -> void: map_asked = true,
		func() -> bool: return jobs.active() != null)
	suggestions = Suggestions.new(state)
	traffic.till.on_angry = suggestions.lost_customer
	for id in state.unlocked:
		_add_built(id, false)
	# Builds the free first bay before the first frame.
	pads.update(0.0, hero.position)
	_refit()
	# A new game opens on a muddy car in the first bay, ready to wash.
	if not state.has_flag("washed"):
		traffic.arrivals.park_first_car()


## Everyone on foot: cars wait for people in front of them.
func _people() -> Array[Vector2]:
	var out: Array[Vector2] = [hero.position]
	out.append_array(staff.positions())
	out.append_array(traffic.mart.positions())
	out.append_array(drivers.positions())
	out.append_array(strollers.positions())
	return out


## A driver's walk to the vending machine and back: round what's built and round the cars.
func _driver_path(from: Vector2, to: Vector2) -> Array[Vector2]:
	var solid: Array[Rect2] = []
	solid.append_array(solids)
	solid.append_array(_fixed)
	solid.append_array(car_rects)
	return NavGrid.new(walkable, solid, DRIVER_NAV_RADIUS).find_path(from, to)


## One frame. `move`: the joystick (length 0..1; screen right = +x, screen down = +z).
func step(dt: float, move: Vector2) -> void:
	Car.tick += 1
	clock += dt
	state.play_seconds += dt
	car_rects.clear()
	for car in pool.active:
		if car.visible and car.state != Car.ANGRY:
			car_rects.append(car.footprint())
	var blocking: Array[Rect2] = []
	blocking.append_array(solids)
	blocking.append_array(_fixed)
	blocking.append_array(car_rects)
	blocking.append_array(job_solids())
	if _decor_seen != Perks.changes:
		_decor_seen = Perks.changes
		_place_decor()
	blocking.append_array(decor_solids)
	hero.update(dt, move, blocking, walkable)
	pads.update(dt, hero.position)
	upgrades.update(hero.position)
	staff.update(dt, traffic.all(), supplies, solids, func(s: Station) -> bool: return Geo.inside(hero.position, s.zone), traffic.valet_call(), car_rects)
	var carriers: Array = [hero_carry]
	carriers.append_array(staff.carriers())
	supplies.update(dt, carriers)
	hero_carry.update(dt)
	# Washing a car, or working at a rush job (polishing the VIP car).
	hero.scrubbing = traffic.update(dt, _work, supplies)
	passing.update(dt, strollers.positions())
	strollers.update(dt, car_rects)
	if cash.update(hero.position, true):
		flag("collected")
	_update_jobs(dt)
	hero.scrubbing = hero.scrubbing or (jobs.active() != null and jobs.active().working)
	hint = _guide(dt)
	state.boost_seconds = maxf(0.0, state.boost_seconds - dt)
	traffic.boost = Data.ads.speedBoost.multiplier if state.boost_seconds > 0.0 else 1.0
	story.update(dt)
	_date_timer -= dt
	if _date_timer <= 0.0:
		_date_timer = DATE_CHECK_SECONDS
		_today = Daily.local_date(WallClock.now_ms())
		# A new day: fresh missions.
		if Daily.roll_day(state, _today):
			save_asked = true
		Wardrobe.roll_featured(state, _today)
	boosts.update(dt)
	_wear_loadout_here()
	_update_day_car()
	_update_town(dt)
	_build_timer -= dt
	if _build_timer <= 0.0:
		_build_timer = 0.5
		_finish_builds()
	_rate_timer += dt
	if _rate_timer >= 5.0:
		_rate_timer = 0.0
		state.auto_rate = income.per_minute(clock)
	if not state.towns.is_empty():
		_earn_in_background(dt)
	var key := _area_key()
	if key != _offered_key:
		_refit()
	slice_done = _slice_only and SLICE_PADS.all(func(id: String) -> bool: return state.unlocked.has(id))


## The town's longer goals (src/core/town.ts): the contracts board and the town goals; and the hero's rank
## (src/core/hero.ts).
func _update_town(dt: float) -> void:
	if board_spot == null and state.unlocked.has("board") and layout.pads.has("board"):
		board_spot = layout.pads.board + Vector2(0.0, BOARD_SPOT_Z)
	on_board = board_spot != null and absf(hero.position.x - board_spot.x) < BOARD_SPOT_RADIUS and absf(hero.position.y - board_spot.y) < BOARD_SPOT_RADIUS
	_town_timer -= dt
	if _town_timer <= 0.0:
		_town_timer = TOWN_CHECK_SECONDS
		if Contracts.refresh_board(state, WallClock.now_ms(), _rand):
			save_asked = true
		var reached := TownGoals.check_goals(state)
		if not reached.is_empty():
			toasts.append("🏁 Town goal reached! ⭐ +1 · its gems are in 🏁")
			save_asked = true
		if not goals_open and TownGoals.all_done(state):
			goals_open = true
			for pad in Data.pads:
				if pad.get("afterGoals", false):
					toasts.append("🏁 Every town goal reached! %s is up for sale" % pad.name)
	# Today's calendar gift pops up as a session opens (once the welcome-back card is closed), never mid-play.
	if not _calendar_checked and clock > 2.0 and not panel_open and _today != "":
		_calendar_checked = true
		calendar_offer = Daily.calendar_ready(state, _today) and not Guide.tutorial_active(state)
	_calm = 0.0 if _something_open() or on_board else _calm + dt
	var suggestion := suggestions.update(dt, hero_carry.full(), not _something_open() and (_starter_offered or not Wardrobe.starter_due(state)), _today)
	if not suggestion.is_empty():
		nudge = suggestion
	_earn_timer -= dt
	if _earn_timer <= 0.0:
		_earn_timer = EARN_CHECK_SECONDS
		check_earned()
		if not _starter_offered and Wardrobe.starter_offer_due(state, Guide.tutorial_active(state), _calm, clock):
			_starter_offered = true
			starter_offer = Wardrobe.STARTER_PICKS.duplicate()
			stats.event("starter_offered", {"town": state.current_town})
	_rank_timer -= dt
	if _rank_timer <= 0.0:
		_rank_timer = RANK_CHECK_SECONDS
		Career.record_net_worth(state, Career.net_worth(state))
		var fresh := Career.uncelebrated_ranks(state)
		if not fresh.is_empty():
			# A player who was already past several ranks (an old save) gets one card, for the highest.
			for rank in fresh:
				flag(Career.rank_flag(rank))
			var top: Dictionary = fresh.back()
			var beat := {
				"shout": "Woohoo!",
				"icon": top.icon,
				"headline": "You’re %s %s now!" % ["an" if "aeiou".contains(top.name.substr(0, 1).to_lower()) else "a", top.name],
				"body": "Everything you own is worth %s. Not bad for a sponge and a bucket!" % Economy.format_cash(top.netWorth),
				"button": "Let’s go!",
			}
			if top.get("perk") != null:
				beat.body += " New perk! " + top.perk
			story.news.append({"beat": beat, "close": null})
			fx.sound("vip")


## A card, panel or offer is on screen (rush jobs wait meanwhile).
func _something_open() -> bool:
	return panel_open or not story.news.is_empty() or not starter_offer.is_empty() or calendar_offer


## The player picked their free starter item (one of `starter_offer`).
func pick_starter(id: String) -> void:
	if Wardrobe.pick_starter(state, id):
		stats.event("starter_picked", {"item_id": id, "town": state.current_town})
		fx.sound("reward")
		save_asked = true
	starter_offer = []


## Puts down everything on the hero's back: it goes back on the shelf, as far as there's room.
func put_down() -> void:
	var gone := hero_carry.clear()
	if gone.is_empty():
		return
	for item in gone:
		supplies.put_back(item)
	fx.burst("smoke", Vector3(hero.position.x, 1.3, hero.position.y), 8, 1.6, 0.5)
	fx.sound("drop")


## Hands over what's newly earned for the shop (a town finished, a rank, a ribbon, a whole set), with a cheer.
func check_earned() -> void:
	var got := Wardrobe.collect_earned(state)
	if got.items.is_empty():
		return
	for item: Dictionary in got.items:
		if not got.sets.any(func(s: Dictionary) -> bool: return s.reward == item.id):
			toasts.append("🏅 " + Words.t("earnedItem", {"name": item.name}))
	for s: Dictionary in got.sets:
		toasts.append("📖 " + Words.t("setDone", {"set": s.name, "title": s.title}))
	fx.sound("reward")
	save_asked = true


## Arriving in a town: its loadout goes on by itself, if one is set to.
func _wear_loadout_here() -> void:
	if _auto_checked or clock <= AUTO_LOADOUT_SECONDS:
		return
	_auto_checked = true
	var i := Wardrobe.auto_loadout(state, state.current_town)
	if i >= 0 and not Wardrobe.loadout_worn(state, i) and Wardrobe.wear_loadout(state, i):
		toasts.append("👕 " + Words.t("loadoutOn", {"name": state.wardrobe.loadouts[i].name}))
		stats.event("loadout_worn", {"town": state.current_town, "auto": 1})
		save_asked = true


## The ground this town's decorations take (half-widths across x and z, as an upright box once turned).
func _place_decor() -> void:
	decor_solids.clear()
	for def: Dictionary in Wardrobe.town_decor(state, state.current_town):
		if not def.has("solid"):
			continue
		var c := absf(cos(def.get("rot", 0.0)))
		var s := absf(sin(def.get("rot", 0.0)))
		var half := Vector2(c * def.solid[0] + s * def.solid[1], s * def.solid[0] + c * def.solid[1])
		decor_solids.append(Geo.rect(def.x - half.x, def.x + half.x, def.z - half.y, def.z + half.y))


## The shop is open for business (from the fuel attendant's pad), and has something new today that the gems
## would buy (its button's dot).
func shop_open() -> bool:
	return Guide.side_button_open(state, "shop")


func shop_dot() -> bool:
	return shop_open() and state.wardrobe.seen != _today and Wardrobe.featured_affordable(state, _today)


## The player opened the shop: today's things are picked, and seen.
func enter_shop() -> void:
	Wardrobe.roll_featured(state, _today)
	state.wardrobe.seen = _today


## The player's local date ("" until the first check, a frame in).
func today() -> String:
	return _today


## Counts something towards today's missions (src/core/meta.ts progress); a toast once one's done, from when the
## missions button is out (the Mini-Mart).
func count_mission(kind: String, amount := 1.0) -> void:
	if Daily.add_progress(state, kind, amount).is_empty() or state.daily.missions.is_empty() or not Guide.side_button_open(state, "missions"):
		return
	toasts.append("✅ Mission done! Claim it in 📋")
	fx.sound("mission")


## Claims today's calendar gift (day 7's chest brings the weekly gift from the shop too). Returns the gems.
func claim_calendar() -> int:
	calendar_offer = false
	var calendar: Array = Data.daily.calendar
	var chest: bool = calendar[int(state.daily.loginDay) % calendar.size()].get("chest", false)
	var gems := Daily.claim_calendar(state, _today)
	if gems > 0:
		fx.sound("reward")
		var gift := Wardrobe.claim_gift(state) if chest else {}
		if not gift.is_empty():
			toasts.append("🎁 Weekly gift: %s!" % gift.name)
		save_asked = true
	return gems


## Claims a finished daily mission's gems.
func claim_mission(i: int) -> int:
	var gems := Daily.claim_mission(state, i)
	if gems > 0:
		fx.sound("reward")
		save_asked = true
	return gems


## Claims a finished contract on the board (the hero's at it), twice over for the day's ad. Returns {"cash", "gems"}.
func claim_contract(i: int, doubled := false) -> Dictionary:
	var reward := Contracts.claim_contract(state, i, WallClock.now_ms(), doubled, _today)
	if reward.cash > 0 or reward.gems > 0:
		fx.sound("reward")
		save_asked = true
	return reward


## The Car of the Day (src/core/meta.ts): once a day, a minute into a session, after the tutorial, a special car that
## pays ten times the best regular car on the lot.
func _update_day_car() -> void:
	var rules: Dictionary = Data.daily.carOfDay
	if state.daily.get("carOfDayDate", "") == _today or Guide.tutorial_active(state) or clock < rules.afterSeconds:
		return
	var day := Daily.car_of_day(_today)
	var def := day.duplicate()
	def.id = "day:" + day.id
	def.unlockedBy = null
	def.dirt = "muddy"
	def.basePay = 0
	def.payMultiplier = rules.payMultiplier
	def.patience = rules.patience
	def.special = true
	if not traffic.arrivals.add_special(def, rules.patience):
		return
	state.daily.carOfDayDate = _today
	toasts.append("🌟 Car of the Day: %s! Pays 10×" % day.name)
	save_asked = true


## What's solid of a rush job now (a parked VIP car), for the hero to walk round.
func job_solids() -> Array[Rect2]:
	var job := jobs.active()
	if job == null:
		return []
	var f := JobBoard.footprint(job.def, job.from)
	return [] if f.size == Vector2.ZERO else [f]


## The way round from one place to another, as a job's time allows for (src/core/jobs.ts `path`): a walking grid of
## the town as it is, made again every 20 s or when the walkable area grows.
func job_path(from: Vector2, to: Vector2) -> Array[Vector2]:
	if _job_nav == null or clock - _job_nav_at > JOB_NAV_SECONDS or _job_nav_area != walkable:
		var solid: Array[Rect2] = []
		solid.append_array(solids)
		solid.append_array(_fixed)
		_job_nav = NavGrid.new(walkable, solid, JOB_NAV_RADIUS)
		_job_nav_at = clock
		_job_nav_area = walkable
	return _job_nav.find_path(from, to)


## Rush jobs, one frame (src/core/jobs.ts): what the town tells the board, and paying out what's done.
func _update_jobs(dt: float) -> void:
	var rise := state.cash - _last_cash
	if rise > 0.0:
		_earned.append(Vector2(clock, rise))
	_taken_ok = false
	var w := walkable
	var ctx := {
		"town": "carWash",
		"hero": hero.position,
		"hero_speed": hero.top_speed(),
		"income_per_minute": _income_per_minute(),
		"next": {} if pads.current.is_empty() else {"cost": float(pads.current.cost), "owed": maxf(0.0, pads.owed() - state.cash)},
		"built": func(id: String) -> bool: return state.unlocked.has(id),
		"spots": layout.job_spots,
		"reachable": func(p: Vector2) -> bool:
			return p.x > w.position.x + JOB_REACH_MARGIN and p.x < w.end.x - JOB_REACH_MARGIN and p.y > w.position.y + JOB_REACH_MARGIN and p.y < w.end.y - JOB_REACH_MARGIN,
		"done": int(state.counts.get("jobs", 0)),
		# Not in the tutorial; and everything waits while a panel's open (an upgrade pad's, a card).
		"allowed": not Guide.tutorial_active(state),
		"paused": _something_open() or upgrades.standing_on != "",
		"blocked": false,
		"free": _job_spot_free,
		"walk": _walk_length,
	}
	for e in jobs.update(dt, ctx):
		var job: JobBoard.Job = e.job
		var above := Vector3(hero.position.x, 3.2, hero.position.y)
		match e.kind:
			"offered":
				# The Velvet Violet suit gives more time, the Party Hat more pay.
				var time := Perks.boost_here(state, "rushTime")
				job.limit *= time
				job.left *= time
				job.pay = roundf(job.pay * Perks.boost_here(state, "rushPay"))
				fx.sound("sparkle")
				# Something solid put down where the hero stands (a car): they step out of its way.
				for r in job_solids():
					var solid: Array[Rect2] = []
					solid.append_array(solids)
					solid.append_array(_fixed)
					hero.position = Geo.step_out_of(hero.position, Data.tuning.player.radius, r, solid, layout.walk)
				if job.golden:
					fx.floater("🌟 Golden job! Triple pay", above, "tip")
				# The first job of all: the mentor says what it's about (the scene shows `job_intro`).
				if not state.flags.has("jobIntro"):
					state.flags.append("jobIntro")
					job_intro = int(state.counts.get("jobs", 0)) == 0
			"picked":
				fx.burst("sparkle", Vector3(e.at.x, 0.6, e.at.y), 8, 2.0, 0.3)
				fx.sound("pick")
			"reached":
				fx.sound("pop")
			"overtime":
				fx.floater("⏱ Extra time!", above, "star")
				fx.sound("whoosh")
			"done":
				state.cash += e.pay
				count_mission("earn", e.pay)
				count_mission("jobs")
				state.counts["jobs"] = int(state.counts.get("jobs", 0)) + 1
				state.counts["jobStreak"] = maxi(int(state.counts.get("jobStreak", 0)), jobs.streak)
				var streak_text := "  🔥Streak ×%s" % str(job.multiplier) if jobs.streak > 1 else ""
				fx.floater("%s Job done! +%s%s" % ["🌟" if job.golden else "⚡", Economy.format_cash(e.pay), streak_text], above, "tip")
				fx.burst("confetti", Vector3(hero.position.x, 2.2, hero.position.y), 60 if job.golden else 36, 5.0, 1.0)
				fx.sound("reward")
				jobs_paid += e.pay
				save_asked = true
				# A golden one: have its pay again? (Not for someone new to the game, and not too often.)
				if job.golden and state.play_seconds >= Data.jobs.tuning.doubleAfter and state.play_seconds - _doubled_at >= Data.jobs.tuning.doubleGap:
					_doubled_at = state.play_seconds
					_double_in = DOUBLE_DELAY
					_double_pay = e.pay
			"expired":
				fx.floater("⌛ Job missed", above, "star")
	if _double_in > 0.0:
		_double_in -= dt
		if _double_in <= 0.0:
			double_offer = _double_pay
	# (Job pay is counted in the cash now, so it's never taken for earnings.)
	_last_cash = state.cash


## The golden job's pay again (src/core/jobs.ts `offerDouble`).
func double_job(pay: float) -> void:
	state.cash += pay
	# (Not earnings, as above.)
	_last_cash += pay
	jobs_paid += pay
	count_mission("earn", pay)
	fx.floater("🌟 %s +%s" % [Words.t("jobDoubled"), Economy.format_cash(pay)], Vector3(hero.position.x, 3.2, hero.position.y), "tip")
	fx.burst("confetti", Vector3(hero.position.x, 2.2, hero.position.y), 44, 5.0, 1.0)
	fx.sound("reward")
	save_asked = true


## What the crew earned while away, `cash`, again for an ad.
func double_offline(cash: float) -> void:
	state.cash += cash * (Data.ads.offline.multiplier - 1)
	fx.sound("coins")
	save_asked = true


## The shop's gems for an ad, a few times a day.
func claim_ad_gems() -> void:
	var gems := Wardrobe.claim_ad_gems(state, _today)
	if gems > 0:
		fx.sound("reward")
		toasts.append("💎 " + Words.t("adGems", {"gems": gems}))
		save_asked = true


## What the hero's businesses earn a minute, all told: the staff's steady takings (and the other towns'), or what came
## in lately by hand too, whichever's more (job pay left out).
func _income_per_minute() -> float:
	var steady := state.auto_rate + Offline.background_income(state) * 60.0
	while not _earned.is_empty() and _earned[0].x < clock - JOB_EARN_WINDOW:
		_earned.pop_front()
	var sum := 0.0
	for e in _earned:
		sum += e.y
	var measured := sum * 60.0 / maxf(30.0, minf(clock, JOB_EARN_WINDOW))
	return maxf(steady, measured)


## A spot clear of everything solid and every pad (stepping on one to pick something up would buy it), with room.
func _job_spot_free(p: Vector2) -> bool:
	if not _taken_ok:
		_taken_ok = true
		_taken.clear()
		_taken.append_array(solids)
		_taken.append_array(_fixed)
		var pad_r: float = Data.tuning.pads.radius
		for id in layout.pads:
			if not state.unlocked.has(id):
				var at: Vector2 = layout.pads[id]
				_taken.append(Geo.rect(at.x - pad_r, at.x + pad_r, at.y - pad_r, at.y + pad_r))
		var up_r: float = Data.tuning.pads.upgradeRadius
		for at: Vector2 in layout.upgrade_pads.values():
			_taken.append(Geo.rect(at.x - up_r, at.x + up_r, at.y - up_r, at.y + up_r))
	for r in _taken:
		if not (p.x < r.position.x - 0.45 or p.x > r.end.x + 0.45 or p.y < r.position.y - 0.45 or p.y > r.end.y + 0.45):
			return false
	return true


## How far it really is to walk from one place to another (round buildings).
func _walk_length(from: Vector2, to: Vector2) -> float:
	var length := 0.0
	var at := from
	for p in job_path(from, to):
		length += at.distance_to(p)
		at = p
	return length


## A word about a purchase, with a fanfare if it's good news.
func _say_bought(words: String, good: bool) -> void:
	toasts.append(words)
	if good:
		fx.sound("reward")


## Records a one-off milestone ("washed", "collected"...).
func flag(name: String) -> void:
	if not state.flags.has(name):
		state.flags.append(name)
		save_asked = true
		stats.progress({"washed": "first_wash", "collected": "first_cash"}.get(name, ""))


## Who is working each station this frame: the player, staff, or both (the faster counts).
func _work(station: Station) -> Dictionary:
	var by_staff := staff.rate_for(station)
	# The hero works by hand, faster in some outfits and hats.
	var by_player := Perks.boost_here(state, "handWork") if Geo.inside(hero.position, station.zone) else 0.0
	return {"rate": maxf(by_staff, by_player), "by_player": by_player > 0.0 and by_player >= by_staff}


func _on_paid(paid: Dictionary) -> void:
	# The town's counts and contracts (src/core/town.ts): vending sales (no car) don't count.
	var car: Car = paid.car
	if car != null:
		var tasks := Contracts.tasks_for(car.def.id, car.served, car.stages)
		if tasks.has("combo"):
			state.counts["combo"] = int(state.counts.get("combo", 0)) + 1
		if tasks.has("wash"):
			state.counts["carWashes"] = int(state.counts.get("carWashes", 0)) + 1
		var finished := false
		for task in tasks:
			if not Contracts.count_task(state, task, WallClock.now_ms()).is_empty():
				finished = true
		if finished:
			toasts.append("📋 Contract done! Claim it at the contracts board")
			fx.sound("mission")
	# Today's missions (src/core/meta.ts onPaid).
	count_mission("earn", paid.amount)
	if car == null:
		if paid.get("snack", false):
			count_mission("snack")
	else:
		if car.served.has("fuel"):
			count_mission("fuel")
		if car.served.has("snack"):
			count_mission("snack")
		if car.served.size() > 1:
			count_mission("combo")
		if car.served.has("wash"):
			count_mission("wash")
			if not paid.automated:
				count_mission("handWash")
			if paid.tip > 0.0:
				count_mission("tips")
			if car.vip:
				count_mission("vip")
			if car.def.id == "monster":
				count_mission("monster")
			if car.stages.any(func(st: Dictionary) -> bool: return st.id == "detail"):
				count_mission("detail")
	var kind := "snack" if paid.get("snack", false) else "bonus" if paid.bonus else "staff" if paid.automated else "hand"
	takings[kind] = takings.get(kind, 0.0) + paid.amount
	# The town's steady staff takings: what it earns while the hero is away (one-offs left out).
	if paid.automated and not paid.bonus:
		income.add(clock, paid.amount)
	if paid.automated:
		paid_by_staff += 1
	else:
		paid_by_hand += 1
	if not paid.automated or paid.bonus:
		flag("washed")


func _on_built(id: String) -> void:
	_add_built(id, true)
	stats.progress(Stats.pad_step(state.current_town, id, Data.pad_by_id(id).get("effects", {})))
	_refit()
	# The truck to the next town. (That town isn't in this version yet: the web game's end of content.)
	if Data.pad_by_id(id).get("effects", {}).has("travel"):
		flag("ended")
		content_ended = true
	save_asked = true


## An upgrade was bought.
func _on_upgrade() -> void:
	flag("upgraded")
	count_mission("upgrade")
	save_asked = true


## What the walkable ground and the camera's area depend on: the pads on offer and being built.
func _area_key() -> String:
	return "%s,%d,%s" % [pads.footprint(), upgrades.shown.size(), ",".join(state.building.keys())]


## A paid-for pad's building went up (it opens when its timer runs out).
func _on_started(_id: String) -> void:
	_refit()
	save_asked = true


## The towns the hero isn't in keep earning while he plays, in whole dollars so the cash counter doesn't twitch.
func _earn_in_background(dt: float) -> void:
	_owed += Offline.background_income(state) * dt
	if _owed >= 1.0:
		var whole := floorf(_owed)
		state.cash += whole
		_owed -= whole


func _add_built(id: String, animate: bool) -> void:
	var at: Variant = layout.build_at.get(id, layout.pads.get(id))
	if at != null:
		for s in SOLID.get(id, []):
			var dx: float = s[2] if s.size() > 2 else 0.0
			var dz: float = s[3] if s.size() > 3 else 0.0
			solids.append(Geo.rect(at.x + dx - s[0], at.x + dx + s[0], at.y + dz - s[1], at.y + dz + s[1]))
	traffic.add_station(id)
	staff.hire(id)
	if id == "vending":
		drivers.ready = true
	built_queue.append({"id": id, "animate": animate})


## Buildings whose construction finished (also while the game was closed) open now.
func _finish_builds() -> void:
	var now := WallClock.now_ms()
	for id in state.building.keys():
		if state.building[id].endsAt <= now:
			state.building.erase(id)
			pads.finish_construction(id)


## What the hand points at this frame: the tutorial, then help with what's holding things up.
func _guide(dt: float) -> Dictionary:
	var first: Car = traffic.bays[0].customer if not traffic.bays.is_empty() else null
	var per_item: float = Data.tuning.stations.usesPerItem
	# The station lowest on its supply, if it's nearly out (an empty one stops its cars).
	var low: Station = null
	var lowest := INF
	for s in traffic.all():
		if s.supply == "":
			continue
		var stock: float = state.supplies.get(s.id + "." + s.supply, 0.0)
		if stock <= per_item and stock < lowest:
			low = s
			lowest = stock
	# A car waiting in a bay with nobody washing it (the work that pays for the next build).
	var next_car: Variant = null
	for b in traffic.bays:
		if b.customer != null and b.customer.state == Car.WAITING and staff.rate_for(b) == 0.0:
			next_car = b.customer.position
			break
	var pump_car: Car = traffic.forecourt.pumps[0].customer if not traffic.forecourt.pumps.is_empty() else null
	if pump_car != null and pump_car.manual and pump_car.served.has("fuel"):
		flag("fueled")
	var upgrade_at: Variant = layout.upgrade_pads.get("bay1")
	var upgrade_cost := UpgradeSystem.cost_of("bay1.speed", int(state.level("bay1.speed")))
	# Shown while the next pad is at least four upgrades away: the first builds aren't held up by it.
	var saving := pads.current.is_empty() or pads.owed() >= 4.0 * upgrade_cost
	var upgrade := state.unlocked.has("bay2") and upgrade_at != null and saving and state.cash >= upgrade_cost
	var pile := cash.fullest_pile()
	var view := {
		"first_car": first.position if first != null and (first.state == Car.WAITING or first.state == Car.ENTERING) else null,
		"pile": pile.get("at"),
		"pile_cash": pile.get("cash", 0.0),
		"pile_cap": cash.pile_cap(),
		"pad": {} if pads.current.is_empty() else {"at": pads.at, "owed": pads.owed()},
		"shelf": layout.pads.get("soap") if state.unlocked.has("soap") else null,
		"low_station": low.at if low != null else null,
		"carrying": low != null and hero_carry.count(low.supply) > 0,
		"low_on_soap": low != null and low.supply == "soap",
		"waiting": _kept(dt),
		"fuel_car": pump_car.position if pump_car != null and pump_car.state == Car.WAITING else null,
		"next_car": next_car,
		"upgrade": upgrade_at if upgrade else null,
	}
	return Guide.guide_target(state, view) if Guide.tutorial_active(state) else Guide.help_target(state, view)


## The station where someone's been kept waiting longest with nobody to serve them (over WAIT_SECONDS), or {}.
func _kept(dt: float) -> Dictionary:
	var worst: Station = null
	for s in traffic.all():
		var someone: bool = s.serving if s is Mart.Counter else s.customer != null and s.customer.state == Car.WAITING
		if not someone or staff.rate_for(s) > 0.0:
			_waits.erase(s)
			continue
		_waits[s] = _waits.get(s, 0.0) + dt
		if _waits[s] >= WAIT_SECONDS and (worst == null or _waits[s] > _waits[worst]):
			worst = s
	if worst == null:
		return {}
	return {"at": worst.side if worst.side != null else worst.at, "kind": worst.kind}


## Works out again where the player may walk and the camera may look: everything built or being built, plus the pad
## on offer.
func _refit() -> void:
	_offered_key = _area_key()
	var area := layout.camera_base
	for id in state.unlocked:
		var at: Variant = layout.pads.get(id)
		if at != null:
			area = area.merge(Geo.rect(at.x - 1.5, at.x + 1.5, at.y - 1.5, at.y + 1.5))
		if layout.areas.has(id):
			area = area.merge(layout.areas[id])
	for id in state.building:
		var site: Dictionary = layout.sites.get(id, {})
		if not site.is_empty():
			area = area.merge(Geo.rect(site.x - site.width / 2, site.x + site.width / 2, site.z - site.depth / 2, site.z + site.depth / 2))
	for v in layout.views:
		if state.unlocked.has(v.after):
			area = area.merge(v.rect)
	if not pads.current.is_empty():
		area = area.merge(pads.footprint())
	for f in upgrades.footprints():
		area = area.merge(f)
	var m := CAMERA_MARGIN
	camera_area = Geo.rect(area.position.x - m, area.end.x + m, area.position.y - CAMERA_BACK_MARGIN, area.end.y + m)
	walkable = area.intersection(layout.walk)
