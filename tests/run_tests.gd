extends SceneTree
## TapFish v0.6 End-to-End Automated QA Test Suite (incl. Phase 1a/1b/2 & Top-Down Redesign)
## Run via:
##   Godot_v4.6.2-stable_win64_console.exe --headless --path <repo> --script res://tests/run_tests.gd
## Exits with code 0 when all checks pass, code 1 if any check fails.

const TEST_DB_PATH: String = "user://test_tapfish_qa.db"
const TEST_FLOWS_DB_PATH: String = "user://test_tapfish_qa_flows.db"
const TEST_FALLBACK_PATH: String = "user://test_tapfish_qa_fallback.json"
const BASELINE_SIM_COUNT: int = 100000
const HIGH_MOD_SIM_COUNT: int = 50000
const SIZE_SIM_COUNT: int = 20000

var _passed: int = 0
var _failed: int = 0
var _current_group: String = ""
var _ran_suite: bool = false
var _frame_count: int = 0


func _process(_delta: float) -> bool:
	_frame_count += 1
	if _ran_suite:
		return false
	# Wait 1 frame so project autoloads (EventBus, AppContainer) finish _ready().
	if _frame_count < 2:
		return false
	_ran_suite = true
	_run_all_tests()
	var exit_code: int = 0 if _failed == 0 else 1
	quit(exit_code)
	return false


func _run_all_tests() -> void:
	print("============================================================")
	print("TapFish v0.6 End-to-End Automated QA Test Suite")
	print("Godot Version: %s" % Engine.get_version_info().get("string", "unknown"))
	print("============================================================")

	var start_ms: int = Time.get_ticks_msec()

	var content_db: ContentDB = ContentDB.new()
	var loaded_content: bool = content_db.load_from_dir()
	_begin_group("ContentDB Baseline & BA Economy Rebalance")
	_assert_true(loaded_content, "ContentDB.load_from_dir() succeeds")
	_assert_true(content_db.is_loaded(), "ContentDB.is_loaded() is true")
	_assert_true(content_db.get_all_fish().size() > 0, "ContentDB loaded fish species (%d)" % content_db.get_all_fish().size())
	_assert_true(content_db.get_all_poles().size() >= 4, "ContentDB loaded poles (%d)" % content_db.get_all_poles().size())
	_assert_true(content_db.get_all_baits().size() >= 3, "ContentDB loaded baits (%d)" % content_db.get_all_baits().size())
	_assert_true(content_db.get_all_achievements().size() >= 10, "ContentDB loaded achievements (%d)" % content_db.get_all_achievements().size())
	_assert_eq(int(content_db.get_bait("bait_worm").get("price", -1)), 3, "Rebalanced bait_worm price == 3c")
	_assert_eq(int(content_db.get_pole("pole_bamboo").get("price", -1)), 250, "Rebalanced pole_bamboo price == 250c")
	_assert_eq(int(content_db.get_pole("pole_fiberglass").get("price", -1)), 900, "Rebalanced pole_fiberglass price == 900c")
	_assert_eq(int(content_db.get_pole("pole_carbon").get("price", -1)), 2500, "Rebalanced pole_carbon price == 2500c")
	_assert_eq(int(content_db.get_tuning_value("xp_curve_base", -1)), 85, "Rebalanced tuning.xp_curve_base == 85")
	_assert_false(content_db.tuning.has("fight_physics"), "data/tuning.json removed legacy 'fight_physics' key")
	_assert_true(content_db.get_tuning_dict("fight_physics").is_empty(), "content_db.get_tuning_dict('fight_physics') is empty")
	_assert_approx(float(content_db.get_tuning_value("bite_reaction_window_sec", -1.0)), 2.2, 0.0001, "tuning.bite_reaction_window_sec == 2.2")
	var cast_phys: Dictionary = content_db.get_tuning_dict("cast_physics")
	_assert_false(cast_phys.is_empty(), "tuning.cast_physics dict exists")
	_assert_approx(float(cast_phys.get("cast_damping", -1.0)), 2.10, 0.0001, "cast_physics.cast_damping == 2.10 (50% of legacy 4.20)")
	_assert_approx(float(cast_phys.get("charge_accel", -1.0)), 2.85, 0.0001, "cast_physics.charge_accel == 2.85")
	_assert_approx(float(cast_phys.get("max_charge_vel", -1.0)), 1.05, 0.0001, "cast_physics.max_charge_vel == 1.05")
	_assert_approx(float(cast_phys.get("bounce_damping", -1.0)), 0.25, 0.0001, "cast_physics.bounce_damping == 0.25")
	_assert_true(float(cast_phys.get("cast_distance_min_px", 999.0)) < float(cast_phys.get("cast_distance_max_px", 0.0)), "cast_physics.cast_distance_min_px < cast_distance_max_px")
	_assert_approx(float(cast_phys.get("walk_in_duration_sec", 0.0)), 1.80, 0.0001, "cast_physics.walk_in_duration_sec == 1.80 (50% slower walk-in)")
	_assert_true(float(cast_phys.get("cast_throw_duration_sec", 0.0)) > 0.0, "cast_physics.cast_throw_duration_sec > 0")
	var bh_cfg: Dictionary = content_db.get_tuning_dict("bumper_harvest")
	_assert_false(bh_cfg.is_empty(), "tuning.bumper_harvest dict exists")
	_assert_true(bool(bh_cfg.get("enabled", false)), "bumper_harvest.enabled == true")
	_assert_eq(int(bh_cfg.get("cycle_days", -1)), 7, "bumper_harvest.cycle_days == 7")
	_assert_eq(int(bh_cfg.get("active_day", -1)), 7, "bumper_harvest.active_day == 7")
	_assert_eq(int(bh_cfg.get("start_hour", -1)), 6, "bumper_harvest.start_hour == 6")
	_assert_eq(int(bh_cfg.get("duration_hours", -1)), 12, "bumper_harvest.duration_hours == 12")
	var bh_rates: Dictionary = bh_cfg.get("base_rarity_rates", {}) if bh_cfg.get("base_rarity_rates", {}) is Dictionary else {}
	_assert_approx(float(bh_rates.get("common", -1.0)), 0.75, 0.0001, "bumper_harvest.base_rarity_rates.common == 0.75")
	_assert_approx(float(bh_rates.get("rare", -1.0)), 0.15, 0.0001, "bumper_harvest.base_rarity_rates.rare == 0.15")
	_assert_approx(float(bh_rates.get("legendary", -1.0)), 0.10, 0.0001, "bumper_harvest.base_rarity_rates.legendary == 0.10")

	_test_native_sqlite()
	_test_catch_resolver_and_monte_carlo(content_db)
	_test_economy_and_bait_rules(content_db)
	_test_achievement_service(content_db)
	_test_world_clock(content_db)
	_test_age_gate()
	_test_phase1b_gameplay_flows()
	_test_phase2_online_community_and_ads(content_db)
	_test_v06_contracts_and_assets()
	_test_v062_bumper_harvest_and_audio(content_db)
	_test_scenes_and_fishing_state_machine()
	_test_phase_a_store_launch(content_db)

	var elapsed_ms: int = Time.get_ticks_msec() - start_ms
	print("")
	print("============================================================")
	print("SUMMARY: %d passed, %d failed (total: %d) in %d ms" % [
		_passed, _failed, _passed + _failed, elapsed_ms
	])
	print("RESULT: %s" % ("PASS" if _failed == 0 else "FAIL"))
	print("============================================================")


# ---------------------------------------------------------------------------
# 1. Native SQLite Verification (NFR-DATA-001..004, Migration v1 -> v2 -> v3)
# ---------------------------------------------------------------------------
func _test_native_sqlite() -> void:
	_begin_group("Native SQLite Verification [NFR-DATA-001..004, schema v3]")

	var sqlite_exists: bool = ClassDB.class_exists("SQLite")
	print("  [INFO] ClassDB.class_exists('SQLite') = %s" % str(sqlite_exists))
	_assert_true(sqlite_exists, "Native SQLite GDExtension class is registered (godot-sqlite)")
	_assert_true(SQLiteRepository.is_sqlite_available(), "SQLiteRepository.is_sqlite_available() == true")

	_cleanup_db_files(TEST_DB_PATH)
	_remove_user_file(TEST_FALLBACK_PATH)

	var repo: SQLiteRepository = SQLiteRepository.new(TEST_DB_PATH, TEST_FALLBACK_PATH)
	var init_ok: bool = repo.init_db()
	_assert_true(init_ok, "SQLiteRepository.init_db() succeeded on fresh temp DB")
	_assert_false(repo.is_using_fallback(), "SQLiteRepository is NOT using JSON fallback")
	_assert_eq(repo.get_backend_name(), "sqlite", "Backend name is 'sqlite'")

	# Inspect schema_version (expect 2 from migration 1 -> 2) and table list directly
	if sqlite_exists and not repo.is_using_fallback():
		var verifier: Object = ClassDB.instantiate("SQLite")
		verifier.set("path", TEST_DB_PATH)
		var v_open: bool = bool(verifier.call("open_db"))
		_assert_true(v_open, "Independent SQLite handle opened temp DB for schema audit")
		if v_open:
			var ver_ok: bool = bool(verifier.call("query", "SELECT MAX(version) AS max_ver FROM schema_version;"))
			_assert_true(ver_ok, "Query schema_version succeeded")
			var ver_rows: Array = verifier.get("query_result") as Array
			var max_ver: int = int((ver_rows[0] as Dictionary).get("max_ver", 0)) if not ver_rows.is_empty() else 0
			print("  [INFO] schema_version MAX(version) = %d" % max_ver)
			_assert_eq(max_ver, 3, "Fresh DB migrated cleanly through schema_version 1 -> 2 -> 3")

			var tbl_ok: bool = bool(verifier.call("query", "SELECT name FROM sqlite_master WHERE type='table' ORDER BY name;"))
			_assert_true(tbl_ok, "Query sqlite_master tables succeeded")
			var tbl_rows: Array = verifier.get("query_result") as Array
			var table_names: Array[String] = []
			for r: Variant in tbl_rows:
				if r is Dictionary:
					table_names.append(String((r as Dictionary).get("name", "")))
			var expected_tables: Array[String] = [
				"schema_version",
				"player_profile",
				"player_settings",
				"inventory",
				"fishdex_entry",
				"owned_item",
				"equipped_loadout",
				"achievement_progress",
				"world_state",
			]
			for t: String in expected_tables:
				_assert_true(table_names.has(t), "Table '%s' exists in migrated schema" % t)

			# Verify migration_002_phase1b columns exist on player_settings
			var col_ok: bool = bool(verifier.call("query", "PRAGMA table_info(player_settings);"))
			_assert_true(col_ok, "PRAGMA table_info(player_settings) succeeded")
			var col_rows: Array = verifier.get("query_result") as Array
			var col_names: Array[String] = []
			for c: Variant in col_rows:
				if c is Dictionary:
					col_names.append(String((c as Dictionary).get("name", "")))
			_assert_true(col_names.has("tutorial_completed"), "player_settings has 'tutorial_completed' column (v2)")
			_assert_true(col_names.has("starter_selected"), "player_settings has 'starter_selected' column (v2)")

			# Verify migration_003_phase2 columns exist on player_profile
			var pcol_ok: bool = bool(verifier.call("query", "PRAGMA table_info(player_profile);"))
			_assert_true(pcol_ok, "PRAGMA table_info(player_profile) succeeded")
			var pcol_rows: Array = verifier.get("query_result") as Array
			var pcol_names: Array[String] = []
			for pc: Variant in pcol_rows:
				if pc is Dictionary:
					pcol_names.append(String((pc as Dictionary).get("name", "")))
			_assert_true(pcol_names.has("account_linked"), "player_profile has 'account_linked' column (v3)")
			_assert_true(pcol_names.has("account_id"), "player_profile has 'account_id' column (v3)")
			_assert_true(pcol_names.has("friend_code"), "player_profile has 'friend_code' column (v3)")
			verifier.call("close_db")

	# Populate comprehensive PlayerState & WorldClock for full round-trip test
	var src_state: PlayerState = PlayerState.new()
	src_state.player_id = "qa_player_1"
	src_state.display_name = "O'Malley's Angler"
	src_state.coins = 1234
	src_state.xp = 88
	src_state.level = 7
	src_state.total_catches = 42
	src_state.rare_catches = 9
	src_state.legendary_catches = 2
	src_state.age_verified = true
	src_state.birth_year = 2000
	src_state.under_13_blocked = false
	src_state.tutorial_completed = true
	src_state.starter_selected = true
	src_state.account_linked = true
	src_state.account_id = "acct_qa_phase2"
	src_state.friend_code = "QA-9876"
	src_state.unlocked_biomes = ["biome_pond", "biome_river"]
	src_state.settings = {
		"music_vol": 0.45,
		"sfx_vol": 0.92,
		"haptics_enabled": false,
		"language": "zh",
	}
	src_state.add_fish("fish_carp", "small", 3, false)
	src_state.add_fish("fish_koi", "large", 2, false)
	src_state.toggle_favorite("fish_koi", "large", false)
	src_state.add_fish("fish_golden_carp", "medium", 1, true)
	src_state.record_fishdex("fish_carp", "small", "common", "Spring Day 1 07:15")
	src_state.record_fishdex("fish_carp", "medium", "common", "Spring Day 2 10:00")
	src_state.record_fishdex("fish_carp", "large", "common", "Spring Day 3 18:30")
	src_state.record_fishdex("fish_koi", "large", "rare", "Summer Day 4 08:20")
	src_state.total_catches = 42
	src_state.rare_catches = 9
	src_state.legendary_catches = 2
	src_state.grant_item("pole", "pole_bamboo", 1, "market")
	src_state.grant_item("bait", "bait_worm", 12, "market")
	src_state.grant_item("cosmetic", "hat_crown", 1, "achievement")
	src_state.equip_slot("biome_id", "biome_river")
	src_state.equip_slot("pole_id", "pole_bamboo")
	src_state.equip_slot("bait_id", "bait_worm")
	src_state.equip_slot("bobber_id", "bobber_cork")
	src_state.equip_slot("animal_id", "animal_fox")
	src_state.equip_slot("hat_id", "hat_crown")
	src_state.equip_slot("outfit_id", "outfit_overalls")
	src_state.equip_slot("accessory_id", "acc_scarf")
	src_state.achievement_progress["ach_first_catch"] = {
		"achievement_id": "ach_first_catch",
		"unlocked": true,
		"unlocked_at": "Spring Day 1 07:15",
		"progress": 1,
	}
	src_state.achievement_progress["ach_catch_10"] = {
		"achievement_id": "ach_catch_10",
		"unlocked": false,
		"unlocked_at": "",
		"progress": 4,
	}

	var src_clock: WorldClock = WorldClock.new()
	src_clock.set_state_direct("autumn", 5, 19, 34.5, "rainy")
	src_clock.hours_since_weather_change = 3

	var save_ok: bool = repo.save_all(src_state, src_clock)
	_assert_true(save_ok, "SQLiteRepository.save_all() transaction succeeded")
	repo.close()

	# Reopen fresh repository instance to verify disk persistence + idempotent v2 migration
	var repo2: SQLiteRepository = SQLiteRepository.new(TEST_DB_PATH, TEST_FALLBACK_PATH)
	_assert_true(repo2.init_db(), "Re-opening migrated v2 DB succeeded idempotently")
	_assert_false(repo2.is_using_fallback(), "Re-opened DB uses native SQLite")

	var dst_state: PlayerState = PlayerState.new()
	dst_state.player_id = "qa_player_1"
	var dst_clock: WorldClock = WorldClock.new()
	var load_ok: bool = repo2.load_all(dst_state, dst_clock)
	_assert_true(load_ok, "SQLiteRepository.load_all() succeeded")

	# Profile assertions (including apostrophe SQL escaping)
	_assert_eq(dst_state.display_name, "O'Malley's Angler", "Profile display_name round-trips (SQL escape intact)")
	_assert_eq(dst_state.coins, 1234, "Profile coins round-trip")
	_assert_eq(dst_state.xp, 88, "Profile xp round-trip")
	_assert_eq(dst_state.level, 7, "Profile level round-trip")
	_assert_eq(dst_state.total_catches, 42, "Profile total_catches round-trip")
	_assert_eq(dst_state.rare_catches, 9, "Profile rare_catches round-trip")
	_assert_eq(dst_state.legendary_catches, 2, "Profile legendary_catches round-trip")
	_assert_true(dst_state.age_verified, "Profile age_verified round-trip")
	_assert_eq(dst_state.birth_year, 2000, "Profile birth_year round-trip")
	_assert_false(dst_state.under_13_blocked, "Profile under_13_blocked round-trip")
	_assert_true(dst_state.unlocked_biomes.has("biome_river") and dst_state.unlocked_biomes.has("biome_pond"), "Profile unlocked_biomes round-trip")

	# Phase 1b Onboarding flags & Phase 2 Account fields round-trip
	_assert_true(dst_state.tutorial_completed, "Phase 1b tutorial_completed round-trips via SQLite v3")
	_assert_true(dst_state.starter_selected, "Phase 1b starter_selected round-trips via SQLite v3")
	_assert_true(dst_state.account_linked, "Phase 2 account_linked round-trips via SQLite v3")
	_assert_eq(dst_state.account_id, "acct_qa_phase2", "Phase 2 account_id round-trips via SQLite v3")
	_assert_eq(dst_state.friend_code, "QA-9876", "Phase 2 friend_code round-trips via SQLite v3")

	# Settings assertions
	_assert_approx(float(dst_state.settings.get("music_vol", 0.0)), 0.45, 0.001, "Settings music_vol round-trip")
	_assert_approx(float(dst_state.settings.get("sfx_vol", 0.0)), 0.92, 0.001, "Settings sfx_vol round-trip")
	_assert_false(bool(dst_state.settings.get("haptics_enabled", true)), "Settings haptics_enabled round-trip")
	_assert_eq(String(dst_state.settings.get("language", "")), "zh", "Settings language round-trip")

	# Inventory assertions (is_favorite & is_tradeable)
	_assert_eq(dst_state.inventory.size(), 3, "Inventory row count round-trip (3 rows)")
	_assert_eq(dst_state.get_fish_count("fish_carp", "small"), 3, "Inventory fish_carp small count == 3")
	_assert_true(dst_state.is_fish_favorite("fish_koi", "large", false), "Inventory fish_koi large is_favorite == true")
	_assert_false(dst_state.is_fish_favorite("fish_carp", "small", false), "Inventory fish_carp small is_favorite == false")
	var found_non_tradeable: bool = false
	var found_tradeable: bool = false
	for row: Dictionary in dst_state.inventory:
		if String(row.get("species_id", "")) == "fish_carp" and not bool(row.get("is_tradeable", true)):
			found_non_tradeable = true
		if String(row.get("species_id", "")) == "fish_golden_carp" and bool(row.get("is_tradeable", false)):
			found_tradeable = true
	_assert_true(found_non_tradeable, "Inventory preserves is_tradeable == false")
	_assert_true(found_tradeable, "Inventory preserves is_tradeable == true")

	# Fishdex assertions
	_assert_eq(dst_state.get_unique_species_count(), 2, "Fishdex unique species count == 2")
	var carp_dex: Dictionary = dst_state.fishdex_entries.get("fish_carp", {})
	_assert_eq(int(carp_dex.get("total_caught", 0)), 3, "Fishdex fish_carp total_caught == 3")
	_assert_eq(String(carp_dex.get("best_size", "")), "large", "Fishdex fish_carp best_size == 'large'")
	var carp_sizes: Array = carp_dex.get("sizes_caught", []) as Array
	_assert_true(carp_sizes.has("small") and carp_sizes.has("medium") and carp_sizes.has("large"), "Fishdex sizes_caught preserves all 3 sizes")

	# Owned items assertions
	_assert_true(dst_state.has_item("pole", "pole_bamboo"), "Owned item pole_bamboo persisted")
	_assert_eq(dst_state.get_item_quantity("bait", "bait_worm"), 12, "Owned item bait_worm qty == 12")
	var crown_entry: Dictionary = dst_state.owned_items.get("cosmetic:hat_crown", {})
	_assert_eq(String(crown_entry.get("acquired_from", "")), "achievement", "Owned item acquired_from == 'achievement' persisted")

	# Equipped loadout assertions (all 8 slots)
	_assert_eq(String(dst_state.equipped_loadout.get("biome_id", "")), "biome_river", "Loadout biome_id round-trip")
	_assert_eq(String(dst_state.equipped_loadout.get("pole_id", "")), "pole_bamboo", "Loadout pole_id round-trip")
	_assert_eq(String(dst_state.equipped_loadout.get("bait_id", "")), "bait_worm", "Loadout bait_id round-trip")
	_assert_eq(String(dst_state.equipped_loadout.get("bobber_id", "")), "bobber_cork", "Loadout bobber_id round-trip")
	_assert_eq(String(dst_state.equipped_loadout.get("animal_id", "")), "animal_fox", "Loadout animal_id round-trip")
	_assert_eq(String(dst_state.equipped_loadout.get("hat_id", "")), "hat_crown", "Loadout hat_id round-trip")
	_assert_eq(String(dst_state.equipped_loadout.get("outfit_id", "")), "outfit_overalls", "Loadout outfit_id round-trip")
	_assert_eq(String(dst_state.equipped_loadout.get("accessory_id", "")), "acc_scarf", "Loadout accessory_id round-trip")

	# Achievement progress assertions
	_assert_true(dst_state.is_achievement_unlocked("ach_first_catch"), "Achievement ach_first_catch unlocked round-trip")
	_assert_false(dst_state.is_achievement_unlocked("ach_catch_10"), "Achievement ach_catch_10 locked round-trip")
	_assert_eq(int((dst_state.achievement_progress.get("ach_catch_10", {}) as Dictionary).get("progress", 0)), 4, "Achievement progress == 4 round-trip")

	# World state assertions
	_assert_eq(dst_clock.get_season(), "autumn", "WorldClock season round-trip")
	_assert_eq(dst_clock.season_index, 2, "WorldClock season_index round-trip")
	_assert_eq(dst_clock.day, 5, "WorldClock day round-trip")
	_assert_eq(dst_clock.hour, 19, "WorldClock hour round-trip")
	_assert_approx(dst_clock.minute, 34.5, 0.01, "WorldClock minute round-trip")
	_assert_eq(dst_clock.weather, "rainy", "WorldClock weather round-trip")
	_assert_eq(dst_clock.hours_since_weather_change, 3, "WorldClock hours_since_weather_change round-trip")

	# Transaction rollback check (verify aborted txn does not corrupt committed state)
	if sqlite_exists and not repo2.is_using_fallback():
		var tx_db: Object = ClassDB.instantiate("SQLite")
		tx_db.set("path", TEST_DB_PATH)
		if bool(tx_db.call("open_db")):
			tx_db.call("query", "BEGIN TRANSACTION;")
			tx_db.call("query", "UPDATE player_profile SET coins = 999999 WHERE player_id = 'qa_player_1';")
			tx_db.call("query", "ROLLBACK;")
			tx_db.call("query", "SELECT coins FROM player_profile WHERE player_id = 'qa_player_1';")
			var rb_rows: Array = tx_db.get("query_result") as Array
			var coins_after_rb: int = int((rb_rows[0] as Dictionary).get("coins", -1)) if not rb_rows.is_empty() else -1
			_assert_eq(coins_after_rb, 1234, "Transaction ROLLBACK preserves committed coins (1234)")
			tx_db.call("close_db")

	# Reset check
	_assert_true(repo2.reset_all(), "SQLiteRepository.reset_all() succeeded")
	var after_reset: PlayerState = PlayerState.new()
	after_reset.player_id = "qa_player_1"
	var after_reset_clock: WorldClock = WorldClock.new()
	_assert_false(repo2.load_all(after_reset, after_reset_clock), "load_all() returns false after reset_all()")

	repo2.close()

	# Cleanup temp DB files
	_cleanup_db_files(TEST_DB_PATH)
	_remove_user_file(TEST_FALLBACK_PATH)
	_assert_false(FileAccess.file_exists(TEST_DB_PATH), "Temp SQLite DB cleaned up after close()")


