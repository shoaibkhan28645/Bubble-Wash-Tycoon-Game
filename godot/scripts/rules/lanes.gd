class_name Lanes
## Which cars may use which wash lane, and where a car goes after a station. The web game's src/systems/lanes.ts
## (the valet's rebalancing comes with the valet).


## Swamp mud needs the pre-soak only the tunnel has; the golden VIP is washed by hand in a bay; everything else can
## go anywhere. `dirt`: the car's; `lane_kind`: "bay" or "tunnel".
static func can_use(dirt: String, vip: bool, lane_kind: String) -> bool:
	if dirt == "swamp":
		return lane_kind == "tunnel"
	if vip:
		return lane_kind == "bay"
	return true


## The station a car goes to after `from` (dryer, then wax, then the garage if it asked for detailing), or null to pay
## and leave. `from` may be a bay or the tunnel, which aren't in the list, so everything is next. The tunnel has its
## own blowers, so its cars skip the dryer.
static func next_stop(finishing: Array, from: Station, wants_detail: bool) -> Station:
	var start := finishing.find(from) + 1
	for i in range(start, finishing.size()):
		var s: Station = finishing[i]
		if (s.kind != "garage" or wants_detail) and (s.kind != "dryer" or from.kind != "tunnel"):
			return s
	return null
