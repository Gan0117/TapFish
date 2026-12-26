extends Node
## Service locator and high-level game facade connecting pure core logic,
## persistence (SQLiteRepository), and EventBus UI notifications.
## Autoload singleton name: AppContainer

var content_db: ContentDB
var world_clock: WorldClock
var catch_resolver: CatchResolver
var economy_service: EconomyService
var achievement_service: AchievementService
var player_state: PlayerState
var repository: Repository
var online_service: OnlineService
var ad_service: AdService

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _is_active: bool = true
var _simulation_enabled: bool = true
var _last_emitted_minute: int = -1
var _last_bumper_harvest: bool = false
var _ready_initialized: bool = false


func _ready() -> void:
	_rng.randomize()
	initialize_services()


## Initializes all core services and loads persisted save state.
func initialize_services(custom_repo: Repository = null, custom_seed: int = -1) -> void:
	if custom_seed >= 0:
		_rng.seed = custom_seed

	content_db = ContentDB.new()
	if not content_db.load_from_dir():
		push_error("AppContainer: failed to load ContentDB from res://data")

	world_clock = WorldClock.new(_rng, content_db.tuning)
	catch_resolver = CatchResolver.new(content_db, _rng)
	economy_service = EconomyService.new(content_db)
	achievement_service = AchievementService.new(content_db)
	player_state = PlayerState.new()

	if custom_repo != null:
		repository = custom_repo
	else:
		repository = SQLiteRepository.new()

	if SupabaseRepository.has_local_config():
		var sb_service: SupabaseOnlineService = SupabaseOnlineService.new()
		sb_service.bind_http_host(self)
		sb_service.load_saved_session()
		online_service = sb_service
	else:
		online_service = MockOnlineService.new()
	ad_service = MockAdService.new()

	repository.init_db()
	var loaded: bool = repository.load_all(player_state, world_clock)
	if not loaded:
		# Save initial default profile right away for clean persistence baseline
		repository.save_all(player_state, world_clock)

	_last_bumper_harvest = world_clock.is_bumper_harvest()
	_ready_initialized = true
	_emit_world_time()


func _process(delta: float) -> void:
	if not _ready_initialized or not _is_active or not _simulation_enabled:
		return
	# FR-TIME-001 / FR-TIME-002: WorldClock advances ONLY while actively playing.
	var changes: Dictionary = world_clock.advance(delta)
	var current_min: int = int(floor(world_clock.minute))
	if bool(changes.get("changed", false)) or current_min != _last_emitted_minute:
		_emit_world_time()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_is_active = false
			if _ready_initialized:
				save_game()
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			_is_active = true
		NOTIFICATION_WM_CLOSE_REQUEST:
			if _ready_initialized:
				save_game()
				if repository != null:
					repository.close()


## Allows UI flows (e.g. age gate modal) to pause/resume active world clock progression.
func set_active_simulation(active: bool) -> void:
	_simulation_enabled = active


## Returns the current bite wait duration using the equipped biome, pole, bait, and bobber.
func get_bite_wait_time() -> float:
	var lo: Dictionary = player_state.equipped_loadout
	var biome_id: String = String(lo.get("biome_id", "biome_pond"))
	var pole_id: String = String(lo.get("pole_id", "pole_wooden"))
	var bait_id: String = String(lo.get("bait_id", ""))
	if bait_id != "" and player_state.get_item_quantity("bait", bait_id) <= 0:
		bait_id = ""
	var bobber_id: String = String(lo.get("bobber_id", "bobber_cork"))
	return catch_resolver.compute_bite_wait_time(biome_id, bait_id, bobber_id, _rng, pole_id)


## Returns the current relaxed tap-to-catch reaction window using equipped pole, bait, and bobber.
func get_bite_reaction_window() -> float:
	var lo: Dictionary = player_state.equipped_loadout
	var pole_id: String = String(lo.get("pole_id", "pole_wooden"))
	var bait_id: String = String(lo.get("bait_id", ""))
	if bait_id != "" and player_state.get_item_quantity("bait", bait_id) <= 0:
		bait_id = ""
	var bobber_id: String = String(lo.get("bobber_id", "bobber_cork"))
	return catch_resolver.compute_bite_reaction_window(pole_id, bait_id, bobber_id)


