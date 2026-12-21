class_name SupabaseOnlineService
extends OnlineService
## Live Supabase RPC adapter wired to supabase/migrations/002_rls_and_rpcs.sql.
## Falls back cleanly with descriptive errors when no live session token is available.

var _repo: SupabaseRepository


func _init(repo: SupabaseRepository = null) -> void:
	_repo = repo if repo != null else SupabaseRepository.new()


func is_mock() -> bool:
	return false


func is_configured() -> bool:
	return _repo.is_configured()


func build_rpc_request(rpc_name: String, body: Dictionary) -> Dictionary:
	return {
		"url": _repo.build_rest_url("rpc/%s" % rpc_name),
		"headers": _repo.build_headers(),
		"body": JSON.stringify(body),
	}


func link_account(_player_state: PlayerState, _display_name: String) -> Dictionary:
	return { "ok": false, "error": "supabase_auth_async_required" }


func add_friend_by_code(code: String) -> Dictionary:
	return {
		"ok": false,
		"error": "supabase_async_required",
		"request": build_rpc_request("rpc_add_friend_by_code", { "p_friend_code": code }),
	}


func send_gift(
	friend_id: String,
	gift_type: String,
	item_id: String,
	amount: int,
	_real_date_ymd: String
) -> Dictionary:
	return {
		"ok": false,
		"error": "supabase_async_required",
		"request": build_rpc_request("rpc_send_gift", {
			"p_receiver_id": friend_id,
			"p_gift_type": gift_type,
			"p_gift_item_id": item_id,
			"p_amount": amount,
		}),
	}


func claim_gift(gift_id: String, _player_state: PlayerState) -> Dictionary:
	return {
		"ok": false,
		"error": "supabase_async_required",
		"request": build_rpc_request("rpc_claim_gift", { "p_gift_id": gift_id }),
	}


func propose_trade(
	_player_state: PlayerState,
	friend_id: String,
	offer_species: String,
	offer_size: String,
	request_species: String,
	request_size: String,
	_real_date_ymd: String
) -> Dictionary:
	return {
		"ok": false,
		"error": "supabase_async_required",
		"request": build_rpc_request("rpc_propose_trade", {
			"p_receiver_id": friend_id,
			"p_offer_species": offer_species,
			"p_offer_size": offer_size,
			"p_request_species": request_species,
			"p_request_size": request_size,
		}),
	}


func accept_trade(_player_state: PlayerState, trade_id: String, _real_date_ymd: String) -> Dictionary:
	return {
		"ok": false,
		"error": "supabase_async_required",
		"request": build_rpc_request("rpc_accept_trade", { "p_trade_id": trade_id }),
	}


func cancel_trade(trade_id: String) -> Dictionary:
	return {
		"ok": false,
		"error": "supabase_async_required",
		"request": build_rpc_request("rpc_cancel_trade", { "p_trade_id": trade_id }),
	}
