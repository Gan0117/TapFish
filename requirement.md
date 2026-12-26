# TapFish — Mobile Game Requirements Document

| Field | Value |
| :--- | :--- |
| **Project Name** | TapFish |
| **Document Version** | 0.6 (2026-12-27) — top-down (俯视) pixel sandbox redesign & tap-to-catch leisure flow |
| **Genre** | Casual / Leisure One-Tap Fishing & Collection |
| **Target Platforms** | Mobile (iOS & Android) |
| **Engine & Renderer** | Godot 4.6 (`Mobile` renderer) |
| **Screen Orientation** | Portrait (one-handed casual play) |
| **Visual Style** | 2D Top-Down (俯视) Pixel Sandbox Art (Stardew Valley / 2D sandbox style; generated pixel art) |
| **Target Audience** | Broad casual audience — ages 13+, adults, elders, and fishing game fans |
| **Age Rating Target** | Strict 13+ (neutral age gate blocks under-13 entry) — see §10 |
| **Monetization** | Free first (Phase 1); monetization planned for later (Phase 2+) |
| **Local Data Store** | SQLite (Phase 1) |
| **Online Backend** | Supabase (PostgreSQL) (Phase 2) — see §11.4 |

### Legend
- **Priority (MoSCoW):** `M` Must · `S` Should · `C` Could · `W` Won't (this phase)
- **Requirement IDs:** `FR-<AREA>-<NNN>` functional, `NFR-<AREA>-<NNN>` non-functional.

---

## 1. Elevator Pitch & Unique Selling Point

### 1.1 Elevator Pitch
**TapFish** is a relaxing, one-tap 2D top-down (俯视) pixel-sandbox mobile fishing game where players walk onto a cozy wooden pier, charge and cast their line out across the water, tap when a fish bites to reel it straight in, sell catches at the market to upgrade poles and bait, customize their animal avatar, and complete a seasonal fish collection.

### 1.2 Unique Selling Point
- **Simple & Leisurely:** Pure one-tap leisure loop — charge to cast, tap on bite to catch (no stressful fight minigame), no energy/stamina limits.
- **Accessible Yet Engaging:** Easy to pick up for teens, adults, and elders, with tactile cast-power skill expression (greater cast power throws the line further into deeper water and boosts rarity & size).
- **Cozy Pixel Sandbox Appeal:** Top-down pixel-sandbox piers, animated walk-in, throwing, and breathing character motion, rotating in-game seasons, multiple biomes, and a collection book.

---

## 2. Core Loops

### 2.1 Economy & Collection Loop
```
Cast & Catch Fish ──► Sell at Market ──► Earn Coins ──► Buy Better Poles / Bait / Cosmetics
        ▲                                                              │
        └────────── Catch Rarer & Larger Fish / Complete Collection ◄──┘
```

### 2.2 Progression & Social Loop
```
Catch Fish ──► Earn XP & Level Up ──► Higher Rare-Fish Catch Rate (Capped)
                                              │
                                              ▼
                       (Phase 2) Trade Fish with Friends & Climb Rankings
```

---

## 3. Release Phasing & Scope

| Phase | Scope | Persistence & Online |
| :--- | :--- | :--- |
| **Phase 1a — Vertical Slice** | Prove the core fun: 1 biome, a small fish set (count TBD, guideline 10–15 species), a few pole tiers (guideline 3), basic bait, damped casting + tap-to-catch, catch roll, size, XP/leveling, market (sell/buy), basic collection book, local save. | Offline, SQLite. |
| **Phase 1b — Content Complete (MVP launch)** | Multiple biomes, full in-game seasons/time-of-day/weather, full bait/bobber/tackle, full collection book & achievements, animal avatar & dress customization, age gate, onboarding/tutorial, settings. | Offline, SQLite. Free, no monetization. |
| **Phase 2 — Online & Community** | Accounts, cloud save, friends, relationship level, gifts, user-to-user fish trading, global & friends rankings, monetization (age-aware ads). | Supabase (PostgreSQL), server-authoritative for trades & rankings. |

---

## 4. Glossary

