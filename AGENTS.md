# AGENTS.md — TapFish Multi-Agent Development Guide & Standards

This document defines the multi-agent team structure, model assignments, workflow protocol, and engineering standards for **TapFish**. Every agent and subagent working in this repository must follow these rules.

**Single Source of Truth for Product Scope:** [requirement.md](requirement.md)

---

## 1. Project Snapshot

| Field | Standard |
| :--- | :--- |
| **Project** | TapFish — 2D pixel-art portrait mobile fishing game (iOS & Android) |
| **Engine** | Godot 4.6 (`Mobile` renderer, GDScript) |
| **Visual Style** | 2D Pixel Art (Stardew Valley / 2D sandbox style; generated pixel art initially) |
| **Persistence** | Phase 1: SQLite (`godot-sqlite`) · Phase 2: Supabase (PostgreSQL) |
| **Phasing** | **Phase 1a** (Vertical Slice) → **Phase 1b** (Content Complete MVP) → **Phase 2** (Online, Community & Monetization) |
| **Performance Target** | Stable **30 FPS** on mid-range mobile devices; cold start **< 3 seconds** |

---

## 2. Agent Team & Model Allocation

This project is developed collaboratively by a coordinator agent and specialist subagents.

### 2.1 Coordinator
| Role | Model | Responsibilities |
| :--- | :--- | :--- |
| **Project Manager (PM)** | **Gemini Neon (Medium)** | Breaks down `requirement.md` into scoped tasks (`FR-*` / `NFR-*`), assigns work to subagents, reviews diffs and deliverables, gives refinement suggestions, enforces architecture and phase boundaries, and escalates unresolved product decisions to the human owner. |

### 2.2 Specialist Subagents
All execution subagents run on **Gemini Helium (High)**:

| Role | Model | Primary Ownership |
| :--- | :--- | :--- |
| **Frontend Developer** | **Gemini Helium (High)** | Godot scenes, UI views (Home, Fishing, Market, Fishdex, Wardrobe, Settings), portrait one-handed touch input, fishing bar visual/physics presentation, pixel-art animation, audio/haptics wiring, and `EventBus` UI bindings. |
| **Backend Developer** | **Gemini Helium (High)** | Pure game logic (`CatchResolver`, `EconomyService`, `WorldClock`, `AchievementService`, `PlayerState`), data-driven `ContentDB` (Resources/JSON), `Repository` interface, SQLite (`godot-sqlite`) schema & migrations (Phase 1), and Supabase PostgreSQL RPC/RLS integration (Phase 2). |
| **UI/UX Designer** | **Gemini Helium (High)** | Portrait ergonomic layouts (lower-half thumb zone), pixel-art style guide & palette consistency, modular animal avatar/cosmetic sprite layer specs, accessibility for ages 7+ to elders (large touch targets, high contrast, legible fonts), FTUE/onboarding flows, and generated pixel-art asset briefs. |
| **Tester (QA Engineer)** | **Gemini Helium (High)** | Unit & integration tests (GUT / gdUnit4), seeded RNG balance simulations (e.g., 100k-catch rarity/size distribution checks), fishing state-machine edge cases (pause/resume on interruption, bait loss on escape vs. kept on missed bite, Favorite lock), SQLite transaction/migration tests, and 30 FPS / portrait layout verification. |
| **Business Analyst (BA)** | **Gemini Helium (High)** | Verifies builds against `requirement.md` IDs and acceptance criteria, playtests the game loop for fun, pacing, and economy balance (coin sinks, rarity progression, daily bonus feel), checks age-gate/compliance requirements, and delivers structured refinement feedback to the PM. |

---

## 3. Multi-Agent Workflow Protocol

1. **Task Scoping (PM):**
   - Every task must reference its `requirement.md` phase (`1a`, `1b`, or `2`) and requirement IDs (e.g., `FR-CATCH-001`, `NFR-DATA-002`).
   - Do not pull Phase 1b or Phase 2 features into Phase 1a unless approved by the PM and human owner.
2. **File Ownership & Parallel Safety:**
   - The PM assigns clear directory/file ownership per subagent task so parallel subagents do not edit the same files simultaneously.