# ---------------------------------------------------------------------------
# 2. CatchResolver & 100,000-Catch Seeded Monte Carlo Simulation
# ---------------------------------------------------------------------------
func _test_catch_resolver_and_monte_carlo(content_db: ContentDB) -> void:
	_begin_group("CatchResolver & Seeded Monte Carlo [FR-CATCH-001..007]")

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20261220
	var resolver: CatchResolver = CatchResolver.new(content_db, rng)

	# Formula baseline check
	var base_rates: Dictionary = resolver.compute_rarity_rates("pole_wooden", "", "bobber_cork", 1, 0.0)
	_assert_approx(float(base_rates.get("common", 0.0)), 0.85, 0.0001, "Baseline formula common rate == 0.85")
	_assert_approx(float(base_rates.get("rare", 0.0)), 0.10, 0.0001, "Baseline formula rare rate == 0.10")
	_assert_approx(float(base_rates.get("legendary", 0.0)), 0.05, 0.0001, "Baseline formula legendary rate == 0.05")

	# Monte Carlo 1: Baseline 100,000 catches (starter pole, Lv.1, no bait, neutral cast 0.0)
	var base_counts: Dictionary = { "common": 0, "rare": 0, "legendary": 0 }
	var fallback_hits: int = 0
	for _i: int in range(BASELINE_SIM_COUNT):
		var c: Dictionary = resolver.resolve_catch(
			"biome_pond", "spring", "morning", "sunny",
			"pole_wooden", "", "bobber_cork", 1, 0.0, rng
		)
		var rar: String = String(c.get("rarity", ""))
		base_counts[rar] = int(base_counts.get(rar, 0)) + 1
		if bool(c.get("used_fallback", false)):
			fallback_hits += 1

	var base_common_pct: float = float(base_counts["common"]) / float(BASELINE_SIM_COUNT)
	var base_rare_pct: float = float(base_counts["rare"]) / float(BASELINE_SIM_COUNT)
	var base_leg_pct: float = float(base_counts["legendary"]) / float(BASELINE_SIM_COUNT)
	print("  [SIM] Baseline %d catches (seed=20261220): Common=%.3f%% (%d) | Rare=%.3f%% (%d) | Legendary=%.3f%% (%d) | fallbacks=%d" % [
		BASELINE_SIM_COUNT,
		base_common_pct * 100.0, int(base_counts["common"]),
		base_rare_pct * 100.0, int(base_counts["rare"]),
		base_leg_pct * 100.0, int(base_counts["legendary"]),
		fallback_hits,
	])
	_assert_eq(fallback_hits, 0, "Baseline pool had zero fallbacks (all 3 rarity tiers populated)")
	_assert_approx(base_common_pct, 0.85, 0.01, "Baseline Common within 85% +/-1%")
	_assert_approx(base_rare_pct, 0.10, 0.01, "Baseline Rare within 10% +/-1%")
	_assert_approx(base_leg_pct, 0.05, 0.01, "Baseline Legendary within 5% +/-1%")

	# Monte Carlo 2: High-modifier 50,000 catches (top pole + best bait + best bobber + max level + cast_quality 1.0)
	var caps: Dictionary = content_db.get_tuning_dict("rarity_caps")
	var rare_cap: float = float(caps.get("rare_max", 0.35))
	var leg_cap: float = float(caps.get("legendary_max", 0.15))
	var max_lvl: int = int(content_db.get_tuning_value("max_level", 50))

	var capped_rates: Dictionary = resolver.compute_rarity_rates(
		"pole_carbon", "bait_golden_chum", "bobber_feather", max_lvl, 1.0
	)
	_assert_true(float(capped_rates["rare"]) <= rare_cap + 0.00001, "Computed Rare rate (%.4f) <= rare_max cap (%.4f)" % [float(capped_rates["rare"]), rare_cap])
	_assert_true(float(capped_rates["legendary"]) <= leg_cap + 0.00001, "Computed Legendary rate (%.4f) <= legendary_max cap (%.4f)" % [float(capped_rates["legendary"]), leg_cap])
	_assert_approx(float(capped_rates["common"]) + float(capped_rates["rare"]) + float(capped_rates["legendary"]), 1.0, 0.0001, "Capped rarity probabilities sum to 1.0")

	var hi_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	hi_rng.seed = 987654321
	var hi_counts: Dictionary = { "common": 0, "rare": 0, "legendary": 0 }
	for _i: int in range(HIGH_MOD_SIM_COUNT):
		var c2: Dictionary = resolver.resolve_catch(
			"biome_pond", "spring", "morning", "sunny",
			"pole_carbon", "bait_golden_chum", "bobber_feather", max_lvl, 1.0, hi_rng
		)
		var rar2: String = String(c2.get("rarity", ""))
		hi_counts[rar2] = int(hi_counts.get(rar2, 0)) + 1

	var hi_common_pct: float = float(hi_counts["common"]) / float(HIGH_MOD_SIM_COUNT)
	var hi_rare_pct: float = float(hi_counts["rare"]) / float(HIGH_MOD_SIM_COUNT)
	var hi_leg_pct: float = float(hi_counts["legendary"]) / float(HIGH_MOD_SIM_COUNT)
	print("  [SIM] High-Mod %d catches (seed=987654321): Common=%.3f%% (%d) | Rare=%.3f%% (%d, cap %.1f%%) | Legendary=%.3f%% (%d, cap %.1f%%)" % [
		HIGH_MOD_SIM_COUNT,
		hi_common_pct * 100.0, int(hi_counts["common"]),
		hi_rare_pct * 100.0, int(hi_counts["rare"]), rare_cap * 100.0,
		hi_leg_pct * 100.0, int(hi_counts["legendary"]), leg_cap * 100.0,
	])
	_assert_approx(hi_rare_pct, rare_cap, 0.01, "High-mod Rare empirical rate tracks rare_max cap (%.2f%% vs %.2f%%)" % [hi_rare_pct * 100.0, rare_cap * 100.0])
	_assert_approx(hi_leg_pct, leg_cap, 0.01, "High-mod Legendary empirical rate tracks legendary_max cap (%.2f%% vs %.2f%%)" % [hi_leg_pct * 100.0, leg_cap * 100.0])

	# Empty-rarity-pool fallback test #1: winter morning sunny in biome_pond has NO legendary species
	var winter_pool: Array[Dictionary] = content_db.filter_eligible_fish("biome_pond", "winter", "morning", "sunny")
	var winter_has_leg: bool = false
	for sp: Dictionary in winter_pool:
		if String(sp.get("rarity", "")) == "legendary":
			winter_has_leg = true
	_assert_false(winter_has_leg, "biome_pond winter morning sunny naturally has empty legendary tier")

	var fb_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	fb_rng.seed = 777
	var saw_rarity_fallback: bool = false
	for _i: int in range(500):
		var wc: Dictionary = resolver.resolve_catch(
			"biome_pond", "winter", "morning", "sunny",
			"pole_carbon", "bait_golden_chum", "bobber_feather", 50, 1.0, fb_rng
		)
		if _i == 0:
			_assert_false(wc.is_empty(), "Fallback catch never empty")
		if String(wc.get("rolled_rarity", "")) == "legendary":
			saw_rarity_fallback = true
			_assert_true(bool(wc.get("used_rarity_fallback", false)), "Legendary roll in empty tier sets used_rarity_fallback == true")
			_assert_true(String(wc.get("rarity", "")) != "legendary", "Fallback downgraded rarity out of empty tier (%s)" % String(wc.get("rarity", "")))
			break
	_assert_true(saw_rarity_fallback, "Observed empty-rarity-pool fallback gracefully without crash")

	# Empty-rarity-pool fallback test #2: minimal custom ContentDB with ONLY a common fish
	var min_db: ContentDB = ContentDB.new()
	min_db.load_from_dicts(
		content_db.tuning,
		{ "biomes": [{ "id": "biome_test", "wait_time_mult": 1.0 }] },
		{
			"fish": [{
				"id": "fish_only_common",
				"name": "Only Common",
				"rarity": "common",
				"biomes": ["biome_test"],
				"seasons": ["spring"],
				"times": ["day"],
				"weathers": ["sunny"],
				"weight": 1.0,
				"difficulty": 0.2,
				"base_xp": 10,
				"base_price": 10,
			}],
		},
		{ "poles": [{ "id": "pole_wooden", "rarity_luck": 0.0, "bite_window_bonus": 0.0, "bite_speed_mult": 1.0 }] },
		{ "baits": [], "bobbers": [] },
		{ "avatars": [] },
		{ "cosmetics": [] },
		{ "achievements": [] }
	)
	var min_resolver: CatchResolver = CatchResolver.new(min_db, fb_rng)
	var fallback_res: Dictionary = min_resolver.resolve_catch(
		"biome_nonexistent", "winter", "night", "stormy",
		"pole_wooden", "", "", 50, 1.0, fb_rng
	)
	_assert_eq(String(fallback_res.get("species_id", "")), "fish_only_common", "Empty biome/season pool falls back cleanly to available common fish")
	_assert_true(bool(fallback_res.get("used_fallback", false)), "Empty biome/season pool flags used_fallback == true")

	# Size roll distribution responds positively to higher Cast Quality (0.0 vs 1.0)
	var size_rng_low: RandomNumberGenerator = RandomNumberGenerator.new()
	size_rng_low.seed = 101010
	var size_rng_hi: RandomNumberGenerator = RandomNumberGenerator.new()
	size_rng_hi.seed = 101010
	var sz_low: Dictionary = { "small": 0, "medium": 0, "large": 0 }
	var sz_hi: Dictionary = { "small": 0, "medium": 0, "large": 0 }
	for _i: int in range(SIZE_SIM_COUNT):
		var cl: Dictionary = resolver.resolve_catch("biome_pond", "spring", "morning", "sunny", "pole_wooden", "", "bobber_cork", 1, 0.0, size_rng_low)
		var ch: Dictionary = resolver.resolve_catch("biome_pond", "spring", "morning", "sunny", "pole_wooden", "", "bobber_cork", 1, 1.0, size_rng_hi)
		sz_low[String(cl.get("size", "small"))] = int(sz_low[String(cl.get("size", "small"))]) + 1
		sz_hi[String(ch.get("size", "small"))] = int(sz_hi[String(ch.get("size", "small"))]) + 1

	var low_s_pct: float = float(sz_low["small"]) / float(SIZE_SIM_COUNT)
	var low_m_pct: float = float(sz_low["medium"]) / float(SIZE_SIM_COUNT)
	var low_l_pct: float = float(sz_low["large"]) / float(SIZE_SIM_COUNT)
	var hi_s_pct: float = float(sz_hi["small"]) / float(SIZE_SIM_COUNT)
	var hi_m_pct: float = float(sz_hi["medium"]) / float(SIZE_SIM_COUNT)
	var hi_l_pct: float = float(sz_hi["large"]) / float(SIZE_SIM_COUNT)
	print("  [SIM] Size @ Q=0.0 (%d): Small=%.2f%% | Medium=%.2f%% | Large=%.2f%%" % [
		SIZE_SIM_COUNT, low_s_pct * 100.0, low_m_pct * 100.0, low_l_pct * 100.0
	])
	print("  [SIM] Size @ Q=1.0 (%d): Small=%.2f%% | Medium=%.2f%% | Large=%.2f%%" % [
		SIZE_SIM_COUNT, hi_s_pct * 100.0, hi_m_pct * 100.0, hi_l_pct * 100.0
	])
	_assert_true(hi_l_pct > low_l_pct + 0.05, "Large size rate rises significantly with Cast Quality 1.0 vs 0.0")
	_assert_true(hi_s_pct < low_s_pct - 0.10, "Small size rate drops significantly with Cast Quality 1.0 vs 0.0")

	# v0.6 Cast distance scaling & clamping
	var dist_min: float = resolver.compute_cast_distance_px(0.0)
	var dist_mid: float = resolver.compute_cast_distance_px(0.5)
	var dist_max: float = resolver.compute_cast_distance_px(1.0)
	_assert_true(dist_max > dist_min, "compute_cast_distance_px(1.0) > compute_cast_distance_px(0.0) (%.1f > %.1f)" % [dist_max, dist_min])
	_assert_true(dist_mid > dist_min and dist_mid < dist_max, "compute_cast_distance_px(0.5) lies between min and max")
	_assert_approx(resolver.compute_cast_distance_px(-0.5), dist_min, 0.0001, "compute_cast_distance_px clamps negative input to 0.0")
	_assert_approx(resolver.compute_cast_distance_px(1.5), dist_max, 0.0001, "compute_cast_distance_px clamps >1.0 input to 1.0")

	# v0.6 Bite reaction window scaling (pole, bait, bobber)
	var win_wood: float = resolver.compute_bite_reaction_window("pole_wooden", "", "bobber_cork")
	var win_carbon: float = resolver.compute_bite_reaction_window("pole_carbon", "", "bobber_cork")
	var win_bait: float = resolver.compute_bite_reaction_window("pole_wooden", "bait_golden_chum", "bobber_cork")
	var win_bobber: float = resolver.compute_bite_reaction_window("pole_wooden", "", "bobber_feather")
	var win_all: float = resolver.compute_bite_reaction_window("pole_carbon", "bait_golden_chum", "bobber_feather")
	_assert_approx(win_wood, 2.2, 0.0001, "Starter bite reaction window == 2.2s")
	_assert_true(win_carbon > win_wood, "Better pole widens bite reaction window (carbon %.2fs > wooden %.2fs)" % [win_carbon, win_wood])
	_assert_true(win_bait > win_wood, "Better bait widens bite reaction window (golden_chum %.2fs > none %.2fs)" % [win_bait, win_wood])
	_assert_true(win_bobber > win_wood, "Better bobber widens bite reaction window (feather %.2fs > cork %.2fs)" % [win_bobber, win_wood])
	_assert_approx(win_all, 4.05, 0.0001, "Combined gear bite reaction window == 4.05s (2.2 + 1.10 + 0.30 + 0.45)")

	# v0.6 resolve_catch payload includes bite_reaction_window & omits legacy fight keys
	var v6_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	v6_rng.seed = 4242
	var v6_catch: Dictionary = resolver.resolve_catch(
		"biome_pond", "spring", "morning", "sunny",
		"pole_carbon", "bait_golden_chum", "bobber_feather", 5, 0.85, v6_rng
	)
	_assert_true(v6_catch.has("bite_reaction_window"), "resolve_catch payload includes 'bite_reaction_window'")
	_assert_approx(float(v6_catch.get("bite_reaction_window", -1.0)), win_all, 0.0001, "resolve_catch.bite_reaction_window matches compute_bite_reaction_window")
	_assert_false(v6_catch.has("fight_difficulty"), "resolve_catch omits removed 'fight_difficulty' key")
	_assert_false(v6_catch.has("catch_bar_size"), "resolve_catch omits removed 'catch_bar_size' key")
	_assert_false(v6_catch.has("drain_reduction"), "resolve_catch omits removed 'drain_reduction' key")

	# Cast quality sweet spot check
	_assert_approx(resolver.compute_cast_quality(0.90), 1.0, 0.0001, "Cast quality in sweet spot (0.90) == 1.0")
	_assert_approx(resolver.compute_cast_quality(0.0), 0.0, 0.0001, "Cast quality at 0.0 == 0.0")
	_assert_true(resolver.compute_cast_quality(1.0) < 1.0 and resolver.compute_cast_quality(1.0) >= 0.25, "Cast quality overshoot (1.0) penalized cleanly")

	# XP & max_level cap check (using rebalanced xp_curve_base = 85)
	var carp_xp_s: int = resolver.calculate_catch_xp("fish_carp", "small")
	var carp_xp_l: int = resolver.calculate_catch_xp("fish_carp", "large")
	_assert_true(carp_xp_l > carp_xp_s, "Large fish awards more XP than small fish (%d > %d)" % [carp_xp_l, carp_xp_s])
	var xp_base: float = float(content_db.get_tuning_value("xp_curve_base", 85.0))
	var xp_exp: float = float(content_db.get_tuning_value("xp_curve_exponent", 1.45))
	var xp_state: PlayerState = PlayerState.new()
	xp_state.add_xp(10000000, 50, xp_base, xp_exp)
	_assert_eq(xp_state.level, 50, "PlayerState.add_xp caps level at max_level (50)")
	_assert_eq(xp_state.xp, 0, "PlayerState.add_xp zeroes overflow XP at max_level")

	# Bite wait time speed multiplier check (bait/bobber & pole)
	var w_rng_a: RandomNumberGenerator = RandomNumberGenerator.new()
	w_rng_a.seed = 555
	var w_rng_b: RandomNumberGenerator = RandomNumberGenerator.new()
	w_rng_b.seed = 555
	var wait_plain: float = resolver.compute_bite_wait_time("biome_pond", "", "bobber_cork", w_rng_a)
	var wait_chum: float = resolver.compute_bite_wait_time("biome_pond", "bait_golden_chum", "bobber_feather", w_rng_b)
	_assert_true(wait_chum < wait_plain, "Better bait+bobber reduces bite wait time (%.2fs < %.2fs)" % [wait_chum, wait_plain])
	_assert_true(wait_chum >= 0.5, "Bite wait time respects >= 0.5s floor")

	var p_rng_a: RandomNumberGenerator = RandomNumberGenerator.new()
	p_rng_a.seed = 888
	var p_rng_b: RandomNumberGenerator = RandomNumberGenerator.new()
	p_rng_b.seed = 888
	var wait_wood: float = resolver.compute_bite_wait_time("biome_pond", "", "bobber_cork", p_rng_a, "pole_wooden")
	var wait_carbon: float = resolver.compute_bite_wait_time("biome_pond", "", "bobber_cork", p_rng_b, "pole_carbon")
	_assert_true(wait_carbon < wait_wood, "Better pole speeds up bite wait time (carbon %.2fs < wooden %.2fs)" % [wait_carbon, wait_wood])


