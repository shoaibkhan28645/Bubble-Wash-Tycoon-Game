class_name SaveStore
extends RefCounted
## Keeps the game on the phone, in user://save.json, in the web game's format (SaveFormat). Saves every 30 seconds of
## play, whenever the rules ask (a pad built or begun, a milestone) and when the game is put away or closed (the web
## game's src/core/save.ts and boot.ts).
##
## Each save is written to a new file first and then put in place of the old one, so a save cut off half way (a flat
## battery, the system closing the game) leaves the last one whole. A file that isn't a save is set aside
## (save.unreadable.json) and a new game begun; one this version can't read, or a file that won't open, is never
## written over: the game is played without saving, so nothing is lost.

const FILE := "user://save.json"
## Autosave interval in game-clock seconds (it stops while the game is put away).
const AUTOSAVE_SECONDS := 30.0

var state: GameState
## What reading found: "new", "loaded", "corrupt", "failed" (see SaveFormat.parse), "unopened" (the file is there
## but wouldn't open) or "off" (a test run: a new game, never saved).
var status := "new"
## False when the save couldn't be read (so it's never written over), and on test runs.
var enabled := true
## Saves written, the last one's milliseconds, and what went wrong last (for the log).
var count := 0
var last_ms := 0.0
var error := ""
var _since := 0.0
## The save, the file each save is written to first, and where a file that isn't a save is set aside.
var _file: String
var _part: String
var _set_aside: String


## Reads the save, or begins a new game if there's none. `keep`: false for test runs, which play a new game and
## save nothing. `file`: the tests' own.
func _init(keep := true, file := FILE) -> void:
	_file = file
	_part = file + ".part"
	_set_aside = file.get_basename() + ".unreadable.json"
	if not keep:
		state = GameState.new()
		status = "off"
		enabled = false
		return
	var text := ""
	if FileAccess.file_exists(_file):
		text = FileAccess.get_file_as_string(_file)
		if text.is_empty() and FileAccess.get_open_error() != OK:
			state = GameState.new()
			status = "unopened"
			enabled = false
			error = error_string(FileAccess.get_open_error())
			return
	var read := SaveFormat.parse(text)
	state = read.state
	status = read.status
	enabled = status != "failed"
	if status == "corrupt":
		DirAccess.remove_absolute(_set_aside)
		DirAccess.rename_absolute(_file, _set_aside)


## Call every frame with the game-clock delta: true when it's time for the regular save (save_now() makes it).
func due(dt: float) -> bool:
	_since += dt
	return _since >= AUTOSAVE_SECONDS


## Writes the save now (nothing on a test run, or when the save couldn't be read). False if writing it failed.
func save_now() -> bool:
	_since = 0.0
	if not enabled:
		return true
	var start := Time.get_ticks_usec()
	state.saved_at = floorf(Time.get_unix_time_from_system() * 1000.0)
	var f := FileAccess.open(_part, FileAccess.WRITE)
	if f == null:
		return _failed("open", FileAccess.get_open_error())
	var written := f.store_string(SaveFormat.serialize(state))
	f.close()
	if not written:
		return _failed("write", ERR_FILE_CANT_WRITE)
	var moved := DirAccess.rename_absolute(_part, _file)
	if moved != OK:
		return _failed("rename", moved)
	count += 1
	last_ms = (Time.get_ticks_usec() - start) / 1000.0
	error = ""
	return true


func _failed(step: String, code: Error) -> bool:
	error = "%s: %s" % [step, error_string(code)]
	return false
