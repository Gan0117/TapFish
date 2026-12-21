class_name AdService
extends RefCounted
## Abstract ad monetization interface gated strictly behind verified 13+ status (FR-AGE-003, FR-AGE-005).


func can_show_ads(player_state: PlayerState) -> bool:
	return player_state.age_verified and not player_state.under_13_blocked


func show_rewarded_ad(_player_state: PlayerState, _reward_type: String) -> Dictionary:
	return { "ok": false, "error": "not_implemented" }


func set_banner_visible(_player_state: PlayerState, _visible: bool) -> Dictionary:
	return { "ok": false, "error": "not_implemented" }
