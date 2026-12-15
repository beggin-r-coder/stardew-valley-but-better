class_name FishingService
extends RefCounted
## Pure catch rules (unit-tested): which fish bites, how soon, how heavy.

const DAY_START := 6.0
const DAY_END := 20.0


static func is_day(hour: float) -> bool:
	return hour >= DAY_START and hour < DAY_END


## Weighted candidates for the current conditions: [[FishDefinition, weight], ...].
static func candidates(zone: FishingZoneDefinition, hour: float, raining: bool, rod_tier: int) -> Array:
	var out: Array = []
	if zone == null:
		return out
	var day := is_day(hour)
	for f in zone.fish:
		if f == null or f.item == null or not f.habitats.has(String(zone.kind)):
			continue
		if f.active_time == &"day" and not day:
			continue
		if f.active_time == &"night" and day:
			continue
		if f.weather == &"rain" and not raining:
			continue
		if rod_tier < f.min_rod_tier:
			continue
		var w := f.weight * float(zone.weight_multipliers.get(String(f.id), 1.0))
		if f.rarity >= FishDefinition.Rarity.RARE:
			if not day:
				w *= zone.night_rare_mult
			if raining:
				w *= 1.5
		if w > 0.0:
			out.append([f, w])
	return out


static func roll(zone: FishingZoneDefinition, hour: float, raining: bool, rod_tier: int,
		rng: RandomNumberGenerator) -> FishDefinition:
	var c := candidates(zone, hour, raining, rod_tier)
	if c.is_empty():
		return null
	var total := 0.0
	for e in c:
		total += float(e[1])
	var r := rng.randf() * total
	for e in c:
		r -= float(e[1])
		if r <= 0.0:
			return e[0]
	return c[c.size() - 1][0]


static func bite_delay(zone: FishingZoneDefinition, raining: bool, rng: RandomNumberGenerator) -> float:
	var d := rng.randf_range(zone.bite_min, zone.bite_max) if zone else 4.0
	if raining and zone:
		d /= zone.rain_bite_mult
	return d


static func roll_weight(f: FishDefinition, rng: RandomNumberGenerator) -> float:
	# skewed towards the light end: big fish are memorable
	var t := pow(rng.randf(), 1.8)
	return snappedf(lerpf(f.weight_min, f.weight_max, t), 0.01)


## Seconds the bite stays catchable.
static func bite_window(f: FishDefinition) -> float:
	return 1.15 - 0.45 * (f.difficulty if f else 0.3)