## Maps normalized cast power (0.0..1.0) to cast distance in pixels.
func get_cast_distance_px(cast_power: float) -> float:
	return catch_resolver.compute_cast_distance_px(cast_power)


## Returns true if Bumper Harvest Hour is currently active.
func is_bumper_harvest() -> bool:
	if world_clock == null:
		return false
	return world_clock.is_bumper_harvest()


## Resolves the fish species, size, and tap-to-catch reaction window when a bite occurs (§5.3).
func resolve_bite(cast_quality: float) -> Dictionary:
	var lo: Dictionary = player_state.equipped_loadout
	var biome_id: String = String(lo.get("biome_id", "biome_pond"))
	var pole_id: String = String(lo.get("pole_id", "pole_wooden"))
	var bait_id: String = String(lo.get("bait_id", ""))
	var bobber_id: String = String(lo.get("bobber_id", "bobber_cork"))
	if bait_id != "" and player_state.get_item_quantity("bait", bait_id) <= 0:
		bait_id = ""
		player_state.equipped_loadout["bait_id"] = ""

	var catch_info: Dictionary = catch_resolver.resolve_catch(
		biome_id,
		world_clock.get_season(),
		world_clock.get_time_of_day(),
		world_clock.weather,
		pole_id,
		bait_id,
		bobber_id,
		player_state.level,
		cast_quality,
		_rng,
		world_clock.is_bumper_harvest()
	)
	if not catch_info.is_empty():
		EventBus.bite_triggered.emit(catch_info)
	return catch_info


## Finalizes a successful catch: adds fish (non-tradeable offline), consumes bait,
## awards XP, evaluates achievements, saves atomically, and emits UI signals.
func complete_catch(catch_info: Dictionary) -> Dictionary:
	var species_id: String = String(catch_info.get("species_id", ""))
	var size: String = String(catch_info.get("size", "small"))
	var rarity: String = String(catch_info.get("rarity", "common"))
	if species_id == "":
		return {}

	var timestamp_label: String = "%s Day %d %s" % [
		world_clock.get_season().capitalize(),
		world_clock.day,
		world_clock.get_formatted_time(),
	]

	# NFR-ONL-002: Offline Phase 1 catches are non-tradeable; post-account-link catches are tradeable.
	player_state.add_fish(species_id, size, 1, player_state.account_linked)
	var dex_info: Dictionary = player_state.record_fishdex(species_id, size, rarity, timestamp_label)

	# FR-BAIT-003: Successful catch consumes equipped bait.
	var prev_bait: String = String(player_state.equipped_loadout.get("bait_id", ""))
	var bait_consumed: bool = economy_service.handle_bait_after_attempt(player_state, "caught")
	var new_bait: String = String(player_state.equipped_loadout.get("bait_id", ""))
	if prev_bait != new_bait:
		EventBus.loadout_changed.emit("bait_id", new_bait)

	var xp_gained: int = catch_resolver.calculate_catch_xp(species_id, size)
	var max_lvl: int = int(content_db.get_tuning_value("max_level", 50))
	var xp_base: float = float(content_db.get_tuning_value("xp_curve_base", 50.0))
	var xp_exp: float = float(content_db.get_tuning_value("xp_curve_exponent", 1.45))
	var lvl_result: Dictionary = player_state.add_xp(xp_gained, max_lvl, xp_base, xp_exp)

	var unlocked_achs: Array[Dictionary] = achievement_service.evaluate(player_state, timestamp_label)
	var daily_id: String = get_daily_bonus_species_id()
	var coin_value: int = economy_service.calculate_fish_price(species_id, size, daily_id)

	var result: Dictionary = catch_info.duplicate(true)
	result["xp_gained"] = xp_gained
	result["coin_value"] = coin_value
	result["is_new_species"] = bool(dex_info.get("is_new_species", false))
	result["is_new_record"] = bool(dex_info.get("is_new_record", false))
	result["is_daily_bonus"] = (species_id == daily_id)
	result["bait_consumed"] = bait_consumed
	result["leveled_up"] = bool(lvl_result.get("leveled_up", false))
	result["new_level"] = int(lvl_result.get("new_level", player_state.level))
	result["achievements_unlocked"] = unlocked_achs

	save_game()

	EventBus.inventory_changed.emit()
	EventBus.xp_changed.emit(
		player_state.xp,
		PlayerState.xp_required_for_level(player_state.level, xp_base, xp_exp),
		player_state.level
	)
	if bool(lvl_result.get("leveled_up", false)):
		EventBus.level_up.emit(player_state.level)
	if not unlocked_achs.is_empty():
		EventBus.coins_changed.emit(player_state.coins)
		for ach: Dictionary in unlocked_achs:
			EventBus.achievement_unlocked.emit(ach)
	EventBus.fish_caught.emit(result)
	return result


