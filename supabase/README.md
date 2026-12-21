# TapFish — Supabase (PostgreSQL) Backend Setup

This directory contains the Phase 2 online PostgreSQL schema, Row Level Security (RLS) policies, and server-authoritative RPC functions for **TapFish**.

## 1. Apply Migrations

1. Create a Supabase project at [https://supabase.com](https://supabase.com).
2. In the **SQL Editor** (or via Supabase CLI `supabase db push`), apply migrations in order:
   - `migrations/001_tapfish_schema.sql`
   - `migrations/002_rls_and_rpcs.sql`

## 2. Configure the Godot Client (No Secrets in Git!)

By default, TapFish runs in **Local Mock Online Mode** (`MockOnlineService`) so Community features, gifts, trading, and leaderboards work offline without a live project.

To connect a real Supabase project locally, create a gitignored file named `supabase_local_config.json` in `user://` (recommended) or the project root (ensure it stays in `.gitignore`):

```json
{
	"supabase_url": "https://YOUR_PROJECT_REF.supabase.co",
	"anon_key": "YOUR_SUPABASE_PUBLISHABLE_ANON_KEY"
}
```

> **Security Warning:** Never commit `supabase_local_config.json`, `service_role` keys, or private credentials to the repository or mobile client builds. Only the public `anon` key should ever be used on the client; all sensitive mutations (trades, gifts, rankings) are enforced server-side via RLS and `SECURITY DEFINER` RPC functions.

## 3. Compliance & Tradeability Guarantees

- **Strict 13+ Gate (`FR-AGE-002`):** Blocked accounts (`under_13_blocked = TRUE`) are excluded from `leaderboard_view` and friend search.
- **Offline vs. Online Fish (`NFR-ONL-002`):** Only catches with `is_tradeable = TRUE` (caught after linking an account) are accepted by `rpc_propose_trade` and `rpc_accept_trade`.
- **Daily Trade Cap (`FR-COM-006`):** Enforced server-side at 5 trades per UTC day.
