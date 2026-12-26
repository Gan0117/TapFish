class_name WorldClock
extends RefCounted
## Active-only in-game clock, seasons, time-of-day, and weather controller (FR-TIME-001..006).
## Pure logic: no SceneTree, UI, or OS wall-clock dependencies.

const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]
const TIMES_OF_DAY: Array[String] = ["morning", "day", "evening", "night"]
const WEATHERS: Array[String] = ["sunny", "rainy", "stormy"]

var day: int = 1
var season_index: int = 0
var hour: int = 7
var minute: float = 0.0
var weather: String = "sunny"
var hours_since_weather_change: int = 0

var days_per_season: int = 7
var minutes_per_ingame_hour: float = 1.0
var weather_change_hours: int = 6
var weather_weights: Dictionary = {
	"sunny": 0.60,
	"rainy": 0.30,
	"stormy": 0.10,
}
var bumper_harvest_enabled: bool = true
var bumper_harvest_cycle_days: int = 7
var bumper_harvest_active_day: int = 7
var bumper_harvest_start_hour: int = 6
var bumper_harvest_duration_hours: int = 12

var _rng: RandomNumberGenerator


func _init(rng: RandomNumberGenerator = null, tuning: Dictionary = {}) -> void:
	if rng != null:
		_rng = rng
	else:
		_rng = RandomNumberGenerator.new()
		_rng.seed = 1337
	if not tuning.is_empty():
		apply_tuning(tuning)


## Applies externalized tuning values from ContentDB.
func apply_tuning(tuning: Dictionary) -> void:
	days_per_season = maxi(1, int(tuning.get("days_per_season", days_per_season)))
	minutes_per_ingame_hour = maxf(0.01, float(tuning.get("minutes_per_ingame_hour", minutes_per_ingame_hour)))
	weather_change_hours = maxi(1, int(tuning.get("weather_change_hours", weather_change_hours)))
	var weights_variant: Variant = tuning.get("weather_weights", null)
	if weights_variant is Dictionary:
		weather_weights = (weights_variant as Dictionary).duplicate(true)
	var bumper_variant: Variant = tuning.get("bumper_harvest", null)
	if bumper_variant is Dictionary:
		var bumper_cfg: Dictionary = bumper_variant as Dictionary
		bumper_harvest_enabled = bool(bumper_cfg.get("enabled", bumper_harvest_enabled))
		bumper_harvest_cycle_days = maxi(1, int(bumper_cfg.get("cycle_days", bumper_harvest_cycle_days)))
		bumper_harvest_active_day = clampi(
			int(bumper_cfg.get("active_day", bumper_harvest_active_day)),
			1,
			bumper_harvest_cycle_days
		)
		bumper_harvest_start_hour = posmod(int(bumper_cfg.get("start_hour", bumper_harvest_start_hour)), 24)
		bumper_harvest_duration_hours = clampi(
			int(bumper_cfg.get("duration_hours", bumper_harvest_duration_hours)),
			0,
			24
		)


## Sets an explicit RNG instance (e.g. for deterministic unit tests).
func set_rng(rng: RandomNumberGenerator) -> void:
	if rng != null:
		_rng = rng


## Advances active in-game time by real_delta_sec seconds.
## 1 real minute (60s) = 1 in-game hour when minutes_per_ingame_hour == 1.0.
func advance(real_delta_sec: float) -> Dictionary:
	var result: Dictionary = {
		"changed": false,
		"hour_changed": false,
		"period_changed": false,
		"day_changed": false,
		"season_changed": false,
		"weather_changed": false,
		"bumper_harvest_changed": false,
	}
	if real_delta_sec <= 0.0:
		return result

	var prev_period: String = get_time_of_day()
	var prev_bumper: bool = is_bumper_harvest()
	# In-game minutes per real second: 60 in-game minutes / (minutes_per_ingame_hour * 60 real sec)
	var ingame_minutes_delta: float = real_delta_sec / minutes_per_ingame_hour
	minute += ingame_minutes_delta

	while minute >= 60.0:
		minute -= 60.0
		hour += 1
		hours_since_weather_change += 1
		result["hour_changed"] = true
		result["changed"] = true

		if hour >= 24:
			hour -= 24
			day += 1
			result["day_changed"] = true
			if day > days_per_season:
				day = 1
				season_index = (season_index + 1) % SEASONS.size()
				result["season_changed"] = true

		if hours_since_weather_change >= weather_change_hours:
			hours_since_weather_change = 0
			var new_weather: String = _roll_weather()
			if new_weather != weather:
				weather = new_weather
				result["weather_changed"] = true

	var new_period: String = get_time_of_day()
	if new_period != prev_period:
		result["period_changed"] = true
		result["changed"] = true

	var new_bumper: bool = is_bumper_harvest()
	if new_bumper != prev_bumper:
		result["bumper_harvest_changed"] = true
		result["changed"] = true

	return result


