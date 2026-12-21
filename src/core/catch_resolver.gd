class_name CatchResolver
extends RefCounted
## Implements the 5-step TapFish catch resolution pipeline (requirement.md §5.3).
## Pure logic: injectable RandomNumberGenerator, ZERO UI/SceneTree/OS clock dependencies.

const RARITY_TIERS_DESC: Array[String] = ["legendary", "rare", "common"]
const SIZE_TIERS: Array[String] = ["small", "medium", "large"]

var _db: ContentDB
var _default_rng: RandomNumberGenerator


func _init(content_db: ContentDB, rng: RandomNumberGenerator = null) -> void:
	_db = content_db
	if rng != null:
		_default_rng = rng
	else:
		_default_rng = RandomNumberGenerator.new()
		_default_rng.seed = 424242


## Converts a raw casting meter release value (0.0..1.0) into Cast Quality (0.0..1.0)
## using the configurable sweet spot from tuning.json.
func compute_cast_quality(meter_value: float) -> float:
	var m: float = clampf(meter_value, 0.0, 1.0)
	var sweet_min: float = float(_db.get_tuning_value("cast_quality_sweet_spot_min", 0.85))
	var sweet_max: float = float(_db.get_tuning_value("cast_quality_sweet_spot_max", 0.95))
	if m >= sweet_min and m <= sweet_max:
		return 1.0
	if m < sweet_min:
		return clampf(m / maxf(0.01, sweet_min), 0.0, 1.0)
	var overshoot: float = (m - sweet_max) / maxf(0.01, 1.0 - sweet_max)
	return clampf(1.0 - overshoot * 0.45, 0.25, 1.0)


## Computes the waiting duration before a bite occurs (in seconds).
func compute_bite_wait_time(
	biome_id: String,
	bait_id: String = "",
	bobber_id: String = "",
	rng: RandomNumberGenerator = null
) -> float:
	var active_rng: RandomNumberGenerator = rng if rng != null else _default_rng
	var wait_min: float = float(_db.get_tuning_value("bite_wait_min_sec", 1.5))
	var wait_max: float = float(_db.get_tuning_value("bite_wait_max_sec", 5.0))
	var base_wait: float = active_rng.randf_range(wait_min, maxf(wait_min, wait_max))

	var biome: Dictionary = _db.get_biome(biome_id)
	var biome_mult: float = float(biome.get("wait_time_mult", 1.0))

	var speed_mult: float = 1.0
	if bait_id != "":
		var bait: Dictionary = _db.get_bait(bait_id)
		speed_mult *= maxf(0.2, float(bait.get("bite_speed_mult", 1.0)))
	if bobber_id != "":
		var bobber: Dictionary = _db.get_bobber(bobber_id)
		speed_mult *= maxf(0.2, float(bobber.get("bite_speed_mult", 1.0)))

	return maxf(0.5, (base_wait * biome_mult) / speed_mult)