| Term | Definition |
| :--- | :--- |
| **Casting Meter** | Vertical damped charge bar beside the character (tap-and-hold to charge, release to cast; damping reduced 50% for smooth responsive feel). Includes a gold sweet spot. |
| **Cast Quality** | Score (0–100%) derived from where the Casting Meter was released. Controls cast distance (line reaches further with greater power) and boosts both fish **rarity** and **size**. |
| **Tap-to-Catch** | Leisure hooking mechanic: tapping during the Bite reaction window immediately reels in and catches the fish (no fight bar minigame). |
| **Rarity** | Fixed attribute of a fish **species**: Common, Rare, or Legendary. |
| **Size** | Rolled per catch: Small, Medium, Large. Size **is** the quality tier — larger = better quality = higher value. |
| **Biome** | A fishing location with its own species pool. |
| **In-Game Hour / Day** | 1 real-world minute of active play = 1 in-game hour; 1 in-game day = 24 real minutes. |
| **Badge (徽章)** | Achievement-exclusive reward item. Cannot be bought in the market. |
| **Favorite** | Player-applied lock on a fish entry that protects it from Sell All. |

---

## 5. Core Fishing System

### 5.1 Controls & Feel
| ID | Requirement | Pri |
| :--- | :--- | :---: |
| FR-FISH-001 | All core fishing actions use a single tap or tap-and-hold gesture, optimized for thumb play in portrait mode. | M |
| FR-FISH-002 | No energy or stamina limits; players can fish without restriction. | M |

### 5.2 Fishing State Machine (Top-Down Leisure Flow)

```mermaid
stateDiagram-v2
    [*] --> WalkingIn
    WalkingIn --> Idle: Arrives at pier edge
    Idle --> Charging: Tap and hold
    Charging --> Casting: Release (cast power & distance)
    Casting --> Waiting: Throw arc & bobber splash
    Waiting --> Bite: Fish bites
    Bite --> Result: Single tap within reaction window (instant catch!)
    Bite --> Idle: Window missed (fish gets away, bait kept)
    Result --> Idle: Dismiss
    Idle --> WalkingIn: Biome changed
```

| ID | Requirement | Pri |
| :--- | :--- | :---: |
| FR-FISH-009 | **Top-Down (俯视) Pixel Sandbox View:** Wooden pier extends from bottom-center into open water; animal character stands at pier edge facing upward toward the water; minimal top bar shows Level, Biome dropdown (`Lake v`), and `[≡]` menu button. | M |
| FR-FISH-010 | **Walking-In Animation:** On game start or biome change, the character walks upward along the wooden pier into fishing position before entering Idle. | M |
| FR-FISH-011 | **Charging & Casting Animation:** Holding charges a vertical damped Casting Meter to the right of the character (50% reduced damping for crisp control). Releasing plays a throwing animation and launches the bobber along an arc; **greater cast power throws the bobber and fishing line visibly further from the character**. | M |
| FR-FISH-012 | **Waiting & Breathing Animation:** While waiting for a bite, the bobber floats with ripples and the character plays a cozy rhythmic breathing animation; wait duration varies by biome, pole, and bait. | M |
| FR-FISH-013 | **Bite & Tap-to-Catch:** A clear visual (`!` / bobber splash), audio cue, and optional haptic signal a bite. A **single tap** within the reaction window immediately reels in and catches the fish (no fighting bar minigame). Missing the window lets the fish swim away (bait is kept). | M |
| FR-FISH-014 | **Result:** Shows fish sprite, name, rarity, size, coin value, XP gained, and a `NEW!` / `NEW RECORD!` badge where applicable. | M |
| FR-FISH-015 | Cast meter damping physics run deterministically inside `_physics_process(delta)` so feel is identical on 60 Hz and 120 Hz devices. | M |
| FR-FISH-016 | If the app is interrupted (backgrounded / phone call) during Charging, Waiting, or Bite, timers pause and resume cleanly on return. | S |

**Acceptance criteria (examples)**
- *Given* the game starts or the player switches biomes, *then* the character walks up the top-down wooden pier to the edge before fishing input begins.
- *Given* the player releases the Casting Meter at higher power vs. lower power, *then* the bobber and fishing line land visibly further away from the character.
- *Given* a Bite occurs, *when* the player taps within the reaction window, *then* the fish is immediately caught without a fighting minigame; *when* no tap is registered in time, *then* the fish swims away and bait is kept.

### 5.3 Catch Resolution Algorithm

The species and size are resolved **when the bite occurs**:

