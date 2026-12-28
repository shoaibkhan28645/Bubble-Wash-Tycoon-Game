class_name ParkTrack
extends RefCounted
## A track ride's track (the log flume's channel, the coaster's rails): where along it (metres from the station's
## middle) is where, facing which way, reached when. The web game's src/render/track.ts works all of it out;
## `npm run godot:sync` saves its answers to data/park.json, and this reads them.

## "flume" or "coaster".
var style: String
var length: float
## Metres between the points it was worked out at.
var step: float
## Where each control point is along the track (metres), and where the lifts are (pairs of control points).
var marks: Array
var lifts: Array
## Seconds for one lap at the track's natural speed.
var lap_seconds: float
## {"x", "z", "r"}: the splash pool, or {}.
var pool: Dictionary
var pos: Array[Vector3] = []
var ahead: Array[Vector3] = []
var up: Array[Vector3] = []
## Seconds from the station to each point (and back to the start), at natural speed.
var _clock: Array


func _init(ride_id: String) -> void:
	var d: Dictionary = Data.park().tracks[ride_id]
	style = d.style
	length = d.length
	step = d.step
	marks = d.marks
	lifts = d.lifts
	pool = d.pool
	lap_seconds = d.lapSeconds
	_clock = d.clock
	for pair: Array in [[pos, d.pos], [ahead, d.ahead], [up, d.up]]:
		var from: Array = pair[1]
		for i in range(0, from.size(), 3):
			pair[0].append(Vector3(from[i], from[i + 1], from[i + 2]))


## Where along the track (metres) a car is `seconds` into a lap at natural speed.
func distance_at(seconds: float) -> float:
	var t := clampf(seconds, 0.0, lap_seconds)
	var lo := 0
	var hi := _clock.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if _clock[mid] <= t:
			lo = mid
		else:
			hi = mid
	var span: float = _clock[hi] - _clock[lo]
	var f: float = (t - _clock[lo]) / span if span > 0.0 else 0.0
	return (lo + f) * step


## A car `s` metres along (wrapping round): where its middle is, its x ahead and its y up.
func frame(s: float) -> Transform3D:
	var x := fposmod(s, length) / step
	var i := floori(x)
	var f := x - i
	var n := pos.size()
	var a := i % n
	var b := (i + 1) % n
	var fore := ahead[a].lerp(ahead[b], f).normalized()
	var over := up[a].lerp(up[b], f)
	over = (over - fore * over.dot(fore)).normalized()
	return Transform3D(Basis(fore, over, fore.cross(over)), pos[a].lerp(pos[b], f))


## The nearest point along the track (metres) to a place on the ground.
func nearest(p: Vector2) -> float:
	var best := 0
	var gap := INF
	for i in pos.size():
		var d := Vector2(pos[i].x, pos[i].z).distance_to(p)
		if d < gap:
			gap = d
			best = i
	return best * step


## On a lift, `s` metres along.
func on_lift(s: float) -> bool:
	return lifts.any(func(l: Array) -> bool: return s >= marks[int(l[0])] and s <= marks[int(l[1])])