## Called when the player misses the bite reaction window. Bait is KEPT (FR-BAIT-003).
func miss_bite() -> Dictionary:
	var bait_consumed: bool = economy_service.handle_bait_after_attempt(player_state, "missed_bite")
	EventBus.fish_escaped.emit("missed_bite", bait_consumed)
	return { "reason": "missed_bite", "bait_consumed": bait_consumed }


func sell_fish(
	species_id: String,
	size: String,
	count: int,
	allow_favorite: bool = false,
	tradeable_filter: int = -1
) -> int:
	var earned: int = economy_service.sell_fish(
		player_state,
		species_id,
		size,
		count,
		allow_favorite,
		get_daily_bonus_species_id(),
		tradeable_filter
	)
	if earned > 0:
		save_game()
		EventBus.inventory_changed.emit()
		EventBus.coins_changed.emit(player_state.coins)
	return earned


func sell_all() -> Dictionary:
	var summary: Dictionary = economy_service.sell_all_unfavorited(
		player_state,
		get_daily_bonus_species_id()
	)
	if int(summary.get("fish_sold", 0)) > 0:
		save_game()
		EventBus.inventory_changed.emit()
		EventBus.coins_changed.emit(player_state.coins)
	return summary


func buy_item(item_type: String, item_id: String, quantity: int = 1) -> Dictionary:
	var res: Dictionary = economy_service.buy_item(player_state, item_type, item_id, quantity)
	if bool(res.get("ok", false)):
		save_game()
		EventBus.coins_changed.emit(player_state.coins)
		EventBus.inventory_changed.emit()
	return res


func toggle_favorite(species_id: String, size: String, is_tradeable: bool = false) -> bool:
	var next_val: bool = player_state.toggle_favorite(species_id, size, is_tradeable)
	save_game()
	EventBus.inventory_changed.emit()
	return next_val


## Equips an item by short item_type ("pole", "bait", "bobber", "animal", "hat", "outfit", "accessory", "biome")
## or legacy slot_key ("pole_id", "bait_id", etc.). Empty item_id unequips optional slots.
func equip_item(item_type_or_slot: String, item_id: String) -> bool:
	var slot_key: String = ""
	var item_type: String = ""
	match item_type_or_slot:
		"biome", "biome_id":
			slot_key = "biome_id"
			item_type = "biome"
		"pole", "pole_id":
			slot_key = "pole_id"
			item_type = "pole"
		"bait", "bait_id":
			slot_key = "bait_id"
			item_type = "bait"
		"bobber", "bobber_id":
			slot_key = "bobber_id"
			item_type = "bobber"
		"animal", "avatar", "animal_id":
			slot_key = "animal_id"
			item_type = "avatar"
		"hat", "hat_id":
			slot_key = "hat_id"
			item_type = "cosmetic"
		"outfit", "outfit_id":
			slot_key = "outfit_id"
			item_type = "cosmetic"
		"accessory", "accessory_id":
			slot_key = "accessory_id"
			item_type = "cosmetic"
		_:
			return false

	if item_id != "":
		if not player_state.has_item(item_type, item_id):
			return false
		if item_type == "cosmetic":
			var cosmetic_def: Dictionary = content_db.get_cosmetic(item_id)
			var expected_slot: String = slot_key.trim_suffix("_id")
			if String(cosmetic_def.get("slot", "")) != expected_slot:
				return false
	else:
		# Only optional slots may be unequipped
		if slot_key == "biome_id" or slot_key == "pole_id" or slot_key == "animal_id":
			return false

	var ok: bool = player_state.equip_slot(slot_key, item_id)
	if ok:
		save_game()
		EventBus.loadout_changed.emit(slot_key, item_id)
		if slot_key == "biome_id":
			EventBus.biome_changed.emit(item_id)
	return ok