# ---------------------------------------------------------------------------
# 3. Economy, Favorite Lock, Exclusivity, Daily Bonus Scoping & Bait Rules
# ---------------------------------------------------------------------------
func _test_economy_and_bait_rules(content_db: ContentDB) -> void:
	_begin_group("Economy, Favorite Lock, Exclusivity & Bait Rules [FR-MKT/FR-BAIT/FR-ACH]")

	var econ: EconomyService = EconomyService.new(content_db)

	# Daily bonus determinism by real-world date
	var d1_a: String = econ.get_daily_bonus_species_id("2026-12-20")
	var d1_b: String = econ.get_daily_bonus_species_id("2026-12-20")
	_assert_true(d1_a != "", "Daily bonus species ID is non-empty (%s)" % d1_a)
	_assert_eq(d1_a, d1_b, "Daily bonus species is deterministic for same date")

	# Phase 1b: Daily bonus unlocked-biome scoping over 30 dates (FR-MKT-003)
	var all_pond_scoped: bool = true
	var bad_bonus_species: String = ""
	for day_num: int in range(1, 31):
		var date_str: String = "2026-12-%02d" % day_num
		var bonus_id: String = econ.get_daily_bonus_species_id(date_str, ["biome_pond"])
		var sp: Dictionary = content_db.get_fish(bonus_id)
		var biomes_arr: Array = sp.get("biomes", []) as Array
		if sp.is_empty() or not biomes_arr.has("biome_pond"):
			all_pond_scoped = false
			bad_bonus_species = "%s on %s" % [bonus_id, date_str]
			break
	_assert_true(all_pond_scoped, "All 30 daily bonus picks with unlocked_biomes=['biome_pond'] are Pond-eligible%s" % ("" if all_pond_scoped else " (bad: %s)" % bad_bonus_species))

	# Pricing formula: base_price * rarity_mult * size_mult * daily_bonus_mult
	_assert_eq(econ.calculate_fish_price("fish_carp", "small", ""), 12, "Common small carp price == 12")
	_assert_eq(econ.calculate_fish_price("fish_carp", "medium", ""), 18, "Common medium carp price == 18 (12*1.5)")
	_assert_eq(econ.calculate_fish_price("fish_carp", "large", ""), 26, "Common large carp price == 26 (round(12*2.2=26.4))")
	_assert_eq(econ.calculate_fish_price("fish_carp", "small", "fish_carp"), 24, "Daily bonus 2x price == 24")
	_assert_eq(econ.calculate_fish_price("fish_koi", "small", ""), 45, "Rare small koi price == 45 (18*2.5)")
	_assert_eq(econ.calculate_fish_price("fish_koi", "large", ""), 99, "Rare large koi price == 99 (18*2.5*2.2)")
	_assert_eq(econ.calculate_fish_price("fish_golden_carp", "small", ""), 168, "Legendary small golden carp price == 168 (28*6.0)")
	_assert_eq(econ.calculate_fish_price("fish_golden_carp", "large", "fish_golden_carp"), 739, "Legendary large golden carp w/ 2x bonus == 739 (round(28*6*2.2*2=739.2))")

	# Offline catches always default to is_tradeable == false (NFR-ONL-002)
	var ps: PlayerState = PlayerState.new()
	ps.add_fish("fish_carp", "small", 2)
	_assert_eq(ps.inventory.size(), 1, "Added 1 inventory stack")
	_assert_false(bool(ps.inventory[0].get("is_tradeable", true)), "Offline catch defaults to is_tradeable == false (NFR-ONL-002)")

	# Phase 1b: Favorite keying isolation with is_tradeable (NFR-ONL-002)
	var fav_ps: PlayerState = PlayerState.new()
	fav_ps.add_fish("fish_carp", "small", 1, false)
	fav_ps.add_fish("fish_carp", "small", 1, true)
	_assert_eq(fav_ps.inventory.size(), 2, "Separate rows kept for (fish_carp, small, tradeable=false/true)")
	var toggled_t: bool = fav_ps.toggle_favorite("fish_carp", "small", true)
	_assert_true(toggled_t, "toggle_favorite(tradeable=true) returned true")
	_assert_true(fav_ps.is_fish_favorite("fish_carp", "small", true), "Tradeable stack is marked favorite")
	_assert_false(fav_ps.is_fish_favorite("fish_carp", "small", false), "Non-tradeable stack remains NOT favorite (isolated)")
	var toggled_f: bool = fav_ps.toggle_favorite("fish_carp", "small", false)
	_assert_true(toggled_f, "toggle_favorite(tradeable=false) toggles independently")
	_assert_true(fav_ps.is_fish_favorite("fish_carp", "small", false), "Non-tradeable stack now favorite")
	_assert_true(fav_ps.is_fish_favorite("fish_carp", "small", true), "Tradeable stack remains favorite")
	fav_ps.toggle_favorite("fish_carp", "small", true)
	_assert_false(fav_ps.is_fish_favorite("fish_carp", "small", true), "Unfavoriting tradeable stack succeeds")
	_assert_true(fav_ps.is_fish_favorite("fish_carp", "small", false), "Non-tradeable stack still favorite after unfavoriting tradeable")

	# Favorite sell protection (FR-MKT-005)
	ps.add_fish("fish_koi", "large", 1)
	ps.toggle_favorite("fish_koi", "large", false)
	_assert_true(ps.is_fish_favorite("fish_koi", "large", false), "fish_koi large marked favorite")

	var blocked_earn: int = econ.sell_fish(ps, "fish_koi", "large", 1, false, "")
	_assert_eq(blocked_earn, 0, "Single sell blocks favorite fish when allow_favorite == false")
	_assert_eq(ps.get_fish_count("fish_koi", "large"), 1, "Favorite fish remains in inventory after blocked sell")

	var sell_all_res: Dictionary = econ.sell_all_unfavorited(ps, "")
	_assert_eq(int(sell_all_res.get("fish_sold", 0)), 2, "sell_all_unfavorited sold 2 non-favorite carp")
	_assert_eq(int(sell_all_res.get("coins_earned", 0)), 24, "sell_all_unfavorited earned 24 coins")
	_assert_eq(ps.get_fish_count("fish_carp", "small"), 0, "Non-favorite carp removed")
	_assert_eq(ps.get_fish_count("fish_koi", "large"), 1, "Favorite koi preserved by sell_all_unfavorited")

	var allowed_earn: int = econ.sell_fish(ps, "fish_koi", "large", 1, true, "")
	_assert_eq(allowed_earn, 99, "Single sell allows favorite fish when allow_favorite == true")
	_assert_eq(ps.get_fish_count("fish_koi", "large"), 0, "Favorite fish removed when explicitly allowed")

	# Achievement-exclusive items excluded from market catalog & rejected by buy_item (FR-ACH-003)
	var exclusive_checks: Array[Array] = [
		["cosmetic", "hat_crown"],
		["cosmetic", "outfit_royal_vest"],
		["cosmetic", "acc_golden_badge"],
		["avatar", "animal_golden_koi_spirit"],
	]
	ps.coins = 999999
	ps.level = 50
	for pair: Array in exclusive_checks:
		var itype: String = String(pair[0])
		var iid: String = String(pair[1])
		var res: Dictionary = econ.buy_item(ps, itype, iid, 1)
		_assert_false(bool(res.get("ok", true)), "buy_item REJECTS achievement-exclusive %s:%s" % [itype, iid])
		_assert_eq(String(res.get("error", "")), "achievement_exclusive", "Rejection reason for %s is 'achievement_exclusive'" % iid)
		_assert_false(ps.has_item(itype, iid), "Player does not own %s after rejected buy" % iid)

		var market_list: Array[Dictionary] = content_db.get_market_items(itype)
		var leaked: bool = false
		for entry: Dictionary in market_list:
			if String(entry.get("id", "")) == iid:
				leaked = true
		_assert_false(leaked, "get_market_items('%s') excludes '%s'" % [itype, iid])

	# Standard buy_item checks using rebalanced economy prices (bait_worm=3c, pole_bamboo=250c)
	var buyer: PlayerState = PlayerState.new()
	buyer.coins = 2
	var poor_res: Dictionary = econ.buy_item(buyer, "bait", "bait_worm", 1)
	_assert_false(bool(poor_res.get("ok", true)), "buy_item rejects insufficient_coins (2c < 3c for bait_worm)")
	_assert_eq(String(poor_res.get("error", "")), "insufficient_coins", "Error code is 'insufficient_coins'")

	buyer.coins = 500
	var lvl_res: Dictionary = econ.buy_item(buyer, "pole", "pole_bamboo", 1)
	_assert_false(bool(lvl_res.get("ok", true)), "buy_item rejects level_too_low for pole_bamboo at Lv.1")
	_assert_eq(String(lvl_res.get("error", "")), "level_too_low", "Error code is 'level_too_low'")

	buyer.level = 2
	var pole_res: Dictionary = econ.buy_item(buyer, "pole", "pole_bamboo", 1)
	_assert_true(bool(pole_res.get("ok", false)), "buy_item succeeds for pole_bamboo at Lv.2")
	_assert_eq(buyer.coins, 250, "Coins deducted correctly at rebalanced price (500 - 250 = 250)")
	var dup_res: Dictionary = econ.buy_item(buyer, "pole", "pole_bamboo", 1)
	_assert_eq(String(dup_res.get("error", "")), "already_owned", "buy_item rejects duplicate non-consumable purchase")

	var inv_qty_res: Dictionary = econ.buy_item(buyer, "bait", "bait_worm", 0)
	_assert_eq(String(inv_qty_res.get("error", "")), "invalid_quantity", "buy_item rejects quantity <= 0")

	# Bait consumption rules (FR-BAIT-003): caught=consumed, escaped=consumed, missed_bite=KEPT
	var bait_buy: Dictionary = econ.buy_item(buyer, "bait", "bait_worm", 2)
	_assert_true(bool(bait_buy.get("ok", false)), "Bought 2x bait_worm (6c total)")
	_assert_eq(buyer.coins, 244, "Coins deducted accurately for 2x bait_worm (250 - 6 = 244)")
	buyer.equip_slot("bait_id", "bait_worm")

	var kept: bool = econ.handle_bait_after_attempt(buyer, "missed_bite")
	_assert_false(kept, "Bait NOT consumed on 'missed_bite'")
	_assert_eq(buyer.get_item_quantity("bait", "bait_worm"), 2, "Bait count remains 2 after missed_bite")
	_assert_eq(String(buyer.equipped_loadout.get("bait_id", "")), "bait_worm", "Bait stays equipped after missed_bite")

	var lost_escape: bool = econ.handle_bait_after_attempt(buyer, "escaped")
	_assert_true(lost_escape, "Bait IS consumed on 'escaped'")
	_assert_eq(buyer.get_item_quantity("bait", "bait_worm"), 1, "Bait count drops to 1 after escaped")

	var consumed_catch: bool = econ.handle_bait_after_attempt(buyer, "caught")
	_assert_true(consumed_catch, "Bait IS consumed on 'caught'")
	_assert_eq(buyer.get_item_quantity("bait", "bait_worm"), 0, "Bait count drops to 0 after caught")
	_assert_eq(String(buyer.equipped_loadout.get("bait_id", "")), "", "Bait auto-unequips when depleted to 0")