## Computes effective rarity probabilities after pole, bait, bobber, player level,
## and cast_quality modifiers, clamped to configured caps (FR-CATCH-001, FR-CATCH-002).
func compute_rarity_rates(
	pole_id: String,
	bait_id: String,
	bobber_id: String,
	player_level: int,
	cast_quality: float
) -> Dictionary:
	var base_rates: Dictionary = _db.get_tuning_dict("base_rarity_rates")
	var caps: Dictionary = _db.get_tuning_dict("rarity_caps")
	var lvl_bonus: Dictionary = _db.get_tuning_dict("level_rarity_bonus_per_level")
	var cast_weight: Dictionary = _db.get_tuning_dict("cast_quality_rarity_weight")

	var pole: Dictionary = _db.get_pole(pole_id)
	var bait: Dictionary = _db.get_bait(bait_id) if bait_id != "" else {}
	var bobber: Dictionary = _db.get_bobber(bobber_id) if bobber_id != "" else {}

	var q: float = clampf(cast_quality, 0.0, 1.0)
	var lvl_steps: float = float(maxi(0, player_level - 1))

	var pole_luck: float = float(pole.get("rarity_luck", 0.0))
	var bait_bonus_dict: Dictionary = bait.get("rarity_bonus", {}) if bait.get("rarity_bonus", {}) is Dictionary else {}
	var bobber_bonus_dict: Dictionary = bobber.get("rarity_bonus", {}) if bobber.get("rarity_bonus", {}) is Dictionary else {}

	var rare_rate: float = float(base_rates.get("rare", 0.10))
	rare_rate += pole_luck
	rare_rate += float(bait_bonus_dict.get("rare", 0.0))
	rare_rate += float(bobber_bonus_dict.get("rare", 0.0))
	rare_rate += lvl_steps * float(lvl_bonus.get("rare", 0.005))
	rare_rate += q * float(cast_weight.get("rare", 0.08))

	var legendary_share: float = float(_db.get_tuning_value("pole_luck_legendary_share", 0.35))
	var legendary_rate: float = float(base_rates.get("legendary", 0.05))
	legendary_rate += pole_luck * legendary_share
	legendary_rate += float(bait_bonus_dict.get("legendary", 0.0))
	legendary_rate += float(bobber_bonus_dict.get("legendary", 0.0))
	legendary_rate += lvl_steps * float(lvl_bonus.get("legendary", 0.002))
	legendary_rate += q * float(cast_weight.get("legendary", 0.03))

	var rare_max: float = clampf(float(caps.get("rare_max", 0.35)), 0.0, 1.0)
	var legendary_max: float = clampf(float(caps.get("legendary_max", 0.15)), 0.0, 1.0)

	rare_rate = clampf(rare_rate, 0.0, rare_max)
	legendary_rate = clampf(legendary_rate, 0.0, legendary_max)

	# Keep total non-common probability <= 1.0
	if rare_rate + legendary_rate > 1.0:
		var scale: float = 1.0 / (rare_rate + legendary_rate)
		rare_rate *= scale
		legendary_rate *= scale

	var common_rate: float = maxf(0.0, 1.0 - rare_rate - legendary_rate)
	return {
		"common": common_rate,
		"rare": rare_rate,
		"legendary": legendary_rate,
	}


