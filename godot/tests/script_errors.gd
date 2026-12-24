class_name ScriptErrors
extends Logger
## Counts script errors while tests run: a test stopped half way by one has no failures of its own to show, and would
## otherwise pass.

var _lock := Mutex.new()
var _found: Array[String] = []


## Starts counting.
static func watch() -> ScriptErrors:
	var errors := ScriptErrors.new()
	OS.add_logger(errors)
	return errors


func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
	if error_type != ERROR_TYPE_SCRIPT:
		return
	_lock.lock()
	_found.append("script error at %s:%d: %s" % [file, line, rationale if rationale != "" else code])
	_lock.unlock()


## What went wrong so far, each once.
func found() -> Array[String]:
	_lock.lock()
	var out: Array[String] = []
	for error in _found:
		if not out.has(error):
			out.append(error)
	_lock.unlock()
	return out