# ---------------------------------------------------------------------------
# 4. AchievementService Verification (FR-ACH-001..003)
# ---------------------------------------------------------------------------
func _test_achievement_service(content_db: ContentDB) -> void:
	_begin_group("AchievementService Verification [FR-ACH-001..003]")

	var ach_svc: AchievementService = AchievementService.new(content_db)
	var ps: PlayerState = PlayerState.new()
	ps.record_fishdex("fish_carp", "small", "common", "Spring Day 1 07:00")
	var unlocked1: Array[Dictionary] = ach_svc.evaluate(ps, "Spring Day 1 07:00")
	_assert_eq(unlocked1.size(), 1, "First catch unlocks exactly 1 achievement (ach_first_catch)")
	_assert_eq(String(unlocked1[0].get("id", "")), "ach_first_catch", "Unlocked ach_first_catch")
	_assert_eq(ps.coins, 50, "ach_first_catch awarded 50 coins")
	_assert_true(ps.has_item("badge", "badge_first_cast"), "ach_first_catch granted badge_first_cast")

	var unlocked_dup: Array[Dictionary] = ach_svc.evaluate(ps, "Spring Day 1 07:05")
	_assert_eq(unlocked_dup.size(), 0, "Re-evaluating does not double-award already unlocked achievements")
	_assert_eq(ps.coins, 50, "Coins unchanged after duplicate evaluate")

	ps.record_fishdex("fish_golden_carp", "small", "legendary", "Spring Day 1 08:00")
	var unlocked2: Array[Dictionary] = ach_svc.evaluate(ps, "Spring Day 1 08:00")
	var unlocked_ids: Array[String] = []
	for a: Dictionary in unlocked2:
		unlocked_ids.append(String(a.get("id", "")))
	_assert_true(unlocked_ids.has("ach_first_legendary"), "Catching legendary unlocks ach_first_legendary")
	_assert_true(ps.has_item("cosmetic", "outfit_royal_vest"), "ach_first_legendary grants exclusive outfit_royal_vest")


# ---------------------------------------------------------------------------
# 5. WorldClock Verification (FR-TIME-001..006)
# ---------------------------------------------------------------------------
func _test_world_clock(content_db: ContentDB) -> void:
	_begin_group("WorldClock Active-Only Time & Season Rollover [FR-TIME-001..006]")

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 42
	var clock: WorldClock = WorldClock.new(rng, content_db.tuning)
	clock.set_state_direct("spring", 1, 7, 0.0, "sunny")

	var noop: Dictionary = clock.advance(0.0)
	_assert_false(bool(noop.get("changed", true)), "advance(0.0) makes no changes")
	_assert_eq(clock.hour, 7, "Hour unchanged on advance(0.0)")

	var h_res: Dictionary = clock.advance(60.0)
	_assert_true(bool(h_res.get("hour_changed", false)), "advance(60.0) sets hour_changed == true")
	_assert_eq(clock.hour, 8, "60 real seconds advances hour from 7 -> 8")
	_assert_eq(clock.get_time_of_day(), "morning", "Hour 8 is 'morning'")

	clock.advance(120.0) # 10:00
	_assert_eq(clock.get_time_of_day(), "day", "Hour 10 is 'day'")
	clock.advance(420.0) # 17:00
	_assert_eq(clock.get_time_of_day(), "evening", "Hour 17 is 'evening'")
	clock.advance(240.0) # 21:00
	_assert_eq(clock.get_time_of_day(), "night", "Hour 21 is 'night'")

	var d_res: Dictionary = clock.advance(180.0) # +3h -> day 2, 00:00
	_assert_true(bool(d_res.get("day_changed", false)), "Crossing hour 24 sets day_changed == true")
	_assert_eq(clock.day, 2, "Day increments to 2 after midnight")
	_assert_eq(clock.hour, 0, "Hour wraps cleanly to 0")

	var days_per_season: int = int(content_db.get_tuning_value("days_per_season", 7))
	_assert_eq(days_per_season, 7, "tuning.days_per_season == 7")
	clock.set_state_direct("spring", 7, 23, 0.0, "sunny")
	var s_res: Dictionary = clock.advance(60.0)
	_assert_true(bool(s_res.get("season_changed", false)), "Rolling past day 7 sets season_changed == true")
	_assert_eq(clock.get_season(), "summer", "Season rolls from spring -> summer")
	_assert_eq(clock.day, 1, "Day resets to 1 on new season")

	clock.set_state_direct("winter", 7, 23, 0.0, "sunny")
	clock.advance(60.0)
	_assert_eq(clock.get_season(), "spring", "Season wraps from winter -> spring")

	# v0.6.2 Bumper Harvest schedule & transitions
	clock.set_state_direct("spring", 1, 12, 0.0, "sunny")
	_assert_false(clock.is_bumper_harvest(), "Bumper Harvest inactive on Day 1 12:00")
	_assert_approx(clock.get_bumper_harvest_minutes_left(), 0.0, 0.0001, "Bumper Harvest minutes left == 0.0 when inactive")
	clock.set_state_direct("spring", 6, 12, 0.0, "sunny")
	_assert_false(clock.is_bumper_harvest(), "Bumper Harvest inactive on Day 6 12:00")
	clock.set_state_direct("spring", 7, 5, 59.0, "sunny")
	_assert_false(clock.is_bumper_harvest(), "Bumper Harvest inactive on Day 7 05:59")
	clock.set_state_direct("spring", 7, 6, 0.0, "sunny")
	_assert_true(clock.is_bumper_harvest(), "Bumper Harvest active on Day 7 06:00")
	_assert_approx(clock.get_bumper_harvest_minutes_left(), 12.0, 0.001, "Bumper Harvest minutes left == 12.0 at Day 7 06:00")
	clock.set_state_direct("spring", 7, 12, 0.0, "sunny")
	_assert_true(clock.is_bumper_harvest(), "Bumper Harvest active on Day 7 12:00")
	_assert_approx(clock.get_bumper_harvest_minutes_left(), 6.0, 0.001, "Bumper Harvest minutes left == 6.0 at Day 7 12:00")
	clock.set_state_direct("spring", 7, 17, 59.0, "sunny")
	_assert_true(clock.is_bumper_harvest(), "Bumper Harvest active on Day 7 17:59")
	clock.set_state_direct("spring", 7, 18, 0.0, "sunny")
	_assert_false(clock.is_bumper_harvest(), "Bumper Harvest inactive on Day 7 18:00")

	clock.set_state_direct("spring", 7, 5, 59.0, "sunny")
	var bh_start_res: Dictionary = clock.advance(1.5) # crosses 05:59 -> 06:00
	_assert_true(bool(bh_start_res.get("bumper_harvest_changed", false)), "Crossing Day 7 05:59 -> 06:00 sets bumper_harvest_changed == true")
	_assert_true(clock.is_bumper_harvest(), "WorldClock enters Bumper Harvest at 06:00")

	clock.set_state_direct("spring", 7, 6, 0.0, "sunny")
	var bh_end_res: Dictionary = clock.advance(720.0) # 12 real minutes -> 18:00
	_assert_eq(clock.hour, 18, "Advancing 720s from Day 7 06:00 lands at hour 18")
	_assert_true(bool(bh_end_res.get("bumper_harvest_changed", false)), "Crossing Day 7 06:00 -> 18:00 sets bumper_harvest_changed == true")
	_assert_false(clock.is_bumper_harvest(), "WorldClock exits Bumper Harvest at 18:00")

	var rng_a: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_a.seed = 9001
	var rng_b: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_b.seed = 9001
	var clock_a: WorldClock = WorldClock.new(rng_a, content_db.tuning)
	var clock_b: WorldClock = WorldClock.new(rng_b, content_db.tuning)
	clock_a.advance(3600.0)
	clock_b.advance(3600.0)
	_assert_eq(clock_a.to_dict(), clock_b.to_dict(), "WorldClock progression is 100% deterministic (no OS clock dependency)")


# ---------------------------------------------------------------------------
# 6. Hardened Strict 13+ Neutral Age Gate (FR-AGE-001..002)
# ---------------------------------------------------------------------------
func _test_age_gate() -> void:
	_begin_group("Hardened Strict 13+ Neutral Age Gate [FR-AGE-001..002]")

	# Fresh instance #1: Age 12 (year-only) blocked & zero birth_year retained
	var ps_12: PlayerState = PlayerState.new()
	_assert_eq(ps_12.birth_year, 0, "Default birth_year is 0 (neutral, no pre-filled year)")
	_assert_false(ps_12.age_verified, "Default age_verified is false")
	_assert_false(ps_12.check_age_gate(2014, 2026), "Fresh instance: Age 12 (2014 in 2026) is BLOCKED")
	_assert_true(ps_12.under_13_blocked, "under_13_blocked set true for age 12")
	_assert_false(ps_12.age_verified, "age_verified remains false for age 12")
	_assert_eq(ps_12.birth_year, 0, "Under-13 birth_year is NOT stored (remains 0)")

	# Fresh instance #2: Age 13 (year-only) allowed
	var ps_13: PlayerState = PlayerState.new()
	_assert_true(ps_13.check_age_gate(2013, 2026), "Fresh instance: Age 13 (2013 in 2026) is ALLOWED")
	_assert_false(ps_13.under_13_blocked, "under_13_blocked cleared for age 13")
	_assert_true(ps_13.age_verified, "age_verified set true for age 13")
	_assert_eq(ps_13.birth_year, 2013, "Verified 13+ birth_year stored")

	# Fresh instance #3: Month-aware under-13 (Dec 2013 checked in Nov 2026 -> age 12) + persisted lock
	var ps_month_blk: PlayerState = PlayerState.new()
	_assert_false(ps_month_blk.check_age_gate(2013, 2026, 12, 11), "Month-aware: born Dec 2013 in Nov 2026 (age 12) is BLOCKED")
	_assert_true(ps_month_blk.under_13_blocked, "under_13_blocked == true for month-aware under-13")
	_assert_eq(ps_month_blk.birth_year, 0, "birth_year == 0 (no data stored for under-13)")
	_assert_false(ps_month_blk.check_age_gate(1990, 2026, 1, 12), "Persisted lock: retry with adult year (1990) MUST remain blocked")
	_assert_true(ps_month_blk.under_13_blocked, "under_13_blocked remains true after retry")
	_assert_false(ps_month_blk.age_verified, "age_verified remains false after retry")

	# Fresh instance #4: Month-aware 13+ (Nov 2013 checked in Dec 2026 -> age 13)
	var ps_month_ok: PlayerState = PlayerState.new()
	_assert_true(ps_month_ok.check_age_gate(2013, 2026, 11, 12), "Month-aware: born Nov 2013 in Dec 2026 (age 13) is ALLOWED")
	_assert_true(ps_month_ok.age_verified, "age_verified == true for month-aware 13+")
	_assert_false(ps_month_ok.under_13_blocked, "under_13_blocked == false for month-aware 13+")

	# Fresh instance #5: Invalid future & archaic years rejected
	var ps_inv: PlayerState = PlayerState.new()
	_assert_false(ps_inv.check_age_gate(2027, 2026), "Future birth year rejected")
	_assert_false(ps_inv.check_age_gate(1899, 2026), "Pre-1901 birth year rejected")