## Executes the 5-step catch resolution pipeline and returns a catch payload Dictionary.
func resolve_catch(
	biome_id: String,
	season: String,
	time_of_day: String,
	weather: String,
	pole_id: String,
	bait_id: String,
	bobber_id: String,
	player_level: int,
	cast_quality: float,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var active_rng: RandomNumberGenerator = rng if rng != null else _default_rng
	var q: float = clampf(cast_quality, 0.0, 1.0)

	# Step 1: Build eligible pool by biome + season + time_of_day + weather (FR-CATCH-003)
	var pool: Array[Dictionary] = _db.filter_eligible_fish(biome_id, season, time_of_day, weather)
	var used_pool_fallback: bool = false
	if pool.is_empty():
		used_pool_fallback = true
		pool = _db.filter_fish_for_dex(biome_id, season, "")
	if pool.is_empty():
		pool = _db.filter_fish_for_dex(biome_id, "", "")
	if pool.is_empty():
		pool = _db.get_all_fish()
	if pool.is_empty():
		return {}

	# Step 2: Roll rarity with modifiers clamped to caps (FR-CATCH-001, FR-CATCH-002)
	var rates: Dictionary = compute_rarity_rates(pole_id, bait_id, bobber_id, player_level, q)
	var rolled_rarity: String = _roll_rarity(rates, active_rng)

	# Step 3: Fallback to next lower rarity if rolled tier has no eligible species (FR-CATCH-004)
	var chosen_rarity: String = rolled_rarity
	var tier_pool: Array[Dictionary] = _filter_by_rarity(pool, chosen_rarity)
	var used_rarity_fallback: bool = false
	if tier_pool.is_empty():
		used_rarity_fallback = true
		var start_idx: int = RARITY_TIERS_DESC.find(rolled_rarity)
		if start_idx < 0:
			start_idx = 0
		for i: int in range(start_idx + 1, RARITY_TIERS_DESC.size()):
			var candidate_rarity: String = RARITY_TIERS_DESC[i]
			tier_pool = _filter_by_rarity(pool, candidate_rarity)
			if not tier_pool.is_empty():
				chosen_rarity = candidate_rarity
				break
	if tier_pool.is_empty():
		tier_pool = pool
		chosen_rarity = String(tier_pool[0].get("rarity", "common"))

	# Step 4: Weighted species selection within chosen rarity tier
	var species: Dictionary = _pick_weighted_species(tier_pool, active_rng)
	var species_id: String = String(species.get("id", ""))

	# Step 5: Roll size & compute fight difficulty (FR-CATCH-005, FR-CATCH-006)
	var size: String = _roll_size(q, active_rng)
	var pole: Dictionary = _db.get_pole(pole_id)
	var bait: Dictionary = _db.get_bait(bait_id) if bait_id != "" else {}
	var bobber: Dictionary = _db.get_bobber(bobber_id) if bobber_id != "" else {}

	var size_mods: Dictionary = _db.get_tuning_dict("size_difficulty_modifiers")
	var base_diff: float = float(species.get("difficulty", 0.25))
	var size_mod: float = float(size_mods.get(size, 0.0))
	var pole_control: float = float(pole.get("control", 0.0))
	var diff_min: float = float(_db.get_tuning_value("fight_difficulty_min", 0.05))
	var diff_max: float = float(_db.get_tuning_value("fight_difficulty_max", 1.0))
	var fight_difficulty: float = clampf(base_diff + size_mod - pole_control, diff_min, diff_max)

	var drain_reduction: float = clampf(
		float(bait.get("drain_reduction", 0.0)) + float(bobber.get("drain_reduction", 0.0)),
		0.0,
		0.6
	)

	return {
		"species_id": species_id,
		"species_name": String(species.get("name", species_id)),
		"rarity": chosen_rarity,
		"rolled_rarity": rolled_rarity,
		"size": size,
		"movement_pattern": String(species.get("movement_pattern", "calm")),
		"fight_difficulty": fight_difficulty,
		"catch_bar_size": float(pole.get("catch_bar_size", 1.0)),
		"drain_reduction": drain_reduction,
		"cast_quality": q,
		"base_xp": int(species.get("base_xp", 10)),
		"used_fallback": used_pool_fallback or used_rarity_fallback,
		"used_rarity_fallback": used_rarity_fallback,
	}


## Computes XP earned for a caught fish based on base_xp, rarity, and size (FR-LVL-001).
func calculate_catch_xp(species_id: String, size: String) -> int:
	var species: Dictionary = _db.get_fish(species_id)
	if species.is_empty():
		return 0
	var base_xp: float = float(species.get("base_xp", 10))
	var rarity: String = String(species.get("rarity", "common"))
	var rarity_mults: Dictionary = _db.get_tuning_dict("rarity_xp_multipliers")
	var size_mults: Dictionary = _db.get_tuning_dict("size_xp_multipliers")
	var r_mult: float = float(rarity_mults.get(rarity, 1.0))
	var s_mult: float = float(size_mults.get(size, 1.0))
	return maxi(1, int(round(base_xp * r_mult * s_mult)))


func _roll_rarity(rates: Dictionary, rng: RandomNumberGenerator) -> String:
	var roll: float = rng.randf()
	var leg: float = float(rates.get("legendary", 0.05))
	var rare: float = float(rates.get("rare", 0.10))
	if roll < leg:
		return "legendary"
	if roll < leg + rare:
		return "rare"
	return "common"


func _filter_by_rarity(pool: Array[Dictionary], rarity: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in pool:
		if String(entry.get("rarity", "")) == rarity:
			result.append(entry)
	return result


func _pick_weighted_species(pool: Array[Dictionary], rng: RandomNumberGenerator) -> Dictionary:
	var total_weight: float = 0.0
	for entry: Dictionary in pool:
		total_weight += maxf(0.01, float(entry.get("weight", 1.0)))
	var roll: float = rng.randf() * total_weight
	var cumulative: float = 0.0
	for entry: Dictionary in pool:
		cumulative += maxf(0.01, float(entry.get("weight", 1.0)))
		if roll <= cumulative:
			return entry
	return pool[pool.size() - 1]


func _roll_size(cast_quality: float, rng: RandomNumberGenerator) -> String:
	var base_w: Dictionary = _db.get_tuning_dict("size_base_weights")
	var q_w: Dictionary = _db.get_tuning_dict("cast_quality_size_weight")

	var w_small: float = maxf(0.01, float(base_w.get("small", 0.55)))
	var w_medium: float = maxf(0.01, float(base_w.get("medium", 0.33)) + cast_quality * float(q_w.get("medium", 0.20)))
	var w_large: float = maxf(0.01, float(base_w.get("large", 0.12)) + cast_quality * float(q_w.get("large", 0.25)))

	var total: float = w_small + w_medium + w_large
	var roll: float = rng.randf() * total
	if roll < w_small:
		return "small"
	if roll < w_small + w_medium:
		return "medium"
	return "large"
