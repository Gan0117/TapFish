-- TapFish Schema Migration 002: Phase 1b Onboarding Flags
-- Compatible with both SQLite (Phase 1) and PostgreSQL (Phase 2 Supabase).
-- Forward-only migration tracked in schema_version (NFR-DATA-002, NFR-DATA-003).

ALTER TABLE player_settings ADD COLUMN tutorial_completed INTEGER NOT NULL DEFAULT 0;
ALTER TABLE player_settings ADD COLUMN starter_selected INTEGER NOT NULL DEFAULT 0;
