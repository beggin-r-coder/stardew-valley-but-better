class_name Seasons
extends RefCounted
## The calendar: four seasons of DAYS days each, starting with spring on day 1.
## Derived only from WorldTime.day, so there is nothing extra to save and an
## older save simply lands in whatever season its day falls in.
##
## Seasons decide which crops can be planted (CropDefinition.seasons), slow
## the growth of crops that are not winter-hardy in winter, weight the weather,
## and tint the world (see SeasonLook).

enum { SPRING, SUMMER, AUTUMN, WINTER }

const DAYS := 7
const IDS := ["spring", "summer", "autumn", "winter"]
const NAMES := ["Spring", "Summer", "Autumn", "Winter"]
const SUBTITLES := [
	"Fields thaw and the first seeds go in",
	"Long days and warm rain",
	"Gold leaves and the harvest",
	"Frost on the roads; only hardy crops grow",
]
## Growth speed of crops that don't list winter, while it is winter.
const WINTER_GROWTH := 0.5
## Weather weight multipliers per season: [clear, cloudy, light rain, heavy rain, fog].
const WEATHER := [
	[1.0, 1.0, 1.5, 1.3, 1.0],
	[1.5, 0.9, 0.7, 0.9, 0.4],
	[0.8, 1.2, 1.1, 1.0, 1.8],
	[0.8, 1.4, 1.3, 0.7, 1.4],
]


static func index(day: int) -> int:
	return posmod(floori(float(day - 1) / DAYS), 4)


## Season of a simulation time in hours (WorldSimulation.now()).
static func at_hours(h: float) -> int:
	return index(floori(h / 24.0) + 1)


static func id(day: int) -> String:
	return IDS[index(day)]


static func display(day: int) -> String:
	return NAMES[index(day)]


## 1..DAYS within the season.
static func day_of(day: int) -> int:
	return posmod(day - 1, DAYS) + 1


static func year(day: int) -> int:
	return floori(float(day - 1) / (DAYS * 4)) + 1


## Days until the next season starts (1 on its last day).
static func days_left(day: int) -> int:
	return DAYS - day_of(day) + 1


## "Spring 3" (and the year after the first).
static func label(day: int) -> String:
	var y := year(day)
	return "%s %d%s" % [display(day), day_of(day), "" if y == 1 else ", Year %d" % y]


## Can this crop be planted in this season? An empty list means any season.
static func crop_allowed(crop: CropDefinition, season: int) -> bool:
	return crop == null or crop.seasons.is_empty() or IDS[season] in crop.seasons


## Growth multiplier for a planted crop in this season.
static func growth(crop: CropDefinition, season: int) -> float:
	if crop == null or season != WINTER or crop.seasons.is_empty() or "winter" in crop.seasons:
		return 1.0
	return WINTER_GROWTH


## "spring and autumn" style list for messages.
static func crop_seasons_text(crop: CropDefinition) -> String:
	if crop == null or crop.seasons.is_empty():
		return "any season"
	var names := PackedStringArray()
	for s in crop.seasons:
		names.append(String(s).capitalize())
	if names.size() == 1:
		return names[0]
	return ", ".join(names.slice(0, names.size() - 1)) + " and " + names[-1]
