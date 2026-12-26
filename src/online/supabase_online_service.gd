class_name SupabaseOnlineService
extends OnlineService
## Live Supabase Auth & RPC adapter wired to supabase/migrations/002_rls_and_rpcs.sql
## and 003_account_deletion.sql.
## Keeps all synchronous contract helpers intact for tests while providing async HTTPRequest
## methods when bound to a host Node via bind_http_host().
## Never hardcodes or logs URLs, anon keys, or access tokens.

const SESSION_PATH: String = "user://supabase_session.json"
const REQUEST_TIMEOUT_SEC: float = 15.0
const CODE_ALPHABET: String = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

var _repo: SupabaseRepository
var _http_host: Node = null
var _access_token: String = ""
var _refresh_token: String = ""
var _user_id: String = ""
var _display_name: String = ""
var _friend_code: String = ""
var _expires_at: int = 0


func _init(repo: SupabaseRepository = null) -> void:
	_repo = repo if repo != null else SupabaseRepository.new()


func is_mock() -> bool:
	return false


func is_configured() -> bool:
	return _repo.is_configured()


func is_authenticated() -> bool:
	return _access_token != "" and _user_id != ""


func get_user_id() -> String:
	return _user_id


func get_friend_code() -> String:
	return _friend_code


## Binds a SceneTree Node used to spawn short-lived HTTPRequest children for async calls.
func bind_http_host(host: Node) -> void:
	_http_host = host


## Loads a saved session from user://supabase_session.json if present and valid.
func load_saved_session() -> bool:
	if not FileAccess.file_exists(SESSION_PATH):
		return false
	var file: FileAccess = FileAccess.open(SESSION_PATH, FileAccess.READ)
	if file == null:
		return false
	var raw: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return false
	var data: Dictionary = parsed as Dictionary
	var token: String = String(data.get("access_token", ""))
	var uid: String = String(data.get("user_id", ""))
	if token == "" or uid == "":
		return false
	_access_token = token
	_refresh_token = String(data.get("refresh_token", ""))
	_user_id = uid
	_display_name = String(data.get("display_name", "Angler"))
	_friend_code = String(data.get("friend_code", ""))
	_expires_at = int(data.get("expires_at", 0))
	_repo.set_access_token(_access_token)
	return true


## Clears in-memory tokens and deletes user://supabase_session.json.
func clear_saved_session() -> void:
	_access_token = ""
	_refresh_token = ""
	_user_id = ""
	_display_name = ""
	_friend_code = ""
	_expires_at = 0
	_repo.set_access_token("")
	if FileAccess.file_exists(SESSION_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SESSION_PATH))


func _save_session() -> bool:
	var file: FileAccess = FileAccess.open(SESSION_PATH, FileAccess.WRITE)
	if file == null:
		return false
	var payload: Dictionary = {
		"access_token": _access_token,
		"refresh_token": _refresh_token,
		"user_id": _user_id,
		"display_name": _display_name,
		"friend_code": _friend_code,
		"expires_at": _expires_at,
	}
	file.store_string(JSON.stringify(payload))
	file.close()
	return true


func _generate_friend_code(seed_text: String) -> String:
	var digest: PackedByteArray = seed_text.sha256_buffer()
	var chars: String = ""
	var alpha_len: int = CODE_ALPHABET.length()
	for i: int in range(6):
		var b: int = int(digest[i]) if i < digest.size() else (i * 17 + 7)
		chars += CODE_ALPHABET.substr(b % alpha_len, 1)
	return "TF-%s" % chars


func _sanitize_display_name(raw_name: String) -> String:
	var clean: String = raw_name.strip_edges()
	if clean == "":
		return "Angler"
	if clean.length() > 24:
		return clean.substr(0, 24)
	return clean


func _extract_error_message(parsed: Variant, http_code: int) -> String:
	if parsed is Dictionary:
		var d: Dictionary = parsed as Dictionary
		for key: String in ["error_description", "msg", "message", "error"]:
			if d.has(key) and String(d[key]).strip_edges() != "":
				return String(d[key]).strip_edges()
	return "http_error_%d" % http_code