```mermaid
flowchart TD
    A["1. Build eligible pool: biome + season + time of day + weather"] --> B["2. Roll rarity: baseline 85/10/5 + modifiers (pole, bait, player level, Cast Quality), clamped to caps"]
    B --> C{"Pool has species of rolled rarity?"}
    C -- No --> D["Fall back to next lower rarity"]
    D --> C
    C -- Yes --> E["3. Pick species (weighted within rarity)"]
    E --> F["4. Roll size: luck + Cast Quality"]
```

| ID | Requirement | Pri |
| :--- | :--- | :---: |
| FR-CATCH-001 | **Rarity baseline:** Common 85% / Rare 10% / Legendary 5%. This is the **starting baseline** before modifiers. | M |
| FR-CATCH-002 | **Rarity modifiers:** better **poles**, **bait**, higher **player level**, and higher **Cast Quality** increase the chance of rarer species. Each tier has a configurable **maximum cap**. | M |
| FR-CATCH-003 | **Eligibility filter:** species are only eligible if they match the current biome, season, time of day, and weather. | M |
| FR-CATCH-004 | **Fallback:** if no eligible species exists for the rolled rarity, fall back to the next lower rarity. | M |
| FR-CATCH-005 | **Size roll:** size (Small / Medium / Large) is determined by **luck (RNG)** and **Cast Quality** — a better cast increases the chance of a larger fish. | M |
| FR-CATCH-006 | **Bite comfort:** effective bite reaction window and bite wait speed scale favorably with the equipped pole (and bait/bobber). | M |
| FR-CATCH-007 | All catch math lives in a pure, unit-testable module with an injectable RNG seed (see §11). | M |

### 5.4 Fishing Biomes
| ID | Requirement | Pri |
| :--- | :--- | :---: |
| FR-BIOME-001 | Multiple distinct pixel-art biomes, each with its own backdrop, ambience, and species pool. Phase 1a ships 1 biome. | M |
| FR-BIOME-002 | Biome unlock conditions (level / coins / collection milestone). | S |

### 5.5 Bait, Bobber & Tackle
| ID | Requirement | Pri |
| :--- | :--- | :---: |
| FR-BAIT-001 | **Bait (consumable):** bought in the market; increases the chance of rarer species and/or shortens bite time. | M |
| FR-BAIT-002 | **Bobber / Tackle (equippable):** optional attachments with light utility effects. | S |
| FR-BAIT-003 | A successful catch consumes 1 bait. If the player misses the bite window, the bait is **kept**. | M |

### 5.6 In-Game Time, Seasons & Weather
| ID | Requirement | Pri |
| :--- | :--- | :---: |
| FR-TIME-001 | In-game time is **fully separate** from real-world time. **1 real-world minute = 1 in-game hour** (1 in-game day = 24 real minutes). | M |
| FR-TIME-002 | In-game time advances **only while the game is actively running**; it does not advance while the app is closed or backgrounded. The real-world clock is used **only** for the daily bonus-price fish (FR-MKT-003). | M |
| FR-TIME-003 | 4 seasons (Spring, Summer, Autumn, Winter) rotate after a configurable number of in-game days per season. | M |
| FR-TIME-004 | Time-of-day periods (e.g., Morning / Day / Evening / Night) with pixel-art lighting shifts. | M |
| FR-TIME-005 | Weather states with particle effects; weather change frequency configurable. | M |
| FR-TIME-006 | Some species only appear in specific seasons, times of day, and/or weather. | M |
| FR-TIME-007 | **Bumper Harvest Hour:** Occurs once per 7-day in-game week for **12 in-game hours (half day = 12 real minutes)**, shifting baseline rarity chances from 85/10/5 to **75% Common / 15% Rare / 10% Legendary** (gear/level/cast modifiers stack on top up to existing caps), accompanied by hyper upbeat chiptune BGM and a golden HUD indicator. | M |

> [!NOTE]
> Because the in-game clock only advances during play, clock manipulation cannot affect seasons, time, or weather. The daily bonus fish uses the device clock in Phase 1 (low-impact if manipulated offline) and switches to server time in Phase 2.

---

## 6. Fish Taxonomy, Collection & Achievements

### 6.1 Rarity (Species Attribute)

