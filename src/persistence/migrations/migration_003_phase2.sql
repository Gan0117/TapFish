-- TapFish Schema Migration 003: Phase 2 Online Account Columns
-- Compatible with both SQLite (Phase 1) and PostgreSQL (Phase 2 Supabase).
-- Forward-only migration tracked in schema_version (NFR-DATA-002, NFR-DATA-003).

ALTER TABLE player_profile ADD COLUMN account_linked INTEGER NOT NULL DEFAULT 0;
ALTER TABLE player_profile ADD COLUMN account_id TEXT NOT NULL DEFAULT '';
ALTER TABLE player_profile ADD COLUMN friend_code TEXT NOT NULL DEFAULT '';
