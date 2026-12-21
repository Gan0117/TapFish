class_name MockAdService
extends AdService
## Mock AdMob-ready provider for Phase 2 development (FR-AGE-003, FR-AGE-005).
## Strictly rejects ad requests if the player is not verified 13+ or is under-13 blocked.

const REWARD_COINS: int = 50
const REWARD_BAIT_QTY: int = 3
const REWARD_BAIT_ID: String = "bait_worm"

var _banner_visible: bool = false


func is_banner_visible() -> bool:
	return _banner_visible


func show_rewarded_ad(player_state: PlayerState, reward_type: String) -> Dictionary:
	if not can_show_ads(player_state):
		return { "ok": false, "error": "age_restricted" }
	match reward_type:
		"coins":
			player_state.coins += REWARD_COINS
			return {
				"ok": true,
				"reward_type": "coins",
				"item_id": "",
				"amount": REWARD_COINS,
			}
		"bait":
			player_state.grant_item("bait", REWARD_BAIT_ID, REWARD_BAIT_QTY, "rewarded_ad")
			return {
				"ok": true,
				"reward_type": "bait",
				"item_id": REWARD_BAIT_ID,
				"amount": REWARD_BAIT_QTY,
			}
		_:
			return { "ok": false, "error": "invalid_reward_type" }


func set_banner_visible(player_state: PlayerState, visible: bool) -> Dictionary:
	if visible and not can_show_ads(player_state):
		_banner_visible = false
		return { "ok": false, "error": "age_restricted" }
	_banner_visible = visible
	return { "ok": true, "visible": _banner_visible }