| Rarity | Baseline Chance | Value & Celebration |
| :--- | :---: | :--- |
| **Common** | 85% | Standard coin & XP value. |
| **Rare** | 10% | Higher coin & XP value. |
| **Legendary** | 5% | Highest coin & XP value; special golden catch celebration. |

### 6.2 Size = Quality (Per Catch)

| Size | Quality | Value |
| :--- | :--- | :--- |
| **Small** | Base | ×1 (baseline) |
| **Medium** | Better | Higher multiplier |
| **Large** | Best (trophy) | Highest multiplier |

### 6.3 Collection Book (Fishdex)
| ID | Requirement | Pri |
| :--- | :--- | :---: |
| FR-DEX-001 | Filterable by season, biome, and rarity. | M |
| FR-DEX-002 | Undiscovered species shown as silhouettes with habitat/season/time hints. | M |
| FR-DEX-003 | Discovered entries show sprite, description, rarity, sizes caught (S/M/L checkmarks), total caught, and best record. | M |

### 6.4 Achievements
| ID | Requirement | Pri |
| :--- | :--- | :---: |
| FR-ACH-001 | Milestones: N unique species, complete a season/biome, first Rare/Legendary, all 3 sizes of a species, total catches. | M |
| FR-ACH-002 | Rewards: coins and **badges (徽章)**: achievement-exclusive titles, cosmetics, and animal species. | M |
| FR-ACH-003 | Items earned from achievements are **exclusive** and **cannot be bought** in the market. Market items and achievement items are separate sets. | M |

---

## 7. Avatar Customization

| ID | Requirement | Pri |
| :--- | :--- | :---: |
| FR-AVA-001 | Player is a 2D pixel-art animal character visible at the fishing spot. | M |
| FR-AVA-002 | New players choose a starter species (e.g., Cat, Dog, Bear, Frog, Fox). | M |
| FR-AVA-003 | More species unlock via market (coins) or achievements (exclusive, not purchasable). | M |
| FR-AVA-004 | Modular sprite layers: hats, outfits, accessories, compatible across all species. | M |

---

## 8. Leveling, Gear & Market

### 8.1 Leveling
| ID | Requirement | Pri |
| :--- | :--- | :---: |
| FR-LVL-001 | XP per catch scales with rarity and size. | M |
| FR-LVL-002 | Each level adds a rarity bonus, contributing to FR-CATCH-002, subject to the cap. | M |

### 8.2 Poles
| ID | Requirement | Pri |
| :--- | :--- | :---: |
| FR-POLE-001 | Starter pole provided; upgraded poles purchased in the market. | M |
| FR-POLE-002 | Pole stats: **Rarity Luck**, **Bite Window Bonus** (more generous tap window), and **Bite Speed** (shorter wait times). | M |

### 8.3 Market & Inventory
| ID | Requirement | Pri |
| :--- | :--- | :---: |
| FR-MKT-001 | Unlimited inventory. | M |
| FR-MKT-002 | Fixed base price per species × rarity × size multiplier. | M |
| FR-MKT-003 | Daily bonus-price fish with a bonus multiplier, rotating every **real-world day** (local midnight; server time in Phase 2). | M |
| FR-MKT-004 | Sell single / Sell all. | M |
| FR-MKT-005 | Players can mark fish as **Favorite**; favorited fish are excluded from Sell All and require confirmation to sell individually. | M |
| FR-MKT-006 | Buy poles, bait, bobber/tackle, animal species, and cosmetics (excluding achievement-exclusive items). | M |

> [!TIP]
> **Economy sinks:** with unlimited inventory and fixed prices, coins accumulate quickly. Consumable bait, cosmetics, species unlocks, and biome unlock fees act as long-term coin sinks. Model coin flow in a spreadsheet before tuning.

---

## 9. Community System (Phase 2)

| ID | Requirement | Pri |
| :--- | :--- | :---: |
| FR-COM-001 | Friends list (add by friend code / username). | C |
| FR-COM-002 | Relationship Level increases via gifts and trades. | C |
| FR-COM-003 | Daily gifts to friends. | C |
| FR-COM-004 | **User-to-user fish trading** with two-step confirmation; executed atomically on the server. | S |
| FR-COM-005 | Global & Friends leaderboards (level, collection %, fishing score). | C |
| FR-COM-006 | Anti-abuse limits for trades (e.g., daily cap). | C |

---

## 10. Age Gate, Compliance & Monetization

