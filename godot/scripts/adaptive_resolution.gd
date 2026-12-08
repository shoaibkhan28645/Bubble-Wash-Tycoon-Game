class_name AdaptiveResolution
extends RefCounted
## Lowers the picture's cost a step at a time while the frame rate stays low: the web game's rules
## (src/render/resolution.ts), with the same numbers. On Android the first step lowers the smoothing (4x to 2x
## multisampling: it costs less sharpness than drawing fewer pixels), the next ones the resolution. A step that
## doesn't make the game faster is undone, and then it stops trying (the phone is busy with something else, and a
## blurrier picture would cost sharpness for nothing), unless the game later gets clearly slower (a phone that has
## warmed up and slowed its graphics chip). It never steps back up on its own, so it can't see-saw.

## Seconds of frames averaged before deciding.
const WINDOW := 3.0
## The first seconds are ignored (shaders still compiling).
const WARMUP := 4.0
const LOW_FPS := 50.0
## A step down must win at least this many frames a second to be kept.
const MIN_GAIN := 4.0
const STEP := 0.15
const MIN_SCALE := 0.6
## After a step that didn't help, it tries again only once the game is this much slower (frames a second).
const RETRY_DROP := 8.0

## Emitted on each step, down or back up.
signal changed

## Steps taken down: with `smoothing_first`, step 1 is the smoothing, the rest the resolution.
var level := 0
## The first step lowers the smoothing (only while it's on its best setting).
var smoothing_first := true
var _frames := 0
var _time := 0.0
var _age := 0.0
## The frame rate before the last step down, while checking whether it helped (negative: none).
var _before := -1.0
## The frame rate when a step down last didn't help (negative: none).
var _gave_up_at := -1.0


## Multiplier on the starting resolution, 1 = full.
func scale() -> float:
	var steps := level - (1 if smoothing_first else 0)
	return maxf(MIN_SCALE, snappedf(1.0 - STEP * maxi(0, steps), 0.01))


## The smoothing is lowered (one step down, while it was first in line).
func smoothing_lowered() -> bool:
	return smoothing_first and level >= 1


func _lowest() -> bool:
	return scale() <= MIN_SCALE and (not smoothing_first or level >= 1)


## Seconds between two drawn frames.
func tick(dt: float) -> void:
	# Gaps from pauses or the app in the background say nothing about speed.
	if dt <= 0.0 or dt > 0.25:
		return
	_age += dt
	if _age < WARMUP:
		return
	_frames += 1
	_time += dt
	if _time < WINDOW:
		return
	var fps := _frames / _time
	_frames = 0
	_time = 0.0
	if _before >= 0.0:
		var helped := fps - _before >= MIN_GAIN
		_before = -1.0
		if not helped:
			level = maxi(0, level - 1)
			_gave_up_at = fps
			changed.emit()
			return
	if _gave_up_at >= 0.0:
		if fps > _gave_up_at - RETRY_DROP:
			return
		_gave_up_at = -1.0
	if fps >= LOW_FPS or _lowest():
		return
	_before = fps
	level += 1
	changed.emit()