## Returns true during Bumper Harvest Hour (active day & hour window, wraparound-safe).
func is_bumper_harvest() -> bool:
	if not bumper_harvest_enabled or bumper_harvest_duration_hours <= 0:
		return false
	var cycle_day: int = posmod(day - 1, maxi(1, bumper_harvest_cycle_days)) + 1
	if cycle_day != bumper_harvest_active_day:
		return false
	var end_hour: int = bumper_harvest_start_hour + bumper_harvest_duration_hours
	if end_hour <= 24:
		return hour >= bumper_harvest_start_hour and hour < end_hour
	return hour >= bumper_harvest_start_hour or hour < (end_hour - 24)


## Returns remaining Bumper Harvest time in real minutes (0.0 when inactive).
func get_bumper_harvest_minutes_left() -> float:
	if not is_bumper_harvest():
		return 0.0
	var current_hours: float = float(hour) + (minute / 60.0)
	var start_h: float = float(bumper_harvest_start_hour)
	var end_h: float = start_h + float(bumper_harvest_duration_hours)
	var remaining_hours: float = 0.0
	if end_h <= 24.0:
		remaining_hours = maxf(0.0, end_h - current_hours)
	elif current_hours >= start_h:
		remaining_hours = maxf(0.0, end_h - current_hours)
	else:
		remaining_hours = maxf(0.0, (end_h - 24.0) - current_hours)
	return remaining_hours * minutes_per_ingame_hour


func get_season() -> String:
	return SEASONS[season_index % SEASONS.size()]


func get_time_of_day() -> String:
	if hour >= 5 and hour <= 9:
		return "morning"
	if hour >= 10 and hour <= 16:
		return "day"
	if hour >= 17 and hour <= 20:
		return "evening"
	return "night"


func get_formatted_time() -> String:
	return "%02d:%02d" % [hour, int(floor(minute))]


func get_total_days_elapsed() -> int:
	return (season_index * days_per_season) + (day - 1)


func set_state_direct(
	new_season: String,
	new_day: int,
	new_hour: int,
	new_minute: float,
	new_weather: String
) -> void:
	var s_idx: int = SEASONS.find(new_season)
	season_index = s_idx if s_idx >= 0 else 0
	day = clampi(new_day, 1, days_per_season)
	hour = posmod(new_hour, 24)
	minute = clampf(new_minute, 0.0, 59.999)
	weather = new_weather if WEATHERS.has(new_weather) else "sunny"


func to_dict() -> Dictionary:
	return {
		"day": day,
		"season": get_season(),
		"season_index": season_index,
		"hour": hour,
		"minute": minute,
		"weather": weather,
		"hours_since_weather_change": hours_since_weather_change,
		"bumper_harvest": is_bumper_harvest(),
		"bumper_harvest_minutes_left": get_bumper_harvest_minutes_left(),
	}


func from_dict(data: Dictionary) -> void:
	var season_str: String = String(data.get("season", ""))
	if season_str != "" and SEASONS.has(season_str):
		season_index = SEASONS.find(season_str)
	else:
		season_index = posmod(int(data.get("season_index", 0)), SEASONS.size())
	day = maxi(1, int(data.get("day", 1)))
	hour = posmod(int(data.get("hour", 7)), 24)
	minute = clampf(float(data.get("minute", 0.0)), 0.0, 59.999)
	var loaded_weather: String = String(data.get("weather", "sunny"))
	weather = loaded_weather if WEATHERS.has(loaded_weather) else "sunny"
	hours_since_weather_change = maxi(0, int(data.get("hours_since_weather_change", 0)))


func _roll_weather() -> String:
	var total_weight: float = 0.0
	for w: String in WEATHERS:
		total_weight += maxf(0.0, float(weather_weights.get(w, 0.0)))
	if total_weight <= 0.0:
		return "sunny"
	var roll: float = _rng.randf() * total_weight
	var cumulative: float = 0.0
	for w: String in WEATHERS:
		cumulative += maxf(0.0, float(weather_weights.get(w, 0.0)))
		if roll <= cumulative:
			return w
	return WEATHERS[0]