# ---------------------------------------------------------------------------
# 7. Phase 1b Gameplay Flows (via isolated temp SQLite repo on AppContainer)
# ---------------------------------------------------------------------------
func _test_phase1b_gameplay_flows() -> void:
	_begin_group("Phase 1b Gameplay Flows [Biomes / Starter / Wardrobe / Settings]")

	var app: Node = root.get_node_or_null("AppContainer")
	_assert_true(app != null, "AppContainer autoload present")
	if app == null:
		return

	# Snapshot original AppContainer fields so we leave real save DB untouched
	var orig_repo: Variant = app.get("repository")
	var orig_state: Variant = app.get("player_state")
	var orig_clock: Variant = app.get("world_clock")

	_cleanup_db_files(TEST_FLOWS_DB_PATH)
	var flows_repo: SQLiteRepository = SQLiteRepository.new(TEST_FLOWS_DB_PATH, TEST_FALLBACK_PATH)
	app.call("initialize_services", flows_repo, 12345)
	var ps: PlayerState = app.get("player_state") as PlayerState

	# Biome unlock & travel (biome_river requires level 3, 250 coins)
	ps.level = 1
	ps.coins = 500
	var b_lvl_fail: Dictionary = app.call("unlock_biome", "biome_river") as Dictionary
	_assert_false(bool(b_lvl_fail.get("ok", true)), "unlock_biome rejects biome_river at Lv.1")
	_assert_eq(String(b_lvl_fail.get("error", "")), "level_too_low", "Biome level gate error == 'level_too_low'")
	_assert_false(bool(app.call("select_biome", "biome_river")), "select_biome rejects locked biome_river")

	ps.level = 3
	ps.coins = 100
	var b_coin_fail: Dictionary = app.call("unlock_biome", "biome_river") as Dictionary
	_assert_false(bool(b_coin_fail.get("ok", true)), "unlock_biome rejects biome_river when coins insufficient (100 < 250)")
	_assert_eq(String(b_coin_fail.get("error", "")), "insufficient_coins", "Biome coin gate error == 'insufficient_coins'")

	ps.coins = 400
	var b_ok: Dictionary = app.call("unlock_biome", "biome_river") as Dictionary
	_assert_true(bool(b_ok.get("ok", false)), "unlock_biome succeeds for biome_river at Lv.3 with 400c")
	_assert_eq(ps.coins, 150, "Coins deducted for biome_river (400 - 250 = 150)")
	_assert_true(bool(app.call("select_biome", "biome_river")), "select_biome travels to unlocked biome_river")
	_assert_eq(String(ps.equipped_loadout.get("biome_id", "")), "biome_river", "Equipped biome_id updated to biome_river")

	# Starter animal selection (rejects non-starter / exclusive)
	_assert_false(bool(app.call("select_starter_animal", "animal_golden_koi_spirit")), "select_starter_animal rejects exclusive non-starter")
	_assert_false(bool(app.call("select_starter_animal", "animal_otter")), "select_starter_animal rejects shop non-starter animal_otter")
	_assert_true(bool(app.call("select_starter_animal", "animal_frog")), "select_starter_animal accepts starter animal_frog")
	_assert_true(ps.starter_selected, "starter_selected flag set true")
	_assert_eq(String(ps.equipped_loadout.get("animal_id", "")), "animal_frog", "Equipped animal_id updated to animal_frog")

	# Cosmetic equip/unequip & slot validation
	_assert_false(bool(app.call("equip_item", "hat", "hat_straw")), "equip_item rejects unowned cosmetic hat_straw")
	ps.coins = 500
	var hat_buy: Dictionary = app.call("buy_item", "cosmetic", "hat_straw", 1) as Dictionary
	_assert_true(bool(hat_buy.get("ok", false)), "Bought cosmetic hat_straw")
	_assert_false(bool(app.call("equip_item", "outfit", "hat_straw")), "equip_item rejects mismatched cosmetic slot (hat in outfit slot)")
	_assert_true(bool(app.call("equip_item", "hat", "hat_straw")), "equip_item equips owned hat_straw")
	_assert_eq(String(ps.equipped_loadout.get("hat_id", "")), "hat_straw", "Equipped hat_id == 'hat_straw'")
	_assert_true(bool(app.call("equip_item", "hat", "")), "equip_item unequips optional hat slot")
	_assert_eq(String(ps.equipped_loadout.get("hat_id", "")), "", "Equipped hat_id cleared on unequip")
	_assert_false(bool(app.call("equip_item", "pole", "")), "equip_item rejects unequipping mandatory pole slot")
	_assert_false(bool(app.call("equip_item", "animal", "")), "equip_item rejects unequipping mandatory animal slot")
	_assert_false(bool(app.call("equip_item", "biome", "")), "equip_item rejects unequipping mandatory biome slot")

	# Settings persistence & clamping
	app.call("update_settings", 1.5, -0.2, false, "zh")
	app.call("complete_tutorial")
	flows_repo.close()

	var verify_repo: SQLiteRepository = SQLiteRepository.new(TEST_FLOWS_DB_PATH, TEST_FALLBACK_PATH)
	_assert_true(verify_repo.init_db(), "Re-opened flows SQLite DB")
	var reloaded: PlayerState = PlayerState.new()
	var reloaded_clock: WorldClock = WorldClock.new()
	_assert_true(verify_repo.load_all(reloaded, reloaded_clock), "Reloaded PlayerState from flows DB")
	_assert_approx(float(reloaded.settings.get("music_vol", -1.0)), 1.0, 0.001, "update_settings clamped music_vol to 1.0 & persisted")
	_assert_approx(float(reloaded.settings.get("sfx_vol", -1.0)), 0.0, 0.001, "update_settings clamped sfx_vol to 0.0 & persisted")
	_assert_false(bool(reloaded.settings.get("haptics_enabled", true)), "update_settings persisted haptics_enabled=false")
	_assert_eq(String(reloaded.settings.get("language", "")), "zh", "update_settings persisted language='zh'")
	_assert_true(reloaded.tutorial_completed, "complete_tutorial persisted tutorial_completed=true")
	_assert_true(reloaded.starter_selected, "select_starter_animal persisted starter_selected=true")
	verify_repo.close()
	_cleanup_db_files(TEST_FLOWS_DB_PATH)
	_remove_user_file(TEST_FALLBACK_PATH)

	# Restore original AppContainer references
	app.set("repository", orig_repo)
	app.set("player_state", orig_state)
	app.set("world_clock", orig_clock)


# ---------------------------------------------------------------------------
# 8. Phase 2 Online, Community, Trading, Rankings, Ads & Supabase Checks
# ---------------------------------------------------------------------------
func _test_phase2_online_community_and_ads(content_db: ContentDB) -> void:
	_begin_group("Phase 2 Online, Community, Trading, Rankings & Ads [FR-COM/FR-AGE/NFR-ONL]")

	var app: Node = root.get_node_or_null("AppContainer")
	_assert_true(app != null, "AppContainer autoload present for Phase 2 checks")
	if app == null:
		return

	var orig_repo: Variant = app.get("repository")
	var orig_state: Variant = app.get("player_state")
	var orig_clock: Variant = app.get("world_clock")
	var orig_online: Variant = app.get("online_service")
	var orig_ad: Variant = app.get("ad_service")

	_cleanup_db_files(TEST_FLOWS_DB_PATH)
	var p2_repo: SQLiteRepository = SQLiteRepository.new(TEST_FLOWS_DB_PATH, TEST_FALLBACK_PATH)
	app.call("initialize_services", p2_repo, 2026)
	var ps: PlayerState = app.get("player_state") as PlayerState
	var mock_online: MockOnlineService = MockOnlineService.new()
	var mock_ad: MockAdService = MockAdService.new()
	app.set("online_service", mock_online)
	app.set("ad_service", mock_ad)

	# --- A. Tradeability Gate (NFR-ONL-002) ---
	_assert_false(ps.account_linked, "Fresh player starts unlinked (account_linked == false)")
	var offline_catch: Dictionary = {
		"species_id": "fish_carp",
		"size": "small",
		"rarity": "common",
		"cast_quality": 0.5,
	}
	app.call("complete_catch", offline_catch)
	_assert_eq(ps.get_fish_count("fish_carp", "small", 0), 1, "Pre-link catch stored as offline/non-tradeable (filter=0)")
	_assert_eq(ps.get_fish_count("fish_carp", "small", 1), 0, "Pre-link catch NOT marked tradeable (filter=1)")

	# Verify link_account blocked when under_13_blocked
	var blocked_ps: PlayerState = PlayerState.new()
	blocked_ps.under_13_blocked = true
	var link_blocked: Dictionary = mock_online.link_account(blocked_ps, "BlockedKid")
	_assert_false(bool(link_blocked.get("ok", true)), "link_account blocked for under_13_blocked player")
	_assert_eq(String(link_blocked.get("error", "")), "age_restricted", "link_account error == 'age_restricted'")

	# Verify valid link_account + post-link catch is tradeable
	ps.check_age_gate(2000, 2026, 6, 12)
	var link_res: Dictionary = app.call("link_account", "QA_Angler") as Dictionary
	_assert_true(bool(link_res.get("ok", false)), "link_account() succeeds for verified 13+ player")
	_assert_true(ps.account_linked, "account_linked == true after link_account()")
	_assert_true(ps.account_id != "", "account_id assigned (%s)" % ps.account_id)
	_assert_true(ps.friend_code != "", "friend_code assigned (%s)" % ps.friend_code)

	app.call("complete_catch", offline_catch)
	_assert_eq(ps.get_fish_count("fish_carp", "small", 0), 1, "Offline stack stays at 1 after post-link catch")
	_assert_eq(ps.get_fish_count("fish_carp", "small", 1), 1, "Post-link catch stored as tradeable (filter=1)")

	# EconomyService.sell_fish tradeable_filter isolation
	var econ: EconomyService = EconomyService.new(content_db)
	var sell_ps: PlayerState = PlayerState.new()
	sell_ps.add_fish("fish_carp", "small", 2, false)
	sell_ps.add_fish("fish_carp", "small", 3, true)
	var earned_offline: int = econ.sell_fish(sell_ps, "fish_carp", "small", 1, false, "", 0)
	_assert_eq(earned_offline, 12, "sell_fish(filter=0) sold 1 offline carp (12c)")
	_assert_eq(sell_ps.get_fish_count("fish_carp", "small", 0), 1, "Offline stack decremented (2 -> 1)")
	_assert_eq(sell_ps.get_fish_count("fish_carp", "small", 1), 3, "Tradeable stack untouched (still 3)")
	var earned_tradeable: int = econ.sell_fish(sell_ps, "fish_carp", "small", 2, false, "", 1)
	_assert_eq(earned_tradeable, 24, "sell_fish(filter=1) sold 2 tradeable carp (24c)")
	_assert_eq(sell_ps.get_fish_count("fish_carp", "small", 0), 1, "Offline stack untouched (still 1)")
	_assert_eq(sell_ps.get_fish_count("fish_carp", "small", 1), 1, "Tradeable stack decremented (3 -> 1)")

	# --- B. Friends & Gifts (FR-COM-001..003) ---
	var add_ok: Dictionary = mock_online.add_friend_by_code("SUNNY-7777")
	_assert_true(bool(add_ok.get("ok", false)), "add_friend_by_code('SUNNY-7777') succeeds")
	var add_dup: Dictionary = mock_online.add_friend_by_code("SUNNY-7777")
	_assert_false(bool(add_dup.get("ok", true)), "Duplicate add_friend_by_code('SUNNY-7777') fails")
	_assert_eq(String(add_dup.get("error", "")), "already_friends", "Duplicate friend error == 'already_friends'")
	var add_missing: Dictionary = mock_online.add_friend_by_code("NOPE-0000")
	_assert_eq(String(add_missing.get("error", "")), "friend_not_found", "Unknown friend code returns 'friend_not_found'")

	var before_xp: int = 0
	for f: Dictionary in mock_online.get_friends():
		if String(f.get("friend_id", "")) == "mock_river_fox":
			before_xp = int(f.get("relationship_xp", 0))
	var gift_date: String = "2026-12-20"
	var sg1: Dictionary = mock_online.send_gift("mock_river_fox", "coins", "", 10, gift_date)
	_assert_true(bool(sg1.get("ok", false)), "send_gift to mock_river_fox succeeds once/day")
	_assert_eq(int(sg1.get("relationship_xp", 0)), before_xp + MockOnlineService.GIFT_RELATIONSHIP_XP, "send_gift increases relationship_xp by 25")
	_assert_true(int(sg1.get("relationship_level", 1)) >= 1, "send_gift returns valid relationship_level")
	var sg2: Dictionary = mock_online.send_gift("mock_river_fox", "coins", "", 10, gift_date)
	_assert_false(bool(sg2.get("ok", true)), "Second send_gift to same friend on same day rejected")
	_assert_eq(String(sg2.get("error", "")), "daily_gift_limit_reached", "Gift limit error == 'daily_gift_limit_reached'")

	# Verify claiming coin & bait gifts
	var coins_before_gift: int = ps.coins
	var cg_coins: Dictionary = mock_online.claim_gift("gift_seed_01", ps)
	_assert_true(bool(cg_coins.get("ok", false)), "claim_gift('gift_seed_01') coins succeeds")
	_assert_eq(ps.coins, coins_before_gift + 25, "claim_gift awarded +25 coins")
	var cg_dup: Dictionary = mock_online.claim_gift("gift_seed_01", ps)
	_assert_eq(String(cg_dup.get("error", "")), "already_claimed", "Double-claiming gift rejected")

	var worm_before_gift: int = ps.get_item_quantity("bait", "bait_worm")
	var cg_bait: Dictionary = mock_online.claim_gift("gift_seed_02", ps)
	_assert_true(bool(cg_bait.get("ok", false)), "claim_gift('gift_seed_02') bait succeeds")
	_assert_eq(ps.get_item_quantity("bait", "bait_worm"), worm_before_gift + 3, "claim_gift awarded +3 bait_worm")

	# --- C. Atomic Fish Trading & Daily Cap (FR-COM-004, FR-COM-006, NFR-ONL-002) ---
	var trade_date: String = "2026-12-21"
	var offline_trader: PlayerState = PlayerState.new()
	offline_trader.account_linked = true
	offline_trader.add_fish("fish_carp", "small", 2, false) # offline ONLY

	var reject_prop: Dictionary = mock_online.propose_trade(
		offline_trader, "mock_mochi_cat", "fish_carp", "small", "fish_koi", "medium", trade_date
	)
	_assert_false(bool(reject_prop.get("ok", true)), "propose_trade strictly rejects offline (is_tradeable=false) fish")
	_assert_eq(String(reject_prop.get("error", "")), "not_tradeable", "propose_trade offline error == 'not_tradeable'")

	var reject_acc: Dictionary = mock_online.accept_trade(offline_trader, "trade_seed_01", trade_date)
	_assert_false(bool(reject_acc.get("ok", true)), "accept_trade strictly rejects offline (is_tradeable=false) fish")
	_assert_eq(String(reject_acc.get("error", "")), "not_tradeable", "accept_trade offline error == 'not_tradeable'")

	# Atomic incoming trade accept with tradeable fish (uses trade_seed_01: give carp small, get koi medium)
	var valid_trader: PlayerState = PlayerState.new()
	valid_trader.account_linked = true
	valid_trader.add_fish("fish_carp", "small", 6, true) # tradeable
	var acc_ok: Dictionary = mock_online.accept_trade(valid_trader, "trade_seed_01", trade_date)
	_assert_true(bool(acc_ok.get("ok", false)), "accept_trade('trade_seed_01') succeeds with tradeable carp")
	_assert_eq(valid_trader.get_fish_count("fish_carp", "small", 1), 5, "Offered tradeable carp atomically removed (6 -> 5)")
	_assert_eq(valid_trader.get_fish_count("fish_koi", "medium", 1), 1, "Received fish_koi (medium) added with is_tradeable == true")
	_assert_true(valid_trader.fishdex_entries.has("fish_koi"), "Received fish_koi recorded in Fishdex")
	_assert_eq(mock_online.get_daily_trades_used(trade_date), 1, "Daily trades used incremented to 1")

	# Fill trades 2..5 on trade_date, verify 6th trade hits daily cap (5/day)
	for n: int in range(2, 6):
		var p_res: Dictionary = mock_online.propose_trade(
			valid_trader, "mock_mochi_cat", "fish_carp", "small", "fish_minnow", "small", trade_date
		)
		_assert_true(bool(p_res.get("ok", false)), "Trade #%d on %s succeeded (within 5/day cap)" % [n, trade_date])
	_assert_eq(mock_online.get_daily_trades_used(trade_date), 5, "Daily trades used == 5")
	var sixth_res: Dictionary = mock_online.propose_trade(
		valid_trader, "mock_mochi_cat", "fish_carp", "small", "fish_minnow", "small", trade_date
	)
	_assert_false(bool(sixth_res.get("ok", true)), "6th trade on same day strictly rejected by daily cap")
	_assert_eq(String(sixth_res.get("error", "")), "daily_trade_cap_reached", "Daily cap error == 'daily_trade_cap_reached'")

	# --- D. Rankings (FR-COM-005) ---
	for scope: String in ["global", "friends"]:
		for metric: String in ["level", "collection_pct", "fishing_score"]:
			var board: Array[Dictionary] = mock_online.get_leaderboard(scope, metric, ps, content_db)
			_assert_true(board.size() >= 2, "Leaderboard (%s, %s) returns rows (%d)" % [scope, metric, board.size()])
			var sorted_ok: bool = true
			var found_player: bool = false
			var found_global_rival: bool = false
			for i: int in range(board.size()):
				var row: Dictionary = board[i]
				if int(row.get("rank", -1)) != i + 1:
					sorted_ok = false
				if i > 0 and float(board[i - 1].get(metric, 0.0)) < float(row.get(metric, 0.0)):
					sorted_ok = false
				if bool(row.get("is_player", false)):
					found_player = true
				if String(row.get("player_id", "")) == "rival_sakura_fin":
					found_global_rival = true
			_assert_true(sorted_ok, "Leaderboard (%s, %s) sorted descending with sequential ranks" % [scope, metric])
			_assert_true(found_player, "Leaderboard (%s, %s) includes live player" % [scope, metric])
			if scope == "friends":
				_assert_false(found_global_rival, "Friends leaderboard (%s) excludes global-only rivals" % metric)
			else:
				_assert_true(found_global_rival, "Global leaderboard (%s) includes global rivals" % metric)

	# --- E. Age-Gated AdService (FR-AGE-003, FR-AGE-005) ---
	var unverified_ps: PlayerState = PlayerState.new()
	_assert_false(bool(mock_ad.show_rewarded_ad(unverified_ps, "coins").get("ok", true)), "Unverified player rejected by show_rewarded_ad('coins')")
	_assert_eq(String(mock_ad.show_rewarded_ad(unverified_ps, "coins").get("error", "")), "age_restricted", "Unverified ad error == 'age_restricted'")
	_assert_eq(String(mock_ad.set_banner_visible(unverified_ps, true).get("error", "")), "age_restricted", "Unverified banner ad error == 'age_restricted'")

	var minor_ps: PlayerState = PlayerState.new()
	minor_ps.check_age_gate(2015, 2026)
	_assert_eq(String(mock_ad.show_rewarded_ad(minor_ps, "bait").get("error", "")), "age_restricted", "Under-13 blocked rewarded ad error == 'age_restricted'")
	_assert_eq(String(mock_ad.set_banner_visible(minor_ps, true).get("error", "")), "age_restricted", "Under-13 blocked banner ad error == 'age_restricted'")

	var adult_ps: PlayerState = PlayerState.new()
	adult_ps.check_age_gate(2000, 2026)
	var ad_coins: Dictionary = mock_ad.show_rewarded_ad(adult_ps, "coins")
	_assert_true(bool(ad_coins.get("ok", false)), "Verified 13+ rewarded ad ('coins') succeeds")
	_assert_eq(adult_ps.coins, 50, "Rewarded ad awarded +50 coins")
	var ad_bait: Dictionary = mock_ad.show_rewarded_ad(adult_ps, "bait")
	_assert_true(bool(ad_bait.get("ok", false)), "Verified 13+ rewarded ad ('bait') succeeds")
	_assert_eq(adult_ps.get_item_quantity("bait", "bait_worm"), 3, "Rewarded ad awarded +3 bait_worm")
	_assert_true(bool(mock_ad.set_banner_visible(adult_ps, true).get("ok", false)), "Verified 13+ banner ad allowed")

	# --- F. Supabase Artifacts & Unconfigured Safety ---
	var supa_files: Array[String] = [
		"res://supabase/migrations/001_tapfish_schema.sql",
		"res://supabase/migrations/002_rls_and_rpcs.sql",
		"res://supabase/README.md",
	]
	for sp: String in supa_files:
		var exists: bool = FileAccess.file_exists(sp)
		_assert_true(exists, "Supabase artifact exists: %s" % sp)
		if exists:
			var f: FileAccess = FileAccess.open(sp, FileAccess.READ)
			_assert_true(f != null and f.get_length() > 100, "Supabase artifact non-empty: %s" % sp)
			if f != null:
				f.close()

	var supa_repo: SupabaseRepository = SupabaseRepository.new()
	supa_repo.apply_config({ "supabase_url": "", "anon_key": "" })
	_assert_false(supa_repo.is_configured(), "Unconfigured SupabaseRepository reports is_configured() == false")
	_assert_false(supa_repo.init_db(), "Unconfigured SupabaseRepository.init_db() returns false cleanly")
	_assert_false(supa_repo.save_all(adult_ps, WorldClock.new()), "Unconfigured SupabaseRepository.save_all() returns false cleanly")
	_assert_false(supa_repo.load_all(adult_ps, WorldClock.new()), "Unconfigured SupabaseRepository.load_all() returns false cleanly")
	_assert_false(supa_repo.reset_all(), "Unconfigured SupabaseRepository.reset_all() returns false cleanly")

	var supa_online: SupabaseOnlineService = SupabaseOnlineService.new(supa_repo)
	_assert_false(supa_online.is_mock(), "SupabaseOnlineService.is_mock() == false")
	_assert_false(supa_online.is_configured(), "SupabaseOnlineService reports unconfigured cleanly")
	_assert_false(bool(supa_online.link_account(adult_ps, "Test").get("ok", true)), "Unconfigured SupabaseOnlineService.link_account() fails cleanly")
	var rpc_req: Dictionary = supa_online.propose_trade(adult_ps, "f1", "fish_carp", "small", "fish_koi", "medium", "2026-12-20")
	_assert_false(bool(rpc_req.get("ok", true)), "Unconfigured SupabaseOnlineService.propose_trade() fails cleanly")
	_assert_true(rpc_req.has("request"), "SupabaseOnlineService builds RPC request payload cleanly")

	# Cleanup & restore AppContainer
	p2_repo.close()
	_cleanup_db_files(TEST_FLOWS_DB_PATH)
	_remove_user_file(TEST_FALLBACK_PATH)
	app.set("repository", orig_repo)
	app.set("player_state", orig_state)
	app.set("world_clock", orig_clock)
	app.set("online_service", orig_online)
	app.set("ad_service", orig_ad)


