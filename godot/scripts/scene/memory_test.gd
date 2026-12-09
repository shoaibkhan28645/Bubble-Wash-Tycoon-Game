class_name MemoryTest
extends RefCounted
## A test for finding what fills a phone's memory until the game is closed: while the game plays itself, each part
## switches one thing off for a while and notes how much memory was taken meanwhile (read by a MemoryProbe at each
## part's start and end). A part where the memory stops growing points at what's leaking. Started from the settings
## panel; its findings go to the log.

const PART_SECONDS := 10.0
## Each part: [what's off, in the log's words; the switch the scene reads].
const PARTS := [
	["nothing", ""],
	["people's animation", "people"],
	["car paint changes", "paint"],
	["sparks and bubbles", "particles"],
	["words and marks on screen", "overlay"],
	["sounds and music", "sounds"],
	["cars", "cars"],
	["shadows", "shadows"],
	["smoothing", "smoothing"],
	["the lower resolution (drawn full size)", "scaling"],
	["the whole 3D picture", "world"],
	["nothing", ""],
]

var part := 0
var _left := PART_SECONDS
var _probe: MemoryProbe
## The reading asked for at each part's start (and the last one's end), and those in so far.
var _marks: Array[int] = []
var _readings: Array[Dictionary] = []
## Parts written to the log.
var _told := 0


func _init(probe: MemoryProbe) -> void:
	_probe = probe
	_marks.append(probe.ask())


## Every part has run (everything is back on).
func done() -> bool:
	return part >= PARTS.size()


## Every part's line is in the log.
func finished() -> bool:
	return done() and _told >= PARTS.size()


## Whether `what` (a switch's name) is off right now.
func off(what: String) -> bool:
	return not done() and PARTS[part][1] == what


## The line on screen while it runs.
func status() -> String:
	if done():
		return "Memory test done: Settings, Copy the last log"
	return "Memory test %d of %d: %s off, %ds" % [part + 1, PARTS.size(), PARTS[part][0], ceili(_left)]


## The first reading, once it's in (for the log: which figures this phone gives).
func first() -> Dictionary:
	return _readings[0] if not _readings.is_empty() else {}


## Moves the test on by `dt`. Returns a part's line for the log once the reading at its end is in (otherwise "").
func tick(dt: float) -> String:
	var latest := _probe.latest
	while _readings.size() < _marks.size() and latest.get("number", 0) >= _marks[_readings.size()]:
		_readings.append(latest)
	if not done():
		_left -= dt
		if _left <= 0.0:
			part += 1
			_left = PART_SECONDS
			_marks.append(_probe.ask())
	if _told < _readings.size() - 1:
		var a := _readings[_told]
		var b := _readings[_told + 1]
		_told += 1
		return "memory test %d/%d, %s off: app %s MB, pss %s MB, graphics %s MB, all apps' graphics %s MB, phone free %s MB" % [
			_told, PARTS.size(), PARTS[_told - 1][0], _change(a, b, "app"), _change(a, b, "pss"), _change(a, b, "graphics"),
			_change(a, b, "kgsl"), _change(a, b, "free")]
	return ""


static func _change(a: Dictionary, b: Dictionary, key: String) -> String:
	var from: float = a.get(key, -1.0)
	var to: float = b.get(key, -1.0)
	if from < 0.0 or to < 0.0:
		return "?"
	return "%+.0f (to %.0f)" % [to - from, to]
