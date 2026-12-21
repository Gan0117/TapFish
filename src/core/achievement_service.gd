class_name AchievementService
extends RefCounted
## Evaluates milestone achievements and awards coins & exclusive badge items (FR-ACH-001..003).
## Pure logic: ZERO UI/SceneTree/OS clock dependencies.

var _db: ContentDB


func _init(content_db: ContentDB) -> void:
	_db = content_db


## Evaluates all achievements against the current PlayerState.
## Grants rewards for newly unlocked achievements and returns an Array of unlocked achievement Dictionaries.
func evaluate(player_state: PlayerState, timestamp_label: String = "") -> Array[Dictionary]:
	var newly_unlocked: Array[Dictionary] = []
	var all_achievements: Array[Dictionary] = _db.get_all_achievements()

	for ach: Dictionary in all_achievements:
		var ach_id: String = String(ach.get("id", ""))
		if ach_id == "" or player_state.is_achievement_unlocked(ach_id):
			continue

		var condition_type: String = String(ach.get("condition_type", ""))
		var target: int = maxi(1, int(ach.get("target", 1)))
		var current_progress: int = _compute_progress(player_state, ach, condition_type)

		var met: bool = current_progress >= target
		player_state.achievement_progress[ach_id] = {
			"achievement_id": ach_id,
			"unlocked": met,
			"unlocked_at": timestamp_label if met else "",
			"progress": mini(current_progress, target),
		}

		if met:
			_grant_rewards(player_state, ach)
			newly_unlocked.append(ach.duplicate(true))

	return newly_unlocked


func _compute_progress(player_state: PlayerState, ach: Dictionary, condition_type: String) -> int:
	match condition_type:
		"total_catches":
			return player_state.total_catches
		"unique_species":
			return player_state.get_unique_species_count()
		"rare_catches":
			return player_state.rare_catches
		"legendary_catches":
			return player_state.legendary_catches
		"species_all_three_sizes":
			return player_state.get_species_with_all_sizes_count()
		"season_completed":
			var target_season: String = String(ach.get("target_season", ""))
			if target_season == "":
				return 0
			var target_biome: String = String(ach.get("target_biome", "biome_pond"))
			var season_fish: Array[Dictionary] = _db.filter_fish_for_dex(target_biome, target_season, "")
			if season_fish.is_empty():
				return 0
			for entry: Dictionary in season_fish:
				var sid: String = String(entry.get("id", ""))
				if not player_state.fishdex_entries.has(sid):
					return 0
			return 1
		_:
			return 0


func _grant_rewards(player_state: PlayerState, ach: Dictionary) -> void:
	var reward_coins: int = maxi(0, int(ach.get("reward_coins", 0)))
	if reward_coins > 0:
		player_state.coins += reward_coins

	var badge_id: String = String(ach.get("reward_badge_id", ""))
	if badge_id != "":
		player_state.grant_item("badge", badge_id, 1, "achievement")

	var reward_item_type: String = String(ach.get("reward_item_type", ""))
	var reward_item_id: String = String(ach.get("reward_item_id", ""))
	if reward_item_type != "" and reward_item_id != "":
		player_state.grant_item(reward_item_type, reward_item_id, 1, "achievement")
