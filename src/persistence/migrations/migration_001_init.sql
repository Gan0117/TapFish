-- TapFish Schema Migration 001: Initial Phase 1 Schema
-- Compatible with both SQLite (Phase 1) and PostgreSQL (Phase 2 Supabase).
-- All identifiers use snake_case and stable string IDs (NFR-DATA-002, NFR-DATA-003).

CREATE TABLE IF NOT EXISTS schema_version (
	version INTEGER PRIMARY KEY,
	applied_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS player_profile (
	player_id TEXT PRIMARY KEY,
	display_name TEXT NOT NULL,
	coins INTEGER NOT NULL DEFAULT 0,
	xp INTEGER NOT NULL DEFAULT 0,
	level INTEGER NOT NULL DEFAULT 1,
	total_catches INTEGER NOT NULL DEFAULT 0,
	rare_catches INTEGER NOT NULL DEFAULT 0,
	legendary_catches INTEGER NOT NULL DEFAULT 0,
	age_verified INTEGER NOT NULL DEFAULT 0,
	birth_year INTEGER NOT NULL DEFAULT 0,
	under_13_blocked INTEGER NOT NULL DEFAULT 0,
	unlocked_biomes_json TEXT NOT NULL DEFAULT '["biome_pond"]'
);

CREATE TABLE IF NOT EXISTS player_settings (
	player_id TEXT PRIMARY KEY,
	music_vol REAL NOT NULL DEFAULT 0.7,
	sfx_vol REAL NOT NULL DEFAULT 0.85,
	haptics_enabled INTEGER NOT NULL DEFAULT 1,
	language TEXT NOT NULL DEFAULT 'en'
);

CREATE TABLE IF NOT EXISTS inventory (
	id TEXT PRIMARY KEY,
	player_id TEXT NOT NULL,
	species_id TEXT NOT NULL,
	size TEXT NOT NULL,
	count INTEGER NOT NULL DEFAULT 0,
	is_favorite INTEGER NOT NULL DEFAULT 0,
	is_tradeable INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS fishdex_entry (
	player_id TEXT NOT NULL,
	species_id TEXT NOT NULL,
	first_caught_at TEXT NOT NULL DEFAULT '',
	total_caught INTEGER NOT NULL DEFAULT 0,
	best_size TEXT NOT NULL DEFAULT 'small',
	sizes_caught TEXT NOT NULL DEFAULT '[]',
	PRIMARY KEY (player_id, species_id)
);

CREATE TABLE IF NOT EXISTS owned_item (
	player_id TEXT NOT NULL,
	item_type TEXT NOT NULL,
	item_id TEXT NOT NULL,
	quantity INTEGER NOT NULL DEFAULT 0,
	acquired_from TEXT NOT NULL DEFAULT 'market',
	PRIMARY KEY (player_id, item_type, item_id)
);

CREATE TABLE IF NOT EXISTS equipped_loadout (
	player_id TEXT PRIMARY KEY,
	biome_id TEXT NOT NULL DEFAULT 'biome_pond',
	pole_id TEXT NOT NULL DEFAULT 'pole_wooden',
	bait_id TEXT NOT NULL DEFAULT '',
	bobber_id TEXT NOT NULL DEFAULT 'bobber_cork',
	animal_id TEXT NOT NULL DEFAULT 'animal_cat',
	hat_id TEXT NOT NULL DEFAULT '',
	outfit_id TEXT NOT NULL DEFAULT '',
	accessory_id TEXT NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS achievement_progress (
	player_id TEXT NOT NULL,
	achievement_id TEXT NOT NULL,
	unlocked INTEGER NOT NULL DEFAULT 0,
	unlocked_at TEXT NOT NULL DEFAULT '',
	progress INTEGER NOT NULL DEFAULT 0,
	PRIMARY KEY (player_id, achievement_id)
);

CREATE TABLE IF NOT EXISTS world_state (
	player_id TEXT PRIMARY KEY,
	day INTEGER NOT NULL DEFAULT 1,
	season TEXT NOT NULL DEFAULT 'spring',
	season_index INTEGER NOT NULL DEFAULT 0,
	hour INTEGER NOT NULL DEFAULT 7,
	minute REAL NOT NULL DEFAULT 0.0,
	weather TEXT NOT NULL DEFAULT 'sunny',
	hours_since_weather_change INTEGER NOT NULL DEFAULT 0
);
