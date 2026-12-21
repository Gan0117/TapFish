"""Apply TapFish Supabase PostgreSQL migrations from supabase/migrations/ using .env.local.

Reads DIRECT_URL / DATABASE_URL and SUPABASE_ANON_KEY from .env.local without printing secrets.
Also generates gitignored supabase_local_config.json for Godot's SupabaseRepository.
"""

from __future__ import annotations

import glob
import json
import os
import re
import sys

import psycopg


def load_env_file(path: str) -> dict[str, str]:
    env: dict[str, str] = {}
    if not os.path.exists(path):
        raise FileNotFoundError(f"Missing {path}")
    with open(path, "r", encoding="utf-8") as f:
        for raw_line in f:
            line = raw_line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, val = line.split("=", 1)
            val = val.strip()
            if len(val) >= 2 and ((val[0] == '"' and val[-1] == '"') or (val[0] == "'" and val[-1] == "'")):
                val = val[1:-1]
            env[key.strip()] = val
    return env


def derive_supabase_url(env: dict[str, str]) -> str:
    if env.get("SUPABASE_URL"):
        return env["SUPABASE_URL"].rstrip("/")
    for key in ("DIRECT_URL", "DATABASE_URL"):
        raw = env.get(key, "")
        m = re.search(r"db\.([a-z0-9]+)\.supabase\.co", raw)
        if m:
            return f"https://{m.group(1)}.supabase.co"
        m2 = re.search(r"postgres\.([a-z0-9]+):", raw)
        if m2:
            return f"https://{m2.group(1)}.supabase.co"
    return ""


def main() -> int:
    env = load_env_file(".env.local")
    conn = None
    last_err = ""
    for label in ("DIRECT_URL", "DATABASE_URL"):
        dsn = env.get(label, "")
        if not dsn:
            continue
        try:
            conn = psycopg.connect(dsn, connect_timeout=15)
            print(f"Connected to Supabase PostgreSQL via {label}.")
            break
        except Exception as exc:
            last_err = f"{label}: {type(exc).__name__}"
            print(f"Connection via {label} failed ({type(exc).__name__}); trying fallback...")

    if conn is None:
        print(f"ERROR: Could not connect to Supabase PostgreSQL ({last_err}).", file=sys.stderr)
        return 1

    migration_files = sorted(glob.glob(os.path.join("supabase", "migrations", "*.sql")))
    if not migration_files:
        print("ERROR: No SQL files found in supabase/migrations/.", file=sys.stderr)
        conn.close()
        return 1

    try:
        with conn:
            with conn.cursor() as cur:
                for mig_path in migration_files:
                    with open(mig_path, "r", encoding="utf-8") as mf:
                        sql = mf.read()
                    cur.execute(sql)
                    print(f"Applied {mig_path}")

            with conn.cursor() as cur:
                cur.execute(
                    "SELECT table_name FROM information_schema.tables "
                    "WHERE table_schema = 'public' AND table_type = 'BASE TABLE' "
                    "ORDER BY table_name"
                )
                tables = [r[0] for r in cur.fetchall()]
                print(f"Tables ({len(tables)}): {', '.join(tables)}")

                cur.execute(
                    "SELECT table_name FROM information_schema.views "
                    "WHERE table_schema = 'public' ORDER BY table_name"
                )
                views = [r[0] for r in cur.fetchall()]
                print(f"Views ({len(views)}): {', '.join(views)}")

                cur.execute("SELECT COUNT(*) FROM pg_policies WHERE schemaname = 'public'")
                pol_count = cur.fetchone()[0]
                print(f"RLS Policies: {pol_count}")

                cur.execute(
                    "SELECT proname FROM pg_proc p "
                    "JOIN pg_namespace n ON n.oid = p.pronamespace "
                    "WHERE n.nspname = 'public' AND (proname LIKE 'rpc_%' OR proname = '_bump_relationship') "
                    "ORDER BY proname"
                )
                funcs = [r[0] for r in cur.fetchall()]
                print(f"Functions ({len(funcs)}): {', '.join(funcs)}")
    finally:
        conn.close()

    supa_url = derive_supabase_url(env)
    anon_key = env.get("SUPABASE_ANON_KEY", "")
    if supa_url and anon_key:
        with open("supabase_local_config.json", "w", encoding="utf-8") as cf:
            json.dump({"supabase_url": supa_url, "supabase_anon_key": anon_key}, cf, indent=2)
        print("Generated gitignored supabase_local_config.json (URL derived + anon key populated).")
    else:
        print("WARNING: Could not derive SUPABASE_URL or missing SUPABASE_ANON_KEY; supabase_local_config.json not written.")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
