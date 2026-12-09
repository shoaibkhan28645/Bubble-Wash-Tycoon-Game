class_name PhoneTest
extends RefCounted
## A test for finding what slows a phone down (and what fills its memory): while the game plays itself, each part
## changes one thing for a while (hard shadows or none, the rules on their own thread, no smoothing, a lower resolution,
## no cars, no people, no words on screen, no sparks, no 3D at all) and notes how fast the game ran meanwhile, where the time went, and how
## much memory was taken (read by a MemoryProbe at each part's start and end). Started from the settings panel; its
## findings go to the log.

const PART_SECONDS := 10.0
## Seconds at a part's start left out of its speed (the picture's buffers are made again as it changes).
const SETTLE := 1.5
## Each part: [what's changed, in the log's words; the switch the scene reads (what's off)].
const PARTS := [
	["as it is", ""],
	["hard shadows", "soft shadows"],
	["no shadows", "shadows"],
	["rules on their own thread", "rules on the main thread"],
	["no smoothing", "smoothing"],
	["lower resolution (1 pixel a point)", "resolution"],
	["no cars", "cars"],
	["no people", "people"],
	["no words or marks on screen", "overlay"],
	["no sparks or bubbles", "particles"],
	["no 3D at all", "world"],
	["as it is", ""],
]

var part := 0
var _left := PART_SECONDS
var _probe: MemoryProbe
## The reading asked for at each part's start (and the last one's end), and those in so far.
var _marks: Array[int] = []
var _readings: Array[Dictionary] = []
## Each part's speed, once it's over (words for the log); and the running part's sums.
var _speeds: Array[String] = []
var _sums := {}
## Parts written to the log.
var _told := 0


func _init(probe: MemoryProbe) -> void:
	_probe = probe
	_marks.append(probe.ask())
	_reset()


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
		return "Phone test done: Settings, Copy the last log"
	return "Phone test %d of %d: %s, %ds" % [part + 1, PARTS.size(), PARTS[part][0], ceili(_left)]


## The first reading, once it's in (for the log: which figures this phone gives).
func first() -> Dictionary:
	return _readings[0] if not _readings.is_empty() else {}


## A frame's figures, for the running part's speed: its length, and the milliseconds the scripts (the rules among them,
## unless on their own thread), the rules, and drawing (on the processor) took; the draw calls.
func measure(delta: float, scripts_ms: float, rules_ms: float, drawing_ms: float, draws: int) -> void:
	if done() or _left > PART_SECONDS - SETTLE:
		return
	_sums.frames += 1
	_sums.seconds += delta
	_sums.slowest = maxf(_sums.slowest, delta)
	_sums.scripts += scripts_ms
	_sums.rules += rules_ms
	_sums.drawing += drawing_ms
	_sums.draws += draws


## Moves the test on by `dt`. Returns a part's line for the log once the reading at its end is in (otherwise "").
func tick(dt: float) -> String:
	var latest := _probe.latest
	while _readings.size() < _marks.size() and latest.get("number", 0) >= _marks[_readings.size()]:
		_readings.append(latest)
	if not done():
		_left -= dt
		if _left <= 0.0:
			_speeds.append(_speed())
			_reset()
			part += 1
			_left = PART_SECONDS
			_marks.append(_probe.ask())
	if _told < _readings.size() - 1:
		var a := _readings[_told]
		var b := _readings[_told + 1]
		_told += 1
		return "phone test %d/%d, %s: %s; memory: app %s MB, graphics %s MB, phone free %s MB" % [
			_told, PARTS.size(), PARTS[_told - 1][0], _speeds[_told - 1], _change(a, b, "app"), _change(a, b, "graphics"),
			_change(a, b, "free")]
	return ""


func _reset() -> void:
	_sums = {"frames": 0, "seconds": 0.0, "slowest": 0.0, "scripts": 0.0, "rules": 0.0, "drawing": 0.0, "draws": 0}


func _speed() -> String:
	var n: int = maxi(1, _sums.frames)
	return "%.0f fps (slowest %.0f ms): scripts %.1f ms, rules %.1f ms, drawing %.1f ms, %d draws" % [
		_sums.frames / maxf(0.001, _sums.seconds), _sums.slowest * 1000.0, _sums.scripts / n, _sums.rules / n,
		_sums.drawing / n, _sums.draws / n]


static func _change(a: Dictionary, b: Dictionary, key: String) -> String:
	var from: float = a.get(key, -1.0)
	var to: float = b.get(key, -1.0)
	if from < 0.0 or to < 0.0:
		return "?"
	return "%+.0f (to %.0f)" % [to - from, to]
