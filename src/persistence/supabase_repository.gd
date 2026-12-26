class_name SupabaseRepository
extends Repository
## Phase 2 Supabase (PostgreSQL) PostgREST repository skeleton (NFR-ARCH-004, NFR-ONL-001).
## Reads endpoint & publishable anon key from gitignored supabase_local_config.json.
## Never hardcodes secrets or service-role keys.

const CONFIG_PATHS: Array[String] = [
	"user://supabase_local_config.json",
	"res://supabase_local_config.json",
]

var supabase_url: String = ""
var anon_key: String = ""
var access_token: String = ""
var _configured: bool = false
var _last_error: String = ""


func _init(config_override: Dictionary = {}) -> void:
	if not config_override.is_empty():
		apply_config(config_override)
	else:
		load_local_config()


## Loads Supabase config from user:// or res:// gitignored JSON if present.
func load_local_config() -> bool:
	for path: String in CONFIG_PATHS:
		if not FileAccess.file_exists(path):
			continue
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		if file == null:
			continue
		var raw: String = file.get_as_text()
		file.close()
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			return apply_config(parsed as Dictionary)
	_configured = false
	return false


func apply_config(cfg: Dictionary) -> bool:
	supabase_url = String(cfg.get("supabase_url", "")).trim_suffix("/")
	anon_key = String(cfg.get("anon_key", ""))
	_configured = supabase_url != "" and anon_key != ""
	return _configured


static func has_local_config() -> bool:
	var probe: SupabaseRepository = SupabaseRepository.new()
	return probe.is_configured()


func is_configured() -> bool:
	return _configured


func set_access_token(token: String) -> void:
	access_token = token


func get_last_error() -> String:
	return _last_error


func get_backend_name() -> String:
	return "supabase_rest"


func build_rest_url(table_or_rpc: String) -> String:
	return "%s/rest/v1/%s" % [supabase_url, table_or_rpc]


func build_auth_url(auth_path: String) -> String:
	return "%s/auth/v1/%s" % [supabase_url, auth_path.trim_prefix("/")]


func build_headers() -> PackedStringArray:
	var bearer: String = access_token if access_token != "" else anon_key
	return PackedStringArray([
		"Content-Type: application/json",
		"apikey: %s" % anon_key,
		"Authorization: Bearer %s" % bearer,
		"Prefer: return=representation",
	])


func build_auth_headers(include_bearer: bool = false) -> PackedStringArray:
	var headers: PackedStringArray = PackedStringArray([
		"Content-Type: application/json",
		"apikey: %s" % anon_key,
	])
	if include_bearer and access_token != "":
		headers.append("Authorization: Bearer %s" % access_token)
	return headers


func init_db() -> bool:
	if not _configured:
		_last_error = "supabase_local_config.json not found or incomplete"
		return false
	return true


## Builds a sync payload suitable for PostgREST upsert when paired with an active HTTPRequest node.
func build_sync_payload(player_state: PlayerState, world_clock: WorldClock) -> Dictionary:
	return {
		"player_profile": {
			"player_id": player_state.account_id,
			"display_name": player_state.display_name,
			"friend_code": player_state.friend_code,
			"coins": player_state.coins,
			"xp": player_state.xp,
			"level": player_state.level,
			"total_catches": player_state.total_catches,
			"rare_catches": player_state.rare_catches,
			"legendary_catches": player_state.legendary_catches,
			"fishing_score": player_state.get_fishing_score(),
			"unique_species_count": player_state.get_unique_species_count(),
			"age_verified": player_state.age_verified,
			"under_13_blocked": player_state.under_13_blocked,
			"unlocked_biomes_json": player_state.unlocked_biomes.duplicate(),
		},
		"player_settings": {
			"player_id": player_state.account_id,
			"music_vol": float(player_state.settings.get("music_vol", 0.7)),
			"sfx_vol": float(player_state.settings.get("sfx_vol", 0.85)),
			"haptics_enabled": bool(player_state.settings.get("haptics_enabled", true)),
			"language": String(player_state.settings.get("language", "en")),
			"tutorial_completed": player_state.tutorial_completed,
			"starter_selected": player_state.starter_selected,
		},
		"equipped_loadout": player_state.equipped_loadout.duplicate(true),
		"world_state": world_clock.to_dict(),
	}


func save_all(_player_state: PlayerState, _world_clock: WorldClock) -> bool:
	if not _configured:
		_last_error = "supabase_not_configured"
		return false
	# Synchronous save stub: real async HTTPRequest dispatch is performed by the online coordinator.
	_last_error = "async_http_required"
	return false


func load_all(_player_state: PlayerState, _world_clock: WorldClock) -> bool:
	if not _configured:
		_last_error = "supabase_not_configured"
		return false
	_last_error = "async_http_required"
	return false


func reset_all() -> bool:
	_last_error = "remote_reset_requires_server_rpc"
	return false
