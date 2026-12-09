class_name AdaptiveResolution
extends RefCounted
## Lowers the picture's cost a step at a time while the game keeps running slow: the web game's rules
## (src/render/resolution.ts), made steadier for phones. On Android the first step lowers the smoothing (4x to 2x
## multisampling: it costs less sharpness than drawing fewer pixels), the next one the resolution, by one step only
## (lower looked too blurry on a phone). What counts is the typical frame of a few seconds (the average once the
## slowest tenth is set aside), so a one-off stall (something loading) doesn't count as running slow; and it takes
## two slow stretches in a row to step. A step that doesn't make the game faster is undone: if it was the smoothing's
## (smoothing costs an Adreno chip next to nothing), the resolution's step is tried next instead; if it was the
## resolution's, it stops trying (the phone is busy with something else, and a blurrier picture would cost sharpness
## for nothing), unless the game later gets clearly slower (a phone that has warmed up and slowed its graphics chip).
## It never steps back up.

## The share of the slowest frames of a stretch left out of its average (stalls, not speed).
const SET_ASIDE := 0.1

## Seconds of frames looked at before deciding.
const WINDOW := 3.0
## The first seconds are ignored (still settling in).
const WARMUP := 5.0
## Slower than this counts as slow (the aim is 60: a phone at 53 a second is held back by something).
const LOW_FPS := 56.0
## Slow stretches in a row before a step down.
const SLOW_WINDOWS := 2
## A step down must win at least this many frames a second to be kept.
const MIN_GAIN := 3.0
const STEP := 0.15
const MIN_SCALE := 0.85
## After a step that didn't help, it tries again only once the game is this much slower (frames a second).
const RETRY_DROP := 8.0

## Emitted on each step, down or back up.
signal changed

## Steps taken down: with `smoothing_first`, step 1 is the smoothing, the rest the resolution.
var level := 0
## The first step lowers the smoothing (only while it's on its best setting).
var smoothing_first := true
## Lowering the smoothing was tried and didn't help: it's left alone from then on.
var _smoothing_no_help := false
var _times := PackedFloat32Array()
var _time := 0.0
var _age := 0.0
var _slow := 0
## The frame rate before the last step down, while checking whether it helped (negative: none).
var _before := -1.0
## The frame rate when a step down last didn't help (negative: none).
var _gave_up_at := -1.0


## Multiplier on the starting resolution, 1 = full.
func scale() -> float:
	var steps := level - (1 if _smoothing_step() else 0)
	return maxf(MIN_SCALE, snappedf(1.0 - STEP * maxi(0, steps), 0.01))


## The smoothing is lowered (one step down, while it was first in line).
func smoothing_lowered() -> bool:
	return _smoothing_step() and level >= 1


## Whether the first step is the smoothing's.
func _smoothing_step() -> bool:
	return smoothing_first and not _smoothing_no_help


func _lowest() -> bool:
	return scale() <= MIN_SCALE and (not _smoothing_step() or level >= 1)


## Seconds between two drawn frames.
func tick(dt: float) -> void:
	# Gaps from pauses or the app in the background say nothing about speed.
	if dt <= 0.0 or dt > 0.25:
		return
	_age += dt
	if _age < WARMUP:
		return
	_times.append(dt)
	_time += dt
	if _time < WINDOW:
		return
	_times.sort()
	var kept := maxi(1, int(_times.size() * (1.0 - SET_ASIDE)))
	var sum := 0.0
	for i in kept:
		sum += _times[i]
	var fps := kept / sum
	_times.clear()
	_time = 0.0
	if _before >= 0.0:
		var helped := fps - _before >= MIN_GAIN
		_before = -1.0
		if not helped:
			level = maxi(0, level - 1)
			if level == 0 and _smoothing_step():
				_smoothing_no_help = true
			else:
				_gave_up_at = fps
			changed.emit()
			return
	if _gave_up_at >= 0.0:
		if fps > _gave_up_at - RETRY_DROP:
			return
		_gave_up_at = -1.0
	_slow = _slow + 1 if fps < LOW_FPS else 0
	if _slow < SLOW_WINDOWS or _lowest():
		return
	_slow = 0
	_before = fps
	level += 1
	changed.emit()