| ID | Requirement | Pri |
| :--- | :--- | :---: |
| FR-AGE-001 | On first launch, show a **neutral age gate** (year of birth; no pre-filled or leading default). | M (1b) |
| FR-AGE-002 | **Strict 13+ Entry:** Players **under 13** are **not allowed to enter the game** (blocked with a polite age-restriction notice and persisted lock). | M (1b) |
| FR-AGE-003 | Players **13+**: allowed to play; standard ads/monetization in Phase 2 with consent prompts where required (GDPR / ATT on iOS). | M (Phase 2 ads) |
| FR-AGE-004 | Store listing targets 13+ / general teen-and-up audience (not the Kids category). | M |
| FR-AGE-005 | Phase 2 includes an `AdService` interface + mock provider ready for AdMob rewarded/banner ad unit IDs, gated behind verified 13+ status. | S (P2) |

> [!IMPORTANT]
> A strict neutral age gate blocking under-13 users prevents COPPA child-directed data collection while keeping the app eligible for standard monetization in Phase 2. Final store ratings come from the IARC (Google) and Apple questionnaires.

---

## 11. Technical Architecture

### 11.1 Module Overview (Godot 4.6)

```mermaid
flowchart TD
    UI["UI Scenes (Home, Fishing, Market, Fishdex, Wardrobe, Settings)"] --> Bus["EventBus (signals)"]
    Fishing["FishingMinigame (state machine)"] --> Resolver["CatchResolver (pure logic, seeded RNG)"]
    Resolver --> DB["ContentDB (Resources: Fish, Biome, Pole, Bait, Cosmetic, Achievement)"]
    Resolver --> Clock["WorldClock (in-game time, season, weather)"]
    Bus --> State["PlayerState (inventory, coins, XP, unlocks)"]
    State --> Economy["EconomyService"]
    State --> Ach["AchievementService"]
    State --> Repo["Repository interface"]
    Repo --> Local["SQLiteRepository (Phase 1)"]
    Repo -. "Phase 2" .-> Remote["SupabaseRepository (Phase 2)"]
```

| ID | Requirement | Pri |
| :--- | :--- | :---: |
| NFR-ARCH-001 | Game rules (catch roll, economy, XP) are pure logic separated from scenes, unit-testable with a seeded RNG, and able to run balance simulations. | M |
| NFR-ARCH-002 | All content and save data reference **stable string IDs** (e.g., `fish_carp`), never file paths or indexes. | M |
| NFR-ARCH-003 | Content definitions (species, biomes, poles, bait, cosmetics, achievements) are data-driven (Godot `Resource` / JSON). | M |
| NFR-ARCH-004 | Persistence goes through a **Repository interface** so SQLite (Phase 1) can be swapped or synced with Supabase (Phase 2) without touching gameplay code. | M |

### 11.2 Local Storage — SQLite (Phase 1)
| ID | Requirement | Pri |
| :--- | :--- | :---: |
| NFR-DATA-001 | Use SQLite through the `godot-sqlite` GDExtension (supports Android & iOS). | M |
| NFR-DATA-002 | Schema versioned with forward migrations (`schema_version` table). | M |
| NFR-DATA-003 | The local schema mirrors the planned PostgreSQL schema (same table/column names and ID types) to simplify Phase 2 migration. | M |
| NFR-DATA-004 | Writes use transactions so a crash cannot corrupt saves. | M |

**Initial tables (draft):** `player_profile`, `player_settings`, `inventory` (`species_id`, `size`, `count`, `is_favorite`, `is_tradeable`), `fishdex_entry` (`species_id`, `first_caught_at`, `total_caught`, `best_size`, `sizes_caught`), `owned_item` (poles, bait, cosmetics, species), `equipped_loadout`, `achievement_progress`, `world_state` (in-game clock, season, weather), `schema_version`.

### 11.3 Display
| ID | Requirement | Pri |
| :--- | :--- | :---: |
| NFR-DISP-001 | Portrait base resolution locked at **360×640**, nearest-neighbor (`Nearest`) filtering, `viewport` stretch mode with `expand` aspect, and mobile safe-area handling. | M |

### 11.4 Phase 2 Backend — Supabase (Decision)

**Decision: Supabase (PostgreSQL).**

