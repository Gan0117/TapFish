class_name OnlineService
extends RefCounted
## Abstract interface for Phase 2 online, community, gifting, trading, and leaderboard operations.
## Allows swapping MockOnlineService (offline/dev) with SupabaseOnlineService (live backend).


func is_mock() -> bool:
	return true


func link_account(_player_state: PlayerState, _display_name: String) -> Dictionary:
	return { "ok": false, "error": "not_implemented" }


func get_friends() -> Array[Dictionary]:
	return []


func add_friend_by_code(_code: String) -> Dictionary:
	return { "ok": false, "error": "not_implemented" }


func get_gifts() -> Array[Dictionary]:
	return []


func send_gift(
	_friend_id: String,
	_gift_type: String,
	_item_id: String,
	_amount: int,
	_real_date_ymd: String
) -> Dictionary:
	return { "ok": false, "error": "not_implemented" }


func claim_gift(_gift_id: String, _player_state: PlayerState) -> Dictionary:
	return { "ok": false, "error": "not_implemented" }


func get_trades() -> Array[Dictionary]:
	return []


func propose_trade(
	_player_state: PlayerState,
	_friend_id: String,
	_offer_species: String,
	_offer_size: String,
	_request_species: String,
	_request_size: String,
	_real_date_ymd: String
) -> Dictionary:
	return { "ok": false, "error": "not_implemented" }


func accept_trade(
	_player_state: PlayerState,
	_trade_id: String,
	_real_date_ymd: String
) -> Dictionary:
	return { "ok": false, "error": "not_implemented" }


func cancel_trade(_trade_id: String) -> Dictionary:
	return { "ok": false, "error": "not_implemented" }


func get_daily_trades_used(_real_date_ymd: String) -> int:
	return 0


func get_daily_trade_cap() -> int:
	return 5


func get_leaderboard(
	_scope: String,
	_metric: String,
	_player_state: PlayerState,
	_content_db: ContentDB
) -> Array[Dictionary]:
	return []
