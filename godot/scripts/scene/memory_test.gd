class_name MemoryTest
extends RefCounted
## A test for finding what fills a phone's memory until the game is closed: while the game plays itself, each part
## switches one thing off for a while and notes how much memory was taken meanwhile. A part where the memory stops
## growing points at what's leaking. Started from the settings panel; its findings go to the log.

const PART_SECONDS := 15.0
## Each part: [what's off, in the log's words; the switch the scene reads].
const PARTS := [
	["nothing", ""],
	["people's animation", "people"],
	["car paint changes", "paint"],
	["sparks and bubbles", "particles"],
	["words and marks on screen", "overlay"],
	["sounds and music", "sounds"],
	["cars", "cars"],
	["the whole 3D picture", "world"],
	["nothing", ""],
]
const MB := 1048576.0
const PAGE := 4096

var part := 0
var _left := PART_SECONDS
var _from: Dictionary


func _init() -> void:
	_from = memory(true)


func done() -> bool:
	return part >= PARTS.size()


## Whether `what` (a switch's name) is off right now.
func off(what: String) -> bool:
	return not done() and PARTS[part][1] == what


## The line on screen while it runs.
func status() -> String:
	if done():
		return "Memory test done: Settings, Copy the last log"
	return "Memory test %d of %d: %s off, %ds" % [part + 1, PARTS.size(), PARTS[part][0], ceili(_left)]


## Moves the test on by `dt`; when a part ends, returns its line for the log (otherwise "").
func tick(dt: float) -> String:
	if done():
		return ""
	_left -= dt
	if _left > 0.0:
		return ""
	var now := memory(true)
	var line := "memory test %d/%d, %s off: app %s MB, graphics %s MB, mapped %s MB, phone free %s MB" % [
		part + 1, PARTS.size(), PARTS[part][0], _change(now, "app"), _change(now, "graphics"), _change(now, "mapped"),
		_change(now, "free")]
	part += 1
	_left = PART_SECONDS
	_from = now
	return line


func _change(now: Dictionary, key: String) -> String:
	if now[key] < 0.0 or _from[key] < 0.0:
		return "?"
	return "%+.0f (to %.0f)" % [now[key] - _from[key], now[key]]


## The memory in use, in MB (-1 where the phone won't say): "app", what the game holds in the phone's memory;
## "virtual", its address space; "graphics", what the graphics driver holds for it (Adreno phones); "mapped", the
## graphics driver's memory mapped into the game (only with `full`: slower, it reads the whole memory map); "free",
## what the phone has left.
static func memory(full := false) -> Dictionary:
	var out := {"app": -1.0, "virtual": -1.0, "graphics": _graphics(), "mapped": -1.0, "free": -1.0}
	var statm := FileAccess.open("/proc/self/statm", FileAccess.READ)
	if statm != null:
		var fields := statm.get_line().split(" ")
		if fields.size() >= 2:
			out.virtual = int(fields[0]) * PAGE / MB
			out.app = int(fields[1]) * PAGE / MB
	var available: int = OS.get_memory_info().get("available", -1)
	if available > 0:
		out.free = available / MB
	if full:
		out.mapped = _mapped()
	return out


## The graphics driver's memory for this game, from the Adreno driver's own count (if the phone lets the game read it).
static var _graphics_files: Array = []


static func _graphics() -> float:
	if _graphics_files.is_empty():
		var dir := "/sys/class/kgsl/kgsl/proc/%d/" % OS.get_process_id()
		for name in ["gpumem_mapped", "gpumem_unmapped"]:
			if FileAccess.file_exists(dir + name) and FileAccess.open(dir + name, FileAccess.READ) != null:
				_graphics_files.append(dir + name)
		if _graphics_files.is_empty():
			_graphics_files.append("")
	if _graphics_files[0] == "":
		return -1.0
	var bytes := 0
	for path: String in _graphics_files:
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			return -1.0
		bytes += f.get_line().strip_edges().to_int()
	return bytes / MB


## The graphics driver's memory mapped into the game (each /dev/kgsl mapping in its memory map).
static func _mapped() -> float:
	var maps := FileAccess.open("/proc/self/maps", FileAccess.READ)
	if maps == null:
		return -1.0
	var bytes := 0
	var found := false
	while not maps.eof_reached():
		var line := maps.get_line()
		if not line.contains("kgsl"):
			continue
		found = true
		var span := line.get_slice(" ", 0)
		bytes += span.get_slice("-", 1).hex_to_int() - span.get_slice("-", 0).hex_to_int()
	return bytes / MB if found else -1.0
