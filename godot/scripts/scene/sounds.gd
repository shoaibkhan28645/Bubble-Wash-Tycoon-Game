class_name Sounds
extends Node
## The game's sound effects and music, as the web game plays them (src/audio/sound.ts, data/audio.json): each effect
## one of its files at a slightly varied pitch, with its layer (the till: a clack and a bell), never again within its
## gap; jingles duck the music while they play; the town's track loops. And while the hero scrubs, sponge squeaks
## with the odd pop and a hose spray now and then (src/audio/washSounds.ts).

const MAX_VOICES := 24
const VARIETY := 0.08

var _def: Dictionary = Data._json("audio")
var _streams := {}
var _last := {}
var _voices: Array[AudioStreamPlayer] = []
var _music := AudioStreamPlayer.new()
var _music_tween: Tween
## Tracks looping quietly under everything (the rain, a music box): name -> AudioStreamPlayer.
var _loops := {}
var _time := 0.0
var _squeak_in := 0.0
var _spray_in := 0.3


## The music playing (a track of data/audio.json).
var track := ""


func _ready() -> void:
	# Every sound read in now: reading one the first time it plays would stall that frame.
	for name in _def.sounds:
		var def: Dictionary = _def.sounds[name]
		for file in def.files + def.get("layer", []):
			_stream(file)
	for i in MAX_VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
	add_child(_music)


func music(its_track: String) -> void:
	track = its_track
	var t: Dictionary = _def.tracks.get(track, {})
	if t.is_empty():
		return
	var stream := _stream(t.file) as AudioStreamMP3
	if stream == null:
		return
	stream.loop = true
	_music.stream = stream
	_music.volume_db = linear_to_db(_def.music.volume * t.get("volume", 1.0))
	_music.play()


## Keeps a track looping at a level (0..1; 0: silent), easing to it.
func loop(its_track: String, level: float) -> void:
	var player: AudioStreamPlayer = _loops.get(its_track)
	if player == null:
		if level <= 0.01:
			return
		var t: Dictionary = _def.tracks.get(its_track, {})
		var stream := _stream(t.file) as AudioStreamMP3 if not t.is_empty() else null
		if stream == null:
			return
		stream.loop = true
		player = AudioStreamPlayer.new()
		player.stream = stream
		player.volume_linear = 0.0
		add_child(player)
		player.play()
		_loops[its_track] = player
	var to: float = _def.tracks[its_track].get("volume", 1.0) * _def.sfxVolume * clampf(level, 0.0, 1.0)
	player.volume_linear += (to - player.volume_linear) * minf(1.0, get_process_delta_time() / 0.3)
	# (Silent, it's stopped: it needn't be decoded.)
	var on := to > 0.0 or player.volume_linear > 0.005
	if player.playing != on:
		player.playing = on


func play(name: String, level := 1.0) -> void:
	if level < 0.05 or not _def.sounds.has(name):
		return
	var def: Dictionary = _def.sounds[name]
	if _time - _last.get(name, -INF) < def.gap:
		return
	_last[name] = _time
	var files: Array = [def.files.pick_random()]
	if def.has("layer"):
		files.append(def.layer.pick_random())
	var duck: bool = def.get("duck", false)
	var rate := 1.0 if duck else 1.0 + (randf() - 0.5) * VARIETY
	var first: AudioStream = null
	for file: String in files:
		var stream := _stream(file)
		var voice := _free_voice()
		if stream == null or voice == null:
			continue
		if first == null:
			first = stream
		voice.stream = stream
		voice.pitch_scale = rate
		voice.volume_db = linear_to_db(def.volume * minf(1.0, level) * _def.sfxVolume)
		voice.play()
	# Jingles: the music steps back while they play.
	if duck and first != null and _music.playing:
		if _music_tween != null:
			_music_tween.kill()
		var full := linear_to_db(_def.music.volume)
		_music_tween = create_tween()
		_music_tween.tween_property(_music, "volume_db", linear_to_db(_def.music.duckVolume), 0.15)
		_music_tween.tween_interval(first.get_length())
		_music_tween.tween_property(_music, "volume_db", full, 0.9)


## Sponge squeaks while the hero scrubs.
func wash(dt: float, scrubbing: bool) -> void:
	_time += dt
	if not scrubbing:
		_squeak_in = 0.0
		_spray_in = 0.3
		return
	_squeak_in -= dt
	if _squeak_in <= 0.0:
		play("pop" if randf() < 0.3 else "squeak")
		_squeak_in = 0.18 + randf() * 0.22
	_spray_in -= dt
	if _spray_in <= 0.0:
		play("spray")
		_spray_in = 1.1 + randf() * 0.6


func _free_voice() -> AudioStreamPlayer:
	for v in _voices:
		if not v.playing:
			return v
	return null


func _stream(file: String) -> AudioStream:
	if not _streams.has(file):
		var path := "res://audio/%s.mp3" % file
		_streams[file] = load(path) if ResourceLoader.exists(path) else null
	return _streams[file]