3. **No Silent Assumptions:**
   - Never invent product rules that contradict or extend `requirement.md`.
   - If a requirement is ambiguous, subagents report the gap to the PM; the PM resolves it from `requirement.md` or escalates to the human owner.
   - Configurable tuning values (Section 13.2 of `requirement.md`) must stay externalized in data files, never hardcoded in logic.
4. **Review & Feedback Loop:**
   - **Build:** Frontend / Backend / UIUX subagents implement the assigned slice.
   - **Verify:** **Tester** runs automated tests and edge-case checks; **BA** playtests and verifies acceptance criteria and game feel.
   - **Refine:** **PM (Neon Medium)** reviews code, test results, and BA feedback, then issues targeted refinement instructions to subagents until the Definition of Done is met.

---

## 4. Repository Structure & Architecture Standards

### 4.1 Recommended Directory Layout
```text
TapFish/
├── project.godot
├── requirement.md          # Product requirements (source of truth)
├── AGENTS.md               # This file
├── addons/                 # Third-party plugins (e.g., godot-sqlite, testing framework)
├── assets/
│   ├── art/                # Pixel art sprites, tilesets, avatar layers, UI icons
│   ├── audio/              # BGM (chiptune/lo-fi) and SFX
│   └── fonts/              # Legible pixel/UI fonts
├── data/                   # Data-driven definitions (fish, biomes, poles, bait, cosmetics, tuning)
├── src/
│   ├── autoload/           # Minimal singletons (EventBus, AppContainer / ServiceLocator)
│   ├── core/               # Pure GDScript logic (NO SceneTree/UI dependencies)
│   │   ├── catch_resolver.gd
│   │   ├── economy_service.gd
│   │   ├── world_clock.gd
│   │   ├── achievement_service.gd
│   │   └── player_state.gd
│   ├── persistence/        # Repository interface + SQLite (P1) & Supabase (P2) adapters
│   │   ├── repository.gd
│   │   ├── sqlite_repository.gd
│   │   └── migrations/
│   └── scenes/             # Godot scenes (.tscn) + presentation scripts (.gd)
│       ├── main/
│       ├── fishing/
│       ├── market/
│       ├── fishdex/
│       ├── wardrobe/
│       └── ui/
└── tests/                  # Automated unit, simulation, and persistence tests
```

### 4.2 Architectural Rules
- **Pure Core Logic (`NFR-ARCH-001`):** `src/core/` scripts must not reference UI nodes, `SceneTree`, or `OS` wall clocks directly. Inject `RandomNumberGenerator` seeds and clock/config dependencies so all math is deterministic and unit-testable.
- **Stable String IDs (`NFR-ARCH-002`):** Always reference content by stable `snake_case` string IDs (e.g., `fish_carp`, `biome_pond`, `pole_bamboo`, `hat_straw`) in code, data files, and database tables. Never store `res://` paths or array indices in save data.
- **Repository Pattern (`NFR-ARCH-004`):** Gameplay and UI code must never run raw SQL or HTTP queries. All reads/writes go through the `Repository` interface so `SQLiteRepository` (Phase 1) can be extended/migrated to `SupabaseRepository` (Phase 2) cleanly.
- **Fixed-Tick Fishing Physics (`FR-FISH-015`):** Run Catch Bar and Fish movement physics inside `_physics_process(delta)` so fight difficulty is identical regardless of device refresh rate.
- **Strict Time Separation (`FR-TIME-001`, `FR-TIME-002`):**
  - In-game clock (`1 real minute = 1 in-game hour`) advances **only** while the app is actively running.
  - Real-world date is used **only** for the daily bonus-price fish (`FR-MKT-003`).
- **Achievement Exclusivity (`FR-ACH-003`):** Market catalog queries must filter out achievement-exclusive badge (`徽章`) items.
- **Tradeability Flag (`NFR-ONL-002`):** Inventory rows must track `is_favorite` and `is_tradeable` from Day 1 (`is_tradeable = false` for offline Phase 1 catches).

---

## 5. Development Environment & Coding Standards

