class_name GameState
extends RefCounted
## The single source of truth for progress: only ids, levels and counts (the web game's src/core/gameState.ts,
## the parts the Roadside slice uses). Positions and other moment-to-moment state belong to the systems.

var cash := 0.0
var gems := 0.0
var current_town := "roadside"
## Ids of built unlock pads, in build order.
var unlocked: Array = []
## Upgrade levels by id, e.g. "bay1.speed": 3.
var levels: Dictionary = {}
## Cash already paid into unlock pads that aren't finished yet, by pad id.
var pad_paid: Dictionary = {}
## Paid-for pads still being built, by pad id: {"endsAt": ms, "halved": bool}.
var building: Dictionary = {}
## Uncollected cash in each pile, by pile id.
var piles: Dictionary = {}
## Star rating, 1-5 (sets how often cars arrive).
var stars: float = Data.tuning.stars.start
## Automated income per minute, measured in play (drives offline earnings).
var auto_rate := 0.0
## One-off milestones reached (the tutorial's steps: "washed", "collected"...).
var flags: Array = []
var play_seconds := 0.0
## Seconds left of double-speed washing (the ad boost).
var boost_seconds := 0.0
## Running counts (jobs done, cars washed...), by name.
var counts: Dictionary = {}


func level(key: String) -> float:
	return levels.get(key, 0.0)


func has_flag(name: String) -> bool:
	return flags.has(name)
