class_name AdaptiveResolution
extends RefCounted
## Lowers the drawing resolution a step at a time while the frame rate stays low: the web game's rules
## (src/render/resolution.ts), with the same numbers. A step that doesn't make the game faster is undone, and then it
## stops trying (the phone is busy with something else, and a blurrier picture would cost sharpness for nothing),
## unless the game later gets clearly slower (a phone that has warmed up and slowed its graphics chip). It never
## steps back up on its own, so it can't see-saw.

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

signal changed(scale: float)

## Multiplier on the starting resolution, 1 = full.
var scale := 1.0
var _frames := 0
var _time := 0.0
var _age := 0.0
## The frame rate before the last step down, while checking whether it helped (negative: none).
var _before := -1.0
## The frame rate when a step down last didn't help (negative: none).
var _gave_up_at := -1.0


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
			scale = minf(1.0, snappedf(scale + STEP, 0.01))
			_gave_up_at = fps
			changed.emit(scale)
			return
	if _gave_up_at >= 0.0:
		if fps > _gave_up_at - RETRY_DROP:
			return
		_gave_up_at = -1.0
	if fps >= LOW_FPS or scale <= MIN_SCALE:
		return
	_before = fps
	scale = maxf(MIN_SCALE, snappedf(scale - STEP, 0.01))
	changed.emit(scale)