# ---------------------------------------------------------------------------
# 9. v0.6 API Contracts & Top-Down Pixel Art Asset Checks
# ---------------------------------------------------------------------------
func _test_v06_contracts_and_assets() -> void:
	_begin_group("v0.6 Contracts & Top-Down Assets [EventBus / AppContainer / Art]")

	var eb: Node = root.get_node_or_null("EventBus")
	_assert_true(eb != null, "EventBus autoload present")
	if eb != null:
		_assert_false(eb.has_signal("fight_started"), "EventBus removed legacy 'fight_started' signal")

	var app: Node = root.get_node_or_null("AppContainer")
	_assert_true(app != null, "AppContainer autoload present")
	if app != null:
		_assert_false(app.has_method("fail_fight"), "AppContainer removed legacy 'fail_fight' method")
		_assert_true(app.has_method("get_bite_wait_time"), "AppContainer exposes get_bite_wait_time()")
		_assert_true(app.has_method("get_bite_reaction_window"), "AppContainer exposes get_bite_reaction_window()")
		_assert_true(app.has_method("get_cast_distance_px"), "AppContainer exposes get_cast_distance_px()")

	# All 3 top-down biome textures
	var biomes: Array[String] = [
		"res://assets/art/biomes/biome_pond.png",
		"res://assets/art/biomes/biome_river.png",
		"res://assets/art/biomes/biome_ocean.png",
	]
	for b_path: String in biomes:
		_assert_true(FileAccess.file_exists(b_path), "Top-down biome asset exists: %s" % b_path)
		_assert_true(ResourceLoader.exists(b_path), "Top-down biome asset imported: %s" % b_path)

	# Required v0.6 UI sprites
	var ui_assets: Array[String] = [
		"res://assets/art/ui/icon_menu.png",
		"res://assets/art/ui/fish_shadow.png",
		"res://assets/art/ui/rod_topdown.png",
	]
	for u_path: String in ui_assets:
		_assert_true(FileAccess.file_exists(u_path), "v0.6 UI asset exists: %s" % u_path)
		_assert_true(ResourceLoader.exists(u_path), "v0.6 UI asset imported: %s" % u_path)

	# All 7 species x 4 poses = 28 top-down avatar PNGs
	var species: Array[String] = [
		"animal_bear",
		"animal_cat",
		"animal_dog",
		"animal_fox",
		"animal_frog",
		"animal_golden_koi_spirit",
		"animal_otter",
	]
	var poses: Array[String] = ["idle", "walk_1", "walk_2", "cast"]
	var avatar_found: int = 0
	for sp: String in species:
		for pose: String in poses:
			var a_path: String = "res://assets/art/avatars_topdown/%s_%s.png" % [sp, pose]
			if FileAccess.file_exists(a_path) and ResourceLoader.exists(a_path):
				avatar_found += 1
			else:
				print("  [MISS] %s" % a_path)
	_assert_eq(avatar_found, 28, "All 7 species x 4 poses (28 PNGs) exist & imported in avatars_topdown/")

	# 12 back-facing cosmetic overlays
	var cosmetics: Array[String] = [
		"acc_backpack", "acc_glasses", "acc_golden_badge", "acc_scarf",
		"hat_beanie", "hat_bucket", "hat_crown", "hat_straw",
		"outfit_overalls", "outfit_raincoat", "outfit_royal_vest", "outfit_sweater",
	]
	var cos_found: int = 0
	for c_id: String in cosmetics:
		var c_path: String = "res://assets/art/avatars_topdown/%s.png" % c_id
		if FileAccess.file_exists(c_path) and ResourceLoader.exists(c_path):
			cos_found += 1
		else:
			print("  [MISS] %s" % c_path)
	_assert_eq(cos_found, 12, "All 12 back-facing cosmetic overlays exist & imported in avatars_topdown/")


# ---------------------------------------------------------------------------
# 9b. v0.6.2 Bumper Harvest 50k Monte Carlo & Hyper Audio Switching
# ---------------------------------------------------------------------------
func _test_v062_bumper_harvest_and_audio(content_db: ContentDB) -> void:
	_begin_group("v0.6.2 Bumper Harvest 50k Monte Carlo & Hyper Audio")

	var bh_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	bh_rng.seed = 20260620
	var resolver: CatchResolver = CatchResolver.new(content_db, bh_rng)

	var bh_rates: Dictionary = resolver.compute_rarity_rates("pole_wooden", "", "bobber_cork", 1, 0.0, true)
	_assert_approx(float(bh_rates.get("common", 0.0)), 0.75, 0.0001, "Bumper Harvest formula common == 0.75")
	_assert_approx(float(bh_rates.get("rare", 0.0)), 0.15, 0.0001, "Bumper Harvest formula rare == 0.15")
	_assert_approx(float(bh_rates.get("legendary", 0.0)), 0.10, 0.0001, "Bumper Harvest formula legendary == 0.10")

	var bh_sim_count: int = 50000
	var bh_counts: Dictionary = { "common": 0, "rare": 0, "legendary": 0 }
	var flag_ok: bool = true
	for _i: int in range(bh_sim_count):
		var c: Dictionary = resolver.resolve_catch(
			"biome_pond", "spring", "morning", "sunny",
			"pole_wooden", "", "bobber_cork", 1, 0.0, bh_rng, true
		)
		var rar: String = String(c.get("rarity", ""))
		bh_counts[rar] = int(bh_counts.get(rar, 0)) + 1
		if not bool(c.get("is_bumper_harvest", false)):
			flag_ok = false

	var c_pct: float = float(bh_counts["common"]) / float(bh_sim_count)
	var r_pct: float = float(bh_counts["rare"]) / float(bh_sim_count)
	var l_pct: float = float(bh_counts["legendary"]) / float(bh_sim_count)
	print("  [SIM] Bumper Harvest %d catches (seed=20260620): Common=%.3f%% (%d) | Rare=%.3f%% (%d) | Legendary=%.3f%% (%d)" % [
		bh_sim_count,
		c_pct * 100.0, int(bh_counts["common"]),
		r_pct * 100.0, int(bh_counts["rare"]),
		l_pct * 100.0, int(bh_counts["legendary"]),
	])
	_assert_true(flag_ok, "All 50k Bumper Harvest catches set is_bumper_harvest == true")
	_assert_approx(c_pct, 0.75, 0.01, "Bumper Harvest Common within 75% +/-1%")
	_assert_approx(r_pct, 0.15, 0.01, "Bumper Harvest Rare within 15% +/-1%")
	_assert_approx(l_pct, 0.10, 0.01, "Bumper Harvest Legendary within 10% +/-1%")

	# Hyper Music Asset & AudioManager Switching
	var bh_audio_path: String = "res://assets/audio/bgm_bumper_harvest.wav"
	_assert_true(FileAccess.file_exists(bh_audio_path), "Bumper Harvest BGM file exists: %s" % bh_audio_path)
	var bh_stream: Resource = load(bh_audio_path)
	_assert_true(bh_stream is AudioStreamWAV, "bgm_bumper_harvest.wav loads as AudioStreamWAV")

	var am_script: Script = load("res://src/scenes/audio/audio_manager.gd") as Script
	_assert_true(am_script != null, "AudioManager script loaded")
	if am_script != null:
		var am: Node = am_script.new() as Node
		root.add_child(am)
		var cozy_s: Variant = am.get("_cozy_bgm_stream")
		var harvest_s: Variant = am.get("_harvest_bgm_stream")
		var player: AudioStreamPlayer = am.get("_bgm_player") as AudioStreamPlayer
		_assert_true(cozy_s != null, "AudioManager loaded _cozy_bgm_stream")
		_assert_true(harvest_s != null, "AudioManager loaded _harvest_bgm_stream")
		_assert_true(player != null, "AudioManager initialized _bgm_player")
		am.call("set_bumper_harvest_music", true)
		_assert_eq(player.stream if player != null else null, harvest_s, "set_bumper_harvest_music(true) switches stream to harvest BGM")
		am.call("set_bumper_harvest_music", false)
		_assert_eq(player.stream if player != null else null, cozy_s, "set_bumper_harvest_music(false) switches stream back to cozy BGM")
		root.remove_child(am)
		am.free()