func select_starter_animal(animal_id: String) -> bool:
	var avatar_def: Dictionary = content_db.get_avatar(animal_id)
	if avatar_def.is_empty() or not bool(avatar_def.get("is_starter", false)):
		return false
	player_state.grant_item("avatar", animal_id, 1, "starter")
	player_state.equip_slot("animal_id", animal_id)
	player_state.starter_selected = true
	save_game()
	EventBus.loadout_changed.emit("animal_id", animal_id)
	return true


func complete_tutorial() -> void:
	player_state.tutorial_completed = true
	save_game()


func unlock_biome(biome_id: String) -> Dictionary:
	var res: Dictionary = economy_service.buy_item(player_state, "biome", biome_id, 1)
	if bool(res.get("ok", false)):
		save_game()
		EventBus.coins_changed.emit(player_state.coins)
		EventBus.inventory_changed.emit()
		EventBus.biome_changed.emit(biome_id)
	return res


func select_biome(biome_id: String) -> bool:
	if not player_state.has_item("biome", biome_id):
		return false
	return equip_item("biome", biome_id)


func change_biome(biome_id: String) -> bool:
	return select_biome(biome_id)


func update_setting(key: String, value: Variant) -> void:
	player_state.settings[key] = value
	save_game()
	EventBus.settings_changed.emit(player_state.settings.duplicate(true))


func update_settings(
	music_vol: float,
	sfx_vol: float,
	haptics_enabled: bool,
	language: String
) -> void:
	player_state.settings["music_vol"] = clampf(music_vol, 0.0, 1.0)
	player_state.settings["sfx_vol"] = clampf(sfx_vol, 0.0, 1.0)
	player_state.settings["haptics_enabled"] = haptics_enabled
	player_state.settings["language"] = language
	save_game()
	EventBus.settings_changed.emit(player_state.settings.duplicate(true))


func verify_age_gate(birth_year: int, birth_month: int = 0) -> bool:
	var sys_date: Dictionary = Time.get_date_dict_from_system()
	var current_year: int = int(sys_date.get("year", 2026))
	var current_month: int = int(sys_date.get("month", 0))
	var allowed: bool = player_state.check_age_gate(birth_year, current_year, birth_month, current_month)
	save_game()
	return allowed


func save_game() -> bool:
	if repository == null:
		return false
	return repository.save_all(player_state, world_clock)


func reset_save() -> bool:
	player_state.reset_to_defaults()
	world_clock.set_state_direct("spring", 1, 7, 0.0, "sunny")
	_last_bumper_harvest = world_clock.is_bumper_harvest()
	var ok: bool = repository.reset_all()
	save_game()
	EventBus.inventory_changed.emit()
	EventBus.coins_changed.emit(player_state.coins)
	_emit_world_time()
	return ok


## Returns local real-world date in YYYY-MM-DD format (used ONLY for FR-MKT-003 daily bonus fish).
func get_real_date_ymd() -> String:
	var d: Dictionary = Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [int(d.get("year", 2026)), int(d.get("month", 1)), int(d.get("day", 1))]


func get_daily_bonus_species_id() -> String:
	return economy_service.get_daily_bonus_species_id(get_real_date_ymd(), player_state.unlocked_biomes)


func get_world_snapshot() -> Dictionary:
	return {
		"season": world_clock.get_season(),
		"day": world_clock.day,
		"hour": world_clock.hour,
		"minute": int(floor(world_clock.minute)),
		"time_of_day": world_clock.get_time_of_day(),
		"formatted_time": world_clock.get_formatted_time(),
		"weather": world_clock.weather,
		"bumper_harvest": world_clock.is_bumper_harvest(),
		"bumper_harvest_minutes_left": world_clock.get_bumper_harvest_minutes_left(),
	}