func _http_post_json_async(
	url: String,
	headers: PackedStringArray,
	body_dict: Dictionary
) -> Dictionary:
	if not is_configured():
		return { "ok": false, "error": "supabase_not_configured", "http_code": 0, "data": null }
	if _http_host == null or not is_instance_valid(_http_host):
		return { "ok": false, "error": "http_host_not_bound", "http_code": 0, "data": null }

	var req: HTTPRequest = HTTPRequest.new()
	req.timeout = REQUEST_TIMEOUT_SEC
	_http_host.add_child(req)

	var body_json: String = JSON.stringify(body_dict)
	var err: Error = req.request(url, headers, HTTPClient.METHOD_POST, body_json)
	if err != OK:
		req.queue_free()
		return { "ok": false, "error": "http_request_failed_%d" % int(err), "http_code": 0, "data": null }

	var response: Array = await req.request_completed
	req.queue_free()

	var result_code: int = int(response[0])
	var http_code: int = int(response[1])
	var resp_body: PackedByteArray = response[3] as PackedByteArray

	if result_code != HTTPRequest.RESULT_SUCCESS:
		return { "ok": false, "error": "network_error_%d" % result_code, "http_code": http_code, "data": null }

	var parsed: Variant = null
	if resp_body.size() > 0:
		var text: String = resp_body.get_string_from_utf8().strip_edges()
		if text != "":
			parsed = JSON.parse_string(text)

	if http_code < 200 or http_code >= 300:
		return {
			"ok": false,
			"error": _extract_error_message(parsed, http_code),
			"http_code": http_code,
			"data": parsed,
		}

	return {
		"ok": true,
		"http_code": http_code,
		"data": parsed,
	}


func _apply_auth_response(data: Variant, fallback_display_name: String) -> Dictionary:
	if not (data is Dictionary):
		return { "ok": false, "error": "invalid_auth_response" }
	var d: Dictionary = data as Dictionary
	var token: String = String(d.get("access_token", ""))
	var user_var: Variant = d.get("user", {})
	var user_dict: Dictionary = user_var as Dictionary if user_var is Dictionary else {}
	var uid: String = String(user_dict.get("id", ""))
	if uid == "" and d.has("id"):
		uid = String(d.get("id", ""))

	if token == "":
		if uid != "":
			return { "ok": false, "error": "email_confirmation_required" }
		return { "ok": false, "error": "missing_access_token" }
	if uid == "":
		return { "ok": false, "error": "missing_user_id" }

	_access_token = token
	_refresh_token = String(d.get("refresh_token", ""))
	_user_id = uid
	var meta_var: Variant = user_dict.get("user_metadata", {})
	var meta: Dictionary = meta_var as Dictionary if meta_var is Dictionary else {}
	var meta_name: String = String(meta.get("display_name", ""))
	_display_name = _sanitize_display_name(meta_name if meta_name != "" else fallback_display_name)
	if _friend_code == "":
		_friend_code = _generate_friend_code(uid)
	if d.has("expires_at"):
		_expires_at = int(d.get("expires_at", 0))
	elif d.has("expires_in"):
		_expires_at = int(Time.get_unix_time_from_system()) + int(d.get("expires_in", 0))
	else:
		_expires_at = 0

	_repo.set_access_token(_access_token)
	_save_session()
	return { "ok": true, "user_id": _user_id, "display_name": _display_name }


func _ensure_profile_after_auth(preferred_name: String) -> Dictionary:
	var clean_name: String = _sanitize_display_name(preferred_name)
	var candidate_code: String = _friend_code if _friend_code != "" else _generate_friend_code(_user_id)
	var rpc_res: Dictionary = await call_rpc_async("rpc_ensure_profile", {
		"p_display_name": clean_name,
		"p_friend_code": candidate_code,
	})
	var profile_ensured: bool = bool(rpc_res.get("ok", false))
	var profile_error: String = ""
	if profile_ensured:
		var server_name: String = String(rpc_res.get("display_name", ""))
		var server_code: String = String(rpc_res.get("friend_code", ""))
		if server_name != "":
			_display_name = server_name
		if server_code != "":
			_friend_code = server_code
		_save_session()
	else:
		profile_error = String(rpc_res.get("error", "profile_ensure_failed"))
	return {
		"ok": true,
		"user_id": _user_id,
		"account_id": _user_id,
		"display_name": _display_name,
		"friend_code": _friend_code,
		"profile_ensured": profile_ensured,
		"profile_error": profile_error,
	}


