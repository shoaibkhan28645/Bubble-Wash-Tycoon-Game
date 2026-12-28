class_name StockTag
extends RefCounted
## A label over a place that keeps something (a stand, a shed, a stall): white, or the colour that asks for something.

var pin: WorldLabels.Pin
var pill := UiPill.new(Color.WHITE, 14, 9)
var asking := false


func _init(labels: WorldLabels, at: Vector3) -> void:
	pin = labels.add(pill, at)


## What it says ("": it's hidden).
func say(text: String, asks := false) -> void:
	pin.shown = text != ""
	if text == "":
		return
	pill.say(text)
	if asks != asking:
		asking = asks
		if asks:
			pill.paint(Color("#fff1d6"), Color("#c9521f"), Color("#b4521f"))
		else:
			pill.paint(Color.WHITE)
