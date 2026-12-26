<p align="center">
  <img src="assets/store/feature_graphic_1024x500.png" alt="TapFish Banner" width="720" />
</p>

<h1 align="center">TapFish</h1>

<p align="center">
  <strong>Cast · Relax · Collect</strong><br/>
  A cozy, one-tap 2D top-down pixel-sandbox mobile &amp; web fishing game built with <strong>Godot 4.6</strong>.
</p>

<p align="center">
  <a href="https://gan0117.itch.io/tapfish"><strong>🎮 Play Now on itch.io</strong></a> ·
  <a href="https://tapfish-docs.vercel.app/">Support</a> ·
  <a href="https://tapfish-docs.vercel.app/privacy.html">Privacy Policy</a>
</p>

---

## Play Online

- **Live Web Build (Free, Desktop & Mobile Browser):** https://gan0117.itch.io/tapfish

---

## Features

- **Relaxed One-Tap Leisure Loop:** Press and hold anywhere on the water or wooden pier to charge the damped casting meter, release to cast further for rarer &amp; bigger fish, and tap once when `!` appears to catch — no stressful fight bar and no energy/stamina limits.
- **Top-Down Pixel-Sandbox World:** Centered wooden pier over open water across **3 unlockable biomes** (*Whispering Pond*, *Mossbrook River*, *Coral Cove*) with animated walk-in, casting throw, waiting breathing, caught fish-leap, weather particles, and day/night lighting.
- **Collection &amp; Seasons (Fishdex):** **22 fish species** across **Common (85%) / Rare (10%) / Legendary (5%)** rarities and **Small / Medium / Large** sizes, cycling through **4 in-game seasons** (`1 real minute = 1 in-game hour`, active-only clock).
- **Weekly Bumper Harvest Hour:** Runs for 12 minutes once per 7-day in-game week, boosting baseline rarity rates to **75% Common / 15% Rare / 10% Legendary** with a **140 BPM** upbeat chiptune festival track and golden countdown badge.
- **Avatar Wardrobe &amp; Exclusive Badges (徽章):** Choose from 5 starter animal anglers (plus unlockables) with modular back-facing &amp; front-facing hats, outfits, and accessories. Achievement rewards are exclusive badges that cannot be bought.
- **Market &amp; Progression:** Fixed rarity/size pricing, a rotating real-world **2× Daily Bonus Fish**, Favorite sell protection, progressive poles, consumable bait, and bobbers.
- **Phase 2 Community Ready:** Friends, relationship levels, daily gifts, tradeable-only atomic fish trading, Global &amp; Friends leaderboards, strict 13+ neutral age gate, and in-app account deletion backed by **Supabase (PostgreSQL + RLS + RPCs)** with a built-in offline mock mode.

---

## Tech Stack

| Layer | Technology |
| :--- | :--- |
| **Engine** | Godot 4.6 (`Mobile` / WebGL2 `gl_compatibility`, GDScript) |
| **Resolution** | `360×640` portrait pixel art (`Nearest` filtering, `viewport`/`expand`) |
| **Local Persistence** | SQLite (`godot-sqlite` v4.8, forward migrations `v1–v3`) + browser IndexedDB JSON fallback |
| **Online Backend (Phase 2)** | Supabase PostgreSQL (RLS policies, atomic `SECURITY DEFINER` RPCs, Auth) |
| **Assets &amp; Audio** | Procedural Python/Pillow pixel-art &amp; 16-bit PCM WAV chiptune generators (`tools/`) |
| **QA &amp; Verification** | Headless Godot test suite (`tests/run_tests.gd` — **737 passing assertions** incl. 100k &amp; 50k seeded Monte Carlo balance simulations) |

---

## Running Locally

### Open &amp; Play in Godot 4.6
1. Open `project.godot` in **Godot 4.6.2+** and press **F5**, or run from PowerShell:
   ```powershell
   & "C:\Users\ganru\Documents\Godot\Godot_v4.6.2-stable_win64.exe" --path "."
   ```

### Run the Automated Test Suite (737 Assertions)
```powershell
& "C:\Users\ganru\Documents\Godot\Godot_v4.6.2-stable_win64_console.exe" --headless --path "." --script res://tests/run_tests.gd
```

### Build &amp; Package for itch.io (Web HTML5)
1. In Godot Editor, install **4.6.2.stable** export templates (**Editor → Manage Export Templates**).
2. Run:
   ```powershell
   .\tools\export_itch.ps1
   ```
   This outputs `build/TapFish-itch-web.zip` ready to upload to itch.io.

### Optional: Supabase Database Setup
See [supabase/README.md](supabase/README.md) and [tools/migrate_supabase.py](tools/migrate_supabase.py) to apply `supabase/migrations/001`–`003` to your own Supabase project.

---

## Project Structure

```text
TapFish/
├── project.godot
├── export_presets.cfg        # Android AAB, iOS, and Web (itch.io HTML5) presets
├── requirement.md            # Full product & architecture specification (v0.6)
├── AGENTS.md                 # Multi-agent engineering workflow & coding standards
├── assets/                   # Pixel-art biomes, fish, modular avatars, store icons, WAV audio
├── data/                     # Data-driven JSON (fish, biomes, poles, bait, cosmetics, tuning)
├── docs/                     # Privacy Policy & Support pages (deployed on Vercel)
├── src/
│   ├── autoload/             # EventBus, AppContainer
│   ├── core/                 # Pure GDScript game logic (CatchResolver, WorldClock, EconomyService, etc.)
│   ├── online/               # OnlineService, MockOnlineService, SupabaseOnlineService, AdService
│   ├── persistence/          # Repository interface, SQLiteRepository + migrations, SupabaseRepository
│   └── scenes/               # Portrait Godot scenes (Main, Fishing, Market, Fishdex, Wardrobe, Community, Settings)
├── supabase/                 # PostgreSQL schema, RLS policies, and atomic RPC migrations
├── tests/                    # Headless automated QA & Monte Carlo balance suite
└── tools/                    # Pixel-art/audio generators, Supabase migrator, itch.io packager
```

---

## License &amp; Contact

For questions, feedback, or support, visit https://tapfish-docs.vercel.app/ or reach out via the support email listed on the privacy page.
