class_name WallClock
## The date and time, in whole milliseconds since 1970 (the web game's Date.now()): building timers, offline earnings,
## the day's missions. The tests and the bench set `fake` and move it on with the game clock, as the web game's
## play-test bot runs on Playwright's fake clock, so a building that takes 30 minutes takes 30 minutes of play.

## The time to give instead of the real one (ms), or -1 for the real one.
static var fake := -1.0


static func now_ms() -> float:
	return fake if fake >= 0.0 else floorf(Time.get_unix_time_from_system() * 1000.0)
