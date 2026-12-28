class_name Fx
extends RefCounted
## What the rules ask the scene to show and play, collected over a frame: sounds, bursts of particles, floating
## texts and bills flying. The web game's systems call its particles, sounds and floaters directly; here they're
## queued, so the rules never touch a scene (and the tests run them without one). The scene takes them each frame.

var sounds: Array[String] = []
## How loud each of them is (0..1: heard from further off).
var levels: Array[float] = []
## {"kind": "sparkle"|"confetti"|"bubble"|"water", "at": Vector3, "count": int, "speed": float, "spread": float}
var bursts: Array[Dictionary] = []
## {"text": String, "at": Vector3, "style": "cash"|"tip"|"combo"|"star"}
var floaters: Array[Dictionary] = []
## {"from": Vector3, "to": Vector3, "seconds": float}: a bill flying (into a pad, up from a pile), taking that long.
var flights: Array[Dictionary] = []


func sound(name: String, level := 1.0) -> void:
	sounds.append(name)
	levels.append(level)


func burst(kind: String, at: Vector3, count: int, speed: float, spread: float) -> void:
	bursts.append({"kind": kind, "at": at, "count": count, "speed": speed, "spread": spread})


func floater(text: String, at: Vector3, style: String) -> void:
	floaters.append({"text": text, "at": at, "style": style})


func fly(from: Vector3, to: Vector3, seconds: float) -> void:
	flights.append({"from": from, "to": to, "seconds": seconds})


func clear() -> void:
	sounds.clear()
	levels.clear()
	bursts.clear()
	floaters.clear()
	flights.clear()