func _emit_world_time() -> void:
	_last_emitted_minute = int(floor(world_clock.minute))
	var active: bool = world_clock.is_bumper_harvest()
	var snapshot: Dictionary = get_world_snapshot()
	snapshot["bumper_harvest"] = active
	snapshot["bumper_harvest_minutes_left"] = world_clock.get_bumper_harvest_minutes_left()
	EventBus.world_time_changed.emit(snapshot)
	if active != _last_bumper_harvest:
		_last_bumper_harvest = active
		EventBus.bumper_harvest_changed.emit(active)
		if active:
			EventBus.toast_requested.emit("Bumper Harvest Hour! 75/15/10 Rarity Boost!", "achievement")
		else:
			EventBus.toast_requested.emit("Bumper Harvest ended.", "info")


## Returns true if rewarded ads are enabled in tuning.json (v1.0 ships with false).
func is_ads_enabled() -> bool:
	if content_db == null:
		return false
	return bool(content_db.get_tuning_value("ads_enabled", false))


# ---------------------------------------------------------------------------
# Phase 2 Online, Community, Trading, Leaderboard & AdService Facade
# ---------------------------------------------------------------------------
func link_account(display_name: String) -> Dictionary:
	var res: Dictionary = online_service.link_account(player_state, display_name)
	if bool(res.get("ok", false)):
		save_game()
		EventBus.account_linked.emit(player_state.account_id, player_state.friend_code)
	return res


## Async account linking: enforces strict 13+ gate first, then uses live Supabase Auth
## (email sign-up/sign-in or anonymous auth) when configured, else delegates to MockOnlineService.
func link_account_async(
	display_name: String,
	email: String = "",
	password: String = ""
) -> Dictionary:
	if not player_state.age_verified or player_state.under_13_blocked:
		return { "ok": false, "error": "age_verification_required" }

	var clean_name: String = display_name.strip_edges()
	if clean_name == "":
		clean_name = player_state.display_name

	if online_service is SupabaseOnlineService:
		var sb: SupabaseOnlineService = online_service as SupabaseOnlineService
		if sb.is_configured():
			var clean_email: String = email.strip_edges()
			var res: Dictionary = {}
			if clean_email != "":
				if password == "":
					return { "ok": false, "error": "password_required" }
				res = await sb.sign_up_email_async(clean_email, password, clean_name)
				if not bool(res.get("ok", false)):
					var err_lower: String = String(res.get("error", "")).to_lower()
					var http_code: int = int(res.get("http_code", 0))
					if http_code == 422 or err_lower.contains("already registered") or err_lower.contains("already exists"):
						res = await sb.sign_in_email_async(clean_email, password)
			else:
				res = await sb.sign_in_anonymous_async(clean_name)

			if bool(res.get("ok", false)):
				player_state.account_linked = true
				player_state.account_id = String(res.get("account_id", res.get("user_id", "")))
				player_state.display_name = String(res.get("display_name", clean_name))
				player_state.friend_code = String(res.get("friend_code", ""))
				save_game()
				EventBus.account_linked.emit(player_state.account_id, player_state.friend_code)
			return res

	return link_account(clean_name)


func _perform_local_account_reset() -> bool:
	var was_under_13_blocked: bool = player_state.under_13_blocked
	var ok: bool = true
	if repository != null:
		ok = repository.reset_all()
	player_state.reset_to_defaults()
	if was_under_13_blocked:
		player_state.under_13_blocked = true
		player_state.age_verified = false
	world_clock.set_state_direct("spring", 1, 7, 0.0, "sunny")
	_last_bumper_harvest = world_clock.is_bumper_harvest()
	save_game()
	EventBus.coins_changed.emit(player_state.coins)
	EventBus.inventory_changed.emit()
	_emit_world_time()
	return ok


## Synchronous local account deletion & reset (for offline/mock & tests).
## Preserves strict under_13_blocked if previously set.
func delete_account_and_reset() -> Dictionary:
	if online_service is SupabaseOnlineService:
		(online_service as SupabaseOnlineService).clear_saved_session()
	var local_ok: bool = _perform_local_account_reset()
	return { "ok": local_ok, "remote_deleted": false }