## Performs Supabase Anonymous Auth (POST /auth/v1/signup with {}), persists session,
## and calls rpc_ensure_profile to provision the player's server profile row.
func sign_in_anonymous_async(display_name: String) -> Dictionary:
	var clean_name: String = _sanitize_display_name(display_name)
	var res: Dictionary = await _http_post_json_async(
		_repo.build_auth_url("signup"),
		_repo.build_auth_headers(false),
		{}
	)
	if not bool(res.get("ok", false)):
		return {
			"ok": false,
			"error": String(res.get("error", "anonymous_auth_failed")),
			"http_code": int(res.get("http_code", 0)),
		}
	var auth_state: Dictionary = _apply_auth_response(res.get("data"), clean_name)
	if not bool(auth_state.get("ok", false)):
		return auth_state
	return await _ensure_profile_after_auth(clean_name)


## Signs in an existing email/password user via POST /auth/v1/token?grant_type=password.
func sign_in_email_async(email: String, password: String) -> Dictionary:
	var clean_email: String = email.strip_edges()
	if clean_email == "" or password == "":
		return { "ok": false, "error": "email_and_password_required" }
	var res: Dictionary = await _http_post_json_async(
		_repo.build_auth_url("token?grant_type=password"),
		_repo.build_auth_headers(false),
		{
			"email": clean_email,
			"password": password,
		}
	)
	if not bool(res.get("ok", false)):
		return {
			"ok": false,
			"error": String(res.get("error", "email_sign_in_failed")),
			"http_code": int(res.get("http_code", 0)),
		}
	var auth_state: Dictionary = _apply_auth_response(res.get("data"), _display_name)
	if not bool(auth_state.get("ok", false)):
		return auth_state
	return await _ensure_profile_after_auth(_display_name)


## Registers a new email/password user via POST /auth/v1/signup.
func sign_up_email_async(email: String, password: String, display_name: String) -> Dictionary:
	var clean_email: String = email.strip_edges()
	var clean_name: String = _sanitize_display_name(display_name)
	if clean_email == "":
		return { "ok": false, "error": "email_required" }
	if password.length() < 6:
		return { "ok": false, "error": "password_too_short" }
	var res: Dictionary = await _http_post_json_async(
		_repo.build_auth_url("signup"),
		_repo.build_auth_headers(false),
		{
			"email": clean_email,
			"password": password,
			"data": { "display_name": clean_name },
		}
	)
	if not bool(res.get("ok", false)):
		return {
			"ok": false,
			"error": String(res.get("error", "email_sign_up_failed")),
			"http_code": int(res.get("http_code", 0)),
		}
	var auth_state: Dictionary = _apply_auth_response(res.get("data"), clean_name)
	if not bool(auth_state.get("ok", false)):
		return auth_state
	return await _ensure_profile_after_auth(clean_name)


## Executes a PostgREST RPC via POST /rest/v1/rpc/<rpc_name>.
## Never crashes on network or HTTP errors; returns { ok: false, error: ... }.
func call_rpc_async(rpc_name: String, payload: Dictionary = {}) -> Dictionary:
	var clean_rpc: String = rpc_name.strip_edges()
	if clean_rpc == "":
		return { "ok": false, "error": "invalid_rpc_name" }
	var res: Dictionary = await _http_post_json_async(
		_repo.build_rest_url("rpc/%s" % clean_rpc),
		_repo.build_headers(),
		payload
	)
	if not bool(res.get("ok", false)):
		return {
			"ok": false,
			"error": String(res.get("error", "rpc_failed")),
			"http_code": int(res.get("http_code", 0)),
		}
	var data: Variant = res.get("data")
	if data is Dictionary:
		var d: Dictionary = data as Dictionary
		if d.has("ok"):
			return d
		return { "ok": true, "data": d }
	return { "ok": true, "data": data }


## Calls rpc_delete_my_account to wipe all server rows + auth.users, then clears local session.
func delete_account_async() -> Dictionary:
	if not is_configured():
		clear_saved_session()
		return { "ok": false, "error": "supabase_not_configured" }
	if not is_authenticated():
		clear_saved_session()
		return { "ok": false, "error": "not_authenticated" }
	var res: Dictionary = await call_rpc_async("rpc_delete_my_account", {})
	if bool(res.get("ok", false)):
		clear_saved_session()
		return { "ok": true }
	return {
		"ok": false,
		"error": String(res.get("error", "delete_account_failed")),
		"http_code": int(res.get("http_code", 0)),
	}


# ---------------------------------------------------------------------------
# Existing synchronous contract / request-builder methods (preserved for tests)
# ---------------------------------------------------------------------------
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
