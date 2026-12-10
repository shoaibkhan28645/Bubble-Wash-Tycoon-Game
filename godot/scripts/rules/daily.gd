class_name Daily
extends RefCounted
## Daily things (the web game's src/systems/daily.ts): for now the date and the Car of the Day; the login calendar
## and the missions come with the shared game. Everything resets at local midnight.


## The player's local date as YYYY-MM-DD, at wall-clock `ms`.
static func local_date(ms: float) -> String:
	var bias: int = Time.get_time_zone_from_system().get("bias", 0)
	var d := Time.get_date_dict_from_unix_time(floori(ms / 1000.0) + bias * 60)
	return "%04d-%02d-%02d" % [d.year, d.month, d.day]


## Small stable hash (FNV-1a, 32 bits), so a date always picks the same missions and car.
static func hash_text(text: String) -> int:
	var h := 2166136261
	for i in text.length():
		h = ((h ^ text.unicode_at(i)) * 16777619) & 0xFFFFFFFF
	return h


## The day's special car: {"id", "name", "model", "scale", "size"}.
static func car_of_day(today: String) -> Dictionary:
	var cars: Array = Data.daily.carOfDay.cars
	return cars[hash_text("car:" + today) % cars.size()]