| Criterion | Supabase | Firebase (Firestore) |
| :--- | :--- | :--- |
| Relational DB (owner requirement) | ✅ PostgreSQL | ❌ NoSQL document store |
| Easy migration from SQLite | ✅ Same relational model & SQL | ⚠️ Requires remodeling into documents |
| Atomic fish trades | ✅ Postgres transactions via RPC functions | ⚠️ Possible via transactions/Cloud Functions, more work |
| Leaderboards | ✅ SQL views / indexed queries | ⚠️ Needs denormalized aggregation |
| Per-user security | ✅ Row Level Security | ✅ Security Rules |
| Godot integration | ⚠️ Community addon or REST via `HTTPRequest` | ⚠️ Community addon or REST |

| ID | Requirement | Pri |
| :--- | :--- | :---: |
| NFR-ONL-001 | Trades and leaderboard scores are **server-authoritative** (Postgres RPC functions + Row Level Security). | M (P2) |
| NFR-ONL-002 | Phase 1 local progress (level, coins, collection, items) carries over to the account. **Only fish caught after creating an account** are tradeable; offline-earned fish are marked non-tradeable. | M (P2) |

### 11.5 Platform & Build
| ID | Requirement | Pri |
| :--- | :--- | :---: |
| NFR-PLAT-001 | iOS and Android; iOS export requires macOS + Xcode + an Apple Developer account. | M |
| NFR-PERF-001 | Target **30 FPS** stable on mid-range devices. | M |
| NFR-PERF-002 | Cold start under 3 seconds. | S |

---

## 12. Art, Audio & UX

| ID | Requirement | Pri |
| :--- | :--- | :---: |
| FR-UX-001 | 2D pixel art inspired by Stardew Valley; initial assets are generated. | M |
| FR-UX-002 | Main touch zone and navigation in the lower half of the screen for one-handed use. | M |
| FR-UX-003 | Large touch targets, high-contrast UI, legible fonts for all ages. | M |
| FR-UX-004 | Onboarding/tutorial covering damped casting, waiting for a bite, and tap-to-catch. | M (1b) |
| FR-UX-005 | Settings: music/SFX volume, haptics toggle, language. | M (1b) |
| FR-UX-006 | Cozy chiptune/lo-fi BGM and ambience. | S |

### 12.1 Success Metrics
D1 / D7 / D30 retention, average session length, sessions per day, % of players completing the first season's collection, and time to first pole upgrade.

---

## 13. Open Items & Configurable Parameters

### 13.1 Open Decisions (need owner input)
| # | Question | Resolution |
| :--- | :--- | :--- |
| Q1 | Does Cast Quality affect rarity, size, or both? | **Both** (FR-CATCH-002, FR-CATCH-005) |
| Q2 | Daily bonus fish cadence? | **Every real-world day** (FR-MKT-003) |
| Q3 | Bait when the fish gets away? | **Consumed on catch; kept on missed bite (v0.6 tap-to-catch)** (FR-BAIT-003) |
| Q4 | Which fish are tradeable in Phase 2? | **Only fish caught after creating an account** (NFR-ONL-002) |
| Q5 | Achievement vs. market items? | **Achievement items are exclusive badges (徽章), never buyable** (FR-ACH-003) |
| Q6 | Confirm items added during documentation | **All confirmed:** 30 FPS target, Favorite fish, pause on interruption, biome unlock conditions, friend code / username, trade daily cap, under-13 community restrictions, cold start < 3 s, haptics toggle, chiptune/lo-fi BGM, success metrics. |

### 13.2 Tuning Parameters (set during playtesting)
| Parameter | Description |
| :--- | :--- |
| Max player level & XP curve | Level cap and XP per level. |
| Rarity caps | Maximum Rare/Legendary chance after all modifiers. |
| Modifier values | Rarity bonus per level, per pole tier, per bait type, and per Cast Quality. |
| Size roll weights | How luck and Cast Quality map to Small/Medium/Large. |
| Cast & bite comfort | Cast damping (`2.10`), distance range (`65..224 px`), walk-in/throw durations, bite window bonus per pole/bait/bobber. |
| Season length | In-game days per season. |
| Weather cadence | How often weather changes. |
| Content counts | Biomes, species, pole tiers, starter/unlockable animals, cosmetics (Phase 1a vs. 1b). |
| Price tables | Base prices, size multipliers, daily bonus multiplier. |
