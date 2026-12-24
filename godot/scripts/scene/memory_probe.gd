class_name MemoryProbe
extends RefCounted
## Reads how much memory the game uses, as the system counts it, away from the frame: Godot can't open the system's
## /proc files on Android, so the system's own `cat` reads them, in a worker thread (starting a command takes a few
## milliseconds on a phone). Ask for a reading, call `poll` each frame, and read `latest` once it's in.
##
## A reading, in MB (-1 where the phone won't say): "app", what the game holds in the phone's memory (resident);
## "anon", "file" and "shared", the parts of it; "pss", its fair share counting shared pages; "virtual", its address
## space; "graphics", what the Adreno graphics driver holds for it; "kgsl", what that driver holds for every app;
## "free", what the phone has left. And "number": the last request it answers.

const MB := 1024.0
## The system's lines read (in kB) and the reading's names for them.
const KEYS := {
	"VmRSS": "app", "RssAnon": "anon", "RssFile": "file", "RssShmem": "shared", "VmSize": "virtual",
	"Pss": "pss", "MemAvailable": "free",
}

var latest := {}
var _asked := 0
var _started := 0
var _task := -1
var _result := {}
var _command := ""


func _init() -> void:
	var pid := OS.get_process_id()
	var kgsl := "/sys/class/kgsl/kgsl/proc/%d" % pid
	_command = "cat /proc/%d/status /proc/%d/smaps_rollup /proc/meminfo 2>/dev/null; " % [pid, pid] \
		+ "echo gpu_mapped: $(cat %s/gpumem_mapped 2>/dev/null); " % kgsl \
		+ "echo gpu_unmapped: $(cat %s/gpumem_unmapped 2>/dev/null); " % kgsl \
		+ "echo kgsl_all: $(cat /sys/class/kgsl/kgsl/page_alloc 2>/dev/null)"


## Asks for a reading; returns its number (`latest.number` reaches it once it's in).
func ask() -> int:
	_asked += 1
	return _asked


## Once a frame: takes in a finished reading, and starts the next one asked for.
func poll() -> void:
	if _task != -1:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		latest = _result
	if _started < _asked:
		_started = _asked
		var number := _asked
		_task = WorkerThreadPool.add_task(func() -> void: _result = _read(number))


## Seconds since the game's process started (just after the tap on its icon), or -1 where the system won't say: how much
## later than it the `cat` that reads this started, as the system counts both. Takes a few milliseconds.
static func seconds_running() -> float:
	var out := []
	if OS.execute("cat", ["/proc/%d/stat" % OS.get_process_id(), "/proc/self/stat"], out) != 0:
		return -1.0
	var started := PackedFloat64Array()
	for line in String(out[0]).strip_edges().split("\n"):
		# (The name comes second, in brackets, and may hold spaces; the start is the 22nd, in hundredths of a second.)
		var fields := line.substr(line.rfind(")") + 2).split(" ")
		if fields.size() < 20:
			return -1.0
		started.append(float(fields[19]))
	return (started[1] - started[0]) / 100.0 if started.size() == 2 else -1.0


## Waits for the reading in hand to finish (when the game is closing).
func finish() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _read(number: int) -> Dictionary:
	var out := {"number": number, "graphics": -1.0, "kgsl": -1.0, "raw": ""}
	for key in KEYS.values():
		out[key] = -1.0
	var lines: Array = []
	if OS.execute("sh", ["-c", _command], lines, true) != 0 and lines.is_empty():
		return out
	var text := "".join(lines)
	var used: PackedStringArray = []
	var gpu := 0.0
	var gpu_found := false
	for line in text.split("\n"):
		var key := line.get_slice(":", 0).strip_edges()
		var value := line.get_slice(":", 1).strip_edges()
		if KEYS.has(key) or key.begins_with("gpu_") or key.begins_with("kgsl_"):
			used.append("%s %s" % [key, value])
		if KEYS.has(key) and out[KEYS[key]] < 0.0:
			out[KEYS[key]] = value.to_int() / MB
		elif key == "gpu_mapped" or key == "gpu_unmapped":
			if value.is_valid_int():
				gpu += value.to_int() / MB / MB
				gpu_found = true
		elif key == "kgsl_all" and value.is_valid_int():
			out.kgsl = value.to_int() / MB / MB
	if gpu_found:
		out.graphics = gpu
	# What the system said, for the log (the lines used).
	out.raw = ", ".join(used)
	return out


## A reading's figure for the log: "1234" (MB), or "?" if the phone won't say.
static func mb(reading: Dictionary, key: String) -> String:
	var v: float = reading.get(key, -1.0)
	return "?" if v < 0.0 else "%.0f" % v