### 5.1 GDScript Standards
- Follow the official **Godot GDScript Style Guide**:
  - Files & folders: `snake_case` (`catch_resolver.gd`, `fishing_minigame.tscn`)
  - Classes & Nodes: `PascalCase` (`class_name CatchResolver`, `CatchBar`)
  - Functions, variables, signals: `snake_case` (`func resolve_catch()`, `signal fish_caught`)
  - Constants & Enum values: `SCREAMING_SNAKE_CASE` (`const BASE_COMMON_RATE := 0.85`)
  - Private members: leading underscore (`_internal_state`)
- **Static Typing Required:** Use explicit types for all variables, parameters, and return values (e.g., `func calculate_price(species_id: String, size: FishSize) -> int:`).
- **Encoding & Formatting:** UTF-8 (per `.editorconfig`), tabs for indentation in `.gd` files (Godot default), concise doc comments (`##`) on public classes and methods.
- **Signal Hygiene:** Prefer upward signals (`EventBus` or direct parent signals) and downward method calls. Avoid deep `get_node("../../...")` paths.

### 5.2 Pixel Art & Portrait UI Standards
- **Filtering:** All pixel-art textures must use `Nearest` filtering (no blurry linear filtering).
- **Base Resolution:** Portrait base pixel resolution is locked at **360×640** with `viewport` stretch, `expand` aspect, and mobile safe-area inset handling (`NFR-DISP-001`).
- **One-Handed Ergonomics:** Keep primary tap/hold fishing controls and bottom navigation comfortably within thumb reach in the lower half of the portrait screen (`FR-UX-002`).
- **Accessibility:** Maintain large touch targets, high contrast, and readable font sizes suitable for kids (7+) and elders (`FR-UX-003`).

### 5.3 Database Standards (SQLite → PostgreSQL)
- Use `snake_case` table and column names compatible with both SQLite and PostgreSQL (`NFR-DATA-003`).
- Every schema change requires a numbered, forward-only migration tracked in `schema_version` (`NFR-DATA-002`).
- Wrap multi-step state updates (e.g., catching a fish + updating Fishdex + awarding XP, or selling fish + adding coins) in a single **database transaction** (`NFR-DATA-004`).
- Never store secrets, API keys, or service-role tokens in the repository or client builds.

### 5.4 Compliance & Safety Guardrails
- **Neutral Age Gate (`FR-AGE-001`):** No pre-filled birth year or nudging toward an adult age.
- **Strict 13+ Entry (`FR-AGE-002`):** Users under 13 are blocked from entering the game; never bypass the age gate or collect data from under-13 users.

---

## 6. Testing & Verification Standards

Every PR or feature slice must include appropriate automated checks run by the **Tester** subagent:
1. **Unit Tests:** Pure logic in `src/core/` (catch roll rarity/size math, fallback when rarity pool is empty, XP/level caps, pricing & daily bonus, bait consumption on escape vs. kept on missed bite, Favorite sell protection).
2. **Monte Carlo Balance Simulation:** Seeded 10,000–100,000 catch simulation verifying baseline rates (`85% / 10% / 5%`) and cap enforcement.
3. **Persistence Tests:** SQLite migration from fresh DB, transactional rollback on failure, save/reload round-trip integrity.
4. **Playtest & BA Sign-Off:** **Business Analyst** verifies acceptance criteria against `requirement.md`, checks portrait ergonomics, and logs playtest feedback for PM refinement.

---

## 7. Git & Definition of Done (DoD)

### 7.1 Git Hygiene
- Keep commits small, focused, and descriptive with requirement IDs where applicable (e.g., `feat(core): implement CatchResolver rarity & size roll [FR-CATCH-001..005]`).
- Never commit `.godot/` cache files, platform build outputs (`/android/`, `/ios/`), local `.db` test files, or credentials.

### 7.2 Definition of Done
A task is **Done** only when:
- [ ] Implementation matches the referenced `FR-*` / `NFR-*` requirements in `requirement.md` with no undocumented scope creep.
- [ ] All GDScript files pass Godot parse/type checks with zero errors.
- [ ] **Tester** automated tests pass (unit, edge-case, and DB tests where applicable).
- [ ] **BA** playtest/acceptance review is complete with no blocking issues.
- [ ] **PM (Gemini Neon Medium)** has reviewed and approved the deliverable.
