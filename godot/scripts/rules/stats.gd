class_name Stats
## What the game tells the analytics, as the web game tells its platform (src/systems/progress.ts, `trackEvent`): the
## steps a player reaches, each once, and what they do in the shop and with ads. The same names, so the two can be
## compared step by step. What sends them is the `backend`: nothing until one's put in.


class Backend:
	extends RefCounted

	func send(_event: String, _data: Dictionary) -> void:
		pass


## Keeps what's sent, for tests.
class Kept:
	extends Backend
	## [event, data] each.
	var sent := []

	func send(event: String, data: Dictionary) -> void:
		sent.append([event, data])


## In the order a player reaches them.
const PROGRESS_STEPS := ["first_wash", "first_cash", "first_build", "first_helper", "mini_mart", "town_willowbrook", "town_starlight", "town_skyport", "game_finished"]
## The first town's pads that mark a step.
const ROADSIDE_PADS := {"register": "first_build", "washer": "first_helper", "mart": "mini_mart"}

var backend := Backend.new()


func event(name: String, data := {}) -> void:
	backend.send(name, data)


## A step, as it first happens ("" for none).
func progress(step: String) -> void:
	if step != "":
		event("progression_completed", {"step_id": step, "step_index": PROGRESS_STEPS.find(step) + 1, "game_version": ProjectSettings.get_setting("application/config/version", "")})


## The step a newly built pad marks, if any: one of the first town's, the land for the next town, or the end.
static func pad_step(town: String, pad: String, effects: Dictionary) -> String:
	if effects.get("endOfContent", false):
		return "game_finished"
	if effects.get("travel", "") != "":
		var next := "town_" + String(effects.travel)
		return next if PROGRESS_STEPS.has(next) else ""
	return ROADSIDE_PADS.get(pad, "") if town == "roadside" else ""