# ---------------------------------------------------------------------------
# 10. Scene Load & v0.6 Top-Down Behavior / Sketch HUD Smoke Tests
# ---------------------------------------------------------------------------
func _test_scenes_and_fishing_state_machine() -> void:
	_begin_group("Scene Load & v0.6 Top-Down / Sketch HUD Tests [FR-FISH / FR-UX / FR-AGE / FR-COM]")

	var app: Node = root.get_node_or_null("AppContainer")
	var orig_repo: Variant = app.get("repository") if app != null else null
	var orig_state: Variant = app.get("player_state") if app != null else null
	var orig_clock: Variant = app.get("world_clock") if app != null else null
	var orig_online: Variant = app.get("online_service") if app != null else null
	var orig_ad: Variant = app.get("ad_service") if app != null else null

	_cleanup_db_files(TEST_FLOWS_DB_PATH)
	var scene_repo: SQLiteRepository = null
	if app != null:
		scene_repo = SQLiteRepository.new(TEST_FLOWS_DB_PATH, TEST_FALLBACK_PATH)
		app.call("initialize_services", scene_repo, 202606)

	# Standalone FishingScene load & v0.6 top-down behavior tests
	var fishing_packed: PackedScene = load("res://src/scenes/fishing/fishing_scene.tscn") as PackedScene
	_assert_true(fishing_packed != null, "fishing_scene.tscn loaded as PackedScene")
	if fishing_packed != null:
		var fs: Node = fishing_packed.instantiate()
		_assert_true(fs != null, "fishing_scene.tscn instantiated")
		root.add_child(fs)
		var fs_script: Variant = fs.get_script()
		_assert_true(fs_script != null, "FishingScene script attached cleanly")
		if fs_script != null:
			_assert_true(fs.has_method("_physics_process"), "FishingScene implements _physics_process (FR-FISH-015)")
			_assert_approx(float(fs.get("_cast_damping")), 2.10, 0.0001, "FishingScene loads _cast_damping == 2.10")
			_assert_approx(float(fs.get("_walk_in_duration")), 1.80, 0.0001, "FishingScene loads _walk_in_duration == 1.80")
			_assert_approx(float(fs.get("WALK_FRAME_INTERVAL")), 0.28, 0.0001, "FishingScene.WALK_FRAME_INTERVAL == 0.28")
			_assert_eq(int(fs.get("state")), 1, "FishingScene boots into IDLE state (enum=1)")
			_assert_true(fs.get_node_or_null("FightGaugePanel") == null, "FishingScene has NO FightGaugePanel UI")
			_assert_false(fs.has_method("_win_fight"), "FishingScene has NO legacy _win_fight method")

			var fs_props: Array[String] = [
				"biome_bg", "ambient_fish_layer", "time_tint", "weather_particles", "storm_flash",
				"ripple_effect", "fishing_line", "bobber_sprite", "alert_bang", "avatar_container",
				"rod_sprite", "layer_base", "layer_outfit", "layer_accessory", "layer_hat", "caught_fish_sprite",
				"lower_touch_zone", "action_hint_panel", "action_hint_label", "quick_equip_btn",
				"pole_icon", "pole_label", "bait_icon", "bait_label", "harvest_badge", "harvest_label", "status_banner", "status_label",
				"cast_meter_panel", "cast_track", "sweet_spot_band", "cast_fill", "cast_marker",
				"result_modal", "result_dismiss_btn", "result_card", "legendary_banner", "legendary_glow",
				"badge_row", "result_fish_sprite", "result_name_label", "result_rarity_pill",
				"result_rarity_label", "result_size_label", "result_coins_label", "result_xp_label",
				"biome_modal", "biome_list", "biome_close_btn",
			]
			var null_fs_props: int = 0
			for prop: String in fs_props:
				if fs.get(prop) == null:
					null_fs_props += 1
					print("  [NULL] FishingScene.%s" % prop)
			_assert_eq(null_fs_props, 0, "FishingScene has zero null @onready refs (%d checked)" % fs_props.size())

			# play_walk_in() enters WALKING_IN (0) below pier edge (y > 344)
			fs.call("play_walk_in")
			_assert_eq(int(fs.get("state")), 0, "play_walk_in() enters FishingState.WALKING_IN (0)")
			var avatar_node: Control = fs.get("avatar_container") as Control
			_assert_true(avatar_node != null and avatar_node.position.y > 344.0, "play_walk_in() places avatar below pier edge (y=%.1f > 344)" % (avatar_node.position.y if avatar_node != null else -1.0))

			# EventBus.biome_changed triggers WALKING_IN when view is active
			fs.call("_enter_state", 1) # IDLE
			fs.call("set_view_active", true)
			var eb: Node = root.get_node_or_null("EventBus")
			if eb != null:
				eb.emit_signal("biome_changed", "biome_pond")
			_assert_eq(int(fs.get("state")), 0, "EventBus.biome_changed triggers WALKING_IN (0) when view is active")

			# Power-scaled bobber distance: 1.0 lands further upward than 0.2 and >= 86.0
			fs.call("_enter_state", 1)
			fs.set("_charge_value", 0.2)
			fs.call("_finish_cast")
			var target_low: Vector2 = fs.get("_bobber_target_pos") as Vector2
			fs.call("_enter_state", 1)
			fs.set("_charge_value", 1.0)
			fs.call("_finish_cast")
			var target_high: Vector2 = fs.get("_bobber_target_pos") as Vector2
			_assert_true(target_high.y < target_low.y, "Cast power 1.0 lands further upward than 0.2 (y=%.1f < y=%.1f)" % [target_high.y, target_low.y])
			_assert_true(target_high.y >= 104.0, "Cast power 1.0 target y (%.1f) >= 104.0 (clear of TopHud & StatusBanner)" % target_high.y)
			_assert_true(target_low.y >= 104.0, "Cast power 0.2 target y (%.1f) >= 104.0" % target_low.y)

			# set_view_active(false) during WAITING resets cleanly to IDLE; pause notification toggles _is_app_paused
			fs.call("_enter_state", 4) # WAITING
			fs.call("set_view_active", false)
			_assert_eq(int(fs.get("state")), 1, "set_view_active(false) during WAITING resets cleanly to IDLE (1)")
			fs.call("set_view_active", true)
			fs.call("_notification", NOTIFICATION_APPLICATION_PAUSED)
			_assert_true(bool(fs.get("_is_app_paused")), "NOTIFICATION_APPLICATION_PAUSED freezes timers (_is_app_paused == true)")
			fs.call("_notification", NOTIFICATION_APPLICATION_RESUMED)
			_assert_false(bool(fs.get("_is_app_paused")), "NOTIFICATION_APPLICATION_RESUMED resumes timers (_is_app_paused == false)")

			# v0.6.2 HarvestBadge follows bumper_harvest state & ignores input
			var h_badge: Control = fs.get("harvest_badge") as Control
			_assert_true(h_badge != null, "FishingScene.harvest_badge != null")
			_assert_eq(h_badge.mouse_filter if h_badge != null else -1, Control.MOUSE_FILTER_IGNORE, "harvest_badge ignores mouse input (MOUSE_FILTER_IGNORE)")
			fs.call("_on_bumper_harvest_changed", false)
			_assert_false(h_badge != null and h_badge.visible, "harvest_badge hidden when bumper_harvest == false")
			fs.call("_on_bumper_harvest_changed", true)
			_assert_true(h_badge != null and h_badge.visible, "harvest_badge visible when bumper_harvest == true")
			fs.call("_on_bumper_harvest_changed", false)

			# v0.6.1 Top Floating Hint & Press-Anywhere Casting checks
			var hint_panel: Control = fs.get("action_hint_panel") as Control
			var status_panel: Control = fs.get("status_banner") as Control
			var touch_zone: Control = fs.get("lower_touch_zone") as Control
			var quick_pill: Control = fs.get_node_or_null("QuickEquipPill") as Control
			_assert_true(hint_panel != null and hint_panel.offset_top < 120.0, "ActionHintPanel positioned at top (offset_top=%.1f < 120)" % (hint_panel.offset_top if hint_panel != null else -1.0))
			_assert_eq(hint_panel.mouse_filter if hint_panel != null else -1, Control.MOUSE_FILTER_IGNORE, "ActionHintPanel ignores mouse input (MOUSE_FILTER_IGNORE)")
			_assert_true(status_panel != null and status_panel.offset_top < 120.0, "StatusBanner shares top slot (offset_top=%.1f < 120)" % (status_panel.offset_top if status_panel != null else -1.0))
			fs.call("_enter_state", 1) # IDLE
			fs.call("_show_status", "Testing top banner", 1.5)
			_assert_true(status_panel != null and status_panel.visible, "StatusBanner becomes visible on _show_status()")
			_assert_false(hint_panel != null and hint_panel.visible, "StatusBanner hides ActionHintPanel while visible")
			fs.set("_status_timer", 0.0)
			status_panel.visible = false
			fs.call("_restore_hint_visibility")
			_assert_true(hint_panel != null and hint_panel.visible, "ActionHintPanel restores visibility after StatusBanner clears")
			_assert_eq(touch_zone.mouse_filter if touch_zone != null else -1, Control.MOUSE_FILTER_STOP, "LowerTouchZone captures open-area presses (MOUSE_FILTER_STOP)")
			_assert_eq(quick_pill.mouse_filter if quick_pill != null else -1, Control.MOUSE_FILTER_STOP, "QuickEquipPill blocks pass-through presses (MOUSE_FILTER_STOP)")

			# Single-tap in BITE (5) transitions to REELING_IN (6) -> RESULT (7) and commits fish immediately
			if app != null:
				var ps: PlayerState = app.get("player_state") as PlayerState
				var inv_before: int = 0
				for r: Dictionary in ps.inventory:
					inv_before += int(r.get("count", 0))
				var bite_payload: Dictionary = {
					"species_id": "fish_carp",
					"species_name": "Carp",
					"rarity": "common",
					"size": "medium",
					"bite_reaction_window": 2.2,
					"cast_quality": 0.9,
				}
				fs.set("_active_bite_info", bite_payload)
				fs.call("_enter_state", 5) # BITE
				fs.call("_handle_press")
				var caught_sprite: CanvasItem = fs.get("caught_fish_sprite") as CanvasItem
				var result_modal_node: CanvasItem = fs.get("result_modal") as CanvasItem
				_assert_eq(int(fs.get("state")), 6, "Single-tap in BITE (5) transitions to REELING_IN (6)")
				_assert_true(caught_sprite != null and caught_sprite.visible, "caught_fish_sprite visible during REELING_IN (6)")
				_assert_false(result_modal_node != null and result_modal_node.visible, "ResultModal remains hidden during REELING_IN (6)")
				var inv_after: int = 0
				for r2: Dictionary in ps.inventory:
					inv_after += int(r2.get("count", 0))
				_assert_eq(inv_after, inv_before + 1, "Tap-to-catch commits fish into PlayerState.inventory immediately")

				fs.call("_update_reeling_in", 0.70)
				_assert_eq(int(fs.get("state")), 7, "Advancing _update_reeling_in(0.70) transitions REELING_IN -> RESULT (7)")
				_assert_false(caught_sprite != null and caught_sprite.visible, "caught_fish_sprite hidden once RESULT (7) opens")
				_assert_true(result_modal_node != null and result_modal_node.visible, "ResultModal becomes visible on RESULT (7)")

				# Missing bite calls miss_bite() and keeps equipped bait intact (FR-BAIT-003)
				ps.grant_item("bait", "bait_worm", 2, "market")
				ps.equip_slot("bait_id", "bait_worm")
				fs.call("_enter_state", 5) # BITE
				fs.set("_active_bite_info", bite_payload)
				fs.call("_on_bite_missed")
				_assert_eq(int(fs.get("state")), 1, "Missing bite returns FishingScene to IDLE (1)")
				_assert_eq(ps.get_item_quantity("bait", "bait_worm"), 2, "Missing bite keeps bait intact (FR-BAIT-003)")
				_assert_eq(String(ps.equipped_loadout.get("bait_id", "")), "bait_worm", "Missing bite keeps bait equipped")
		root.remove_child(fs)
		fs.free()

	if scene_repo != null:
		scene_repo.close()
	_cleanup_db_files(TEST_FLOWS_DB_PATH)
	_remove_user_file(TEST_FALLBACK_PATH)
	if app != null:
		app.set("repository", orig_repo)
		app.set("player_state", orig_state)
		app.set("world_clock", orig_clock)
		app.set("online_service", orig_online)
		app.set("ad_service", orig_ad)

	# Phase 1b standalone scene smoke tests
	_smoke_check_scene(
		"res://src/scenes/wardrobe/wardrobe_scene.tscn",
		"WardrobeScene",
		["preview_base", "preview_outfit", "preview_accessory", "preview_hat", "preview_name_label", "preview_stats_label", "species_tab_btn", "hats_tab_btn", "outfits_tab_btn", "acc_tab_btn", "badges_tab_btn", "item_list"]
	)
	_smoke_check_scene(
		"res://src/scenes/settings/settings_scene.tscn",
		"SettingsScene",
		["music_slider", "music_val_label", "sfx_slider", "sfx_val_label", "haptics_toggle", "lang_opt", "replay_tut_btn", "community_btn"]
	)
	_smoke_check_scene(
		"res://src/scenes/onboarding/age_gate_overlay.tscn",
		"AgeGateOverlay",
		["input_card", "month_opt", "year_opt", "confirm_btn", "blocked_card", "exit_btn"]
	)
	_smoke_check_scene(
		"res://src/scenes/onboarding/onboarding_overlay.tscn",
		"OnboardingOverlay",
		["starter_card", "animal_grid", "animal_desc_label", "pick_starter_btn", "tutorial_card", "tut_step_label", "tut_icon", "tut_title_label", "tut_body_label", "tut_next_btn"]
	)

	# IntroOverlay smoke check & immediate headless completion
	var intro_packed: PackedScene = load("res://src/scenes/onboarding/intro_overlay.tscn") as PackedScene
	_assert_true(intro_packed != null, "IntroOverlay loaded (res://src/scenes/onboarding/intro_overlay.tscn)")
	if intro_packed != null:
		var intro: Node = intro_packed.instantiate()
		_assert_true(intro != null, "IntroOverlay instantiated")
		root.add_child(intro)
		_assert_true(intro.get_script() != null, "IntroOverlay script attached cleanly")
		for prop: String in ["content_group", "emblem", "title_label", "subtitle_label"]:
			_assert_true(intro.get(prop) != null, "IntroOverlay.%s != null" % prop)
		var finished_box: Array[bool] = [false]
		intro.connect("intro_finished", func() -> void: finished_box[0] = true)
		intro.call("play_intro")
		_assert_true(finished_box[0], "IntroOverlay.play_intro() emits intro_finished immediately in headless mode")
		_assert_false((intro as CanvasItem).visible, "IntroOverlay hides itself after headless intro_finished")
		root.remove_child(intro)
		intro.free()
	_smoke_check_scene(
		"res://src/scenes/community/community_scene.tscn",
		"CommunityScene",
		[
			"unlink_card", "link_name_input", "link_btn", "linked_card", "friend_code_label", "mode_badge_label", "copy_code_btn",
			"friends_tab_btn", "trade_tab_btn", "ranks_tab_btn", "bonus_tab_btn",
			"friends_view", "add_code_input", "add_friend_btn", "friends_list",
			"trade_view", "trade_cap_label", "trade_friend_opt", "trade_offer_opt", "trade_no_fish_label", "trade_req_species_opt", "trade_req_size_opt", "propose_btn", "trades_list",
			"ranks_view", "scope_global_btn", "scope_friends_btn", "metric_opt", "ranks_list",
			"bonus_view", "age_status_label", "ad_coins_btn", "ad_bait_btn",
		]
	)

	# MainScene full shell load test (6 tabs + overlays)
	var main_packed: PackedScene = load("res://src/scenes/main/main.tscn") as PackedScene
	_assert_true(main_packed != null, "main.tscn loaded as PackedScene")
	if main_packed != null:
		var ms: Node = main_packed.instantiate()
		_assert_true(ms != null, "main.tscn instantiated")
		root.add_child(ms)
		var ms_script: Variant = ms.get_script()
		_assert_true(ms_script != null, "MainScene script attached cleanly")
		if ms_script != null:
			var ms_props: Array[String] = [
				"audio_manager", "safe_area",
				"hud_avatar_icon", "level_label", "biome_pill_btn", "menu_btn",
				"sub_view_area", "back_bar", "back_to_pier_btn",
				"menu_drawer_overlay", "drawer_backdrop", "drawer_backdrop_btn", "drawer_panel", "close_drawer_btn",
				"coins_label", "weather_label", "time_label", "drawer_level_label", "xp_bar",
				"fishing_scene", "market_scene", "fishdex_scene", "wardrobe_scene", "community_scene", "settings_scene",
				"fish_nav_btn", "market_nav_btn", "fishdex_nav_btn", "wardrobe_nav_btn", "community_nav_btn", "settings_nav_btn",
				"toast_panel", "toast_icon", "toast_label", "age_gate_overlay", "onboarding_overlay", "intro_overlay",
			]
			for prop: String in ms_props:
				_assert_true(ms.get(prop) != null, "MainScene.%s != null" % prop)

			var nested_fs: Node = ms.get("fishing_scene") as Node
			if nested_fs != null:
				_assert_true(nested_fs.has_method("_physics_process"), "MainScene.fishing_scene implements _physics_process")

			# Sketch HUD sliding hamburger menu drawer toggle check
			var drawer: CanvasItem = ms.get("menu_drawer_overlay") as CanvasItem
			var drawer_panel_node: Control = ms.get("drawer_panel") as Control
			_assert_false(bool(ms.get("_is_drawer_open")), "_is_drawer_open starts false")
			_assert_true(drawer != null and not drawer.visible, "menu_drawer_overlay starts hidden")
			ms.call("_toggle_menu_drawer")
			_assert_true(bool(ms.get("_is_drawer_open")), "_toggle_menu_drawer() sets _is_drawer_open == true")
			_assert_true(drawer != null and drawer.visible, "_toggle_menu_drawer() opens menu_drawer_overlay")
			_assert_approx(drawer_panel_node.offset_left if drawer_panel_node != null else 999.0, -252.0, 0.001, "drawer_panel snaps to offset_left == -252.0 when open (headless)")
			ms.call("_toggle_menu_drawer")
			_assert_false(bool(ms.get("_is_drawer_open")), "_toggle_menu_drawer() sets _is_drawer_open == false")
			_assert_true(drawer != null and not drawer.visible, "_toggle_menu_drawer() closes menu_drawer_overlay")
			_assert_approx(drawer_panel_node.offset_left if drawer_panel_node != null else 999.0, 0.0, 0.001, "drawer_panel resets to offset_left == 0.0 when closed (headless)")

			# Navigate across all 6 routes + verify exclusivity & back_bar visibility
			var back_bar_node: CanvasItem = ms.get("back_bar") as CanvasItem
			var sub_area_node: CanvasItem = ms.get("sub_view_area") as CanvasItem
			var tab_checks: Array[Array] = [
				["market", "market_scene"],
				["fishdex", "fishdex_scene"],
				["wardrobe", "wardrobe_scene"],
				["community", "community_scene"],
				["settings", "settings_scene"],
				["fishing", "fishing_scene"],
			]
			for tc: Array in tab_checks:
				var route: String = String(tc[0])
				var expected_prop: String = String(tc[1])
				ms.call("navigate_to", route)
				var shown: CanvasItem = ms.get(expected_prop) as CanvasItem
				_assert_true(shown != null and shown.visible, "navigate_to('%s') shows %s" % [route, expected_prop])
				if route == "fishing":
					_assert_false(back_bar_node != null and back_bar_node.visible, "back_bar hidden on 'fishing' route")
					_assert_false(sub_area_node != null and sub_area_node.visible, "sub_view_area hidden on 'fishing' route")
				else:
					_assert_true(back_bar_node != null and back_bar_node.visible, "back_bar visible on '%s' route" % route)
					_assert_true(sub_area_node != null and sub_area_node.visible, "sub_view_area visible on '%s' route" % route)
				for other_tc: Array in tab_checks:
					var other_prop: String = String(other_tc[1])
					if other_prop == expected_prop:
						continue
					var hidden_item: CanvasItem = ms.get(other_prop) as CanvasItem
					_assert_false(hidden_item != null and hidden_item.visible, "navigate_to('%s') hides %s" % [route, other_prop])
		root.remove_child(ms)
		ms.free()