## Async account deletion & reset: calls Supabase rpc_delete_my_account when live & signed in,
## then wipes local SQLite and resets PlayerState & WorldClock (preserving under_13_blocked).
func delete_account_and_reset_async() -> Dictionary:
	var remote_deleted: bool = false
	if online_service is SupabaseOnlineService:
		var sb: SupabaseOnlineService = online_service as SupabaseOnlineService
		if sb.is_configured() and sb.is_authenticated():
			var remote_res: Dictionary = await sb.delete_account_async()
			if not bool(remote_res.get("ok", false)):
				return {
					"ok": false,
					"remote_deleted": false,
					"error": String(remote_res.get("error", "delete_account_failed")),
				}
			remote_deleted = true
		else:
			sb.clear_saved_session()
	var local_ok: bool = _perform_local_account_reset()
	return { "ok": local_ok, "remote_deleted": remote_deleted }


func get_friends() -> Array[Dictionary]:
	return online_service.get_friends()


func add_friend_by_code(code: String) -> Dictionary:
	var res: Dictionary = online_service.add_friend_by_code(code)
	if bool(res.get("ok", false)):
		EventBus.friends_updated.emit()
	return res


func get_gifts() -> Array[Dictionary]:
	return online_service.get_gifts()


func send_gift(friend_id: String, gift_type: String, item_id: String, amount: int) -> Dictionary:
	var res: Dictionary = online_service.send_gift(
		friend_id, gift_type, item_id, amount, get_real_date_ymd()
	)
	if bool(res.get("ok", false)):
		EventBus.gifts_updated.emit()
		EventBus.friends_updated.emit()
	return res


func claim_gift(gift_id: String) -> Dictionary:
	var res: Dictionary = online_service.claim_gift(gift_id, player_state)
	if bool(res.get("ok", false)):
		save_game()
		EventBus.gifts_updated.emit()
		EventBus.friends_updated.emit()
		EventBus.coins_changed.emit(player_state.coins)
		EventBus.inventory_changed.emit()
	return res


func get_trades() -> Array[Dictionary]:
	return online_service.get_trades()


func propose_trade(
	friend_id: String,
	offer_species: String,
	offer_size: String,
	request_species: String,
	request_size: String
) -> Dictionary:
	var res: Dictionary = online_service.propose_trade(
		player_state,
		friend_id,
		offer_species,
		offer_size,
		request_species,
		request_size,
		get_real_date_ymd()
	)
	if bool(res.get("ok", false)):
		EventBus.trades_updated.emit()
	return res


func accept_trade(trade_id: String) -> Dictionary:
	var res: Dictionary = online_service.accept_trade(
		player_state, trade_id, get_real_date_ymd()
	)
	if bool(res.get("ok", false)):
		save_game()
		EventBus.trades_updated.emit()
		EventBus.friends_updated.emit()
		EventBus.inventory_changed.emit()
	return res


func cancel_trade(trade_id: String) -> Dictionary:
	var res: Dictionary = online_service.cancel_trade(trade_id)
	if bool(res.get("ok", false)):
		EventBus.trades_updated.emit()
	return res


func get_daily_trade_status() -> Dictionary:
	var used: int = online_service.get_daily_trades_used(get_real_date_ymd())
	var cap: int = online_service.get_daily_trade_cap()
	return {
		"used": used,
		"cap": cap,
		"remaining": maxi(0, cap - used),
	}


func get_leaderboard(scope: String = "global", metric: String = "level") -> Array[Dictionary]:
	var rows: Array[Dictionary] = online_service.get_leaderboard(scope, metric, player_state, content_db)
	EventBus.leaderboard_updated.emit(scope, metric)
	return rows


func watch_rewarded_ad(reward_type: String) -> Dictionary:
	var res: Dictionary = ad_service.show_rewarded_ad(player_state, reward_type)
	if bool(res.get("ok", false)):
		save_game()
		var amount: int = int(res.get("amount", 0))
		EventBus.ad_reward_granted.emit(reward_type, amount)
		if reward_type == "coins":
			EventBus.coins_changed.emit(player_state.coins)
		elif reward_type == "bait":
			EventBus.inventory_changed.emit()
	return res
