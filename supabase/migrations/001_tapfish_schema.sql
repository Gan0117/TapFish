-- TapFish Phase 2 Supabase PostgreSQL Schema (Migration 001)
-- Mirrors the Phase 1 SQLite v3 schema (NFR-DATA-003) and adds Phase 2 Community tables.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ---------------------------------------------------------------------------
-- Core Player Data (mirrors SQLite v3)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.player_profile (
	player_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
	display_name TEXT NOT NULL DEFAULT 'Angler',
	friend_code TEXT UNIQUE NOT NULL,
	coins INTEGER NOT NULL DEFAULT 0 CHECK (coins >= 0),
	xp INTEGER NOT NULL DEFAULT 0 CHECK (xp >= 0),
	level INTEGER NOT NULL DEFAULT 1 CHECK (level >= 1),
	total_catches INTEGER NOT NULL DEFAULT 0 CHECK (total_catches >= 0),
	rare_catches INTEGER NOT NULL DEFAULT 0 CHECK (rare_catches >= 0),
	legendary_catches INTEGER NOT NULL DEFAULT 0 CHECK (legendary_catches >= 0),
	fishing_score INTEGER NOT NULL DEFAULT 0 CHECK (fishing_score >= 0),
	unique_species_count INTEGER NOT NULL DEFAULT 0 CHECK (unique_species_count >= 0),
	age_verified BOOLEAN NOT NULL DEFAULT FALSE,
	under_13_blocked BOOLEAN NOT NULL DEFAULT FALSE,
	unlocked_biomes_json JSONB NOT NULL DEFAULT '["biome_pond"]'::jsonb,
	created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
	updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_player_profile_friend_code ON public.player_profile (friend_code);
CREATE INDEX IF NOT EXISTS idx_player_profile_level ON public.player_profile (level DESC);
CREATE INDEX IF NOT EXISTS idx_player_profile_fishing_score ON public.player_profile (fishing_score DESC);

CREATE TABLE IF NOT EXISTS public.player_settings (
	player_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
	music_vol REAL NOT NULL DEFAULT 0.7,
	sfx_vol REAL NOT NULL DEFAULT 0.85,
	haptics_enabled BOOLEAN NOT NULL DEFAULT TRUE,
	language TEXT NOT NULL DEFAULT 'en',
	tutorial_completed BOOLEAN NOT NULL DEFAULT FALSE,
	starter_selected BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE TABLE IF NOT EXISTS public.inventory (
	id TEXT PRIMARY KEY,
	player_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
	species_id TEXT NOT NULL,
	size TEXT NOT NULL CHECK (size IN ('small', 'medium', 'large')),
	count INTEGER NOT NULL DEFAULT 0 CHECK (count >= 0),
	is_favorite BOOLEAN NOT NULL DEFAULT FALSE,
	is_tradeable BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE INDEX IF NOT EXISTS idx_inventory_player_species ON public.inventory (player_id, species_id, size, is_tradeable);

CREATE TABLE IF NOT EXISTS public.fishdex_entry (
	player_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
	species_id TEXT NOT NULL,
	first_caught_at TEXT NOT NULL DEFAULT '',
	total_caught INTEGER NOT NULL DEFAULT 0 CHECK (total_caught >= 0),
	best_size TEXT NOT NULL DEFAULT 'small' CHECK (best_size IN ('small', 'medium', 'large')),
	sizes_caught JSONB NOT NULL DEFAULT '[]'::jsonb,
	PRIMARY KEY (player_id, species_id)
);

CREATE TABLE IF NOT EXISTS public.owned_item (
	player_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
	item_type TEXT NOT NULL,
	item_id TEXT NOT NULL,
	quantity INTEGER NOT NULL DEFAULT 0 CHECK (quantity >= 0),
	acquired_from TEXT NOT NULL DEFAULT 'market',
	PRIMARY KEY (player_id, item_type, item_id)
);

CREATE TABLE IF NOT EXISTS public.equipped_loadout (
	player_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
	biome_id TEXT NOT NULL DEFAULT 'biome_pond',
	pole_id TEXT NOT NULL DEFAULT 'pole_wooden',
	bait_id TEXT NOT NULL DEFAULT '',
	bobber_id TEXT NOT NULL DEFAULT 'bobber_cork',
	animal_id TEXT NOT NULL DEFAULT 'animal_cat',
	hat_id TEXT NOT NULL DEFAULT '',
	outfit_id TEXT NOT NULL DEFAULT '',
	accessory_id TEXT NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS public.achievement_progress (
	player_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
	achievement_id TEXT NOT NULL,
	unlocked BOOLEAN NOT NULL DEFAULT FALSE,
	unlocked_at TEXT NOT NULL DEFAULT '',
	progress INTEGER NOT NULL DEFAULT 0,
	PRIMARY KEY (player_id, achievement_id)
);

CREATE TABLE IF NOT EXISTS public.world_state (
	player_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
	day INTEGER NOT NULL DEFAULT 1,
	season TEXT NOT NULL DEFAULT 'spring',
	season_index INTEGER NOT NULL DEFAULT 0,
	hour INTEGER NOT NULL DEFAULT 7,
	minute REAL NOT NULL DEFAULT 0.0,
	weather TEXT NOT NULL DEFAULT 'sunny',
	hours_since_weather_change INTEGER NOT NULL DEFAULT 0
);

-- ---------------------------------------------------------------------------
-- Phase 2 Community Tables (FR-COM-001..006)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.friendships (
	user_a UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
	user_b UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
	relationship_xp INTEGER NOT NULL DEFAULT 0 CHECK (relationship_xp >= 0),
	relationship_level INTEGER NOT NULL DEFAULT 1 CHECK (relationship_level >= 1),
	created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
	PRIMARY KEY (user_a, user_b),
	CHECK (user_a < user_b)
);

CREATE INDEX IF NOT EXISTS idx_friendships_user_b ON public.friendships (user_b);

CREATE TABLE IF NOT EXISTS public.gifts (
	id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
	sender_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
	receiver_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
	gift_type TEXT NOT NULL CHECK (gift_type IN ('coins', 'bait')),
	gift_item_id TEXT NOT NULL DEFAULT '',
	amount INTEGER NOT NULL CHECK (amount > 0),
	claimed BOOLEAN NOT NULL DEFAULT FALSE,
	sent_date DATE NOT NULL DEFAULT CURRENT_DATE,
	created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_gifts_daily_pair ON public.gifts (sender_id, receiver_id, sent_date);
CREATE INDEX IF NOT EXISTS idx_gifts_receiver_claimed ON public.gifts (receiver_id, claimed);

CREATE TABLE IF NOT EXISTS public.fish_trades (
	id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
	proposer_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
	receiver_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
	offer_species_id TEXT NOT NULL,
	offer_size TEXT NOT NULL CHECK (offer_size IN ('small', 'medium', 'large')),
	request_species_id TEXT NOT NULL,
	request_size TEXT NOT NULL CHECK (request_size IN ('small', 'medium', 'large')),
	status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'completed', 'cancelled', 'rejected')),
	trade_date DATE NOT NULL DEFAULT CURRENT_DATE,
	created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
	completed_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_trades_participants ON public.fish_trades (proposer_id, receiver_id, status);
CREATE INDEX IF NOT EXISTS idx_trades_daily_cap ON public.fish_trades (proposer_id, trade_date, status);

-- ---------------------------------------------------------------------------
-- Leaderboard View (FR-COM-005)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW public.leaderboard_view AS
SELECT
	p.player_id,
	p.display_name,
	p.level,
	p.unique_species_count,
	p.fishing_score,
	ROUND((p.unique_species_count::NUMERIC / 22.0) * 100.0, 1) AS collection_pct
FROM public.player_profile p
WHERE p.under_13_blocked = FALSE;