func _smoke_check_scene(scene_path: String, label: String, props: Array[String]) -> void:
	var packed: PackedScene = load(scene_path) as PackedScene
	_assert_true(packed != null, "%s loaded (%s)" % [label, scene_path])
	if packed == null:
		return
	var inst: Node = packed.instantiate()
	_assert_true(inst != null, "%s instantiated" % label)
	root.add_child(inst)
	_assert_true(inst.get_script() != null, "%s script attached cleanly" % label)
	for prop: String in props:
		_assert_true(inst.get(prop) != null, "%s.%s != null" % [label, prop])
	root.remove_child(inst)
	inst.free()


# ---------------------------------------------------------------------------
# 11. Phase A Store-Launch QA Checks
# ---------------------------------------------------------------------------
func _test_phase_a_store_launch(content_db: ContentDB) -> void:
	_begin_group("Phase A Store-Launch QA [Ad-Free v1.0 / Account Deletion / Supabase / Store Assets]")

	# 1. v1.0 Ad-Free Flag (data/tuning.json + AppContainer + CommunityScene)
	_assert_true(content_db.tuning.has("ads_enabled"), "data/tuning.json defines 'ads_enabled' key")
	_assert_false(bool(content_db.get_tuning_value("ads_enabled", true)), "data/tuning.json has ads_enabled == false")

	var app: Node = root.get_node_or_null("AppContainer")
	_assert_true(app != null, "AppContainer autoload exists for Phase A checks")
	if app != null:
		_assert_true(app.has_method("is_ads_enabled"), "AppContainer exposes is_ads_enabled()")
		_assert_false(bool(app.call("is_ads_enabled")), "AppContainer.is_ads_enabled() == false")

	var comm_packed: PackedScene = load("res://src/scenes/community/community_scene.tscn") as PackedScene
	_assert_true(comm_packed != null, "CommunityScene loaded for ad-free UI check")
	if comm_packed != null:
		var comm: Node = comm_packed.instantiate()
		root.add_child(comm)
		comm.call("refresh")
		var bonus_btn: CanvasItem = comm.get("bonus_tab_btn") as CanvasItem
		var bonus_v: CanvasItem = comm.get("bonus_view") as CanvasItem
		_assert_true(bonus_btn != null and not bonus_btn.visible, "CommunityScene hides bonus_tab_btn when ads_enabled == false")
		_assert_true(bonus_v != null and not bonus_v.visible, "CommunityScene hides bonus_view when ads_enabled == false")
		# Attempt switching to CommunityTab.BONUS (3) and confirm it remains hidden
		comm.call("_switch_tab", 3)
		_assert_true(bonus_btn != null and not bonus_btn.visible, "CommunityScene keeps bonus_tab_btn hidden after _switch_tab(BONUS)")
		_assert_true(bonus_v != null and not bonus_v.visible, "CommunityScene keeps bonus_view hidden after _switch_tab(BONUS)")
		root.remove_child(comm)
		comm.free()

	# 2. Account Deletion & Privacy UI (SettingsScene + AppContainer)
	var settings_packed: PackedScene = load("res://src/scenes/settings/settings_scene.tscn") as PackedScene
	_assert_true(settings_packed != null, "SettingsScene loaded for privacy/deletion UI check")
	if settings_packed != null:
		var st: Node = settings_packed.instantiate()
		root.add_child(st)
		for prop: String in [
			"privacy_btn",
			"delete_account_btn",
			"delete_confirm_modal",
			"confirm_delete_btn",
			"cancel_delete_btn",
		]:
			_assert_true(st.get(prop) != null, "SettingsScene.%s != null" % prop)
		var del_modal: CanvasItem = st.get("delete_confirm_modal") as CanvasItem
		_assert_true(del_modal != null and not del_modal.visible, "SettingsScene.delete_confirm_modal hidden by default")
		_assert_true(st.has_signal("account_deleted"), "SettingsScene exposes 'account_deleted' signal")
		root.remove_child(st)
		st.free()

	if app != null:
		_assert_true(app.has_method("delete_account_and_reset"), "AppContainer exposes delete_account_and_reset()")
		var orig_repo: Variant = app.get("repository")
		var orig_state: Variant = app.get("player_state")
		var orig_clock: Variant = app.get("world_clock")
		var orig_online: Variant = app.get("online_service")
		var orig_ad: Variant = app.get("ad_service")

		_cleanup_db_files(TEST_FLOWS_DB_PATH)
		var del_repo: SQLiteRepository = SQLiteRepository.new(TEST_FLOWS_DB_PATH, TEST_FALLBACK_PATH)
		app.call("initialize_services", del_repo, 202607)
		# Use MockOnlineService so no real user://supabase_session.json is touched.
		app.set("online_service", MockOnlineService.new())

		var ps: PlayerState = app.get("player_state") as PlayerState
		ps.coins = 777
		ps.add_fish("fish_carp", "large", 3, false)
		ps.record_fishdex("fish_carp", "large", "common", "Spring Day 1 08:00")
		ps.account_linked = true
		ps.account_id = "acct_del_test_1"
		ps.friend_code = "TF-DEL1"
		ps.age_verified = true
		ps.under_13_blocked = false

		var del_res1: Dictionary = app.call("delete_account_and_reset") as Dictionary
		_assert_true(bool(del_res1.get("ok", false)), "delete_account_and_reset() returns ok=true (normal user)")
		_assert_eq(ps.coins, 0, "delete_account_and_reset() clears coins to 0")
		_assert_eq(ps.inventory.size(), 0, "delete_account_and_reset() clears inventory")
		_assert_eq(ps.fishdex_entries.size(), 0, "delete_account_and_reset() clears fishdex_entries")
		_assert_false(ps.account_linked, "delete_account_and_reset() clears account_linked")
		_assert_eq(ps.account_id, "", "delete_account_and_reset() clears account_id")
		_assert_eq(ps.friend_code, "", "delete_account_and_reset() clears friend_code")
		_assert_false(ps.under_13_blocked, "delete_account_and_reset() leaves under_13_blocked false when unset")

		# Repopulate with under_13_blocked == true and confirm block is preserved
		ps.coins = 333
		ps.add_fish("fish_koi", "small", 1, false)
		ps.record_fishdex("fish_koi", "small", "rare", "Spring Day 2 09:00")
		ps.account_linked = true
		ps.age_verified = false
		ps.under_13_blocked = true

		var del_res2: Dictionary = app.call("delete_account_and_reset") as Dictionary
		_assert_true(bool(del_res2.get("ok", false)), "delete_account_and_reset() returns ok=true (under-13 blocked)")
		_assert_eq(ps.coins, 0, "delete_account_and_reset() clears coins while under_13_blocked")
		_assert_eq(ps.inventory.size(), 0, "delete_account_and_reset() clears inventory while under_13_blocked")
		_assert_eq(ps.fishdex_entries.size(), 0, "delete_account_and_reset() clears fishdex while under_13_blocked")
		_assert_false(ps.account_linked, "delete_account_and_reset() clears account_linked while under_13_blocked")
		_assert_true(ps.under_13_blocked, "delete_account_and_reset() preserves under_13_blocked == true")
		_assert_false(ps.age_verified, "delete_account_and_reset() keeps age_verified == false when under_13_blocked")

		del_repo.close()
		_cleanup_db_files(TEST_FLOWS_DB_PATH)
		_remove_user_file(TEST_FALLBACK_PATH)
		app.set("repository", orig_repo)
		app.set("player_state", orig_state)
		app.set("world_clock", orig_clock)
		app.set("online_service", orig_online)
		app.set("ad_service", orig_ad)

	# 3. Live Supabase Auth / Deletion Artifacts & Helpers
	var mig_path: String = "res://supabase/migrations/003_account_deletion.sql"
	_assert_true(FileAccess.file_exists(mig_path), "Migration file exists: %s" % mig_path)
	var mig_text: String = ""
	if FileAccess.file_exists(mig_path):
		var mig_file: FileAccess = FileAccess.open(mig_path, FileAccess.READ)
		if mig_file != null:
			mig_text = mig_file.get_as_text()
			mig_file.close()
	_assert_true(mig_text.contains("rpc_delete_my_account"), "003_account_deletion.sql contains rpc_delete_my_account")
	_assert_true(mig_text.contains("rpc_ensure_profile"), "003_account_deletion.sql contains rpc_ensure_profile")

	var sb_svc: SupabaseOnlineService = SupabaseOnlineService.new()
	for method_name: String in [
		"bind_http_host",
		"sign_in_anonymous_async",
		"sign_in_email_async",
		"sign_up_email_async",
		"call_rpc_async",
		"delete_account_async",
		"load_saved_session",
		"clear_saved_session",
	]:
		_assert_true(sb_svc.has_method(method_name), "SupabaseOnlineService exposes %s()" % method_name)

	# 4. Store Assets, Privacy Docs & Export Presets
	var store_pngs: Array[String] = [
		"res://assets/store/app_icon_1024.png",
		"res://assets/store/app_icon_512.png",
		"res://assets/store/app_icon_adaptive_fg.png",
		"res://assets/store/app_icon_adaptive_bg.png",
		"res://assets/store/feature_graphic_1024x500.png",
	]
	for png_path: String in store_pngs:
		var exists: bool = FileAccess.file_exists(png_path)
		var size_bytes: int = 0
		if exists:
			var f: FileAccess = FileAccess.open(png_path, FileAccess.READ)
			if f != null:
				size_bytes = f.get_length()
				f.close()
		_assert_true(exists and size_bytes > 0, "Store asset exists and is non-empty: %s (%d bytes)" % [png_path, size_bytes])

	var doc_files: Array[String] = [
		"res://docs/privacy.html",
		"res://docs/index.html",
		"res://export_presets.cfg",
	]
	for doc_path: String in doc_files:
		var d_exists: bool = FileAccess.file_exists(doc_path)
		var d_size: int = 0
		if d_exists:
			var df: FileAccess = FileAccess.open(doc_path, FileAccess.READ)
			if df != null:
				d_size = df.get_length()
				df.close()
		_assert_true(d_exists and d_size > 0, "File exists and is non-empty: %s (%d bytes)" % [doc_path, d_size])


# ---------------------------------------------------------------------------
# Helpers & Assertions
# ---------------------------------------------------------------------------
func _begin_group(title: String) -> void:
	_current_group = title
	print("\n--- %s ---" % title)


func _assert_true(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("  [PASS] %s" % label)
	else:
		_failed += 1
		print("  [FAIL] %s (group: %s)" % [label, _current_group])


func _assert_false(condition: bool, label: String) -> void:
	_assert_true(not condition, label)


func _assert_eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		_passed += 1
		print("  [PASS] %s" % label)
	else:
		_failed += 1
		print("  [FAIL] %s | expected=%s actual=%s (group: %s)" % [
			label, str(expected), str(actual), _current_group
		])


func _assert_approx(actual: float, expected: float, tolerance: float, label: String) -> void:
	if absf(actual - expected) <= tolerance:
		_passed += 1
		print("  [PASS] %s" % label)
	else:
		_failed += 1
		print("  [FAIL] %s | expected=%.6f +/-%.6f actual=%.6f (group: %s)" % [
			label, expected, tolerance, actual, _current_group
		])


func _cleanup_db_files(db_path: String) -> void:
	_remove_user_file(db_path)
	_remove_user_file(db_path + "-wal")
	_remove_user_file(db_path + "-shm")


func _remove_user_file(user_path: String) -> void:
	var global_path: String = ProjectSettings.globalize_path(user_path)
	if FileAccess.file_exists(global_path):
		DirAccess.remove_absolute(global_path)
